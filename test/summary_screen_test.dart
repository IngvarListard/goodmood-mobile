import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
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

  @override
  final _Catalog scaleCatalog = _Catalog();

  @override
  Future<HistorySummary> readSummary({
    required int days,
    required DateTime through,
  }) async {
    if (failRead) throw StateError('synthetic read failure');
    return HistorySummary.calculate(
      days: days,
      through: through,
      scales: _scales,
      entries: [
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

Widget _app(Widget home) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  locale: const Locale('en'),
  home: _captureL10n(home),
);

String get _stateName => _l10n!.summaryOverall;

Finder _chip(String id) => find.descendant(
  of: find.byKey(ValueKey('summary-series-$id')),
  matching: find.byType(FilterChip),
);

void main() {
  testWidgets(
    'disabled historical data only appears in its window and remembers visibility',
    (tester) async {
      final store = _Store();
      await tester.pumpWidget(_app(SummaryScreen(store: store)));
      await tester.pumpAndSettle();
      expect(_chip('historical'), findsNothing);
      expect(find.text('Current scale: 0'), findsOneWidget);
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(_chip('historical')).selected, isTrue);
      await tester.tap(_chip('historical'));
      await tester.pumpAndSettle();
      expect(store.scaleCatalog.hidden, {'historical'});
      expect(find.text('Historical scale: 9'), findsNothing);
      await tester.tap(find.text('7 days'));
      await tester.pumpAndSettle();
      expect(_chip('historical'), findsNothing);
      await tester.pumpWidget(
        _app(SummaryScreen(key: const ValueKey('reopened'), store: store)),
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
          store.readSummary(days: 7, through: DateTime.now());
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
    await tester.pumpWidget(_app(SummaryScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('$_stateName: 0'), findsOneWidget);
    expect(find.text('Current scale: 0'), findsOneWidget);
    expect(find.text('Historical scale: 9'), findsNothing);
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(find.text('$_stateName: 4.5'), findsOneWidget);
    expect(find.text('Current scale: 0'), findsOneWidget);
    expect(find.text('Historical scale: 9'), findsOneWidget);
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
    await tester.pumpWidget(largeText(SummaryScreen(store: store)));
    await tester.pumpAndSettle();
    final scroll = find.byKey(const ValueKey('summary-metrics-scroll'));
    expect(scroll, findsOneWidget);
    // Единственная горизонтальная прокрутка — колонки метрик; экран целиком
    // горизонтально не прокручивается.
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(
      find.descendant(of: find.byType(ListView), matching: scroll),
      findsOneWidget,
    );
    final date = find.text('Date');
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('summary-metrics-scroll')),
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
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
      _app(SummaryScreen(store: store, periodStore: periods)),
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
    expect(find.text('Historical scale: 9'), findsOneWidget);

    periods.reads.single.completeError(StateError('synthetic periods failure'));
    await tester.pumpAndSettle();
    expect(find.text('Could not read periods.'), findsOneWidget);
    expect(find.text('Historical scale: 9'), findsOneWidget);
    expect(tester.widget<FilterChip>(_chip('current')).selected, isFalse);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(periods.reads, hasLength(2));
    final today = DateTime.now();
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
    expect(find.text('Historical scale: 9'), findsOneWidget);
    expect(tester.widget<FilterChip>(_chip('current')).selected, isFalse);
  });
}
