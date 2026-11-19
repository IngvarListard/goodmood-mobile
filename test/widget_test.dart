import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/main.dart';

class FakeStore implements EntryStore {
  final entries = <SavedEntry>[];
  int attempts = 0;
  bool fail = false;
  bool unknown = false;
  Completer<void>? pending;

  @override
  Future<int> create(Entry entry) async {
    attempts++;
    if (pending != null) await pending!.future;
    if (fail) throw EntryCreateRolledBack(StateError('synthetic failure'));
    entries.insert(
      0,
      SavedEntry(id: attempts, createdAt: DateTime.now(), entry: entry),
    );
    if (unknown) throw StateError('synthetic unknown outcome');
    return attempts;
  }

  @override
  Future<List<SavedEntry>> readPage({DateTime? before}) async =>
      before == null ? List.of(entries) : [];

  @override
  Future<void> close() async {}
}

Future<void> enterCore(WidgetTester tester) async {
  for (final pair in [
    ('Mood (0–10)', '0'),
    ('Energy (0–10)', '10'),
    ('Anxiety (0–10)', '5'),
  ]) {
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, pair.$1),
      150,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, pair.$1),
      pair.$2,
    );
  }
}

Future<void> tapSave(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Save'),
    250,
    scrollable: find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first,
  );
  await tester.tap(find.text('Save'));
  await tester.pump();
}

