import 'dart:convert';

import '../entries/entry.dart';

/// A rejected transfer never includes source data in its error message.
class LegacyPayloadException implements Exception {
  const LegacyPayloadException(this.code);
  final String code;
  @override
  String toString() => 'LegacyPayloadException: $code';
}

class LegacySleep {
  const LegacySleep(this.minutes, this.originalHours, this.negative);
  final int? minutes;

  /// Non-null when the source value must be archived.
  final num? originalHours;
  final bool negative;
}

class LegacyLink {
  const LegacyLink(this.table, this.sourceId, this.resolved);
  final String table;
  final int sourceId;

  /// Only true for a target in this payload with the same owner.
  final bool resolved;
}

class LegacyRow {
  const LegacyRow(this.values, this.links, this.sleep, this.createdAtUtc);
  final Map<String, Object?> values;
  final Map<String, LegacyLink> links;
  final LegacySleep? sleep;

  /// Null when the source timestamp does not explicitly specify a timezone.
  final DateTime? createdAtUtc;

  /// Converts only the diary projection; source values remain intact for
  /// archive hashing and for the unchanged transfer format.
  Entry toEntry() {
    final rawLabel = values['state_label'];
    final ratings = <String, int>{};
    for (final field in _legacyRatingFields.entries) {
      final value = values[field.value] as int?;
      if (value == null) continue;
      if (value < 0 || value > 10) _fail('field.entries.${field.value}');
      ratings[field.key] = value;
    }
    return Entry(
      date: DateTime.parse(values['date'] as String),
      ratings: ratings,
      sleepMinutes: sleep?.minutes,
      note: values['note'] as String?,
      stateLabel: StateLabel.values
          .where((label) => label.name == rawLabel)
          .firstOrNull,
    );
  }
}

class LegacyPayload {
  const LegacyPayload._(
    this.sourceId,
    this.ownerId,
    this.excludedUnowned,
    this.negativeSleepCount,
    this.tables,
  );
  final String sourceId;
  final int ownerId;
  final int excludedUnowned;
  final int negativeSleepCount;
  final Map<String, List<LegacyRow>> tables;

  /// [bytes] must already have passed authentication on Android.
  static LegacyPayload parse(List<int> bytes) {
    try {
      // The encrypted envelope consumes 53 bytes of the total file limit.
      if (bytes.length > 32 * 1024 * 1024 - 53) _fail('size');
      final text = utf8.decode(bytes);
      _JsonGuard(text).check();
      final root = jsonDecode(text);
      if (root is! Map<String, dynamic> ||
          !_exact(root, {
            'version',
            'sourceId',
            'ownerId',
            'excludedUnowned',
            'tables',
          })) {
        _fail('schema');
      }
      if (root['version'] is! int || root['version'] != 1) _fail('version');
      final source = root['sourceId'];
      if (source is! String ||
          !RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
          ).hasMatch(source)) {
        _fail('source');
      }
      final owner = root['ownerId'];
      final excluded = root['excludedUnowned'];
      if (!_integer(owner) || (owner as int) <= 0) _fail('owner');
      if (!_integer(excluded) || (excluded as int) < 0) {
        _fail('excluded_unowned');
      }
      final input = root['tables'];
      if (input is! Map<String, dynamic> ||
          !_exact(input, _schemas.keys.toSet())) {
        _fail('schema');
      }
      final result = <String, List<LegacyRow>>{};
      final ids = <String, Set<int>>{};
      var negatives = 0;
      for (final table in _schemas.keys) {
        final rows = input[table];
        if (rows is! List) _fail('schema');
        final seen = <Object>{};
        final typed = <LegacyRow>[];
        ids[table] = <int>{};
        for (final item in rows) {
          if (item is! Map<String, dynamic> ||
              !_exact(item, _schemas[table]!.keys.toSet())) {
            _fail('schema.$table');
          }
          for (final column in _schemas[table]!.entries) {
            final value = item[column.key];
            final kind = column.value;
            if (value == null) {
              if (!kind.endsWith('?')) _fail('field.$table.${column.key}');
              continue;
            }
            final base = kind.replaceAll('?', '');
            if (base == 'i' && !_integer(value) ||
                base == 'r' && (value is! num || !value.isFinite) ||
                base == 's' && value is! String) {
              _fail('field.$table.${column.key}');
            }
            if (value is String && utf8.encode(value).length > 256 * 1024) {
              _fail('size');
            }
          }
          if (item['user_id'] != owner) _fail('owner');
          final Object identity = table == 'user_ai_settings'
              ? owner
              : table == 'user_notification_settings'
              ? item['slot'] as String
              : item['id'] as int;
          if (!seen.add(identity)) _fail('duplicate');
          if (item.containsKey('id')) ids[table]!.add(item['id'] as int);
          for (final date
              in table == 'entries'
                  ? ['date']
                  : table == 'medication_logs'
                  ? ['log_date']
                  : <String>[]) {
            if (!_calendarDate(item[date] as String)) _fail('date');
          }
          LegacySleep? sleep;
          if (table == 'entries') {
            final hours = item['sleep_hours'] as num?;
            if (hours == null) {
              sleep = const LegacySleep(null, null, false);
            } else if (hours < 0) {
              sleep = LegacySleep(null, hours, true);
              negatives++;
            } else {
              final int rounded;
              if (hours is int) {
                if (hours > 9223372036854775807 ~/ 60) _fail('sleep_overflow');
                rounded = hours * 60;
              } else {
                final minutes = hours * 60;
                if (!minutes.isFinite || minutes >= 9223372036854775808.0) {
                  _fail('sleep_overflow');
                }
                rounded = minutes.round();
              }
              sleep = LegacySleep(
                rounded,
                rounded / 60 == hours ? null : hours,
                false,
              );
            }
          }
          final createdAtUtc = table == 'entries'
              ? _utcTimestamp(item['created_at'] as String)
              : null;
          typed.add(
            LegacyRow(
              Map<String, Object?>.unmodifiable(item),
              const {},
              sleep,
              createdAtUtc,
            ),
          );
        }
        result[table] = typed;
      }
      for (final entry in result.entries) {
        final links = _links[entry.key];
        if (links == null) continue;
        result[entry.key] = entry.value.map((row) {
          final resolved = <String, LegacyLink>{};
          for (final link in links.entries) {
            final id = row.values[link.key] as int?;
            if (id == null) continue;
            final found = ids[link.value]!.contains(id);
            if (!found &&
                (entry.key == 'medication_logs' ||
                    entry.key == 'medication_dose_changes')) {
              _fail('link');
            }
            resolved[link.key] = LegacyLink(link.value, id, found);
          }
          return LegacyRow(
            row.values,
            Map.unmodifiable(resolved),
            row.sleep,
            row.createdAtUtc,
          );
        }).toList();
      }
      return LegacyPayload._(
        source,
        owner,
        excluded,
        negatives,
        Map.unmodifiable(
          result.map(
            (key, value) => MapEntry(key, List<LegacyRow>.unmodifiable(value)),
          ),
        ),
      );
    } on LegacyPayloadException {
      rethrow;
    } catch (_) {
      throw const LegacyPayloadException('format');
    }
  }
}

