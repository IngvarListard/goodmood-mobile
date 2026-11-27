// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'reminder_channel.dart';

class ReminderSettings extends StatefulWidget {
  const ReminderSettings({super.key});

  @override
  State<ReminderSettings> createState() => _ReminderSettingsState();
}

class _ReminderSettingsState extends State<ReminderSettings>
    with WidgetsBindingObserver {
  ReminderSnapshot? snapshot;
  bool busy = false;
  bool error = false;
  bool refreshPending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (busy) {
      refreshPending = true;
      return;
    }
    await _run(readReminders);
  }

  Future<void> _run(Future<ReminderSnapshot> Function() action) async {
    setState(() {
      busy = true;
      error = false;
    });
    try {
      final result = await action();
      if (mounted) setState(() => snapshot = result);
    } catch (_) {
      if (mounted) setState(() => error = true);
    } finally {
      if (mounted) {
        setState(() => busy = false);
        if (refreshPending) {
          refreshPending = false;
          _refresh();
        }
      }
    }
  }

  Future<void> _toggle(int index, bool enabled) async {
    final slot = snapshot!.slots[index];
    var minute = slot.minute;
    if (enabled && minute == null) {
      minute = await _chooseTime(index);
      if (minute == null || !mounted) return;
    }
    await _run(() => writeReminder(index, enabled, minute));
  }

  Future<int?> _chooseTime(int index) async {
    final minute =
        snapshot!.slots[index].minute ??
        [9 * 60, 13 * 60, 19 * 60, 19 * 60][index];
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          alwaysUse24HourFormat:
              Localizations.localeOf(context).languageCode == 'ru' ||
              MediaQuery.alwaysUse24HourFormatOf(context),
        ),
        child: child!,
      ),
    );
    return selected == null ? null : selected.hour * 60 + selected.minute;
  }

  Future<void> _editTime(int index) async {
    final minute = await _chooseTime(index);
    if (minute == null || !mounted) return;
    final slot = snapshot!.slots[index];
    if (minute != slot.minute) {
      await _run(() => writeReminder(index, slot.enabled, minute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final russian = Localizations.localeOf(context).languageCode == 'ru';
    final l = AppLocalizations.of(context)!;
    final names = [
      russian ? 'Утро' : 'Morning',
      russian ? 'День' : 'Day',
      russian ? 'Вечер' : 'Evening',
      l.reminderInsight,
    ];
    final current = snapshot;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          russian ? 'Напоминания' : 'Reminders',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (current != null && !current.available)
          Text(
            russian
                ? 'Уведомления недоступны. Проверьте разрешение и настройки уведомлений.'
                : 'Notifications are unavailable. Check notification permission and settings.',
          ),
        if (error) ...[
          Text(
            russian
                ? 'Не удалось изменить или загрузить напоминания. Попробуйте ещё раз.'
                : 'Could not load or change reminders. Please try again.',
          ),
          TextButton(onPressed: busy ? null : _refresh, child: Text(l.retry)),
        ],
        if (current == null && !error) const CircularProgressIndicator(),
        if (current != null)
          for (var index = 0; index < 4; index++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(names[index]),
              subtitle: TextButton(
                onPressed: busy ? null : () => _editTime(index),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    current.slots[index].minute == null
                        ? (russian ? 'Выбрать время' : 'Choose time')
                        : MaterialLocalizations.of(context).formatTimeOfDay(
                            TimeOfDay(
                              hour: current.slots[index].minute! ~/ 60,
                              minute: current.slots[index].minute! % 60,
                            ),
                            alwaysUse24HourFormat:
                                russian ||
                                MediaQuery.alwaysUse24HourFormatOf(context),
                          ),
                  ),
                ),
              ),
              trailing: Semantics(
                label: names[index],
                child: Switch(
                  value: current.slots[index].enabled,
                  onChanged: busy ? null : (value) => _toggle(index, value),
                ),
              ),
            ),
      ],
    );
  }
}
