from contextlib import closing
import json
import os
import sqlite3
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

import legacy_export as exporter

SOURCE = '12345678-1234-4234-8234-123456789abc'
PASSWORD = 'пароль🔐e\u0301'
MIGRATIONS_DDL = 'CREATE TABLE schema_migrations (id BIGINT UNIQUE NOT NULL, applied TIMESTAMP, description VARCHAR(1024))'


class ExportTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.database = Path(self.temp.name) / 'source.sqlite'
        self.output = Path(self.temp.name) / 'out.gmlegacy'
        with closing(sqlite3.connect(self.database)) as db, db:
            for name, columns in {**exporter.TABLES, **exporter.EXCLUDED}.items():
                db.execute(f'CREATE TABLE "{name}" (' + ', '.join(f'"{column}"' for column in columns) + ')')
            db.execute(MIGRATIONS_DDL)
            db.execute("INSERT INTO schema_migrations (id, applied, description) VALUES (1, 1700000000000, '001-init')")
            db.execute("INSERT INTO users (id, password_hash) VALUES (1, 'secret-hash'), (2, 'foreign-hash')")
            db.execute("INSERT INTO entries (id, user_id, date, note, sleep_hours, aggression) VALUES (1, 1, '2020-01-01', 'личное', 7.2, NULL), (2, 2, '2020-01-02', 'foreign-content', 8, 2), (3, NULL, '2020-01-03', 'unowned-content', 9, 3)")
            db.execute("INSERT INTO push_subscriptions (id, user_id, auth) VALUES (1, 1, 'push-secret')")
            db.execute("INSERT INTO user_ai_settings (user_id, master_enabled, episode_warning_enabled) VALUES (1, 0, 1)")

    def run_export(self, **kwargs):
        args = dict(source_path=self.database, output_path=self.output, owner=1, source_id=SOURCE, password=PASSWORD)
        args.update(kwargs)
        exporter.export(**args)

    def decrypt(self):
        data = self.output.read_bytes()
        self.assertEqual(data[:9], b'GMLEGACY\x01')
        key = PBKDF2HMAC(algorithm=hashes.SHA256(), length=32, salt=data[9:25], iterations=600000).derive(PASSWORD.encode('utf-8'))
        plaintext = AESGCM(key).decrypt(data[25:37], data[37:], data[:37])
        return data, plaintext, json.loads(plaintext)

    def test_roundtrip_private_and_source_unchanged(self):
        before = self.database.read_bytes()
        self.run_export()
        self.assertEqual(before, self.database.read_bytes())
        self.assertEqual(os.stat(self.output).st_mode & 0o777, 0o600)
        data, plaintext, payload = self.decrypt()
        self.assertNotIn('личное'.encode(), data)
        for secret in (b'secret-hash', b'push-secret', b'foreign-content', b'unowned-content'):
            self.assertNotIn(secret, plaintext)
        self.assertEqual(set(payload), {'version', 'sourceId', 'ownerId', 'excludedUnowned', 'tables'})
        self.assertEqual((payload['version'], payload['sourceId'], payload['ownerId'], payload['excludedUnowned']), (1, SOURCE, 1, 1))
        self.assertEqual(set(payload['tables']), set(exporter.TABLES))
        row = payload['tables']['entries'][0]
        self.assertEqual(set(row), set(exporter.TABLES['entries']))
        self.assertEqual((row['note'], row['sleep_hours'], row['aggression']), ('личное', 7.2, None))
        self.assertEqual(payload['tables']['user_ai_settings'][0]['master_enabled'], 0)
        self.assertTrue(all(r['user_id'] == 1 for rows in payload['tables'].values() for r in rows))
        corrupted = bytearray(data)
        corrupted[-1] ^= 1
        key = PBKDF2HMAC(algorithm=hashes.SHA256(), length=32, salt=data[9:25], iterations=600000).derive(PASSWORD.encode('utf-8'))
        with self.assertRaises(InvalidTag):
            AESGCM(key).decrypt(data[25:37], bytes(corrupted[37:]), data[:37])

    def test_reject_invalid_and_existing_output(self):
        for args in ({'owner': 0}, {'owner': 999}, {'source_id': SOURCE.upper()}, {'password': ''}):
            with self.subTest(args=args), self.assertRaises(exporter.ExportError):
                self.run_export(**args)
            self.assertFalse(self.output.exists())
        self.output.write_bytes(b'keep')
        with self.assertRaises(FileExistsError):
            self.run_export()
        self.assertEqual(self.output.read_bytes(), b'keep')

    def test_reject_unknown_schema(self):
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('ALTER TABLE entries ADD COLUMN private_extra TEXT')
        with self.assertRaises(exporter.ExportError):
            self.run_export()
        self.assertFalse(self.output.exists())

    def test_reject_sqlite_prefix_lookalike(self):
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('CREATE TABLE sqliteXprivate (secret TEXT)')
        with self.assertRaises(exporter.ExportError):
            self.run_export()
        self.assertFalse(self.output.exists())

    def test_reject_unknown_migration_table(self):
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('CREATE TABLE migrations (id INTEGER)')
        with self.assertRaises(exporter.ExportError):
            self.run_export()
        self.assertFalse(self.output.exists())

    def test_reject_unknown_migration_table_shape(self):
        for ddl in (
            'CREATE TABLE schema_migrations (id BIGINT UNIQUE NOT NULL, applied TIMESTAMP, description VARCHAR(1024), extra TEXT)',
            'CREATE TABLE schema_migrations (id BIGINT UNIQUE NOT NULL, applied TIMESTAMP)',
            'CREATE TABLE schema_migrations (id BIGINT UNIQUE NOT NULL, applied TEXT, description VARCHAR(1024))',
            'CREATE TABLE schema_migrations (id BIGINT, applied TIMESTAMP, description VARCHAR(1024))',
        ):
            with self.subTest(ddl=ddl):
                with closing(sqlite3.connect(self.database)) as db, db:
                    db.execute('DROP TABLE schema_migrations')
                    db.execute(ddl)
                with self.assertRaises(exporter.ExportError):
                    self.run_export()
                self.assertFalse(self.output.exists())

    def test_reject_migration_view_and_missing_table(self):
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('DROP TABLE schema_migrations')
            db.execute('CREATE VIEW schema_migrations AS SELECT 1 AS id, 1 AS applied, 1 AS description')
        with self.assertRaises(exporter.ExportError):
            self.run_export()
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('DROP VIEW schema_migrations')
        with self.assertRaises(exporter.ExportError):
            self.run_export()
        self.assertFalse(self.output.exists())

    def test_migration_reserved_row_is_not_exported(self):
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('INSERT INTO schema_migrations (id) VALUES (-1)')
        self.run_export()
        _data, plaintext, payload = self.decrypt()
        self.assertEqual(set(payload['tables']), set(exporter.TABLES))
        self.assertNotIn(b'001-init', plaintext)

    def test_utf16_text_limits_are_utf8_bytes(self):
        database = Path(self.temp.name) / 'utf16.sqlite'
        with closing(sqlite3.connect(database)) as db, db:
            db.execute("PRAGMA encoding = 'UTF-16'")
            for name, columns in {**exporter.TABLES, **exporter.EXCLUDED}.items():
                db.execute(f'CREATE TABLE "{name}" (' + ', '.join(f'"{column}"' for column in columns) + ')')
            db.execute(MIGRATIONS_DDL)
            db.execute('INSERT INTO users (id) VALUES (1)')
            db.execute('INSERT INTO entries (id, user_id, note) VALUES (1, 1, ?)', ('a' * exporter.MAX_TEXT,))
        self.run_export(source_path=database)
        self.assertEqual(len(self.decrypt()[2]['tables']['entries'][0]['note']), exporter.MAX_TEXT)
        self.output.unlink()
        with closing(sqlite3.connect(database)) as db, db:
            db.execute('UPDATE entries SET note = ?', ('漢' * (exporter.MAX_TEXT // 3 + 1),))
        with self.assertRaises(exporter.ExportError):
            self.run_export(source_path=database)
        self.assertFalse(self.output.exists())

    def test_oversize_and_bounded_payload(self):
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('UPDATE entries SET note = ? WHERE id = 1', ('я' * (exporter.MAX_TEXT // 2 + 1),))
        with self.assertRaises(exporter.ExportError):
            self.run_export()
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute("UPDATE entries SET note = 'small' WHERE id = 1")
        with patch.object(exporter, 'MAX_FILE', 100), self.assertRaises(exporter.ExportError):
            self.run_export()
        self.assertFalse(self.output.exists())

    def test_references(self):
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('UPDATE entries SET state_period_id = 42 WHERE id = 1')
        self.run_export()  # Missing soft targets are retained.
        self.output.unlink()
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('INSERT INTO state_periods (id, user_id) VALUES (42, 2)')
        with self.assertRaises(exporter.ExportError):
            self.run_export()
        with closing(sqlite3.connect(self.database)) as db, db:
            db.execute('UPDATE entries SET state_period_id = NULL WHERE id = 1')
            db.execute('INSERT INTO medication_logs (id, user_id, medication_id) VALUES (1, 1, 123)')
        with self.assertRaises(exporter.ExportError):
            self.run_export()


if __name__ == '__main__':
    unittest.main()