void main() {
  testWidgets('empty history, explicit core, save and full literal detail', (
    tester,
  ) async {
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet.'), findsOneWidget);
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    await tapSave(tester);
    expect(store.attempts, 0);
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'Mood (0–10)'),
      -250,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await enterCore(tester);
    final note = '<b>literal</b>${'x' * 5100}';
    await tester.scrollUntilVisible(
      find.widgetWithText(TextFormField, 'Note'),
      250,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Note'), note);
    await tapSave(tester);
    await tester.pumpAndSettle();
    expect(store.entries.single.entry.note, note);
    expect(store.entries.single.entry.focus, isNull);
    await tester.tap(find.textContaining('Mood: 0'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(note),
      300,
      scrollable: find
          .descendant(
            of: find.byType(EntryDetail),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text(note), findsOneWidget);
    expect(find.textContaining('Added:'), findsOneWidget);
  });

  testWidgets(
    'failed save keeps input for retry and pending save cannot duplicate',
    (tester) async {
      final store = FakeStore()..fail = true;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      final scroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Focus (0–10)'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Focus (0–10)'),
        '0',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Hours'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Hours'), '7');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minutes'),
        '2',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Note'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Note'),
        'synthetic input',
      );
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not save'), findsOneWidget);
      expect(store.entries, isEmpty);
      store.fail = false;
      store.pending = Completer<void>();
      await tapSave(tester);
      await tapSave(tester);
      expect(store.attempts, 2);
      expect(store.entries, isEmpty);
      store.pending!.complete();
      await tester.pumpAndSettle();
      expect(store.entries, hasLength(1));
      expect(store.entries.single.entry.mood, 0);
      expect(store.entries.single.entry.focus, 0);
      expect(store.entries.single.entry.sleepMinutes, 422);
      expect(store.entries.single.entry.note, 'synthetic input');
    },
  );

  testWidgets('360dp sliders and numeric input share explicit scores', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    expect(find.text('Not selected'), findsWidgets);
    await tapSave(tester);
    expect(store.attempts, 0);
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    final field = find.widgetWithText(TextFormField, 'Mood (0–10)');
    await tester.scrollUntilVisible(field, -200, scrollable: scroll);
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.byType(Slider).first).toString(),
      contains('Not selected'),
    );
    expect(
      tester.getSemantics(find.byType(Slider).first).toString(),
      contains('Mood'),
    );
    await tester.tapAt(tester.getCenter(find.byType(Slider).first));
    await tester.pump();
    expect(tester.widget<TextFormField>(field).controller!.text, '5');
    semantics.dispose();
    await tester.enterText(field, '8');
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider).first).value, 8);
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(Slider).first));
    await tester.pump();
    expect(tester.widget<TextFormField>(field).controller!.text, '5');
    final focusField = find.widgetWithText(TextFormField, 'Focus (0–10)');
    await tester.scrollUntilVisible(focusField, 200, scrollable: scroll);
    await tester.enterText(focusField, '4');
    await tester.pump();
    await tester.tap(
      find.descendant(of: focusField, matching: find.byIcon(Icons.clear)),
    );
    await tester.pump();
    expect(tester.widget<TextFormField>(focusField).controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dirty form offers continue and discard', (tester) async {
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mood (0–10)'),
      '7',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard this entry?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('7'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet.'), findsOneWidget);
    expect(store.entries, isEmpty);
  });

  testWidgets('open failure is not empty and retry opens history', (
    tester,
  ) async {
    final store = FakeStore();
    var attempts = 0;
    await tester.pumpWidget(
      GoodMoodApp(
        openStore: () async {
          if (++attempts == 1) throw StateError('synthetic failure');
          return store;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not open'), findsOneWidget);
    expect(find.text('No entries yet.'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No entries yet.'), findsOneWidget);
  });
  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets('360dp $locale $brightness reaches form with keyboard', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.localesTestValue = [locale];
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetViewInsets();
          tester.platformDispatcher.clearLocalesTestValue();
          tester.platformDispatcher.clearPlatformBrightnessTestValue();
        });
        final store = FakeStore();
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(locale.languageCode == 'ru' ? 'Новая запись' : 'New entry'),
        );
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump();
        final save = find.text(
          locale.languageCode == 'ru' ? 'Сохранить' : 'Save',
        );
        await tester.scrollUntilVisible(
          save,
          200,
          scrollable: find
              .descendant(
                of: find.byType(Form),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(save, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
    'sleep boundary error keeps values; zero and nullable scores persist',
    (tester) async {
      final store = FakeStore();
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      final formScroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Hours'),
        200,
        scrollable: formScroll,
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Hours'), '24');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minutes'),
        '1',
      );
      await tapSave(tester);
      expect(find.textContaining('up to 24 hours total'), findsWidgets);
      expect(store.attempts, 0);
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Minutes'),
        -200,
        scrollable: formScroll,
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Hours'), '0');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minutes'),
        '0',
      );
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(store.entries.single.entry.sleepMinutes, 0);
      expect(store.entries.single.entry.aggression, isNull);
    },
  );
  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        '360dp $locale $brightness displays literal history and full detail',
        (tester) async {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.localesTestValue = [locale];
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
            tester.platformDispatcher.clearLocalesTestValue();
            tester.platformDispatcher.clearPlatformBrightnessTestValue();
          });
          final note = '<synthetic>${'x' * 5200}';
          final store = FakeStore();
          store.entries.add(
            SavedEntry(
              id: 1,
              createdAt: DateTime.now(),
              entry: Entry(
                date: DateTime.now(),
                mood: 0,
                energy: 10,
                anxiety: 5,
                focus: 0,
                aggression: 0,
                sleepMinutes: 422,
                note: note,
              ),
            ),
          );
          await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
          await tester.pumpAndSettle();
          expect(find.text(note), findsOneWidget);
          await tester.tap(find.byType(ListTile));
          await tester.pumpAndSettle();
          final detailScroll = find
              .descendant(
                of: find.byType(EntryDetail),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.text(note),
            200,
            scrollable: detailScroll,
          );
          expect(find.text(note), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'calendar stores the selected past day separately from creation time',
    (tester) async {
      final store = FakeStore();
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.calendar_today));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15').last);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      await tapSave(tester);
      await tester.pumpAndSettle();
      final now = DateTime.now();
      expect(
        store.entries.single.entry.date,
        DateTime(now.year, now.month - 1, 15),
      );
      expect(store.entries.single.createdAt.day, now.day);
    },
  );
  testWidgets(
    'unknown commit outcome keeps input, blocks retry and allows checking history',
    (tester) async {
      final store = FakeStore()..unknown = true;
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      await enterCore(tester);
      final scroll = find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Note'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Note'),
        'preserved synthetic input',
      );
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not confirm'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Save'),
        200,
        scrollable: scroll,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );
      expect(store.attempts, 1);
      await tester.tap(find.text('Check history'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Mood: 0'), findsOneWidget);
      expect(find.text('New entry'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Note'),
        -200,
        scrollable: scroll,
      );
      expect(
        tester
            .widget<TextFormField>(find.widgetWithText(TextFormField, 'Note'))
            .controller!
            .text,
        'preserved synthetic input',
      );
      expect(store.attempts, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Mood: 0'), findsOneWidget);
      expect(store.entries, hasLength(1));
    },
  );
}
