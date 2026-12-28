import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_screen.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';
import 'package:intl/intl.dart';

const _historical = DiaryScale(
  id: 'historical',
  name: 'Historical scale',
  isRequired: false,
  color: 0xff7239a1,
  marker: ScaleMarker.diamond,
  contribution: ScaleContribution.direct,
  isEnabled: false,
  position: 1,
);
const _overall = DiaryScale(
  id: summaryScaleId,
  name: null,
  isRequired: false,
  color: 0xff315c39,
  marker: ScaleMarker.circle,
  contribution: ScaleContribution.none,
  isEnabled: true,
  position: -1,
);

const _current = DiaryScale(
  id: 'current',
  name: 'Current scale',
  isRequired: false,
  color: 0xffa9510e,
  marker: ScaleMarker.square,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 0,
);

final _wideScales = [
  for (var i = 0; i < 20; i++)
    DiaryScale(
      id: 'wide$i',
      name: 'Wide scale $i',
      isRequired: false,
      color: 0xff315c39,
      marker: ScaleMarker.circle,
      contribution: ScaleContribution.direct,
      isEnabled: true,
      position: i,
    ),
];

class _Catalog implements DiaryScaleCatalog {
  final hidden = <String>{};
  bool failWrite = false;

  @override
  Future<Set<String>> readHiddenSeries() async => {...hidden};

