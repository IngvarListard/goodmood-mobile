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
  bool failRead = false;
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
  Future<List<SavedEntry>> readPage({DateTime? before}) async {
    if (failRead) throw StateError('synthetic read failure');
    return before == null ? List.of(entries) : [];
  }

  @override
  Future<void> close() async {}
}

Finder entryField(String label) => find.byKey(ValueKey(label));

void expectNoHorizontalPageScroll(WidgetTester tester, Finder scope) {
  final scrollables = find.descendant(
    of: scope,
    matching: find.byType(Scrollable),
  );
  for (final element in scrollables.evaluate()) {
    if (element.findAncestorWidgetOfExactType<EditableText>() != null) continue;
    final state = tester.state<ScrollableState>(find.byWidget(element.widget));
    if (state.position.axis == Axis.horizontal) {
      expect(state.position.maxScrollExtent, state.position.minScrollExtent);
    }
  }
}

Finder badge(String label, String value) => find.text('$label  $value');

Future<void> enterCore(WidgetTester tester) async {
  for (final pair in [
    ('Mood (0–10)', '0'),
    ('Energy (0–10)', '10'),
    ('Anxiety (0–10)', '5'),
  ]) {
    await tester.scrollUntilVisible(
      entryField(pair.$1),
      150,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(entryField(pair.$1), pair.$2);
  }
}

Future<void> tapSave(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text('Save entry'),
    250,
    scrollable: find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first,
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Save entry'));
  await tester.tap(find.text('Save entry'));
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
      entryField('Mood (0–10)'),
      -250,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await enterCore(tester);
    final note = '<b>literal</b>${'x' * 5100}';
    await tester.scrollUntilVisible(
      entryField('Note'),
      250,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.enterText(entryField('Note'), note);
    await tapSave(tester);
    await tester.pumpAndSettle();
    expect(store.entries.single.entry.note, note);
    expect(store.entries.single.entry.focus, isNull);
    await tester.tap(find.text('Mood  0'));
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
        entryField('Focus (0–10)'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(entryField('Focus (0–10)'), '0');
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
        entryField('Note'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(entryField('Note'), 'synthetic input');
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
    expect(find.text('—'), findsNWidgets(5));
    await tapSave(tester);
    expect(store.attempts, 0);
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    final field = entryField('Mood (0–10)');
    await tester.scrollUntilVisible(field, -200, scrollable: scroll);
    final semantics = tester.ensureSemantics();
    expect(
      find.semantics.byPredicate((node) {
        final data = node.getSemanticsData();
        return data.label == 'Mood' && data.value == 'Not selected';
      }).evaluate(),
      hasLength(1),
    );
    expect(tester.getSize(field), const Size(48, 48));
    expect(
      tester.getTopRight(field).dx,
      tester.getTopRight(entryField('Energy (0–10)')).dx,
    );
    expect(tester.getSize(find.byType(Slider).first).height, 48);
    await tester.tapAt(tester.getCenter(find.byType(Slider).first));
    await tester.pump();
    expect(tester.widget<TextFormField>(field).controller!.text, '5');
    semantics.dispose();
    final moodSlider = find.byType(Slider).first;
    final drag = await tester.startGesture(tester.getCenter(moodSlider));
    await drag.moveBy(const Offset(30, 0));
    await tester.pump();
    await drag.moveBy(const Offset(55, 0));
    await tester.pump();
    expect(
      int.parse(tester.widget<TextFormField>(field).controller!.text),
      greaterThan(5),
    );
    await drag.up();
    await tester.pumpAndSettle();
    await tester.enterText(field, '8');
    await tester.pump();
    expect(tester.widget<Slider>(moodSlider).value, 8);
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(Slider).first));
    await tester.pump();
    expect(tester.widget<TextFormField>(field).controller!.text, '5');
    final focusField = entryField('Focus (0–10)');
    await tester.scrollUntilVisible(focusField, 200, scrollable: scroll);
    await tester.enterText(focusField, '4');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pump();
    expect(tester.widget<TextFormField>(focusField).controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('360dp non-score controls have accessible hit targets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final semantics = tester.ensureSemantics();
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();

    void check(Finder target, String name, String label) {
      final size = tester.getSize(target);
      expect(
        size.width,
        greaterThanOrEqualTo(48),
        reason: '$name width: $size',
      );
      expect(
        size.height,
        greaterThanOrEqualTo(48),
        reason: '$name height: $size',
      );
      expect(target.hitTestable(), findsOneWidget, reason: name);
      final data = tester.getSemantics(target);
      expect('${data.label} ${data.tooltip}', contains(label), reason: name);
    }

    final newEntry = find.widgetWithText(FilledButton, 'New entry');
    check(newEntry, 'New entry', 'New entry');
    await tester.tap(newEntry);
    await tester.pumpAndSettle();
    check(
      find.descendant(
        of: find.byType(BackButton),
        matching: find.byType(IconButton),
      ),
      'form Back',
      'Back',
    );
    final date = find.widgetWithIcon(TextButton, Icons.calendar_today);
    check(date, 'date picker', 'Date:');
    await tester.tap(date);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    for (final label in ['Hours', 'Minutes', 'Note']) {
      final field = label == 'Note'
          ? entryField(label)
          : find.widgetWithText(TextFormField, label);
      await tester.scrollUntilVisible(field, 200, scrollable: scroll);
      await tester.pumpAndSettle();
      final input = find.descendant(
        of: field,
        matching: find.byType(TextField),
      );
      check(input, label, label);
      await tester.tap(input);
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isTrue,
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
    }
    final save = find.widgetWithText(FilledButton, 'Save entry');
    await tester.scrollUntilVisible(save, 200, scrollable: scroll);
    await tester.pumpAndSettle();
    check(save, 'Save entry', 'Save entry');
    await tester.enterText(entryField('Note'), 'synthetic');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    for (final label in ['Keep editing', 'Discard']) {
      check(find.widgetWithText(TextButton, label), label, label);
    }
    await tester.tap(find.widgetWithText(TextButton, 'Keep editing'));
    await tester.pumpAndSettle();
    await enterCore(tester);
    await tapSave(tester);
    await tester.pumpAndSettle();
    final row = find
        .ancestor(of: find.text('Mood  0'), matching: find.byType(InkWell))
        .first;
    check(row, 'history row', 'Mood');
    final loadMore = find.widgetWithText(TextButton, 'Load more');
    await tester.ensureVisible(loadMore);
    await tester.pumpAndSettle();
    check(loadMore, 'Load more', 'Load more');
    store.failRead = true;
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    final retryMore = find.widgetWithText(TextButton, 'Retry');
    check(retryMore, 'load more Retry', 'Retry');
    store.failRead = false;
    await tester.tap(retryMore);
    await tester.pumpAndSettle();
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    check(
      find.descendant(
        of: find.byType(BackButton),
        matching: find.byType(IconButton),
      ),
      'detail Back',
      'Back',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      GoodMoodApp(openStore: () async => FakeStore()..failRead = true),
    );
    await tester.pumpAndSettle();
    check(find.widgetWithText(FilledButton, 'Retry'), 'history Retry', 'Retry');
    semantics.dispose();
  });

  testWidgets('360dp score controls have accessible 48dp hit targets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => FakeStore()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    for (final (index, label) in [
      'Mood',
      'Energy',
      'Anxiety',
      'Focus',
      'Aggression',
    ].indexed) {
      final field = entryField('$label (0–10)');
      await tester.scrollUntilVisible(field, 150, scrollable: scroll);
      final input = find.descendant(
        of: field,
        matching: find.byType(TextField),
      );
      final slider = find.byType(Slider).at(index);
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      for (final target in [input, slider]) {
        final size = tester.getSize(target);
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
        expect(target.hitTestable(), findsOneWidget, reason: label);
      }
      await tester.tapAt(tester.getTopLeft(input) + const Offset(4, 4));
      await tester.pump();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(of: input, matching: find.byType(EditableText)),
            )
            .focusNode
            .hasFocus,
        isTrue,
        reason: label,
      );
      expect(tester.getSemantics(field).label, contains('$label (0–10)'));
      expect(tester.getSemantics(slider).label, contains(label));
      await tester.enterText(field, '7');
      await tester.pump();
      expect(tester.widget<Slider>(slider).value, 7);
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      if (index >= 3) {
        final clear = find.widgetWithIcon(IconButton, Icons.clear).last;
        final size = tester.getSize(clear);
        expect(size.width, greaterThanOrEqualTo(48), reason: label);
        expect(size.height, greaterThanOrEqualTo(48), reason: label);
        expect(clear.hitTestable(), findsOneWidget, reason: label);
        expect(tester.getSemantics(clear).tooltip, 'Clear text');
        await tester.tap(clear);
        await tester.pump();
        expect(tester.widget<TextFormField>(field).controller!.text, isEmpty);
      }
    }
    semantics.dispose();
  });

  testWidgets('360dp scroll reaches inline optionals and saves them blank', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 688);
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
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    final fields = [
      find.byIcon(Icons.calendar_today),
      for (final label in ['Mood', 'Energy', 'Anxiety', 'Focus', 'Aggression'])
        entryField('$label (0–10)'),
      find.text('Sleep'),
      entryField('Note'),
    ];
    for (var i = 1; i < fields.length; i++) {
      expect(
        tester.getTopLeft(fields[i]).dy,
        greaterThan(tester.getTopLeft(fields[i - 1]).dy),
      );
    }
    await enterCore(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final semantics = tester.ensureSemantics();
    final focusField = fields[4];
    final focusSlider = find.byWidgetPredicate(
      (widget) => widget is Slider && widget.label == 'Focus',
    );
    await tester.ensureVisible(focusSlider);
    await tester.pumpAndSettle();
    expect(focusSlider.hitTestable(), findsOneWidget);
    final position = tester.state<ScrollableState>(scroll).position;
    final before = position.pixels;
    final gesture = await tester.startGesture(tester.getCenter(focusSlider));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, 45));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(position.pixels, lessThan(before));
    expect(tester.widget<TextFormField>(focusField).controller!.text, isEmpty);
    expect(
      find.semantics.byPredicate((node) {
        final data = node.getSemanticsData();
        return data.label == 'Focus' && data.value == 'Not selected';
      }).evaluate(),
      hasLength(1),
    );
    semantics.dispose();
    expect(store.attempts, 0);
    for (final field in fields.skip(4)) {
      await tester.scrollUntilVisible(field, 200, scrollable: scroll);
      await tester.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget);
    }
    for (final label in ['Hours', 'Minutes']) {
      expect(
        find.widgetWithText(TextFormField, label).hitTestable(),
        findsOneWidget,
      );
    }
    await tapSave(tester);
    await tester.pumpAndSettle();
    final entry = store.entries.single.entry;
    expect(entry.focus, isNull);
    expect(entry.aggression, isNull);
    expect(entry.sleepMinutes, isNull);
    expect(entry.note, isNull);
  });

  testWidgets('dirty form offers continue and discard', (tester) async {
    final store = FakeStore();
    await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    await tester.enterText(entryField('Mood (0–10)'), '7');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Discard this entry?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(entryField('Mood (0–10)')).controller!.text,
      '7',
    );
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
        final ru = locale.languageCode == 'ru';
        final empty = find.text(ru ? 'Записей пока нет.' : 'No entries yet.');
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        expect(empty, findsOneWidget);
        expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
        await tester.tap(find.text(ru ? 'Новая запись' : 'New entry'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            locale.languageCode == 'ru'
                ? 'Настроение, энергия и тревога обязательны. Остальное — по желанию.'
                : 'Mood, energy, and anxiety are required. The rest is optional.',
          ),
          findsOneWidget,
        );
        final scroll = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        final note = entryField(
          locale.languageCode == 'ru' ? 'Заметка' : 'Note',
        );
        await tester.scrollUntilVisible(note, 200, scrollable: scroll);
        expectNoHorizontalPageScroll(tester, find.byType(Form));
        await tester.showKeyboard(note);
        expect(tester.testTextInput.isVisible, isTrue);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump();
        expectNoHorizontalPageScroll(tester, find.byType(Form));
        final labels = ru
            ? ['Настроение', 'Энергия', 'Тревога', 'Фокус', 'Агрессия']
            : ['Mood', 'Energy', 'Anxiety', 'Focus', 'Aggression'];
        for (final label in labels) {
          final field = entryField('$label (0–10)');
          await tester.scrollUntilVisible(field, -200, scrollable: scroll);
          expect(field.hitTestable(), findsOneWidget);
          if (labels.indexOf(label) < 3) await tester.enterText(field, '5');
        }
        for (final label in [
          ru ? 'Часы' : 'Hours',
          ru ? 'Минуты' : 'Minutes',
        ]) {
          final field = find.widgetWithText(TextFormField, label);
          await tester.scrollUntilVisible(field, 200, scrollable: scroll);
          expect(field.hitTestable(), findsOneWidget);
        }
        await tester.scrollUntilVisible(note, 200, scrollable: scroll);
        expect(note.hitTestable(), findsOneWidget);
        final save = find.text(
          locale.languageCode == 'ru' ? 'Сохранить запись' : 'Save entry',
        );
        await tester.scrollUntilVisible(save, 200, scrollable: scroll);
        expect(save.hitTestable(), findsOneWidget);
        await tester.pumpAndSettle();
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(store.entries, hasLength(1));
        expect(store.entries.single.entry.mood, 5);
        expect(tester.takeException(), isNull);
      });

      testWidgets('360dp $locale $brightness error and safe discard', (
        tester,
      ) async {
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
        final ru = locale.languageCode == 'ru';
        final store = FakeStore()..fail = true;
        await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
        await tester.pumpAndSettle();
        final empty = find.text(ru ? 'Записей пока нет.' : 'No entries yet.');
        expect(empty, findsOneWidget);
        await tester.tap(find.text(ru ? 'Новая запись' : 'New entry'));
        await tester.pumpAndSettle();
        final scroll = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        for (final label
            in ru
                ? ['Настроение', 'Энергия', 'Тревога']
                : ['Mood', 'Energy', 'Anxiety']) {
          final field = entryField('$label (0–10)');
          await tester.scrollUntilVisible(field, 150, scrollable: scroll);
          await tester.enterText(field, '5');
        }
        final save = find.text(ru ? 'Сохранить запись' : 'Save entry');
        await tester.scrollUntilVisible(save, 200, scrollable: scroll);
        await tester.pumpAndSettle();
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(
          find.text(
            ru
                ? 'Не удалось сохранить. Введённые данные остались в форме. Попробуйте снова.'
                : 'Could not save. Your input is still here. Please try again.',
          ),
          findsOneWidget,
        );
        expect(store.attempts, 1);
        expect(store.entries, isEmpty);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(
          find.text(ru ? 'Отбросить запись?' : 'Discard this entry?'),
          findsOneWidget,
        );
        await tester.tap(find.text(ru ? 'Продолжить ввод' : 'Keep editing'));
        await tester.pumpAndSettle();
        final mood = entryField('${ru ? 'Настроение' : 'Mood'} (0–10)');
        expect(tester.widget<TextFormField>(mood).controller!.text, '5');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text(ru ? 'Отбросить' : 'Discard'));
        await tester.pumpAndSettle();
        expect(empty, findsOneWidget);
        expect(store.entries, isEmpty);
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
      await tester.pumpAndSettle();
      expect(find.textContaining('up to 24 hours total'), findsWidgets);
      expect(store.attempts, 0);
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Minutes'),
        -200,
        scrollable: formScroll,
      );
      final hours = find.widgetWithText(TextFormField, 'Hours');
      final minutes = find.widgetWithText(TextFormField, 'Minutes');
      expect(tester.widget<TextFormField>(hours).controller!.text, '24');
      expect(tester.widget<TextFormField>(minutes).controller!.text, '1');
      await tester.enterText(hours, '0');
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
          final created = DateTime(2026, 11, 17, 14, 37);
          final store = FakeStore();
          store.entries.add(
            SavedEntry(
              id: 1,
              createdAt: created,
              entry: Entry(
                date: created,
                mood: 0,
                energy: 10,
                anxiety: 5,
                focus: 6,
                aggression: 8,
                sleepMinutes: 437,
                note: note,
              ),
            ),
          );
          final semantics = tester.ensureSemantics();
          await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
          await tester.pumpAndSettle();
          expect(find.text(note), findsOneWidget);
          final ru = locale.languageCode == 'ru';
          final moodBadge = badge(ru ? 'Настроение' : 'Mood', '0');
          expect(moodBadge, findsOneWidget);
          expect(badge(ru ? 'Энергия' : 'Energy', '10'), findsOneWidget);
          expect(badge(ru ? 'Тревога' : 'Anxiety', '5'), findsOneWidget);
          expect(badge(ru ? 'Фокус' : 'Focus', '6'), findsOneWidget);
          expect(badge(ru ? 'Агрессия' : 'Aggression', '8'), findsOneWidget);
          expect(
            badge(ru ? 'Сон' : 'Sleep', ru ? '7 ч 17 мин' : '7 h 17 min'),
            findsOneWidget,
          );
          expect(
            tester
                .getTopLeft(
                  badge(ru ? 'Сон' : 'Sleep', ru ? '7 ч 17 мин' : '7 h 17 min'),
                )
                .dy,
            greaterThan(tester.getTopLeft(moodBadge).dy),
          );
          expect(
            tester
                .getSemantics(
                  badge(ru ? 'Сон' : 'Sleep', ru ? '7 ч 17 мин' : '7 h 17 min'),
                )
                .label,
            contains(ru ? 'Сон: 7 ч 17 мин' : 'Sleep: 7 h 17 min'),
          );
          expectNoHorizontalPageScroll(tester, find.byType(HistoryScreen));
          final context = tester.element(find.text(note));
          final time = MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(created),
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
          final added = locale.languageCode == 'ru' ? 'Добавлено' : 'Added';
          final timestamp = find.text('$added: $time');
          expect(timestamp, findsOneWidget);
          await tester.tap(timestamp);
          await tester.pumpAndSettle();
          final duration = ru ? '7 ч 17 мин' : '7 h 17 min';
          expect(
            find.text('${ru ? 'Сон' : 'Sleep'}: $duration'),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel('${ru ? 'Сон' : 'Sleep'}: $duration'),
            findsOneWidget,
          );
          expectNoHorizontalPageScroll(tester, find.byType(EntryDetail));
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
          semantics.dispose();
        },
      );
    }
  }
  testWidgets(
    'history distinguishes zero optional values from omitted values',
    (tester) async {
      final date = DateTime(2026, 11, 17);
      final store = FakeStore();
      for (final (id, note, focus, aggression, sleep) in [
        (1, 'zero values', 0, 0, 0),
        (2, 'omitted values', null, null, null),
      ]) {
        store.entries.add(
          SavedEntry(
            id: id,
            createdAt: date,
            entry: Entry(
              date: date,
              mood: 1,
              energy: 2,
              anxiety: 3,
              focus: focus,
              aggression: aggression,
              sleepMinutes: sleep,
              note: note,
            ),
          ),
        );
      }
      await tester.pumpWidget(GoodMoodApp(openStore: () async => store));
      await tester.pumpAndSettle();
      Finder card(String note) => find
          .ancestor(of: find.text(note), matching: find.byType(InkWell))
          .first;
      for (final (label, value) in [
        ('Focus', '0'),
        ('Aggression', '0'),
        ('Sleep', '0 h 0 min'),
      ]) {
        expect(
          find.descendant(
            of: card('zero values'),
            matching: badge(label, value),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card('omitted values'),
            matching: find.textContaining(label),
          ),
          findsNothing,
        );
      }
      await tester.tap(find.text('zero values'));
      await tester.pumpAndSettle();
      expect(find.text('Sleep: 0 h 0 min'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('omitted values'));
      await tester.pumpAndSettle();
      expect(find.text('Sleep: —'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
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
        entryField('Note'),
        200,
        scrollable: scroll,
      );
      await tester.enterText(entryField('Note'), 'preserved synthetic input');
      await tapSave(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Could not confirm'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Save entry'),
        200,
        scrollable: scroll,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save entry'),
            )
            .onPressed,
        isNull,
      );
      expect(store.attempts, 1);
      await tester.tap(find.text('Check history'));
      await tester.pumpAndSettle();
      expect(find.text('Mood  0'), findsOneWidget);
      expect(find.text('New entry'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        entryField('Note'),
        -200,
        scrollable: scroll,
      );
      expect(
        tester.widget<TextFormField>(entryField('Note')).controller!.text,
        'preserved synthetic input',
      );
      expect(store.attempts, 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Mood  0'), findsOneWidget);
      expect(store.entries, hasLength(1));
    },
  );
}
