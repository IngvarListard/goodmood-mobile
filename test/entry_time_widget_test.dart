import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/main.dart';

import 'widget_test.dart' as helpers;

void main() {
  testWidgets('today uses the same save instant for event and creation', (
    tester,
  ) async {
    final store = helpers.FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    await helpers.enterCore(tester);
    await helpers.tapSave(tester);
    await tester.pumpAndSettle();
    final saved = store.entries.single;
    final local = saved.createdAt!.toLocal();
    expect(saved.entry.date, DateUtils.dateOnly(local));
    expect(saved.entry.eventMinuteOfDay, local.hour * 60 + local.minute);
  });

  testWidgets('entry card hides creation moment and event day duplication', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = helpers.FakeStore();
    store.entries.add(
      SavedEntry(
        id: 2,
        createdAt: DateTime.utc(2026, 11, 28, 12, 10),
        entry: Entry(
          date: DateTime(2026, 11, 27),
          ratings: const {'mood': 5, 'energy': 4, 'anxiety': 3},
          eventMinuteOfDay: 14 * 60 + 32,
          note: 'synthetic card note',
        ),
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    final context = tester.element(find.text('synthetic card note'));
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      const TimeOfDay(hour: 14, minute: 32),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    expect(find.text(time), findsOneWidget);
    expect(find.textContaining('14:32'), findsNothing);
    expect(find.textContaining('Added:'), findsNothing);
    await tester.tap(find.text('synthetic card note'));
    await tester.pumpAndSettle();
    final detailContext = tester.element(find.byType(EntryDetail));
    final detailTime = MaterialLocalizations.of(detailContext).formatTimeOfDay(
      const TimeOfDay(hour: 14, minute: 32),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(detailContext),
    );
    expect(find.textContaining(detailTime), findsWidgets);
  });

  testWidgets('entry card omits unknown event time and empty metadata', (
    tester,
  ) async {
    final store = helpers.FakeStore();
    store.entries.add(
      SavedEntry(
        id: 3,
        createdAt: null,
        entry: Entry(
          date: DateTime(2020, 1, 2),
          ratings: const {'mood': 5, 'energy': 4, 'anxiety': 3},
        ),
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.textContaining('Added:'), findsNothing);
    expect(find.textContaining('— ?'), findsNothing);
    expect(find.text('Mood  5'), findsOneWidget);
  });

  testWidgets('card without note and time keeps only score rows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = helpers.FakeStore()
      ..entries.add(
        SavedEntry(
          id: 5,
          createdAt: DateTime.utc(2026, 11, 28, 12),
          entry: Entry(
            date: DateTime(2026, 11, 27),
            ratings: const {'mood': 5, 'energy': 4, 'anxiety': 3},
            note: 'synthetic full note',
            eventMinuteOfDay: 10 * 60 + 5,
          ),
        ),
      )
      ..entries.add(
        SavedEntry(
          id: 6,
          createdAt: DateTime.utc(2026, 11, 28, 11),
          entry: Entry(
            date: DateTime(2026, 11, 26),
            ratings: const {'mood': 7, 'energy': 4, 'anxiety': 3},
          ),
        ),
      );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    final fullCard = find
        .ancestor(
          of: find.text('synthetic full note'),
          matching: find.byType(InkWell),
        )
        .first;
    final compactCard = find
        .ancestor(of: find.text('Mood  7'), matching: find.byType(InkWell))
        .first;
    // Компактная карточка без заметки и времени ниже полной: пустых строк нет.
    expect(
      tester.getSize(compactCard).height,
      lessThan(tester.getSize(fullCard).height),
    );
    expect(find.textContaining('Added:'), findsNothing);
    expect(find.textContaining('— ?'), findsNothing);
  });
  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final width in [320.0, 360.0]) {
      testWidgets(
        'compact historical evening wraps at ${width.toInt()}dp $locale',
        (tester) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.localesTestValue = [locale];
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearLocalesTestValue);
          // Сценарий про «вчерашнюю» запись: дата была захардкожена и
          // перестала быть вчера, поэтому считаем её от текущего дня.
          final now = DateUtils.dateOnly(DateTime.now());
          final yesterday = DateTime(now.year, now.month, now.day - 1);
          final store = helpers.FakeStore()
            ..entries.add(
              SavedEntry(
                id: 4,
                createdAt: DateTime(now.year, now.month, now.day, 12),
                entry: Entry(
                  date: yesterday,
                  ratings: const {
                    'mood': 4,
                    'energy': 10,
                    'anxiety': 9,
                    'focus': 8,
                    'aggression': 10,
                  },
                  sleepMinutes: 1502,
                  note: 'synthetic wrapping note ' * 8,
                  historicalEventPeriod: 'evening',
                ),
              ),
            );
          await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
          await tester.pumpAndSettle();
          final periodText = locale.languageCode == 'ru'
              ? 'Вечер · ≈20:00'
              : 'Evening · ≈20:00';
          final period = find.text(periodText);
          expect(period, findsOneWidget);
          expect(find.textContaining('Added:'), findsNothing);
          expect(find.textContaining('2026'), findsNothing);
          final card = find
              .ancestor(of: period, matching: find.byType(InkWell))
              .first;
          final wrap = find.descendant(of: card, matching: find.byType(Wrap));
          final mood = find.descendant(
            of: wrap,
            matching: find.textContaining(
              locale.languageCode == 'ru' ? 'Настроение' : 'Mood',
            ),
          );
          final sleep = find.descendant(
            of: wrap,
            matching: find.textContaining(
              locale.languageCode == 'ru' ? 'Сон' : 'Sleep',
            ),
          );
          expect(
            tester.getTopLeft(sleep).dy,
            greaterThan(tester.getTopLeft(mood).dy),
          );
          // Подпись прижата к правому нижнему углу: проверяем правый край,
          // длинный текст может начинаться левее центра карточки.
          expect(
            tester.getBottomRight(period).dx,
            greaterThan(tester.getCenter(card).dx),
          );
          expect(
            tester.getBottomRight(period).dx,
            greaterThan(tester.getBottomRight(card).dx - 40),
          );
          expect(
            tester.getBottomRight(period).dy,
            lessThanOrEqualTo(tester.getBottomRight(card).dy),
          );
          helpers.expectNoHorizontalPageScroll(
            tester,
            find.byType(HistoryScreen),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('past date requires time and picker cancellation retains draft', (
    tester,
  ) async {
    final store = helpers.FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    final yesterday = DateUtils.dateOnly(DateTime.now())
        .subtract(const Duration(days: 1));
    await tester.tap(find.widgetWithIcon(TextButton, Icons.calendar_today));
    await tester.pumpAndSettle();
    if (yesterday.month != DateTime.now().month) {
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('${yesterday.day}').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await helpers.enterCore(tester);
    await helpers.tapNext(tester);
    await tester.pumpAndSettle();
    expect(find.text('Choose a time for a past date.'), findsOneWidget);
    expect(store.entries, isEmpty);
    ScaffoldMessenger.of(tester.element(find.byType(EntryForm)))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('event-time')));
    await tester.tap(find.byKey(const ValueKey('event-time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(helpers.entryField('Mood (0–10)'))
          .controller!
          .text,
      '0',
    );
    await tester.tap(find.byKey(const ValueKey('event-time')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await helpers.tapSave(tester);
    await tester.pumpAndSettle();
    expect(store.entries.single.entry.date, yesterday);
    expect(store.entries.single.entry.eventMinuteOfDay, isNotNull);
  });

  testWidgets('historical period is shown and unknown time survives editing', (
    tester,
  ) async {
    final store = helpers.FakeStore();
    final date = DateTime(2020, 1, 2);
    final created = DateTime.utc(2020, 1, 3, 15);
    store.entries.add(
      SavedEntry(
        id: 1,
        createdAt: created,
        entry: Entry(
          date: date,
          ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
          historicalEventPeriod: 'morning',
        ),
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.textContaining('Morning · ≈09:00'), findsOneWidget);
    await tester.tap(find.textContaining('Morning · ≈09:00'));
    await tester.pumpAndSettle();
    expect(find.text('Time: Morning · ≈09:00'), findsOneWidget);
    // Строки сводки удлинили детали: метка «Added» ниже вьюпорта.
    await tester.scrollUntilVisible(
      find.textContaining('Added:'),
      200,
      scrollable: find.descendant(
        of: find.byType(EntryDetail),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Added:'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await helpers.tapSave(tester, 'Save changes');
    await tester.pumpAndSettle();
    expect(store.entries.single.createdAt, created);
    expect(store.entries.single.entry.eventMinuteOfDay, isNull);
    expect(store.entries.single.entry.historicalEventPeriod, 'morning');
  });

  testWidgets('future time is rejected without losing the edited draft', (
    tester,
  ) async {
    final now = DateTime.now();
    final currentMinute = now.hour * 60 + now.minute;
    if (currentMinute == 1439) return;
    final store = helpers.FakeStore();
    store.entries.add(
      SavedEntry(
        id: 1,
        createdAt: now.toUtc(),
        entry: Entry(
          date: now,
          ratings: const {'mood': 5, 'energy': 5, 'anxiety': 5},
          eventMinuteOfDay: 1439,
          note: 'synthetic draft',
        ),
      ),
    );
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('synthetic draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await helpers.tapSave(tester, 'Save changes');
    expect(
      find.text('Choose a time no later than the current minute.'),
      findsOneWidget,
    );
    expect(find.byType(EntryForm), findsOneWidget);
    expect(store.updated, isNull);
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    testWidgets('320dp $locale keeps the date readable and time compact', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.localesTestValue = [locale];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final store = helpers.FakeStore();
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          locale.languageCode == 'ru' ? 'Новая запись' : 'New entry',
        ),
      );
      await tester.pumpAndSettle();
      final date = find.widgetWithIcon(TextButton, Icons.calendar_today);
      final time = find.byKey(const ValueKey('event-time'));
      final label = find.descendant(
        of: find.descendant(of: date, matching: find.byType(Text)),
        matching: find.byType(RichText),
      );
      expect(
        tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
      );
      expect(tester.getSize(time).width, lessThan(tester.getSize(date).width));
      expect(tester.getTopLeft(date).dy, tester.getTopLeft(time).dy);
      expect(tester.takeException(), isNull);
    });
    for (final scale in [1.0, 1.5]) {
      testWidgets('date and time controls at 360dp $locale scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.localesTestValue = [locale];
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearLocalesTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final store = helpers.FakeStore();
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            locale.languageCode == 'ru' ? 'Новая запись' : 'New entry',
          ),
        );
        await tester.pumpAndSettle();
        final date = find.widgetWithIcon(TextButton, Icons.calendar_today);
        final time = find.byKey(const ValueKey('event-time'));
        for (final control in [date, time]) {
          expect(tester.getSize(control).width, greaterThanOrEqualTo(48));
          expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
          expect(control.hitTestable(), findsOneWidget);
        }
        if (scale == 1.0) {
          expect(tester.getTopLeft(date).dy, tester.getTopLeft(time).dy);
          expect(
            tester.getTopRight(date).dx,
            lessThan(tester.getTopLeft(time).dx),
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('implicit today follows the save instant across midnight', (
    tester,
  ) async {
    var now = DateTime(2026, 1, 1, 23, 59);
    final store = helpers.FakeStore();
    await tester.pumpWidget(
      GoodMoodApp(openStore: () async => store, now: () => now),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'New entry'));
    await tester.pumpAndSettle();
    await helpers.enterCore(tester);
    await helpers.tapNext(tester);
    await tester.pumpAndSettle();

    now = DateTime(2026, 1, 2, 0, 1);
    await helpers.tapActivitySave(tester);
    await tester.pumpAndSettle();

    final saved = store.entries.single;
    expect(saved.entry.date, DateTime(2026, 1, 2));
    expect(saved.entry.eventMinuteOfDay, 1);
  });
}