  @override
  Future<void> setSeriesVisible(String id, bool visible) async {
    if (failWrite) throw StateError('synthetic failure');
    if (visible) {
      hidden.remove(id);
    } else {
      hidden.add(id);
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Store implements EntryStore {
  _Store([this._scales = const [_overall, _current, _historical]]);

  final List<DiaryScale> _scales;
  bool failRead = false;
  bool failDayRead = false;
  DateTime? emptyBefore;
  final pending = <int, Completer<HistorySummary>>{};
  final sleepByDaysAgo = <int, int>{};
  List<({DateTime date, Map<String, int> ratings})>? summaryEntries;
  final dayEntries = <DateTime, List<SavedEntry>>{};
  int readSummaryCalls = 0;
  int readDayCalls = 0;

  @override
  final _Catalog scaleCatalog = _Catalog();

  @override
  Future<HistorySummary> readSummary({
    required int days,
    required DateTime through,
  }) async {
    readSummaryCalls++;
    if (failRead) throw StateError('synthetic read failure');
    if (pending[days] case final read?) return read.future;
    final entries =
        summaryEntries ??
        (through.isBefore(emptyBefore ?? through)
            ? const <({DateTime date, Map<String, int> ratings})>[]
            : <({DateTime date, Map<String, int> ratings})>[
                (
                  date: DateTime(through.year, through.month, through.day),
                  ratings: {
                    for (final scale in _scales)
                      if (scale.id == 'current' || scale.id.startsWith('wide'))
                        scale.id: 0,
                  },
                ),
                (
                  date: DateTime(through.year, through.month, through.day - 10),
                  ratings: const {'historical': 9},
                ),
              ]);
    return HistorySummary.calculate(
      days: days,
      through: through,
      scales: _scales,
      sleepEntries: [
        for (final episode in sleepByDaysAgo.entries)
          (
            date: DateTime(_today.year, _today.month, _today.day - episode.key),
            sleepMinutes: episode.value,
          ),
      ],
      entries: entries,
    );
  }

  @override
  Future<List<SavedEntry>> readDay(DateTime date) async {
    readDayCalls++;
    if (failDayRead) throw StateError('synthetic day read failure');
    return dayEntries[DateTime(date.year, date.month, date.day)] ?? const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SavedEntry _savedEntry(
  int id,
  DateTime date, {
  Map<String, int> ratings = const {},
  int? minute,
}) => SavedEntry(
  id: id,
  createdAt: DateTime.utc(date.year, date.month, date.day, 12),
  entry: Entry(date: date, ratings: ratings, eventMinuteOfDay: minute),
);

/// Локализация захватывается при первой сборке, чтобы ожидания не зависели
/// от точного текста ARB (значение переименовывается отдельно).
AppLocalizations? _l10n;

Widget _captureL10n(Widget home) => Builder(
  builder: (context) {
    _l10n ??= AppLocalizations.of(context)!;
    return home;
  },
);

Widget _app(
  Widget home, {
  Locale locale = const Locale('en'),
  ThemeData? theme,
  TextScaler? scaler,
}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: locale,
  theme: theme,
  builder: scaler == null
      ? null
      : (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: scaler),
          child: child!,
        ),
  home: _captureL10n(home),
);

String get _stateName => _l10n!.summaryOverall;

String _keyDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

Finder _chip(String id) => find.descendant(
  of: find.byKey(ValueKey('summary-series-$id')),
  matching: find.byType(FilterChip),
);

final _today = DateTime(2026, 12, 16);
DateTime _clock() => _today;

Finder _control(String name) => find.byKey(ValueKey('summary-$name'));

String _visibleRange(WidgetTester tester) => tester
    .widget<Text>(
      find.descendant(of: _control('date'), matching: find.byType(Text)),
    )
    .data!;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

ScrollPosition _summaryPosition(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position;

Future<void> _showAverages(WidgetTester tester) async {
  await _showControls(tester);
  await _reveal(tester, find.text(_l10n!.summaryAverage));
}

Future<void> _showControls(WidgetTester tester) async {
  _summaryPosition(tester).jumpTo(0);
  await tester.pump();
}

Finder _tableCell(String label) => find.byWidgetPredicate(
  (widget) => widget is Text && widget.semanticsLabel == label,
);

String _text(WidgetTester tester, String control) =>
    tester.widget<Text>(_control(control)).data!;

String _sleepLabel(int hours, String minutes) =>
    '${_l10n!.summarySleep}: ${_l10n!.summarySleepDuration(hours, minutes)}';

Finder _sleepCell(int decemberDay, String label) {
  final date = DateFormat.yMMMd(_l10n!.localeName)
      .format(DateTime(_today.year, _today.month, decemberDay));
  return _tableCell('$date, $label');
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _tapChartDay(WidgetTester tester, int index, int days) async {
  await _showControls(tester);
  final rect = tester.getRect(_control('chart'));
  const inset = 14.0;
  final x = inset + index * (rect.width - 2 * inset) / (days - 1);
  await tester.tapAt(Offset(rect.left + x, rect.center.dy));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => _l10n = null);

  testWidgets('longer windows expand the axis only while sleep is shown', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final store = _Store()..sleepByDaysAgo.addAll({0: 435, 4: 660});
    await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
    await tester.pumpAndSettle();
    await _tap(tester, find.text(_l10n!.summaryWindow(3)));
    expect(_text(tester, 'axis-max'), '10');
    final sleep = _chip(sleepSeriesId);
    expect(tester.widget<FilterChip>(sleep).selected, isTrue);

    await _tap(tester, find.text(_l10n!.summaryWindow(7)));
    expect(_text(tester, 'axis-max'), '12');
    expect(_text(tester, 'selected-value-sleep'), _sleepLabel(7, '15'));
    expect(
      find.bySemanticsLabel(RegExp(RegExp.escape(_l10n!.summaryAxisRange(12)))),
      findsOneWidget,
    );
    await _reveal(tester, _control('sleep-heading'));
    expect(_control('sleep-heading').hitTestable(), findsOneWidget);
    await _showAverages(tester);
    expect(_text(tester, 'average-sleep'), _sleepLabel(9, '08'));

    await _showControls(tester);
    await _tap(tester, sleep);
    expect(_text(tester, 'axis-max'), '10');
    expect(_control('chart'), findsOneWidget);
    expect(_control('selected-value-sleep'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp(RegExp.escape(_l10n!.summaryAxisRange(12)))),
      findsNothing,
    );
    semantics.dispose();
    await _reveal(tester, _tableCell(_l10n!.date));
    expect(_control('sleep-heading'), findsNothing);
    expect(_sleepCell(16, _sleepLabel(7, '15')), findsNothing);
    await _showAverages(tester);
    expect(_control('average-sleep'), findsNothing);
  });

  testWidgets('sleep alone distinguishes exact minutes, zero and missing', (
    tester,
  ) async {
    final store = _Store(const [])..sleepByDaysAgo.addAll({1: 0, 3: 435});
    final data = await store.readSummary(days: 7, through: _today);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SummaryPreview(
            store: store,
            summary: Future.value(data),
            retry: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_control('preview-chart'), findsNothing);
    expect(find.text(_l10n!.summaryNoData), findsOneWidget);

    await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
    await tester.pumpAndSettle();
    expect(_chip(summaryScaleId), findsNothing);
    expect(tester.widget<FilterChip>(_chip(sleepSeriesId)).selected, isTrue);
    await _tap(tester, _control('chart')); // Centre of seven days: Dec 13.
    expect(_text(tester, 'selected-value-sleep'), _sleepLabel(7, '15'));
    final missing = _sleepCell(
      16,
      '${_l10n!.summarySleep}: ${_l10n!.summaryNoData}',
    );
    await _reveal(tester, missing);
    expect(tester.widget<Text>(missing).data, '—');
    final zero = _sleepCell(15, _sleepLabel(0, '00'));
    await _reveal(tester, zero);
    expect(
      tester.widget<Text>(zero).data,
      _l10n!.summarySleepDuration(0, '00'),
    );
    final exact = _sleepCell(13, _sleepLabel(7, '15'));
    await _reveal(tester, exact);
    expect(
      tester.widget<Text>(exact).data,
      _l10n!.summarySleepDuration(7, '15'),
    );
    await _showAverages(tester);
    expect(_text(tester, 'average-sleep'), _sleepLabel(3, '38'));

    await _tapChartDay(tester, 5, 7); // Dec 15 is second from the right.
    expect(_text(tester, 'selected-value-sleep'), _sleepLabel(0, '00'));

    await _tap(tester, _chip(sleepSeriesId));
    expect(tester.widget<FilterChip>(_chip(sleepSeriesId)).selected, isFalse);
    expect(find.text(_l10n!.summarySelect), findsOneWidget);
    expect(_control('chart'), findsNothing);
    expect(_control('selected-day'), findsNothing);
    expect(find.text(_l10n!.summaryAverage), findsNothing);
    expect(_control('sleep-heading'), findsNothing);
  });

  testWidgets('sleep visibility can be retried and survives an absent window', (
    tester,
  ) async {
    final store = _Store()..sleepByDaysAgo[4] = 660;
    await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
    await tester.pumpAndSettle();
    final sleep = _chip(sleepSeriesId);
    store.scaleCatalog.failWrite = true;
    await _tap(tester, sleep);
    expect(find.text(_l10n!.summaryVisibilityError), findsOneWidget);
    expect(tester.widget<FilterChip>(sleep).selected, isTrue);
    expect(_text(tester, 'axis-max'), '12');
    store.scaleCatalog.failWrite = false;
    await _tap(tester, find.text(_l10n!.retry));
    expect(tester.widget<FilterChip>(sleep).selected, isFalse);
    expect(_text(tester, 'axis-max'), '10');

    await _tap(tester, find.text(_l10n!.summaryWindow(3)));
    expect(sleep, findsNothing);
    store.failRead = true;
    await _tap(tester, find.text(_l10n!.summaryWindow(7)));
    final failedRange = _visibleRange(tester);
    expect(find.text(_l10n!.summaryError), findsOneWidget);
    expect(_control('chart'), findsNothing);
    expect(_control('average-sleep'), findsNothing);
    store.failRead = false;
    await _tap(tester, find.text(_l10n!.retry));
    expect(_visibleRange(tester), failedRange);
    expect(tester.widget<FilterChip>(sleep).selected, isFalse);

    await tester.pumpWidget(
      _app(
        SummaryScreen(
          key: const ValueKey('reopened'),
          store: store,
          now: _clock,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(sleep).selected, isFalse);
    await _tap(tester, sleep);
    expect(_text(tester, 'axis-max'), '12');
  });

  testWidgets(
    'defaults to seven days; presets and a custom duration apply explicitly',
    (tester) async {
      await tester.pumpWidget(
        _app(SummaryScreen(store: _Store(), now: _clock)),
      );
      await tester.pumpAndSettle();
      expect(_visibleRange(tester), 'December 10–16, 2026');
      expect(_control('today'), findsNothing);
      expect(tester.widget<IconButton>(_control('next')).onPressed, isNull);
      await _tap(tester, find.text(_l10n!.summaryWindow(3)));
      expect(_visibleRange(tester), 'December 14–16, 2026');

      await _tap(tester, _control('more'));
      await _tap(tester, _control('preset-90'));
      expect(
        find.text(_l10n!.summaryRangePreview('Sep 18 – Dec 16, 2026')),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_visibleRange(tester), 'December 14–16, 2026');

      await _tap(tester, _control('more'));
      await _tap(tester, _control('preset-365'));
      await _tap(tester, _control('apply'));
      expect(_visibleRange(tester), 'Dec 17, 2025 – Dec 16, 2026');
      expect(find.byKey(const ValueKey('summary-chart')), findsOneWidget);
      await _showAverages(tester);
      expect(find.text('Historical scale: 9'), findsOneWidget);
      await _showControls(tester);
      expect(_tableCell('Dec 16, 2026, Current scale: 0'), findsOneWidget);
      expect(
        _tableCell('Dec 15, 2026, Current scale: ${_l10n!.summaryNoData}'),
        findsOneWidget,
      );
      final position = _summaryPosition(tester);
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(_tableCell('Dec 17, 2025'), findsOneWidget);
      expect(
        tester.widget<Text>(_tableCell('Dec 17, 2025')).data,
        '12/17/2025',
      );
      await _showControls(tester);

      await _tap(tester, _control('more'));
      for (final invalid in ['', '0', '1.5', '4000000']) {
        await tester.enterText(_control('custom-days'), invalid);
        await _tap(tester, _control('apply'));
        expect(
          tester
              .widget<TextField>(_control('custom-days'))
              .decoration!
              .errorText,
          isNotNull,
        );
        expect(_control('range-preview'), findsNothing);
      }
      await tester.enterText(_control('custom-days'), '1');
      await _tap(tester, _control('apply'));
      expect(_visibleRange(tester), 'Dec 16, 2026');
      expect(_chip('historical'), findsNothing);
      expect(find.text('Current scale: 0'), findsOneWidget);
      expect(find.text('—'), findsNothing);
    },
  );

  testWidgets(
    'end-date preview is confirmed separately and arrows keep the length',
    (tester) async {
      await tester.pumpWidget(
        _app(SummaryScreen(store: _Store(), now: _clock)),
      );
      await tester.pumpAndSettle();
      await _tap(tester, _control('date'));
      expect(find.byType(CalendarDatePicker), findsOneWidget);
      await _tap(
        tester,
        find.descendant(
          of: find.byType(CalendarDatePicker),
          matching: find.text('12'),
        ),
      );
      expect(
        find.text(_l10n!.summaryRangePreview('December 6–12, 2026')),
        findsOneWidget,
      );
      await _tap(tester, find.text(_l10n!.cancel));
      expect(_visibleRange(tester), 'December 10–16, 2026');

      await _tap(tester, _control('date'));
      await _tap(tester, _control('date-input-mode'));
      final dateInput = _control('end-date-input');
      await tester.enterText(dateInput, '12/17/2026');
      await _tap(tester, _control('apply'));
      expect(
        tester.widget<TextField>(dateInput).decoration!.errorText,
        isNotNull,
      );
      await tester.enterText(dateInput, '02/20/2026');
      await _tap(tester, _control('apply'));
      expect(_visibleRange(tester), 'February 14–20, 2026');

      await _tap(tester, _control('more'));
      await tester.enterText(_control('custom-days'), '120');
      await _tap(tester, _control('apply'));
      expect(_visibleRange(tester), 'Oct 24, 2025 – Feb 20, 2026');
      await _tap(tester, _control('prev'));
      expect(_visibleRange(tester), 'Jun 26 – Oct 23, 2025');
      await _tap(tester, _control('next'));
      expect(_visibleRange(tester), 'Oct 24, 2025 – Feb 20, 2026');
      await _tap(tester, _control('today'));
      expect(_visibleRange(tester), 'Aug 19 – Dec 16, 2026');
      expect(_control('today'), findsNothing);
      await _tap(tester, _control('prev'));
      await _tap(tester, _control('next'));
      expect(tester.widget<IconButton>(_control('next')).onPressed, isNull);
    },
  );

  testWidgets(
    'historical empty window stays selected across failure and retry',
    (tester) async {
      final store = _Store()..emptyBefore = _today;
      await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
      await tester.pumpAndSettle();
      store.failRead = true;
      await _tap(tester, _control('prev'));
      final previous = _visibleRange(tester);
      expect(find.text(_l10n!.summaryError), findsOneWidget);
      expect(_control('chart'), findsNothing);
      store.failRead = false;
      await _tap(tester, find.text(_l10n!.retry));
      expect(_visibleRange(tester), previous);
      expect(find.text(_l10n!.summaryEmpty), findsOneWidget);
      expect(find.text('Current scale: 0'), findsNothing);
      await _tap(tester, _control('today'));
      expect(find.text('Current scale: 0'), findsOneWidget);
    },
  );

  testWidgets('late reads cannot replace the current window', (tester) async {
    final stale = Completer<HistorySummary>();
    final store = _Store()..pending[30] = stale;
    await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n!.summaryWindow(30)));
    await tester.pump();
    expect(_control('chart'), findsNothing);
    expect(find.text('Current scale: 0'), findsNothing);
    await _tap(tester, find.text(_l10n!.summaryWindow(3)));
    stale.completeError(StateError('stale synthetic error'));
    await tester.pumpAndSettle();
    expect(_visibleRange(tester), 'December 14–16, 2026');
    expect(find.text('Current scale: 0'), findsOneWidget);
    expect(find.text(_l10n!.summaryError), findsNothing);
  });

  testWidgets('large Russian text in dark mode keeps window dialogs usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        SummaryScreen(store: _Store(), now: _clock),
        locale: const Locale('ru'),
        theme: ThemeData.dark(),
        scaler: const TextScaler.linear(2.2),
      ),
    );
    await tester.pumpAndSettle();
    expect(_visibleRange(tester), '10–16 декабря 2026\u202fг.');
    expect(
      _tableCell('10 дек. 2026\u202fг. – 16 дек. 2026\u202fг.'),
      findsOneWidget,
    );
    await _tap(tester, _control('prev'));
    final previous = _visibleRange(tester);
    expect(_control('today'), findsOneWidget);
    await _tap(tester, _control('more'));
    expect(_control('range-preview'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, _control('date'));
    expect(_control('range-preview'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_visibleRange(tester), previous);
    await _tap(tester, _control('today'));
    expect(_control('today'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'large text keeps sleep and the pinned date usable across years',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _app(
          SummaryScreen(
            store: _Store(_wideScales.take(6).toList())
              ..sleepByDaysAgo.addAll({0: 435, 364: 660}),
            now: _clock,
          ),
          locale: const Locale('ru'),
          theme: ThemeData.dark(),
          scaler: const TextScaler.linear(2),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, _control('more'));
      await _tap(tester, _control('preset-365'));
      await _tap(tester, _control('apply'));

      await _reveal(tester, _control('axis-max'));
      expect(_text(tester, 'axis-max'), '12');
      final date = _tableCell(DateFormat.yMMMd('ru').format(_today));
      final metrics = _control('metrics-scroll');
      await _reveal(tester, metrics);
      final horizontal = tester
          .widget<SingleChildScrollView>(metrics)
          .controller!;
      await _reveal(tester, date);
      expect(tester.widget<Text>(date).data, '16.12.2026');
      expect(date.hitTestable(), findsOneWidget);
      final paragraph = find.descendant(
        of: date,
        matching: find.byType(RichText),
      );
      expect(
        tester.renderObject<RenderParagraph>(paragraph).didExceedMaxLines,
        isFalse,
      );
      final datePosition = tester.getCenter(date);
      horizontal.jumpTo(horizontal.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(tester.getCenter(date), datePosition);
      final sleep = _sleepCell(16, _sleepLabel(7, '15'));
      expect(sleep, findsOneWidget);
      expect(sleep.hitTestable(at: const Alignment(0.9, 0)), findsOneWidget);
      expect(
        tester.widget<Text>(sleep).data,
        _l10n!.summarySleepDuration(7, '15'),
      );

      final position = _summaryPosition(tester);
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      final oldest = DateFormat.yMMMd('ru').format(DateTime(2025, 12, 17));
      expect(_tableCell(oldest).hitTestable(), findsOneWidget);
      expect(
        _tableCell('$oldest, ${_sleepLabel(11, '00')}')
            .hitTestable(at: const Alignment(0.9, 0)),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'disabled historical data only appears in its window and remembers visibility',
    (tester) async {
      final store = _Store();
      await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
      await tester.pumpAndSettle();
      expect(_chip('historical'), findsNothing);
      expect(find.text('Current scale: 0'), findsOneWidget);
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(_chip('historical')).selected, isTrue);
      await tester.tap(_chip('historical'));
      await tester.pumpAndSettle();
      expect(store.scaleCatalog.hidden, {'historical'});
      await _showAverages(tester);
      expect(find.text('Historical scale: 9'), findsNothing);
      await _showControls(tester);
      await tester.tap(find.text('7 days'));
      await tester.pumpAndSettle();
      expect(_chip('historical'), findsNothing);
      await tester.pumpWidget(
        _app(
          SummaryScreen(
            key: const ValueKey('reopened'),
            store: store,
            now: _clock,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(_chip('historical')).selected, isFalse);
    },
  );

  testWidgets(
    'visibility failure keeps prior state and retry leaves the mini-chart intact',
    (tester) async {
      final store = _Store();
      Widget previewApp(Future<HistorySummary> summary) => _app(
        Scaffold(
          body: SummaryPreview(store: store, summary: summary, retry: () {}),
        ),
      );
      Future<HistorySummary> load() =>
          store.readSummary(days: 7, through: _today);
      await tester.pumpWidget(previewApp(load()));
      await tester.pumpAndSettle();
      final preview = find.byKey(const ValueKey('summary-preview-chart'));
      expect(preview, findsOneWidget);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      // Одна общая диаграмма: «Состояние» и обычные шкалы на одном полотне.
      final semantics = tester.ensureSemantics();
      // Хэндл закрываем явно: проверка фреймворка идёт до tearDown.
      // Дерево нужно перестроить после включения семантики.
      await tester.pump();
      // Фреймворк сливает статистику в один узел семантики, поэтому
      // лейбл диаграммы проверяем подстрокой, а не точным совпадением.
      expect(
        find.bySemanticsLabel(RegExp('$_stateName, Current scale')),
        findsOneWidget,
      );
      store.scaleCatalog.failWrite = true;
      await tester.tap(_chip(summaryScaleId));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(_chip(summaryScaleId)).selected, isTrue);
      expect(store.scaleCatalog.hidden, isEmpty);
      store.scaleCatalog.failWrite = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilterChip>(_chip(summaryScaleId)).selected,
        isFalse,
      );
      expect(store.scaleCatalog.hidden, {summaryScaleId});
      // Чип скрывает «Состояние» только с общей диаграммы; полотно остаётся.
      expect(find.byKey(const ValueKey('summary-chart')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('$_stateName, Current scale')),
        findsNothing,
      );
      semantics.dispose();
      expect(find.text('$_stateName: 0'), findsNothing);
      expect(find.text('Current scale: 0'), findsOneWidget);
      await tester.tap(_chip('current'));
      await tester.pumpAndSettle();
      expect(find.text('Current scale: 0'), findsNothing);
      expect(find.text(_l10n!.summarySelect), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(preview, findsOneWidget);
      await tester.pumpWidget(previewApp(load()));
      await tester.pumpAndSettle();
      expect(preview, findsOneWidget);
    },
  );

  testWidgets('windows show their own values and the load error offers retry', (
    tester,
  ) async {
    final store = _Store();
    await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
    await tester.pumpAndSettle();
    expect(find.text('$_stateName: 0'), findsOneWidget);
    expect(find.text('Current scale: 0'), findsOneWidget);
    expect(find.text('Historical scale: 9'), findsNothing);
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    // В 30-дневном окне все три серии — на одной диаграмме.
    final semantics = tester.ensureSemantics();
    // Хэндл закрываем явно: проверка фреймворка идёт до tearDown.
    // Дерево нужно перестроить после включения семантики.
    await tester.pump();
    expect(
      find.bySemanticsLabel(
        RegExp('$_stateName, Current scale, Historical scale'),
      ),
      findsOneWidget,
    );
    semantics.dispose();
    await _showAverages(tester);
    expect(find.text('$_stateName: 4.5'), findsOneWidget);
    expect(find.text('Current scale: 0'), findsOneWidget);
    expect(find.text('Historical scale: 9'), findsOneWidget);
    await _showControls(tester);
    store.failRead = true;
    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(find.text('Could not read the summary.'), findsOneWidget);
    expect(find.text('Current scale: 0'), findsNothing);
    store.failRead = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Current scale: 0'), findsOneWidget);
    expect(find.text('Could not read the summary.'), findsNothing);
  });

  testWidgets('preview without data shows no chart and no fake zero', (
    tester,
  ) async {
    final empty = HistorySummary.calculate(
      days: 7,
      through: DateTime(2026, 11, 29),
      entries: const [],
      scales: const [_current],
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SummaryPreview(
            store: _Store(),
            summary: Future.value(empty),
            retry: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('summary-preview-chart')), findsNothing);
    expect(find.text('No data'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets(
    'summary rows count active entries and open day review for the same date',
    (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _Store();
      const ratings = <Map<String, int>>[
        {'current': 1},
        {'current': 2},
        {'current': 3},
        {'current': 4},
        <String, int>{},
      ];
      store.summaryEntries = [
        for (final entry in ratings) (date: _today, ratings: entry),
      ];
      store.dayEntries[_today] = [
        for (var i = 0; i < ratings.length; i++)
          _savedEntry(i + 1, _today, ratings: ratings[i], minute: 60 * (i + 1)),
      ];
      await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
      await tester.pumpAndSettle();

      expect(find.text(_l10n!.dayReviewEntries), findsOneWidget);
      for (var offset = 0; offset < 7; offset++) {
        final date = DateTime(_today.year, _today.month, _today.day - offset);
        final key = _keyDate(date);
        expect(_text(tester, 'day-count-$key'), offset == 0 ? '5' : '0');
        expect(
          find.byKey(ValueKey('summary-day-arrow-$key')),
          offset == 0 ? findsOneWidget : findsNothing,
        );
      }
      final fullDate = DateFormat.yMMMd('en').format(_today);
      final dateCell = _tableCell(fullDate);
      final metric = _tableCell('$fullDate, Current scale: 2.5');
      final count = _control('day-count-2026-12-16');
      final arrow = _control('day-arrow-2026-12-16');
      for (final target in [dateCell, metric, count, arrow]) {
        await _tap(tester, target);
        expect(find.byType(DayReviewScreen), findsOneWidget);
        final review = tester.widget<DayReviewScreen>(
          find.byType(DayReviewScreen),
        );
        expect(review.store, same(store));
        expect(review.initialDate, _today);
        expect(review.now!(), _today);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('day-review-count')))
              .data,
          _l10n!.dayReviewEntryCount(5),
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(DayReviewScreen), findsNothing);
      }
      expect(store.readSummaryCalls, 1);

      // Deselect every scale: counts and active-row navigation remain.
      await _showControls(tester);
      await _tap(tester, _chip(summaryScaleId));
      await _tap(tester, _chip('current'));
      expect(find.text(_l10n!.summarySelect), findsOneWidget);
      expect(_control('chart'), findsNothing);
      expect(find.text(_l10n!.dayReviewEntries), findsOneWidget);
      expect(_text(tester, 'day-count-2026-12-16'), '5');
      expect(_text(tester, 'day-count-2026-12-15'), '0');
      await _showControls(tester);
      await _reveal(tester, _control('day-2026-12-16'));
      await _tap(tester, _control('day-2026-12-16'));
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(
        tester
            .widget<DayReviewScreen>(find.byType(DayReviewScreen))
            .initialDate,
        _today,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(store.readSummaryCalls, 1);
    },
  );

  testWidgets('zero-count rows are disabled and have no arrow', (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _Store();
    store.dayEntries[_today] = [
      _savedEntry(1, _today, ratings: const {'current': 5}, minute: 60),
    ];
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
    await tester.pumpAndSettle();

    final zeroDate = DateTime(_today.year, _today.month, _today.day - 1);
    final zeroKey = _keyDate(zeroDate);
    expect(_text(tester, 'day-count-$zeroKey'), '0');
    expect(find.byKey(ValueKey('summary-day-arrow-$zeroKey')), findsNothing);
    SemanticsData rowData(DateTime date, int count) => find.semantics
        .byPredicate((node) {
          final data = node.getSemanticsData();
          return data.label.startsWith(
                '${DateFormat.yMMMd('en').format(date)}, ',
              ) &&
              data.label.endsWith(_l10n!.dayReviewEntryCount(count));
        })
        .evaluate()
        .single
        .getSemanticsData();
    final zero = rowData(zeroDate, 0);
    expect(zero.hasAction(SemanticsAction.tap), isFalse);
    final active = rowData(_today, 1);
    expect(active.hasAction(SemanticsAction.tap), isTrue);
    semantics.dispose();

    await _tap(tester, _control('day-$zeroKey'));
    expect(find.byType(DayReviewScreen), findsNothing);
    expect(store.readDayCalls, 0);
    await _tap(tester, _control('day-${_keyDate(_today)}'));
    expect(find.byType(DayReviewScreen), findsOneWidget);
    expect(store.readDayCalls, 1);
  });

  testWidgets(
    'day review route preserves range, scale selection and both scroll offsets',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _Store(_wideScales.take(6).toList());
      final end = DateTime(2026, 11, 16);
      store.dayEntries[end] = [
        _savedEntry(1, end, ratings: const {'wide0': 4}, minute: 600),
      ];
      await tester.pumpWidget(_app(SummaryScreen(store: store, now: _clock)));
      await tester.pumpAndSettle();

      await _tap(tester, find.text(_l10n!.summaryWindow(30)));
      await _tap(tester, _control('prev'));
      final range = _visibleRange(tester);
      expect(range, contains('Nov 16, 2026'));
      await _tap(tester, _chip('wide0'));
      expect(tester.widget<FilterChip>(_chip('wide0')).selected, isFalse);
      expect(store.scaleCatalog.hidden, {'wide0'});

      final row = find.byKey(ValueKey('summary-day-${_keyDate(end)}'));
      final outer = find.byType(Scrollable).first;
      final scroll = find.byKey(const ValueKey('summary-metrics-scroll'));
      await tester.scrollUntilVisible(scroll, 50, scrollable: outer);
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      final vertical = _summaryPosition(tester);
      if (vertical.pixels < 10) {
        vertical.jumpTo(10);
        await tester.pump();
      }
      expect(scroll, findsOneWidget);
      final horizontal = tester
          .widget<SingleChildScrollView>(scroll)
          .controller!;
      expect(horizontal.position.maxScrollExtent, greaterThan(0));
      horizontal.jumpTo(60);
      await tester.pump();
      final verticalOffset = _summaryPosition(tester).pixels;
      final horizontalOffset = horizontal.offset;
      expect(verticalOffset, greaterThan(0));
      expect(horizontalOffset, greaterThan(0));
      final reads = store.readSummaryCalls;
      final dayReads = store.readDayCalls;

      await _tap(tester, row);
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(
        tester
            .widget<DayReviewScreen>(find.byType(DayReviewScreen))
            .initialDate,
        end,
      );
      expect(store.readSummaryCalls, reads);
      expect(store.readDayCalls, dayReads + 1);
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.byType(DayReviewScreen), findsNothing);
      expect(store.scaleCatalog.hidden, {'wide0'});
      expect(store.readSummaryCalls, reads);
      expect(_summaryPosition(tester).pixels, verticalOffset);
      expect(
        tester.widget<SingleChildScrollView>(scroll).controller!.offset,
        horizontalOffset,
      );
      await _showControls(tester);
      expect(_visibleRange(tester), range);
      expect(tester.widget<FilterChip>(_chip('wide0')).selected, isFalse);

      // A row reached after the table header scrolled away still pushes and
      // returns without losing either offset; the header restores horizontal
      // position when it scrolls back into view.
      final older = find.byKey(const ValueKey('summary-day-2026-11-06'));
      await _reveal(tester, older);
      final olderVertical = _summaryPosition(tester).pixels;
      final dayReadsBeforeOlder = store.readDayCalls;
      await _tap(tester, older);
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(
        tester
            .widget<DayReviewScreen>(find.byType(DayReviewScreen))
            .initialDate,
        DateTime(2026, 11, 6),
      );
      expect(store.readDayCalls, dayReadsBeforeOlder + 1);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_summaryPosition(tester).pixels, olderVertical);
      await _showControls(tester);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        scroll,
        50,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SingleChildScrollView>(scroll).controller!.offset,
        horizontalOffset,
      );
    },
  );

  testWidgets('large text scrolls only the metric columns and pins the date', (
    tester,
  ) async {
    final store = _Store(_wideScales);
    Widget largeText(Widget home) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(3)),
        child: child!,
      ),
      home: home,
    );
    await tester.pumpWidget(
      largeText(SummaryScreen(store: store, now: _clock)),
    );
    await tester.pumpAndSettle();
    final scroll = find.byKey(const ValueKey('summary-metrics-scroll'));
    await tester.dragUntilVisible(
      scroll,
      find.byType(CustomScrollView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(scroll, findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    final date = find.text('Date');
    expect(tester.getTopLeft(date).dx, greaterThanOrEqualTo(0));
    final dateX = tester.getCenter(date).dx;
    final firstMetric = find.descendant(
      of: find.byKey(const ValueKey('summary-metrics-scroll')),
      matching: find.text('Wide scale 0'),
    );
    final metricX = tester.getCenter(firstMetric).dx;
    await tester.drag(scroll, const Offset(-400, 0));
    await tester.pumpAndSettle();
    // Колонка даты остаётся на месте при горизонтальной прокрутке.
    expect(tester.getCenter(date).dx, dateX);
    expect(tester.getTopLeft(date).dx, greaterThanOrEqualTo(0));
    expect(tester.getCenter(firstMetric).dx, lessThan(metricX));
  });

  testWidgets(
    'true entry result refreshes summary behind without resetting bounds, scales or offsets; false does not',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _Store(_wideScales.take(6).toList());
      final end = DateTime(2026, 11, 16);
      Map<String, int> ratings(int value) => {
        for (var i = 0; i < 6; i++) 'wide$i': value,
      };
      store.dayEntries[end] = [
        _savedEntry(7, end, ratings: const {'wide0': 4}, minute: 600),
      ];
      store.summaryEntries = [
        (date: end, ratings: ratings(2)),
        (date: DateTime(2026, 11, 6), ratings: const {'wide0': 3}),
      ];
      final opened = <int>[];
      var changed = false;
      Future<bool> open(BuildContext context, int id) async {
        opened.add(id);
        if (changed) {
          store.dayEntries[end] = [
            _savedEntry(7, end, ratings: const {'wide0': 9}, minute: 600),
          ];
          store.summaryEntries = [
            (date: end, ratings: ratings(9)),
            (date: DateTime(2026, 11, 6), ratings: const {'wide0': 3}),
          ];
        }
        return changed;
      }

      await tester.pumpWidget(
        _app(SummaryScreen(store: store, now: _clock, openEntryById: open)),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text(_l10n!.summaryWindow(30)));
      await _tap(tester, _control('prev'));
      final range = _visibleRange(tester);
      await _tap(tester, _chip('wide1'));
      expect(tester.widget<FilterChip>(_chip('wide1')).selected, isFalse);
      expect(store.scaleCatalog.hidden, {'wide1'});

      final row = find.byKey(ValueKey('summary-day-${_keyDate(end)}'));
      final outer = find.byType(Scrollable).first;
      final scroll = find.byKey(const ValueKey('summary-metrics-scroll'));
      await tester.scrollUntilVisible(scroll, 50, scrollable: outer);
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
      final vertical = _summaryPosition(tester);
      if (vertical.pixels < 10) {
        vertical.jumpTo(10);
        await tester.pump();
      }
      final horizontal = tester
          .widget<SingleChildScrollView>(scroll)
          .controller!;
      expect(horizontal.position.maxScrollExtent, greaterThan(0));
      horizontal.jumpTo(60);
      await tester.pump();
      final verticalOffset = _summaryPosition(tester).pixels;
      final horizontalOffset = horizontal.offset;
      final summaryReads = store.readSummaryCalls;
      final dayReads = store.readDayCalls;

      await _tap(tester, row);
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(store.readDayCalls, dayReads + 1);
      expect(store.readSummaryCalls, summaryReads);
      await _tap(tester, find.byKey(const ValueKey('day-review-scale-wide0')));
      final entry = find.byKey(const ValueKey('day-review-entry-7'));
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await _tap(tester, entry);
      expect(opened, [7]);
      expect(store.readDayCalls, dayReads + 1);
      expect(store.readSummaryCalls, summaryReads);
      expect(find.byType(DayReviewScreen), findsOneWidget);

      changed = true;
      await _tap(tester, entry);
      expect(opened, [7, 7]);
      expect(store.readDayCalls, dayReads + 2);
      expect(store.readSummaryCalls, summaryReads + 1);
      expect(find.byType(DayReviewScreen), findsOneWidget);
      expect(find.text('9'), findsWidgets);
      expect(
        tester.getSemantics(entry).getSemanticsData().label,
        contains('Wide scale 0: 9'),
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(DayReviewScreen), findsNothing);
      expect(store.readSummaryCalls, summaryReads + 1);
      expect(_summaryPosition(tester).pixels, verticalOffset);
      expect(
        tester.widget<SingleChildScrollView>(scroll).controller!.offset,
        horizontalOffset,
      );
      expect(store.scaleCatalog.hidden, {'wide1'});
      await _showControls(tester);
      expect(_visibleRange(tester), range);
      expect(tester.widget<FilterChip>(_chip('wide1')).selected, isFalse);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('summary-selected-value-wide0')),
          matching: find.text('9'),
        ),
        findsOneWidget,
      );
    },
  );
}
