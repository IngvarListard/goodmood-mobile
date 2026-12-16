import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry_repository.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/history_summary.dart';
import 'package:goodmood_mobile/entries/state_period.dart';
import 'package:goodmood_mobile/entries/summary_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';
import 'package:goodmood_mobile/scales/diary_scale_catalog.dart';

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
  DateTime? emptyBefore;
  final pending = <int, Completer<HistorySummary>>{};

  @override
  final _Catalog scaleCatalog = _Catalog();

  @override
  Future<HistorySummary> readSummary({
    required int days,
    required DateTime through,
  }) async {
    if (failRead) throw StateError('synthetic read failure');
    if (pending[days] case final read?) return read.future;
    return HistorySummary.calculate(
      days: days,
      through: through,
      scales: _scales,
      entries: through.isBefore(emptyBefore ?? through)
          ? const []
          : [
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
            ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PeriodStore implements PeriodStore {
  final reads = <Completer<List<StatePeriod>>>[];

  @override
  Future<List<StatePeriod>> readPeriods() {
    final completer = Completer<List<StatePeriod>>();
    reads.add(completer);
    return completer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
  await tester.scrollUntilVisible(
    find.text(_l10n!.summaryAverage),
    400,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

Future<void> _showControls(WidgetTester tester) async {
  _summaryPosition(tester).jumpTo(0);
  await tester.pump();
}

Finder _tableCell(String label) => find.byWidgetPredicate(
  (widget) => widget is Text && widget.semanticsLabel == label,
);

void main() {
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

  testWidgets('a cross-year date fits in the pinned column at 360dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _app(
        SummaryScreen(store: _Store(), now: _clock),
        locale: const Locale('ru'),
        theme: ThemeData(
          textTheme: const TextTheme(bodyMedium: TextStyle(letterSpacing: 1.8)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, _control('more'));
    await _tap(tester, _control('preset-365'));
    await _tap(tester, _control('apply'));

    final date = _tableCell('16 дек. 2026\u202fг.');
    await tester.scrollUntilVisible(
      date,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(date).data, '16.12.2026');
    expect(date.hitTestable(), findsOneWidget);
    final paragraph = find.descendant(of: date, matching: find.byType(RichText));
    expect(
      tester.renderObject<RenderParagraph>(paragraph).didExceedMaxLines,
      isFalse,
    );
  });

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
      expect(find.text('Date'), findsNothing);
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

  testWidgets('period band read failure retry keeps window filters and table', (
    tester,
  ) async {
    final store = _Store();
    final periods = _PeriodStore();
    await tester.pumpWidget(
      _app(SummaryScreen(store: store, periodStore: periods, now: _clock)),
    );
    await tester.pump();
    await tester.pump();
    expect(periods.reads, hasLength(1));

    await tester.tap(find.text('30 days'));
    await tester.pump();
    await tester.pump();
    await tester.tap(_chip('current'));
    await tester.pump();
    expect(tester.widget<FilterChip>(_chip('current')).selected, isFalse);
    expect(find.byKey(const ValueKey('summary-chart')), findsOneWidget);
    await _showAverages(tester);
    expect(find.text('Historical scale: 9'), findsOneWidget);
    await _showControls(tester);

    periods.reads.single.completeError(StateError('synthetic periods failure'));
    await tester.pumpAndSettle();
    expect(find.text('Could not read periods.'), findsOneWidget);
    expect(tester.widget<FilterChip>(_chip('current')).selected, isFalse);
    await _showAverages(tester);
    expect(find.text('Historical scale: 9'), findsOneWidget);
    await _showControls(tester);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(periods.reads, hasLength(2));
    final today = _today;
    periods.reads.last.complete([
      StatePeriod(
        id: 1,
        start: DateTime(today.year, today.month, today.day - 10),
        end: DateTime(today.year, today.month, today.day - 8),
        label: StateLabel.low,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Could not read periods.'), findsNothing);
    expect(find.byKey(const ValueKey('period-band-1')), findsOneWidget);
    expect(tester.widget<FilterChip>(_chip('current')).selected, isFalse);
    await _showAverages(tester);
    expect(find.text('Historical scale: 9'), findsOneWidget);
  });
}
