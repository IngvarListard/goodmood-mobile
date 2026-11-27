#!/usr/bin/env python3
"""Export one legacy SQLite owner to a password-encrypted .gmlegacy file."""
import argparse
import getpass
import json
import math
import os
import sqlite3
import sys
import uuid
import warnings
from pathlib import Path

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from cryptography.hazmat.primitives.kdf.pbkdf2 import PBKDF2HMAC

MAX_FILE = 32 * 1024 * 1024
MAX_TEXT = 256 * 1024
HEADER_SIZE = 37
TAG_SIZE = 16

# Every column of every tracked table is classified; excluded tables are never read.
TABLES = {
    'entries': 'id date activity effect mood_score sleep_hours created_at user_id energy anxiety focus note template state_label state_period_id aggression',
    'medications': 'id user_id name dose dose_unit schedule active sensitive notes created_at updated_at',
    'medication_logs': 'id user_id medication_id log_date scheduled_time status taken_at actual_dose notes created_at',
    'medication_dose_changes': 'id medication_id user_id previous_dose new_dose changed_at reason',
    'insights': 'id user_id context category advice_to_self identity state_label entry_id created_at updated_at',
    'user_notification_settings': 'user_id slot enabled time last_summary_date last_slot_shown',
    'ai_findings': 'id user_id type content confidence source_refs feedback hidden created_at',
    'user_ai_settings': 'user_id master_enabled correlations_enabled labels_enabled advice_enabled allow_novel_advice episode_warning_enabled',
    'state_periods': 'id user_id label started_at ended_at notes created_at',
    'ai_chat_messages': 'id user_id role content created_at session_id',
    'episode_warnings': 'id user_id type pattern_description confidence feedback dismissed created_at',
}
EXCLUDED = {
    'users': 'id email password_hash display_name role created_at',
    'push_subscriptions': 'id user_id endpoint p256dh auth created_at',
}
# Migratus bookkeeping (migratus/database.clj 1.6.7); service metadata, never exported.
# Explicit (column, declared type, notnull) shape, not just a table-name allowlist.
SERVICE = {
    'schema_migrations': (('id', 'BIGINT', 1), ('applied', 'TIMESTAMP', 0), ('description', 'VARCHAR(1024)', 0)),
}
TABLES = {name: columns.split() for name, columns in TABLES.items()}
EXCLUDED = {name: columns.split() for name, columns in EXCLUDED.items()}


class ExportError(Exception):
    pass


def validate_schema(db):
    expected = {**TABLES, **EXCLUDED}
    objects = db.execute("SELECT name, type FROM sqlite_schema WHERE substr(name, 1, 7) != 'sqlite_' AND type IN ('table', 'view')").fetchall()
    if {(name, kind) for name, kind in objects} != {(name, 'table') for name in {**expected, **SERVICE}}:
        raise ExportError('Unclassified or missing schema object')
    for name, columns in expected.items():
        # table_xinfo includes generated and hidden columns, unlike table_info.
        actual = db.execute(f'PRAGMA table_xinfo("{name}")').fetchall()
        if len(actual) != len(columns) or {row[1] for row in actual} != set(columns) or any(row[6] for row in actual):
            raise ExportError('Unclassified or missing schema column')
    for name, columns in SERVICE.items():
        actual = db.execute(f'PRAGMA table_xinfo("{name}")').fetchall()
        if {(row[1], (row[2] or '').upper(), row[3], row[4], row[5], row[6]) for row in actual} != {
            (column, kind, notnull, None, 0, 0) for column, kind, notnull in columns
        }:
            raise ExportError('Unclassified service table schema')


