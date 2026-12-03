import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/portability/legacy_payload.dart';

Map<String, dynamic> payload() => {
  'version': 1,
  'sourceId': '12345678-1234-1234-1234-123456789abc',
  'ownerId': 7,
  'excludedUnowned': 2,
  'tables': {
    for (final table in [
      'entries',
      'medications',
      'medication_logs',
      'medication_dose_changes',
      'insights',
      'user_notification_settings',
      'ai_findings',
      'user_ai_settings',
      'state_periods',
      'ai_chat_messages',
      'episode_warnings',
    ])
      table: <dynamic>[],
  },
};

Map<String, dynamic> entry(int id, num? sleep) => {
  'id': id,
  'date': '2024-02-29',
  'activity': '',
  'effect': '',
  'mood_score': 5,
  'sleep_hours': sleep,
  'created_at': '2024-01-01T10:00:00+02:00',
  'user_id': 7,
  'energy': null,
  'anxiety': null,
  'focus': null,
  'note': null,
  'template': null,
  'state_label': null,
  'state_period_id': null,
  'aggression': null,
};

LegacyPayload parse(Map<String, dynamic> value) =>
    LegacyPayload.parse(utf8.encode(jsonEncode(value)));

void main() {
  test(
    'converts sleep, preserves originals, timestamps and immutable data',
    () {
      final data = payload();
      data['tables']['entries'].addAll([
        entry(1, 7.2),
        entry(2, 7.21),
        entry(3, null),
        entry(4, 0),
        entry(5, -1),
        entry(6, 25.5),
      ]);
      final result = parse(data);
      final rows = result.tables['entries']!;
      expect(rows.map((r) => r.sleep!.minutes), [
        432,
        433,
        null,
        0,
        null,
        1530,
      ]);
      expect(rows[0].sleep!.originalHours, isNull);
      expect(rows[1].sleep!.originalHours, 7.21);
      expect(rows[4].sleep!.originalHours, -1);
      expect(result.negativeSleepCount, 1);
      expect(result.excludedUnowned, 2);
      expect(rows.first.createdAtUtc, DateTime.utc(2024, 1, 1, 8));
      expect(() => rows.first.values['note'] = 'x', throwsUnsupportedError);
      expect(() => rows.clear(), throwsUnsupportedError);
    },
  );

  test('resolves same-owner links and leaves absent soft links unresolved', () {
    final data = payload();
    final a = entry(1, null)..['state_period_id'] = 10;
    final b = entry(2, null)..['state_period_id'] = 11;
    data['tables']['entries'].addAll([a, b]);
    data['tables']['state_periods'].add({
      'id': 10,
      'user_id': 7,
      'label': 'x',
      'started_at': 'unknown zone',
      'ended_at': null,
      'notes': null,
      'created_at': 'x',
    });
    final rows = parse(data).tables['entries']!;
    expect(rows[0].links['state_period_id']!.resolved, isTrue);
    expect(rows[1].links['state_period_id']!.resolved, isFalse);
    expect(rows[1].links['state_period_id']!.sourceId, 11);
  });

  test('rejects wrong owner, duplicate IDs, fields, dates and overflow', () {
    for (final mutation in <void Function(Map<String, dynamic>)>[
      (p) => p['tables']['entries'].add(entry(1, null)..['user_id'] = 8),
      (p) => p['tables']['entries'].addAll([entry(1, null), entry(1, null)]),
      (p) => p['tables']['entries'].add(entry(1, null)..['secret'] = 'private'),
      (p) =>
          p['tables']['entries'].add(entry(1, null)..['date'] = '2023-02-29'),
      (p) => p['tables']['entries'].add(entry(1, 1e30)),
      (p) => p['tables'].remove('insights'),
      (p) => p['version'] = 2,
    ]) {
      final p = payload();
      mutation(p);
      expect(() => parse(p), throwsA(isA<LegacyPayloadException>()));
    }
  });

  test('rejects malformed, duplicate and deep JSON without leaking text', () {
    for (final input in [
      '{"private":"secret","private":1}',
      '[${'[' * 40}0${']' * 40}]',
      '{"secret":',
    ]) {
      try {
        LegacyPayload.parse(utf8.encode(input));
        fail('expected rejection');
      } on LegacyPayloadException catch (error) {
        expect(error.toString(), isNot(contains('secret')));
      }
    }
  });

  test('preserves timezone uncertainty and enforces field size', () {
    final p = payload();
    p['tables']['entries'].add(
      entry(1, null)..['created_at'] = '2024-01-01 10:00:00',
    );
    expect(parse(p).tables['entries']!.first.createdAtUtc, isNull);
    p['tables']['entries'][0]['note'] = 'é' * (128 * 1024 + 1);
    expect(() => parse(p), throwsA(isA<LegacyPayloadException>()));
  });
  test('rejects integer wrap, invalid owner and oversized integer lexemes', () {
    for (final hours in [153722867280912931, 9223372036854775807]) {
      final p = payload();
      p['tables']['entries'].add(entry(1, hours));
      expect(
        () => parse(p),
        throwsA(
          isA<LegacyPayloadException>().having(
            (e) => e.code,
            'code',
            'sleep_overflow',
          ),
        ),
      );
    }
    final p = payload()..['ownerId'] = 0;
    expect(() => parse(p), throwsA(isA<LegacyPayloadException>()));
    final raw = jsonEncode(payload())
        .replaceFirst('"ownerId":7', '"ownerId":18446744073709551623');
    expect(
      () => LegacyPayload.parse(utf8.encode(raw)),
      throwsA(isA<LegacyPayloadException>()),
    );
  });

  test('rejects lone surrogates and invalid zoned dates', () {
    final raw = jsonEncode(payload()).replaceFirst(
      '"excludedUnowned":2',
      r'"excludedUnowned":2,"bad":"\ud800"',
    );
    expect(
      () => LegacyPayload.parse(utf8.encode(raw)),
      throwsA(
        isA<LegacyPayloadException>().having((e) => e.code, 'code', 'unicode'),
      ),
    );
    for (final value in [
      '2023-02-29T10:00:00Z',
      '2024-01-01T25:00:00+02:00',
      '2024-01-01T10:00:00+24:00',
    ]) {
      final p = payload();
      p['tables']['entries'].add(entry(1, null)..['created_at'] = value);
      expect(
        () => parse(p),
        throwsA(
          isA<LegacyPayloadException>().having(
            (e) => e.code,
            'code',
            'date.entries.created_at',
          ),
        ),
      );
    }
  });
  test('maps legacy diary fields to canonical scale identities', () {
    final data = payload();
    final full = entry(1, null)
      ..['mood_score'] = 0
      ..['energy'] = 0
      ..['anxiety'] = 10
      ..['focus'] = 7
      ..['aggression'] = 0;
    data['tables']['entries'].addAll([entry(2, null), full]);
    final rows = parse(data).tables['entries']!;
    // Отсутствующие поля остаются пропусками, а не нулями.
    expect(rows[0].toEntry().ratings, {'mood': 5});
    expect(rows[1].toEntry().ratings, {
      'mood': 0,
      'energy': 0,
      'anxiety': 10,
      'focus': 7,
      'aggression': 0,
    });
    expect(rows[1].toEntry().stateLabel, isNull);
    for (final mutation in <void Function(Map<String, dynamic>)>[
      (m) => m..['mood_score'] = 11,
      (m) => m..['aggression'] = -1,
    ]) {
      final mutated = entry(1, null);
      final p = payload();
      mutation(mutated);
      p['tables']['entries'].add(mutated);
      final code = p['tables']['entries'].single['mood_score'] == 11
          ? 'field.entries.mood_score'
          : 'field.entries.aggression';
      expect(
        () => parse(p).tables['entries']!.single.toEntry(),
        throwsA(
          isA<LegacyPayloadException>().having((e) => e.code, 'code', code),
        ),
      );
    }
  });
}