Never _fail(String code) => throw LegacyPayloadException(code);
DateTime? _utcTimestamp(String value) {
  if (!RegExp(r'(?:[zZ]|[+-]\d{2}:?\d{2})$').hasMatch(value)) return null;
  final match = RegExp(
    r'^(\d{4}-\d{2}-\d{2})[Tt ](\d{2}):(\d{2}):(\d{2})(?:\.\d+)?([zZ]|[+-]\d{2}:?\d{2})$',
  ).firstMatch(value);
  if (match == null ||
      !_calendarDate(match[1]!) ||
      int.parse(match[2]!) > 23 ||
      int.parse(match[3]!) > 59 ||
      int.parse(match[4]!) > 59) {
    _fail('date.entries.created_at');
  }
  final zone = match[5]!;
  if (zone.length > 1) {
    final digits = zone.substring(1).replaceAll(':', '');
    if (int.parse(digits.substring(0, 2)) > 23 ||
        int.parse(digits.substring(2)) > 59) {
      _fail('date.entries.created_at');
    }
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null) _fail('date.entries.created_at');
  return parsed.toUtc();
}

bool _integer(Object? value) =>
    value is int &&
    value >= -9223372036854775808 &&
    value <= 9223372036854775807;
bool _exact(Map<String, dynamic> map, Set<String> keys) =>
    map.length == keys.length && map.keys.every(keys.contains);
bool _calendarDate(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
  final y = int.parse(value.substring(0, 4));
  final m = int.parse(value.substring(5, 7));
  final d = int.parse(value.substring(8, 10));
  if (y == 0 || m < 1 || m > 12 || d < 1) return false;
  return d <= DateTime.utc(y, m + 1, 0).day;
}

const _links = <String, Map<String, String>>{
  'entries': {'state_period_id': 'state_periods'},
  'insights': {'entry_id': 'entries'},
  'medication_logs': {'medication_id': 'medications'},
  'medication_dose_changes': {'medication_id': 'medications'},
};

const _legacyRatingFields = {
  'mood': 'mood_score',
  'energy': 'energy',
  'anxiety': 'anxiety',
  'focus': 'focus',
  'aggression': 'aggression',
};

