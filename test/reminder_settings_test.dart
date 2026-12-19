// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/reminders/reminder_channel.dart';
import 'package:goodmood_mobile/reminders/reminder_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late bool available;
  late bool failRead;
  late bool failWrite;
  late List<Map<String, Object?>> slots;
  late List<Map<Object?, Object?>> writes;

  setUp(() {
    available = true;
    failRead = false;
    failWrite = false;
    slots = List.generate(4, (_) => {'enabled': false, 'minute': null});
    writes = [];
    messenger.setMockMethodCallHandler(reminderChannel, (call) async {
      if (call.method == 'read' && failRead) {
        throw PlatformException(code: 'read');
      }
      if (call.method == 'write') {
        if (failWrite) throw PlatformException(code: 'write');
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        writes.add(args);
        final index = args['slot'] as int;
        slots[index] = {
          'enabled': available && args['enabled'] == true,
          'minute': args['minute'],
        };
      }
      return {'available': available, 'slots': slots};
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(reminderChannel, null));

  Future<void> pumpSettings(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    bool screen = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child!,
        ),
        home: screen
            ? const ReminderSettingsScreen()
            : const Scaffold(
                body: SingleChildScrollView(child: ReminderSettings()),
              ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder pickerButton(WidgetTester tester, {required bool cancel}) {
    final dialog = find.byType(TimePickerDialog);
    final localizations = MaterialLocalizations.of(tester.element(dialog));
    return find.descendant(
      of: dialog,
      matching: find.text(
        cancel ? localizations.cancelButtonLabel : localizations.okButtonLabel,
      ),
    );
  }

  testWidgets('first enable chooses time; cancellation changes nothing', (
    tester,
  ) async {
    await pumpSettings(tester);
    expect(find.byType(Switch), findsNWidgets(4));
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    expect(writes, isEmpty);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(pickerButton(tester, cancel: true));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(pickerButton(tester, cancel: false));
    await tester.pumpAndSettle();
    expect(writes.single, {'slot': 0, 'enabled': true, 'minute': 540});
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isTrue);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(writes.last, {'slot': 0, 'enabled': false, 'minute': 540});
    expect(tester.widget<Switch>(find.byType(Switch).at(1)).value, isFalse);
  });

  testWidgets('denial stays disabled and resume refreshes availability', (
    tester,
  ) async {
    available = false;
    slots[1]['minute'] = 780;
    await pumpSettings(tester);
    expect(
      find.textContaining('Notifications are unavailable'),
      findsOneWidget,
    );
    await tester.tap(find.byType(Switch).at(1));
    await tester.pumpAndSettle();
    expect(writes.single, {'slot': 1, 'enabled': true, 'minute': 780});
    expect(tester.widget<Switch>(find.byType(Switch).at(1)).value, isFalse);
    available = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('Notifications are unavailable'), findsNothing);
  });

  testWidgets('read and write errors are visible and retry restores state', (
    tester,
  ) async {
    failRead = true;
    await pumpSettings(tester);
    expect(find.textContaining('Could not load or change'), findsOneWidget);
    failRead = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNWidgets(4));
    failWrite = true;
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tap(pickerButton(tester, cancel: false));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not load or change'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
  });

  testWidgets('time can be set independently and Russian strings are shown', (
    tester,
  ) async {
    await pumpSettings(tester, locale: const Locale('ru'));
    expect(find.text('Напоминания'), findsNothing);
    expect(find.text('Утро'), findsOneWidget);
    expect(find.text('День'), findsOneWidget);
    expect(find.text('Вечер'), findsOneWidget);
    expect(find.text('Инсайт'), findsOneWidget);
    await tester.tap(find.text('Выбрать время').at(2));
    await tester.pumpAndSettle();
    await tester.tap(pickerButton(tester, cancel: false));
    await tester.pumpAndSettle();
    expect(writes.single, {'slot': 2, 'enabled': false, 'minute': 1140});
  });

  for (final (locale, title, morning, day, evening, insight) in [
    (const Locale('ru'), 'Уведомления', 'Утро', 'День', 'Вечер', 'Инсайт'),
    (
      const Locale('en'),
      'Notifications',
      'Morning',
      'Day',
      'Evening',
      'Insight',
    ),
  ]) {
    testWidgets(
      'screen shows localized title and slots ${locale.languageCode}',
      (tester) async {
        await pumpSettings(tester, locale: locale, screen: true);
        final appBar = find.byType(AppBar);
        expect(
          find.descendant(of: appBar, matching: find.text(title)),
          findsOneWidget,
        );
        for (final label in [morning, day, evening, insight]) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('Напоминания'), findsNothing);
        expect(find.text('Reminders'), findsNothing);
      },
    );
  }

  testWidgets('insight slot is independent of diary slots', (tester) async {
    slots[0] = {'enabled': true, 'minute': 540};
    await pumpSettings(tester);
    expect(find.text('Insight'), findsOneWidget);
    await tester.ensureVisible(find.byType(Switch).last);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    await tester.tap(pickerButton(tester, cancel: true));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    expect(slots[0], {'enabled': true, 'minute': 540});
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    await tester.tap(pickerButton(tester, cancel: false));
    await tester.pumpAndSettle();
    expect(writes.single, {'slot': 3, 'enabled': true, 'minute': 1140});
    expect(slots[0], {'enabled': true, 'minute': 540});
    expect(tester.widget<Switch>(find.byType(Switch).last).value, isTrue);
    await tester.tap(find.byType(Switch).last);
    await tester.pumpAndSettle();
    expect(writes.last, {'slot': 3, 'enabled': false, 'minute': 1140});
    expect(slots[0], {'enabled': true, 'minute': 540});
  });

  testWidgets(
    'Russian picker accepts 24-hour input when system uses 12 hours',
    (tester) async {
      await pumpSettings(tester, locale: const Locale('ru'));
      await tester.tap(find.text('Выбрать время').first);
      await tester.pumpAndSettle();
      final dialog = find.byType(TimePickerDialog);
      final localizations = MaterialLocalizations.of(tester.element(dialog));
      await tester.tap(find.byTooltip(localizations.inputTimeModeButtonLabel));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '15');
      await tester.enterText(find.byType(TextField).at(1), '23');
      await tester.tap(pickerButton(tester, cancel: false));
      await tester.pumpAndSettle();
      expect(writes.single, {'slot': 0, 'enabled': false, 'minute': 923});
      expect(find.text('15:23'), findsOneWidget);
    },
  );

  test('invalid platform snapshots are rejected', () {
    expect(
      () => ReminderSnapshot.fromPlatform({'available': true, 'slots': []}),
      throwsFormatException,
    );
    expect(
      () => ReminderSnapshot.fromPlatform({
        'available': true,
        'slots': [
          {'enabled': false, 'minute': null},
          {'enabled': false, 'minute': null},
          {'enabled': false, 'minute': null},
        ],
      }),
      throwsFormatException,
    );
    expect(
      () => ReminderSnapshot.fromPlatform({
        'available': true,
        'slots': [
          {'enabled': true, 'minute': null},
          {'enabled': false, 'minute': null},
          {'enabled': false, 'minute': null},
          {'enabled': false, 'minute': 1440},
        ],
      }),
      throwsFormatException,
    );
  });

  test('launch accepts only the two known actions or null', () async {
    Object? launch;
    messenger.setMockMethodCallHandler(reminderChannel, (call) async => launch);
    for (final value in [null, 'diary', 'insight']) {
      launch = value;
      expect(await takeReminderLaunch(), value);
    }
    for (final value in [true, 'other', 3]) {
      launch = value;
      await expectLater(takeReminderLaunch(), throwsFormatException);
    }
  });
}
