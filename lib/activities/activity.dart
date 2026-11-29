import 'package:flutter/widgets.dart' show StringCharacters;

import 'activity_schema.dart';

const activityBuiltinIconKind = 'builtin';
const activityEmojiIconKind = 'emoji';
const activityGroupNameKeys = ActivitySchema.starterGroupKeys;
final activityNameKeys = Set<String>.unmodifiable(
  ActivitySchema.starterActivityKeys.expand((keys) => keys),
);
final activityBuiltinIconKeys = activityNameKeys;

bool isValidActivityName(String name) =>
    name.trim().isNotEmpty && !name.contains('\u0000');

bool isValidActivityGroupNameFields(String? name, String? nameKey) =>
    name == null
        ? activityGroupNameKeys.contains(nameKey)
        : nameKey == null && isValidActivityName(name);

bool isValidActivityNameFields(String? name, String? nameKey) => name == null
    ? activityNameKeys.contains(nameKey)
    : nameKey == null && isValidActivityName(name);

// Most emoji have a pictographic base. Keycaps, regional flags and subdivision
// flags have separate forms; digits and isolated modifiers are not emoji here.
const _pictograph = r'(?=\p{Emoji})\p{Extended_Pictographic}';
const _emojiComponent =
    '(?:$_pictograph\\uFE0F?|\\p{Emoji_Modifier_Base}\\uFE0F?\\p{Emoji_Modifier})';
final _emoji = RegExp(
  '(?:[0-9#*]\\uFE0F?\\u20E3|'
  r'\p{Regional_Indicator}{2}|'
  r'\u{1F3F4}\u{E0067}\u{E0062}'
  r'(?:\u{E0065}\u{E006E}\u{E0067}|\u{E0073}\u{E0063}\u{E0074}|'
  r'\u{E0077}\u{E006C}\u{E0073})\u{E007F}|'
  '$_emojiComponent(?:\\u200D$_emojiComponent)*)\$',
  unicode: true,
);

bool isValidActivityEmoji(String value) {
  final graphemes = value.characters.iterator;
  return graphemes.moveNext() &&
      !graphemes.moveNext() &&
      _emoji.matchAsPrefix(value)?.end == value.length;
}

bool isValidActivityIcon(String kind, String value) => switch (kind) {
  activityBuiltinIconKind => activityBuiltinIconKeys.contains(value),
  activityEmojiIconKind => isValidActivityEmoji(value),
  _ => false,
};

class ActivityIcon {
  const ActivityIcon(this.kind, this.value);

  final String kind;
  final String value;
}

class ActivityGroup {
  const ActivityGroup({
    required this.id,
    required this.name,
    required this.nameKey,
    required this.position,
  });

  factory ActivityGroup.fromRow(Map<String, Object?> row) => ActivityGroup(
    id: row['id'] as int,
    name: row['name'] as String?,
    nameKey: row['name_key'] as String?,
    position: row['position'] as int,
  );

  final int id;
  final String? name;
  final String? nameKey;
  final int position;
}

class Activity {
  const Activity({
    required this.id,
    required this.groupId,
    required this.name,
    required this.nameKey,
    required this.icon,
    required this.position,
    required this.archived,
  });

  factory Activity.fromRow(Map<String, Object?> row) => Activity(
    id: row['id'] as int,
    groupId: row['group_id'] as int,
    name: row['name'] as String?,
    nameKey: row['name_key'] as String?,
    icon: ActivityIcon(row['icon_kind'] as String, row['icon_value'] as String),
    position: row['position'] as int,
    archived: row['archived'] == 1,
  );

  final int id;
  final int groupId;
  final String? name;
  final String? nameKey;
  final ActivityIcon icon;
  final int position;
  final bool archived;
}