// i = SQLite INTEGER, r = REAL, s = TEXT; ? indicates nullable.
const _schemas = <String, Map<String, String>>{
  'entries': {
    'id': 'i',
    'date': 's',
    'activity': 's',
    'effect': 's',
    'mood_score': 'i',
    'sleep_hours': 'r?',
    'created_at': 's',
    'user_id': 'i',
    'energy': 'i?',
    'anxiety': 'i?',
    'focus': 'i?',
    'note': 's?',
    'template': 's?',
    'state_label': 's?',
    'state_period_id': 'i?',
    'aggression': 'i?',
  },
  'medications': {
    'id': 'i',
    'user_id': 'i',
    'name': 's',
    'dose': 'r',
    'dose_unit': 's',
    'schedule': 's',
    'active': 'i',
    'sensitive': 'i',
    'notes': 's?',
    'created_at': 's',
    'updated_at': 's',
  },
  'medication_logs': {
    'id': 'i',
    'user_id': 'i',
    'medication_id': 'i',
    'log_date': 's',
    'scheduled_time': 's',
    'status': 's',
    'taken_at': 's?',
    'actual_dose': 'r?',
    'notes': 's?',
    'created_at': 's',
  },
  'medication_dose_changes': {
    'id': 'i',
    'medication_id': 'i',
    'user_id': 'i',
    'previous_dose': 'r',
    'new_dose': 'r',
    'changed_at': 's',
    'reason': 's?',
  },
  'insights': {
    'id': 'i',
    'user_id': 'i',
    'context': 's',
    'category': 's',
    'advice_to_self': 's',
    'identity': 's?',
    'state_label': 's?',
    'entry_id': 'i?',
    'created_at': 's',
    'updated_at': 's',
  },
  'user_notification_settings': {
    'user_id': 'i',
    'slot': 's',
    'enabled': 'i',
    'time': 's',
    'last_summary_date': 's?',
    'last_slot_shown': 's?',
  },
  'ai_findings': {
    'id': 'i',
    'user_id': 'i',
    'type': 's',
    'content': 's',
    'confidence': 's?',
    'source_refs': 's?',
    'feedback': 's?',
    'hidden': 'i',
    'created_at': 's',
  },
  'user_ai_settings': {
    'user_id': 'i',
    'master_enabled': 'i',
    'correlations_enabled': 'i',
    'labels_enabled': 'i',
    'advice_enabled': 'i',
    'allow_novel_advice': 'i',
    'episode_warning_enabled': 'i',
  },
  'state_periods': {
    'id': 'i',
    'user_id': 'i',
    'label': 's',
    'started_at': 's',
    'ended_at': 's?',
    'notes': 's?',
    'created_at': 's',
  },
  'ai_chat_messages': {
    'id': 'i',
    'user_id': 'i',
    'role': 's',
    'content': 's',
    'created_at': 's',
    'session_id': 'i',
  },
  'episode_warnings': {
    'id': 'i',
    'user_id': 'i',
    'type': 's',
    'pattern_description': 's',
    'confidence': 'r',
    'feedback': 's?',
    'dismissed': 'i',
    'created_at': 's',
  },
};

// Detect duplicate object keys before jsonDecode discards them, and bound nesting.
class _JsonGuard {
  _JsonGuard(this.text);
  final String text;
  int pos = 0;
  void check() {
    _value(0);
    _space();
    if (pos != text.length) _fail('format');
  }

  void _space() {
    while (pos < text.length && ' \n\r\t'.contains(text[pos])) {
      pos++;
    }
  }

  String _string() {
    final start = pos++;
    while (pos < text.length) {
      final c = text[pos++];
      if (c == '\\') {
        if (pos >= text.length) _fail('format');
        pos++;
      } else if (c == '"') {
        final value = jsonDecode(text.substring(start, pos)) as String;
        for (var i = 0; i < value.length; i++) {
          final unit = value.codeUnitAt(i);
          if (unit >= 0xd800 && unit <= 0xdbff) {
            if (++i >= value.length ||
                value.codeUnitAt(i) < 0xdc00 ||
                value.codeUnitAt(i) > 0xdfff) {
              _fail('unicode');
            }
          } else if (unit >= 0xdc00 && unit <= 0xdfff) {
            _fail('unicode');
          }
        }
        return value;
      }
    }
    _fail('format');
  }

  void _value(int depth) {
    if (depth > 32) _fail('depth');
    _space();
    if (pos >= text.length) _fail('format');
    final c = text[pos];
    if (c == '"') {
      _string();
      return;
    }
    if (c == '{' || c == '[') {
      pos++;
      final object = c == '{';
      final end = object ? '}' : ']';
      final keys = <String>{};
      _space();
      if (pos < text.length && text[pos] == end) {
        pos++;
        return;
      }
      while (true) {
        if (object) {
          _space();
          if (pos >= text.length || text[pos] != '"') _fail('format');
          if (!keys.add(_string())) _fail('duplicate');
          _space();
          if (pos >= text.length || text[pos++] != ':') _fail('format');
        }
        _value(depth + 1);
        _space();
        if (pos >= text.length) _fail('format');
        final next = text[pos++];
        if (next == end) return;
        if (next != ',') _fail('format');
      }
    }
    final start = pos;
    while (pos < text.length && !' \n\r\t,]}'.contains(text[pos])) {
      pos++;
    }
    if (start == pos) _fail('format');
    final token = text.substring(start, pos);
    if (RegExp(r'^-?(?:0|[1-9]\d*)$').hasMatch(token)) {
      final decoded = jsonDecode(token);
      if (decoded is int && BigInt.parse(token) != BigInt.from(decoded)) {
        _fail('integer_overflow');
      }
    }
  }
}
