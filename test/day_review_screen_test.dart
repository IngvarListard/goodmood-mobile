import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_screen.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:intl/intl.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ru = lookupAppLocalizations(const Locale('ru'));
final _today = DateTime(2026, 12, 16);
DateTime _clock() => _today;

SavedEntry _saved(
  int id,
  DateTime date, {
  int? minute,
  Map<String, int> ratings = const {},
}) => SavedEntry(
  id: id,
  createdAt: DateTime.utc(date.year, date.month, date.day, 12),
  entry: Entry(date: date, ratings: ratings, eventMinuteOfDay: minute),
);

class _Store implements EntryStore {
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
      // Ratings belong to the next slice; the shell must not invent scores.
      expect(find.text('7'), findsNothing);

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
}
