import 'dart:async';
import 'dart:ui' show Tristate;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_chart.dart';
import 'package:goodmood_mobile/entries/day_review_screen.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/preferences/preferences_store.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';
import 'package:intl/intl.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ru = lookupAppLocalizations(const Locale('ru'));
final _today = DateTime(2026, 12, 16);
DateTime _clock() => _today;

SavedEntry _saved(
  int id,
  DateTime date, {
  int? minute,
  String? period,
  Map<String, int> ratings = const {},
  String? note,
}) => SavedEntry(
  id: id,
  createdAt: DateTime.utc(date.year, date.month, date.day, 12),
  entry: Entry(
    date: date,
    ratings: ratings,
    eventMinuteOfDay: minute,
    historicalEventPeriod: period,
    note: note,
  ),
);

const _mood = DiaryScale(
  id: 'mood',
  name: null,
  isRequired: true,
  color: 0xff3a7045,
  marker: ScaleMarker.diamond,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 0,
);
const _energy = DiaryScale(
  id: 'energy',
  name: null,
  isRequired: true,
  color: 0xffa35d02,
  marker: ScaleMarker.square,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 1,
);
const _anxiety = DiaryScale(
  id: 'anxiety',
  name: null,
  isRequired: true,
  color: 0xff89529b,
  marker: ScaleMarker.circle,
  contribution: ScaleContribution.reverse,
  isEnabled: true,
  position: 2,
);
const _historical = DiaryScale(
  id: 'historical',
  name: 'Historical',
  isRequired: false,
  color: 0xff7239a1,
  marker: ScaleMarker.square,
  contribution: ScaleContribution.direct,
  isEnabled: false,
  position: 3,
);

class _Catalog implements DiaryScaleCatalog {
  _Catalog(this.scales);
  List<DiaryScale> scales;

  @override
  Future<List<DiaryScale>> readAll() async => scales;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryPreferences implements DayReviewScalePreferenceStore {
  _MemoryPreferences([this.value]);
  Set<String>? value;
  final writes = <Set<String>>[];
  bool failWrite = false;

  @override
  Future<Set<String>?> readSelectedScaleIds() async =>
      value == null ? null : Set<String>.of(value!);

  @override
  Future<void> writeSelectedScaleIds(Set<String> ids) async {
    if (failWrite) throw StateError('synthetic preference failure');
    writes.add(Set<String>.of(ids));
    value = Set<String>.of(ids);
  }
}

class _Store implements EntryStore {
  final scales = <DiaryScale>[_mood, _energy, _anxiety, _historical];
  @override
  late final DiaryScaleCatalog scaleCatalog = _Catalog(scales);
  final entries = <DateTime, List<SavedEntry>>{};
  final failing = <DateTime>{};
  final pending = <DateTime, Completer<List<SavedEntry>>>{};
  final reads = <DateTime>[];

  DateTime _key(DateTime date) => DateTime(date.year, date.month, date.day);