def make_payload(db, owner, source):
    if isinstance(owner, bool) or not isinstance(owner, int) or owner <= 0 or owner > 2**63 - 1:
        raise ExportError('Invalid owner ID')
    try:
        if str(uuid.UUID(source)) != source:
            raise ValueError()
    except (ValueError, TypeError, AttributeError):
        raise ExportError('Source ID must be a canonical lowercase UUID') from None
    validate_schema(db)
    if db.execute('SELECT 1 FROM users WHERE id = ?', (owner,)).fetchone() is None:
        raise ExportError('Owner not found')
    for table, column, target, hard in (
        ('entries', 'state_period_id', 'state_periods', False),
        ('insights', 'entry_id', 'entries', False),
        ('medication_logs', 'medication_id', 'medications', True),
        ('medication_dose_changes', 'medication_id', 'medications', True),
    ):
        # Existence checks never fetch another owner's content.
        foreign = f'EXISTS (SELECT 1 FROM "{target}" t WHERE t.id = s."{column}" AND (t.user_id IS NULL OR t.user_id != ?))'
        missing = f'NOT EXISTS (SELECT 1 FROM "{target}" t WHERE t.id = s."{column}" AND t.user_id = ?)'
        predicate = f'(s."{column}" IS NULL OR {foreign} OR {missing})' if hard else f'(s."{column}" IS NOT NULL AND {foreign})'
        params = (owner, owner, owner) if hard else (owner, owner)
        if db.execute(f'SELECT 1 FROM "{table}" s WHERE s.user_id = ? AND {predicate} LIMIT 1', params).fetchone():
            raise ExportError('Invalid owner or missing referenced record')
    excluded = db.execute('SELECT count(*) FROM entries WHERE user_id IS NULL').fetchone()[0]
    limit = MAX_FILE - HEADER_SIZE - TAG_SIZE
    payload = bytearray()

    def append(data):
        if len(payload) + len(data) > limit:
            raise ExportError('Transfer file exceeds size limit')
        payload.extend(data)

    def encode(value):
        return json.dumps(value, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')

    append(b'{"version":1,"sourceId":' + encode(source) + b',"ownerId":' + encode(owner) + b',"excludedUnowned":' + encode(excluded) + b',"tables":{')
    for table_index, (table, columns) in enumerate(TABLES.items()):
        if table_index:
            append(b',')
        append(encode(table) + b':[')
        # Test byte lengths in SQLite before materializing potentially huge values.
        oversized = ' OR '.join(f'(typeof("{c}") = \'text\' AND length(CAST("{c}" AS BLOB)) > ?)' for c in columns)
        if db.execute(f'SELECT 1 FROM "{table}" WHERE user_id = ? AND ({oversized}) LIMIT 1', (owner, *([2 * MAX_TEXT] * len(columns)))).fetchone():
            raise ExportError('Text field exceeds size limit')
        selection = ','.join(f'"{c}"' for c in columns)
        for row_index, row in enumerate(db.execute(f'SELECT {selection} FROM "{table}" WHERE user_id = ?', (owner,))):
            if row_index:
                append(b',')
            for value in row:
                if not (value is None or isinstance(value, (str, int, float))) or isinstance(value, float) and not math.isfinite(value):
                    raise ExportError('Unsupported SQLite value')
                if isinstance(value, str) and len(value.encode('utf-8')) > MAX_TEXT:
                    raise ExportError('Text field exceeds size limit')
            append(encode(dict(zip(columns, row))))
        append(b']')
    append(b'}}')
    return bytes(payload)


def export(source_path, output_path, owner, source_id, password):
    if not password:
        raise ExportError('Password must not be empty')
    # URI escaping also prevents database filenames from becoming URI options.
    uri = Path(source_path).resolve().as_uri() + '?mode=ro'
    db = sqlite3.connect(uri, uri=True)
    try:
        db.execute('PRAGMA query_only = ON')
        db.execute('BEGIN')
        payload = make_payload(db, owner, source_id)
    finally:
        db.close()
    salt, nonce = os.urandom(16), os.urandom(12)
    header = b'GMLEGACY\x01' + salt + nonce
    key = PBKDF2HMAC(algorithm=hashes.SHA256(), length=32, salt=salt, iterations=600000).derive(password.encode('utf-8'))
    ciphertext = AESGCM(key).encrypt(nonce, payload, header)
    fd = os.open(output_path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(fd, 'wb') as out:
            out.write(header)
            out.write(ciphertext)
    except BaseException:
        try:
            os.unlink(output_path)
        except OSError:
            pass
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('database', help='legacy SQLite database (read only)')
    parser.add_argument('output', help='new encrypted transfer file')
    parser.add_argument('--owner', type=int, required=True, help='legacy users.id')
    parser.add_argument('--source-id', required=True, help='stable UUID of the legacy installation')
    args = parser.parse_args()
    try:
        with warnings.catch_warnings():
            warnings.simplefilter('error', getpass.GetPassWarning)
            password = getpass.getpass('Transfer password: ')
            if password != getpass.getpass('Confirm transfer password: '):
                raise ExportError('Passwords do not match')
        export(args.database, args.output, args.owner, args.source_id, password)
    except (ExportError, sqlite3.Error, OSError, UnicodeError, ValueError, OverflowError, EOFError, KeyboardInterrupt, getpass.GetPassWarning) as error:
        # Database errors and filesystem paths may contain private information.
        print(str(error) if isinstance(error, ExportError) else 'Export failed; source and destination were not changed.', file=sys.stderr)
        return 1
    print('Encrypted transfer created.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
