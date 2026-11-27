import 'package:flutter/services.dart';

const reminderChannel = MethodChannel('dev.goodmood.app/reminders');

class ReminderSlot {
  const ReminderSlot({required this.enabled, required this.minute});

  final bool enabled;
  final int? minute;
}

class ReminderSnapshot {
  const ReminderSnapshot({required this.available, required this.slots});

  final bool available;
  final List<ReminderSlot> slots;

  factory ReminderSnapshot.fromPlatform(Object? value) {
    if (value is! Map ||
        value['available'] is! bool ||
        value['slots'] is! List) {
      throw const FormatException('Invalid reminder snapshot');
    }
    final items = value['slots'] as List;
    if (items.length != 4) {
      throw const FormatException('Invalid reminder slots');
    }
    final slots = <ReminderSlot>[];
    for (final item in items) {
      if (item is! Map ||
          item['enabled'] is! bool ||
          (item['minute'] != null &&
              (item['minute'] is! int ||
                  item['minute'] < 0 ||
                  item['minute'] >= 1440)) ||
          (item['enabled'] == true && item['minute'] == null)) {
        throw const FormatException('Invalid reminder slot');
      }
      slots.add(
        ReminderSlot(
          enabled: item['enabled'] as bool,
          minute: item['minute'] as int?,
        ),
      );
    }
    return ReminderSnapshot(
      available: value['available'] as bool,
      slots: slots,
    );
  }
}

Future<ReminderSnapshot> readReminders() async => ReminderSnapshot.fromPlatform(
  await reminderChannel.invokeMethod<Object?>('read'),
);

Future<ReminderSnapshot> writeReminder(
  int slot,
  bool enabled,
  int? minute,
) async => ReminderSnapshot.fromPlatform(
  await reminderChannel.invokeMethod<Object?>('write', {
    'slot': slot,
    'enabled': enabled,
    'minute': minute,
  }),
);

Future<String?> takeReminderLaunch() async {
  final value = await reminderChannel.invokeMethod<Object?>('takeLaunch');
  if (value == null || value == 'diary' || value == 'insight') {
    return value as String?;
  }
  throw const FormatException('Invalid reminder launch');
}