  @override
  Future<List<SavedEntry>> readDay(DateTime date) async {
    final key = _key(date);
    reads.add(key);
    if (pending[key] case final pending?) return pending.future;
    if (failing.contains(key)) throw StateError('synthetic read failure');
    return entries[key] ?? const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(
  Widget home, {
  Locale locale = const Locale('en'),
  ThemeData? theme,
  TextScaler? scaler,
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: theme,
  builder: scaler == null
      ? null
      : (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: child!,
        ),
  home: home,
);

String _dateTitle(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('day-review-date-title')))
    .data!;

String _titleFor(DateTime date, {String locale = 'en'}) =>
    DateFormat.MMMMd(locale).format(date);

IconButton _iconButton(WidgetTester tester, String key) =>
    tester.widget<IconButton>(find.byKey(ValueKey(key)));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool _scaleSelected(WidgetTester tester, String id) => tester
    .widget<FilterChip>(
      find.descendant(
        of: find.byKey(ValueKey('day-review-scale-$id')),
        matching: find.byType(FilterChip),
      ),
    )
    .selected;

void main() {
  test('day review count strings localize zero and Russian plural forms', () {
    expect(_en.dayReviewEntryCount(0), '0 entries');
    expect(_en.dayReviewEntryCount(1), '1 entry');
    expect(_en.dayReviewEntryCount(2), '2 entries');
    expect(_ru.dayReviewEntryCount(0), '0 записей');
    expect(_ru.dayReviewEntryCount(1), '1 запись');
    expect(_ru.dayReviewEntryCount(2), '2 записи');
    expect(_ru.dayReviewEntryCount(5), '5 записей');
    expect(_ru.dayReviewEntryCount(11), '11 записей');
    expect(_ru.dayReviewEntryCount(21), '21 запись');
    expect(_en.dayReviewEntries, 'Entries');
    expect(_ru.dayReviewEntries, 'Записи');
  });

  testWidgets(
    'arrows move between civil days, keep today last, and show empty without fake values',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final store = _Store()
        ..entries[date] = [
          _saved(1, date, minute: 600, ratings: const {'mood': 7}),
        ];
      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: DateTime(2026, 12, 15, 18, 45),
            now: _clock,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_dateTitle(tester), _titleFor(date));
      expect(find.text(_en.dayReviewEntryCount(1)), findsOneWidget);
      expect(find.byKey(const ValueKey('day-review-count')), findsOneWidget);
      expect(find.text('7'), findsWidgets);
      expect(find.byKey(const ValueKey('day-review-entry-1')), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('day-review-previous')));
      expect(_dateTitle(tester), _titleFor(DateTime(2026, 12, 14)));
      expect(find.text(_en.dayReviewEmptyTitle), findsOneWidget);
      expect(find.byKey(const ValueKey('day-review-count')), findsNothing);
      expect(find.text(_en.dayReviewEntryCount(0)), findsNothing);

      await _tap(tester, find.byKey(const ValueKey('day-review-next')));
      expect(_dateTitle(tester), _titleFor(date));
      expect(find.text(_en.dayReviewEntryCount(1)), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('day-review-next')));
      expect(_dateTitle(tester), _titleFor(_today));
      expect(_iconButton(tester, 'day-review-next').onPressed, isNull);
      expect(_iconButton(tester, 'day-review-previous').onPressed, isNotNull);
      final reads = store.reads.length;
      await tester.tap(
        find.byKey(const ValueKey('day-review-next')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      expect(_dateTitle(tester), _titleFor(_today));
      expect(store.reads.length, reads);
    },
  );

  testWidgets(
    'future initial date clamps to today and date picker cannot select future',
    (tester) async {
      final store = _Store();
      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: DateTime(2026, 12, 20),
            now: _clock,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_dateTitle(tester), _titleFor(_today));
      expect(_iconButton(tester, 'day-review-next').onPressed, isNull);
      expect(_iconButton(tester, 'day-review-previous').onPressed, isNotNull);

      await _tap(tester, find.byKey(const ValueKey('day-review-date')));
      expect(find.byType(DatePickerDialog), findsOneWidget);
      final picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(picker.firstDate, SummaryWindow.earliestDate);
      expect(picker.lastDate, _today);
      await _tap(tester, find.text(_en.cancel));
      expect(_dateTitle(tester), _titleFor(_today));
    },
  );

  testWidgets('horizontal swipe changes day and stops at today', (
    tester,
  ) async {
    final date = DateTime(2026, 12, 15);
    final store = _Store()..entries[date] = [_saved(1, date, minute: 60)];
    await tester.pumpWidget(
      _app(DayReviewScreen(store: store, initialDate: date, now: _clock)),
    );
    await tester.pumpAndSettle();
    expect(_dateTitle(tester), _titleFor(date));

    final pages = find.byKey(const ValueKey('day-review-pages'));
    await tester.fling(pages, const Offset(-320, 0), 1200);
    await tester.pumpAndSettle();
    expect(_dateTitle(tester), _titleFor(_today));

    await tester.fling(pages, const Offset(-320, 0), 1200);
    await tester.pumpAndSettle();
    expect(_dateTitle(tester), _titleFor(_today));

    await tester.fling(pages, const Offset(320, 0), 1200);
    await tester.pumpAndSettle();
    expect(_dateTitle(tester), _titleFor(date));
  });

  testWidgets('date picker cancel preserves date and selection navigates', (
    tester,
  ) async {
    final date = DateTime(2026, 12, 15);
    final picked = DateTime(2026, 12, 10);
    final store = _Store()..entries[date] = [_saved(1, date, minute: 60)];
    await tester.pumpWidget(
      _app(DayReviewScreen(store: store, initialDate: date, now: _clock)),
    );
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(const ValueKey('day-review-date')));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await _tap(tester, find.text(_en.cancel));
    expect(_dateTitle(tester), _titleFor(date));
    expect(store.reads, [date]);

    await _tap(tester, find.byKey(const ValueKey('day-review-date')));
    await _tap(
      tester,
      find.descendant(
        of: find.byType(CalendarDatePicker),
        matching: find.text('10'),
      ),
    );
    await _tap(tester, find.text('OK'));
    expect(_dateTitle(tester), _titleFor(picked));
    expect(store.reads.last, picked);
  });

  testWidgets('read failure retries the same date and is not an empty day', (
    tester,
  ) async {
    final date = DateTime(2026, 12, 15);
    final store = _Store()
      ..failing.add(date)
      ..entries[date] = [
        _saved(1, date, minute: 120),
        _saved(2, date, minute: 600),
      ];
    await tester.pumpWidget(
      _app(DayReviewScreen(store: store, initialDate: date, now: _clock)),
    );
    await tester.pumpAndSettle();

    expect(find.text(_en.dayReviewReadError), findsOneWidget);
    expect(find.text(_en.dayReviewEmptyTitle), findsNothing);
    expect(find.byKey(const ValueKey('day-review-count')), findsNothing);
    expect(find.byKey(const ValueKey('day-review-retry')), findsOneWidget);

    store.failing.remove(date);
    await _tap(tester, find.byKey(const ValueKey('day-review-retry')));
    expect(_dateTitle(tester), _titleFor(date));
    expect(find.text(_en.dayReviewEntryCount(2)), findsOneWidget);
    expect(find.byKey(const ValueKey('day-review-retry')), findsNothing);
    expect(store.reads, [date, date]);
  });

  testWidgets('late failures from a previous day cannot replace current day', (
    tester,
  ) async {
    final date = DateTime(2026, 12, 15);
    final stale = Completer<List<SavedEntry>>();
    final store = _Store()..pending[date] = stale;
    await tester.pumpWidget(
      _app(DayReviewScreen(store: store, initialDate: date, now: _clock)),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('day-review-loading')), findsOneWidget);
    expect(find.text(_en.dayReviewEmptyTitle), findsNothing);

    await _tap(tester, find.byKey(const ValueKey('day-review-next')));
    expect(_dateTitle(tester), _titleFor(_today));
    expect(find.text(_en.dayReviewEmptyTitle), findsOneWidget);

    stale.completeError(StateError('late synthetic failure'));
    await tester.pumpAndSettle();
    expect(_dateTitle(tester), _titleFor(_today));
    expect(find.text(_en.dayReviewEmptyTitle), findsOneWidget);
    expect(find.text(_en.dayReviewReadError), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('earliest supported date disables previous and moves forward', (
    tester,
  ) async {
    final store = _Store();
    final first = SummaryWindow.earliestDate;
    await tester.pumpWidget(
      _app(DayReviewScreen(store: store, initialDate: first, now: _clock)),
    );
    await tester.pumpAndSettle();
    expect(_dateTitle(tester), _titleFor(first));
    expect(_iconButton(tester, 'day-review-previous').onPressed, isNull);
    expect(_iconButton(tester, 'day-review-next').onPressed, isNotNull);

    await _tap(tester, find.byKey(const ValueKey('day-review-next')));
    expect(_dateTitle(tester), _titleFor(DateTime(1, 1, 2)));
    expect(_iconButton(tester, 'day-review-previous').onPressed, isNotNull);
  });

  testWidgets('civil date arithmetic follows leap day', (tester) async {
    final store = _Store();
    final leap = DateTime(2024, 2, 29);
    await tester.pumpWidget(
      _app(DayReviewScreen(store: store, initialDate: leap, now: _clock)),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const ValueKey('day-review-next')));
    expect(_dateTitle(tester), _titleFor(DateTime(2024, 3, 1)));
    await _tap(tester, find.byKey(const ValueKey('day-review-previous')));
    expect(_dateTitle(tester), _titleFor(leap));
    await _tap(tester, find.byKey(const ValueKey('day-review-previous')));
    expect(_dateTitle(tester), _titleFor(DateTime(2024, 2, 28)));
  });

  testWidgets('date controls expose accessible labels and 48px targets', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final date = DateTime(2026, 12, 15);
    final store = _Store()..entries[date] = [_saved(1, date, minute: 60)];
    await tester.pumpWidget(
      _app(DayReviewScreen(store: store, initialDate: date, now: _clock)),
    );
    await tester.pumpAndSettle();

    for (final key in [
      'day-review-previous',
      'day-review-date',
      'day-review-next',
    ]) {
      final target = find.byKey(ValueKey(key));
      final size = tester.getSize(target);
      expect(size.width, greaterThanOrEqualTo(48), reason: key);
      expect(size.height, greaterThanOrEqualTo(48), reason: key);
      expect(target.hitTestable(), findsOneWidget, reason: key);
    }
    final previous = tester.getSemantics(
      find.byKey(const ValueKey('day-review-previous')),
    );
    expect(
      '${previous.label} ${previous.tooltip}',
      contains(_en.dayReviewPreviousDay),
    );
    final next = tester.getSemantics(
      find.byKey(const ValueKey('day-review-next')),
    );
    expect('${next.label} ${next.tooltip}', contains(_en.dayReviewNextDay));
    final dateButton = tester.getSemantics(
      find.byKey(const ValueKey('day-review-date')),
    );
    expect(dateButton.label, contains('Choose date: '));
    semantics.dispose();
  });

  testWidgets(
    'narrow layout with large Russian text keeps navigation and picker usable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final date = DateTime(2026, 12, 15);
      final store = _Store()..entries[date] = [_saved(1, date, minute: 60)];
      await tester.pumpWidget(
        _app(
          DayReviewScreen(store: store, initialDate: date, now: _clock),
          locale: const Locale('ru'),
          theme: ThemeData.dark(),
          scaler: const TextScaler.linear(2),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('day-review-previous')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-date')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-next')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text(_ru.dayReviewEntryCount(1)), findsOneWidget);

      await _tap(tester, find.byKey(const ValueKey('day-review-next')));
      expect(_dateTitle(tester), _titleFor(_today, locale: 'ru'));
      expect(find.text(_ru.dayReviewEmptyTitle), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('day-review-date')));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.text(_ru.cancel));
      expect(_dateTitle(tester), _titleFor(_today, locale: 'ru'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('pushed day review has back navigation and no bottom bar', (
    tester,
  ) async {
    final store = _Store();
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open-day'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DayReviewScreen(
                      store: store,
                      initialDate: DateTime(2026, 12, 15),
                      now: _clock,
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, find.byKey(const ValueKey('open-day')));
    expect(find.text(_en.dayReviewTitle), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    await _tap(tester, find.byType(BackButton));
    expect(find.byKey(const ValueKey('open-day')), findsOneWidget);
  });
  testWidgets(
    'defaults to mood only, keeps enabled scales across dates and restart',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final preferences = _MemoryPreferences();
      final store = _Store()
        ..entries[date] = [
          _saved(
            1,
            date,
            minute: 600,
            ratings: const {'mood': 7, 'energy': 5},
            note: 'Morning walk',
          ),
        ];
      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: date,
            now: _clock,
            scalePreferenceStore: preferences,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isFalse);
      expect(_scaleSelected(tester, 'anxiety'), isFalse);
      expect(find.byType(DayReviewChart), findsOneWidget);
      expect(
        find.byKey(const ValueKey('day-review-comparison-name-mood')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-comparison-name-energy')),
        findsNothing,
      );

      await _tap(tester, find.byKey(const ValueKey('day-review-scale-energy')));
      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isTrue);
      expect(preferences.value, {'mood', 'energy'});
      expect(
        find.byKey(const ValueKey('day-review-comparison-name-energy')),
        findsOneWidget,
      );

      // The empty next day keeps both selected scales even without values.
      await _tap(tester, find.byKey(const ValueKey('day-review-next')));
      expect(find.text(_en.dayReviewEmptyTitle), findsOneWidget);
      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isTrue);

      await _tap(tester, find.byKey(const ValueKey('day-review-previous')));
      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isTrue);

      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            key: const ValueKey('reopened'),
            store: store,
            initialDate: date,
            now: _clock,
            scalePreferenceStore: preferences,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isTrue);
    },
  );

  testWidgets('disabling every scale is distinct from the default', (
    tester,
  ) async {
    final date = DateTime(2026, 12, 15);
    final preferences = _MemoryPreferences(<String>{});
    final store = _Store()
      ..entries[date] = [
        _saved(1, date, minute: 600, ratings: const {'mood': 7}),
      ];
    await tester.pumpWidget(
      _app(
        DayReviewScreen(
          store: store,
          initialDate: date,
          now: _clock,
          scalePreferenceStore: preferences,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_scaleSelected(tester, 'mood'), isFalse);
    expect(_scaleSelected(tester, 'energy'), isFalse);
    expect(find.byType(DayReviewChart), findsNothing);
    expect(find.text(_en.dayReviewChartNoScales), findsOneWidget);
    expect(find.byKey(const ValueKey('day-review-comparison')), findsNothing);
    expect(find.byKey(const ValueKey('day-review-entry-1')), findsOneWidget);
    expect(find.text('7'), findsNothing);

    await _tap(tester, find.byKey(const ValueKey('day-review-scale-mood')));
    expect(_scaleSelected(tester, 'mood'), isTrue);
    expect(preferences.value, {'mood'});
    await _tap(tester, find.byKey(const ValueKey('day-review-scale-mood')));
    expect(_scaleSelected(tester, 'mood'), isFalse);
    expect(preferences.value, isEmpty);
    expect(preferences.value, isNotNull);
  });

  testWidgets('unavailable mood does not substitute another scale', (
    tester,
  ) async {
    final date = DateTime(2026, 12, 15);
    final preferences = _MemoryPreferences();
    final store = _Store()
      ..scales.removeWhere((scale) => scale.id == 'mood')
      ..entries[date] = [
        _saved(1, date, minute: 600, ratings: const {'energy': 5}),
      ];
    await tester.pumpWidget(
      _app(
        DayReviewScreen(
          store: store,
          initialDate: date,
          now: _clock,
          scalePreferenceStore: preferences,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('day-review-scale-mood')), findsNothing);
    expect(_scaleSelected(tester, 'energy'), isFalse);
    expect(_scaleSelected(tester, 'anxiety'), isFalse);
    expect(find.byType(DayReviewChart), findsNothing);
    expect(find.text(_en.dayReviewChartNoScales), findsOneWidget);
    expect(preferences.value, isNull);

    await _tap(tester, find.byKey(const ValueKey('day-review-scale-energy')));
    expect(preferences.value, {'energy'});
    expect(_scaleSelected(tester, 'energy'), isTrue);
  });

  testWidgets('hidden selections survive catalog changes', (tester) async {
    final date = DateTime(2026, 12, 15);
    final preferences = _MemoryPreferences({'mood', 'historical'});
    final store = _Store()
      ..entries[date] = [
        _saved(1, date, minute: 600, ratings: const {'mood': 7}),
      ];
    await tester.pumpWidget(
      _app(
        DayReviewScreen(
          store: store,
          initialDate: date,
          now: _clock,
          scalePreferenceStore: preferences,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('day-review-scale-historical')),
      findsNothing,
    );
    expect(_scaleSelected(tester, 'mood'), isTrue);

    await _tap(tester, find.byKey(const ValueKey('day-review-scale-energy')));
    expect(preferences.value, {'mood', 'historical', 'energy'});
    expect(preferences.writes.single, {'mood', 'historical', 'energy'});

    // Re-enabling the hidden scale makes the preserved choice visible again.
    final index = store.scales.indexWhere((scale) => scale.id == 'historical');
    store.scales[index] = const DiaryScale(
      id: 'historical',
      name: 'Historical',
      isRequired: false,
      color: 0xff7239a1,
      marker: ScaleMarker.square,
      contribution: ScaleContribution.direct,
      isEnabled: true,
      position: 3,
    );
    await tester.pumpWidget(
      _app(
        DayReviewScreen(
          key: const ValueKey('reevaluated'),
          store: store,
          initialDate: date,
          now: _clock,
          scalePreferenceStore: preferences,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_scaleSelected(tester, 'historical'), isTrue);
  });

  testWidgets(
    'selection shows time, every selected score, and highlights the whole minute group',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final preferences = _MemoryPreferences({'mood', 'energy'});
      final store = _Store()
        ..entries[date] = [
          _saved(
            1,
            date,
            minute: 600,
            ratings: const {'mood': 7, 'energy': 5},
            note: 'First',
          ),
          _saved(2, date, minute: 600, note: 'No scores'),
          _saved(
            3,
            date,
            minute: 720,
            ratings: const {'mood': 3},
            note: 'Later',
          ),
          _saved(4, date, period: 'morning', ratings: const {'mood': 4}),
        ];
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: date,
            now: _clock,
            scalePreferenceStore: preferences,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final chart = tester.widget<DayReviewChart>(find.byType(DayReviewChart));
      chart.onSelectMinute(600);
      await tester.pump();

      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('day-review-selection-time')),
            )
            .data,
        '10:00',
      );
      final firstSelection = find.byKey(
        const ValueKey('day-review-selection-entry-1'),
      );
      expect(firstSelection, findsOneWidget);
      expect(
        find.descendant(of: firstSelection, matching: find.text('7')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: firstSelection, matching: find.text('5')),
        findsOneWidget,
      );
      final secondSelection = find.byKey(
        const ValueKey('day-review-selection-entry-2'),
      );
      expect(secondSelection, findsOneWidget);
      expect(
        find.descendant(
          of: secondSelection,
          matching: find.text(_en.dayReviewNoSelectedScores),
        ),
        findsOneWidget,
      );

      bool selected(String key) =>
          tester
              .getSemantics(find.byKey(ValueKey(key)))
              .getSemanticsData()
              .flagsCollection
              .isSelected ==
          Tristate.isTrue;
      expect(selected('day-review-entry-1'), isTrue);
      expect(selected('day-review-entry-2'), isTrue);
      expect(selected('day-review-entry-3'), isFalse);
      expect(selected('day-review-entry-4'), isFalse);

      // Tapping the same minute again clears the selection.
      chart.onSelectMinute(600);
      await tester.pump();
      expect(find.byKey(const ValueKey('day-review-selection')), findsNothing);
      expect(selected('day-review-entry-1'), isFalse);
      semantics.dispose();
    },
  );

  testWidgets(
    'timeline keeps all entries, ID order for duplicates, and separate untimed labels',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final store = _Store()
        ..entries[date] = [
          _saved(
            2,
            date,
            minute: 600,
            ratings: const {'mood': 5},
            note: 'Second ten',
          ),
          _saved(
            1,
            date,
            minute: 600,
            ratings: const {'mood': 4},
            note: 'First ten',
          ),
          _saved(
            3,
            date,
            minute: 60,
            ratings: const {'mood': 6},
            note: 'Early',
          ),
          _saved(
            4,
            date,
            period: 'morning',
            ratings: const {'mood': 3},
            note: 'Approx note',
          ),
          _saved(5, date, note: 'Unknown note'),
          _saved(6, date, minute: 700, note: 'Timed note only'),
        ];
      await tester.pumpWidget(
        _app(DayReviewScreen(store: store, initialDate: date, now: _clock)),
      );
      await tester.pumpAndSettle();

      for (final id in [1, 2, 3, 4, 5, 6]) {
        expect(
          find.byKey(ValueKey('day-review-entry-$id')),
          findsOneWidget,
          reason: 'entry $id',
        );
      }
      final chart = tester.widget<DayReviewChart>(find.byType(DayReviewChart));
      expect(chart.timedEntries.map((entry) => entry.id), [3, 1, 2, 6]);

      double y(String key) => tester.getTopLeft(find.byKey(ValueKey(key))).dy;
      expect(y('day-review-entry-3'), lessThan(y('day-review-entry-1')));
      expect(y('day-review-entry-1'), lessThan(y('day-review-entry-2')));
      expect(y('day-review-entry-2'), lessThan(y('day-review-entry-6')));

      expect(find.text(_en.dayReviewApproximateTime), findsOneWidget);
      expect(find.text(_en.dayReviewUnknownTime), findsOneWidget);
      expect(find.text(_en.dayReviewPeriodMorning), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('day-review-entry-time-4')))
            .data,
        _en.dayReviewPeriodMorning,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('day-review-entry-time-5')))
            .data,
        '—',
      );
      expect(y('day-review-entry-4'), greaterThan(y('day-review-entry-6')));
      expect(y('day-review-entry-5'), greaterThan(y('day-review-entry-4')));
      expect(find.text('Approx note'), findsOneWidget);
      expect(find.text('Unknown note'), findsOneWidget);
      expect(find.text('Timed note only'), findsOneWidget);
    },
  );

  testWidgets(
    'no ratings still show the entry, dashes in comparison, and no plot',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final store = _Store()
        ..entries[date] = [_saved(7, date, minute: 300, note: 'Only note')];
      await tester.pumpWidget(
        _app(DayReviewScreen(store: store, initialDate: date, now: _clock)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(DayReviewChart), findsNothing);
      expect(find.text(_en.dayReviewChartNoTimed), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('day-review-comparison-mood-minimum')),
            )
            .data,
        '—',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('day-review-comparison-mood-delta')),
            )
            .data,
        '—',
      );
      expect(find.byKey(const ValueKey('day-review-entry-7')), findsOneWidget);
      expect(find.text('Only note'), findsOneWidget);
    },
  );

  testWidgets(
    'loaded day review stays usable in Russian dark theme with large text at 320dp',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final date = DateTime(2026, 12, 15);
      final store = _Store()
        ..entries[date] = [
          _saved(
            1,
            date,
            minute: 600,
            ratings: const {'mood': 7, 'energy': 5},
            note: 'Очень длинная заметка для проверки переноса и прокрутки',
          ),
          _saved(2, date, period: 'evening', ratings: const {'mood': 4}),
        ];
      await tester.pumpWidget(
        _app(
          DayReviewScreen(store: store, initialDate: date, now: _clock),
          locale: const Locale('ru'),
          theme: ThemeData.dark(),
          scaler: const TextScaler.linear(2),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('day-review-previous')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-date')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-next')).hitTestable(),
        findsOneWidget,
      );
      expect(find.text(_ru.dayReviewTimelineTitle), findsOneWidget);
      expect(find.text(_ru.dayReviewApproximateTime), findsOneWidget);
      expect(
        find.byKey(const ValueKey('day-review-comparison-name-mood')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('day-review-entry-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'plotted selection opens explicitly and duplicate minute uses an ID chooser without mutation',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final opened = <int>[];
      final store = _Store()
        ..entries[date] = [
          _saved(
            1,
            date,
            minute: 600,
            ratings: const {'mood': 7},
            note: 'First note',
          ),
          _saved(2, date, minute: 600, note: 'Duplicate note'),
          _saved(3, date, minute: 720, ratings: const {'mood': 4}),
        ];
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: date,
            now: _clock,
            openEntryById: (context, id) async {
              opened.add(id);
              return false;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(store.reads, [date]);

      final chart = tester.widget<DayReviewChart>(find.byType(DayReviewChart));
      chart.onSelectMinute(600);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('day-review-selection')),
        findsOneWidget,
      );
      final openButton = find.byKey(const ValueKey('day-review-open-selected'));
      expect(
        tester.widget<FilledButton>(openButton).child,
        isA<Text>().having((text) => text.data, 'data', _en.dayReviewOpenEntry),
      );
      expect(tester.getSize(openButton).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(openButton).width, greaterThanOrEqualTo(48));
      final selected = tester.getSemantics(
        find.byKey(const ValueKey('day-review-entry-1')),
      );
      expect(selected.flagsCollection.isSelected, Tristate.isTrue);
      expect(opened, isEmpty);
      expect(store.reads, [date]);

      await _tap(tester, openButton);
      expect(
        find.byKey(const ValueKey('day-review-entry-chooser')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-choose-entry-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('day-review-choose-entry-2')),
        findsOneWidget,
      );
      final row1 = find.byKey(const ValueKey('day-review-choose-entry-1'));
      final row2 = find.byKey(const ValueKey('day-review-choose-entry-2'));
      expect(tester.getSize(row1).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(row2).height, greaterThanOrEqualTo(48));
      expect(
        find.descendant(of: row1, matching: find.text('7')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: row2,
          matching: find.text(_en.dayReviewNoSelectedScores),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row2, matching: find.text('Duplicate note')),
        findsOneWidget,
      );
      expect(
        tester
            .getSemantics(row2)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(opened, isEmpty);
      expect(store.reads, [date]);

      await _tap(
        tester,
        find.byKey(const ValueKey('day-review-choose-cancel')),
      );
      expect(
        find.byKey(const ValueKey('day-review-entry-chooser')),
        findsNothing,
      );
      expect(opened, isEmpty);
      expect(store.reads, [date]);
      expect(
        find.byKey(const ValueKey('day-review-selection')),
        findsOneWidget,
      );

      await _tap(tester, openButton);
      await _tap(tester, row2);
      expect(opened, [2]);
      expect(store.reads, [date]);
      expect(
        find.byKey(const ValueKey('day-review-entry-chooser')),
        findsNothing,
      );

      tester
          .widget<DayReviewChart>(find.byType(DayReviewChart))
          .onSelectMinute(720);
      await tester.pump();
      await _tap(
        tester,
        find.byKey(const ValueKey('day-review-open-selected')),
      );
      expect(
        find.byKey(const ValueKey('day-review-entry-chooser')),
        findsNothing,
      );
      expect(opened, [2, 3]);
      expect(store.reads, [date]);
      semantics.dispose();
    },
  );

  testWidgets(
    'timeline rows open exact IDs for timed, approximate and unknown entries',
    (tester) async {
      final date = DateTime(2026, 12, 15);
      final opened = <int>[];
      final store = _Store()
        ..entries[date] = [
          _saved(5, date, minute: 600, note: 'Timed without scores'),
          _saved(6, date, period: 'morning', note: 'Approximate'),
          _saved(7, date, note: 'Unknown'),
        ];
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: date,
            now: _clock,
            openEntryById: (context, id) async {
              opened.add(id);
              return false;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final id in [5, 6, 7]) {
        final row = find.byKey(ValueKey('day-review-entry-$id'));
        expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
        final data = tester.getSemantics(row).getSemanticsData();
        expect(data.hasAction(SemanticsAction.tap), isTrue);
        expect(data.flagsCollection.isButton, isTrue);
      }
      for (final id in [7, 6, 5]) {
        await tester.ensureVisible(
          find.byKey(ValueKey('day-review-entry-$id')),
        );
        await _tap(tester, find.byKey(ValueKey('day-review-entry-$id')));
      }
      expect(opened, [7, 6, 5]);
      expect(store.reads, [date]);
      semantics.dispose();
    },
  );

  testWidgets(
    'true callback rereads and updates the day with scroll preserved and clamped; false does not',
    (tester) async {
      tester.view.physicalSize = const Size(400, 520);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final date = DateTime(2026, 12, 15);
      final preferences = _MemoryPreferences();
      final opened = <int>[];
      var changed = false;
      final store = _Store()
        ..entries[date] = [
          for (var id = 1; id <= 20; id++)
            _saved(
              id,
              date,
              minute: id * 10,
              ratings: const {'mood': 5},
              note: 'Note for entry $id',
            ),
        ];
      Future<bool> open(BuildContext context, int id) async {
        opened.add(id);
        if (changed) {
          store.entries[date] = [
            for (var remaining = 1; remaining <= 4; remaining++)
              _saved(
                remaining,
                date,
                minute: remaining * 10,
                ratings: const {'mood': 8},
                note: 'Updated $remaining',
              ),
          ];
        }
        return changed;
      }

      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: date,
            now: _clock,
            scalePreferenceStore: preferences,
            openEntryById: open,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('day-review-scale-energy')));
      expect(preferences.value, {'mood', 'energy'});
      final scrollable = find.byKey(const ValueKey('day-review-scroll'));
      final controller = tester
          .widget<SingleChildScrollView>(scrollable)
          .controller!;
      await tester.ensureVisible(
        find.byKey(const ValueKey('day-review-entry-20')),
      );
      await tester.pumpAndSettle();
      final beforeFalse = controller.offset;
      expect(beforeFalse, greaterThan(0));

      await _tap(tester, find.byKey(const ValueKey('day-review-entry-20')));
      expect(store.reads, [date]);
      expect(controller.offset, beforeFalse);
      expect(find.text(_en.dayReviewEntryCount(20)), findsOneWidget);

      changed = true;
      await _tap(tester, find.byKey(const ValueKey('day-review-entry-20')));
      expect(opened, [20, 20]);
      expect(store.reads, [date, date]);
      expect(find.text(_en.dayReviewEntryCount(4)), findsOneWidget);
      expect(find.byKey(const ValueKey('day-review-entry-20')), findsNothing);
      expect(find.byKey(const ValueKey('day-review-entry-4')), findsOneWidget);
      expect(_dateTitle(tester), _titleFor(date));
      expect(_scaleSelected(tester, 'mood'), isTrue);
      expect(_scaleSelected(tester, 'energy'), isTrue);
      expect(preferences.value, {'mood', 'energy'});
      expect(
        controller.offset,
        lessThanOrEqualTo(controller.position.maxScrollExtent),
      );
    },
  );

  testWidgets(
    'open targets stay usable with Russian large text and scrolling at 320dp',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final date = DateTime(2026, 12, 15);
      final opened = <int>[];
      final store = _Store()
        ..entries[date] = [
          for (var id = 1; id <= 10; id++)
            _saved(
              id,
              date,
              minute: 60 * id,
              ratings: const {'mood': 5},
              note: 'Длинная заметка для строки $id',
            ),
        ];
      await tester.pumpWidget(
        _app(
          DayReviewScreen(
            store: store,
            initialDate: date,
            now: _clock,
            openEntryById: (context, id) async {
              opened.add(id);
              return false;
            },
          ),
          locale: const Locale('ru'),
          theme: ThemeData.dark(),
          scaler: const TextScaler.linear(2),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final row = find.byKey(const ValueKey('day-review-entry-10'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
      await _tap(tester, row);
      expect(opened, [10]);
      expect(tester.takeException(), isNull);
    },
  );
}
