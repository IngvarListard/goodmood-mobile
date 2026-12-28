// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/day_review_comparison.dart';
import 'package:goodmood_mobile/entries/day_review_data.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';

final _en = lookupAppLocalizations(const Locale('en'));
final _ru = lookupAppLocalizations(const Locale('ru'));
final _day = DateTime(2026, 12, 15);

DiaryScale _scale(String id, {ScaleMarker marker = ScaleMarker.circle}) =>
    DiaryScale(
      id: id,
      name: null,
      isRequired: false,
      color: 0xff865685,
      marker: marker,
      contribution: ScaleContribution.direct,
      isEnabled: true,
      position: 0,
    );

SavedEntry _saved(
  int id,
  DateTime date, {
  int? minute,
  required Map<String, int> ratings,
}) => SavedEntry(
  id: id,
  createdAt: DateTime.utc(date.year, date.month, date.day, 12),
  entry: Entry(date: date, ratings: ratings, eventMinuteOfDay: minute),
);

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

String _cell(WidgetTester tester, String scaleId, String metric) => tester
    .widget<Text>(
      find.byKey(ValueKey('day-review-comparison-$scaleId-$metric')),
    )
    .data!;

void main() {
  testWidgets('mood 3, 5, 8, 4, 7 shows exact statistics and signed delta', (
    tester,
  ) async {
    final mood = _scale('mood', marker: ScaleMarker.diamond);
    final energy = _scale('energy', marker: ScaleMarker.square);
    final projection = DayReviewProjection.fromEntries(
      date: _day,
      entries: [
        for (final (index, value) in [3, 5, 8, 4, 7].indexed)
          _saved(
            index + 1,
            _day,
            minute: 60 * (index + 1),
            ratings: {'mood': value},
          ),
      ],
      selectedScaleIds: const ['mood'],
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SingleChildScrollView(
            child: DayReviewComparison(
              scales: [mood, energy],
              projection: projection,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_en.dayReviewComparisonTitle), findsOneWidget);
    expect(find.text(_en.dayReviewScaleHeader), findsOneWidget);
    expect(find.text(_en.dayReviewMinimum), findsOneWidget);
    expect(find.text(_en.dayReviewMean), findsOneWidget);
    expect(find.text(_en.dayReviewMaximum), findsOneWidget);
    expect(find.text(_en.dayReviewRange), findsOneWidget);
    expect(find.text('Δ'), findsOneWidget);
    expect(find.text(_en.dayReviewDeltaHint), findsOneWidget);
    expect(find.text('Mood'), findsOneWidget);
    // Only the selected scale has a row even when all definitions are passed.
    expect(find.text('Energy'), findsNothing);
    expect(
      find.byKey(const ValueKey('day-review-comparison-energy-minimum')),
      findsNothing,
    );

    expect(_cell(tester, 'mood', 'minimum'), '3');
    expect(_cell(tester, 'mood', 'mean'), '5.4');
    expect(_cell(tester, 'mood', 'maximum'), '8');
    expect(_cell(tester, 'mood', 'range'), '5');
    expect(_cell(tester, 'mood', 'delta'), '+4');
  });

  testWidgets('Russian locale localizes labels and decimal separator', (
    tester,
  ) async {
    final projection = DayReviewProjection.fromEntries(
      date: _day,
      entries: [
        for (final (index, value) in [3, 5, 8, 4, 7].indexed)
          _saved(
            index + 1,
            _day,
            minute: 60 * (index + 1),
            ratings: {'mood': value},
          ),
      ],
      selectedScaleIds: const ['mood'],
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SingleChildScrollView(
            child: DayReviewComparison(
              scales: [_scale('mood', marker: ScaleMarker.diamond)],
              projection: projection,
            ),
          ),
        ),
        locale: const Locale('ru'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(_ru.dayReviewComparisonTitle), findsOneWidget);
    expect(find.text(_ru.dayReviewScaleHeader), findsOneWidget);
    expect(find.text(_ru.dayReviewMinimum), findsOneWidget);
    expect(find.text(_ru.dayReviewMean), findsOneWidget);
    expect(find.text(_ru.dayReviewMaximum), findsOneWidget);
    expect(find.text(_ru.dayReviewRange), findsOneWidget);
    expect(find.text('Настроение'), findsOneWidget);
    expect(_cell(tester, 'mood', 'minimum'), '3');
    expect(_cell(tester, 'mood', 'mean'), '5,4');
    expect(_cell(tester, 'mood', 'maximum'), '8');
    expect(_cell(tester, 'mood', 'range'), '5');
    expect(_cell(tester, 'mood', 'delta'), '+4');
  });

  testWidgets(
    'single zero keeps 0 values while missing and single ranges stay dashes',
    (tester) async {
      final projection = DayReviewProjection.fromEntries(
        date: _day,
        entries: [
          _saved(1, _day, minute: 600, ratings: const {'mood': 0}),
        ],
        selectedScaleIds: const ['mood', 'energy'],
      );
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SingleChildScrollView(
              child: DayReviewComparison(
                scales: [
                  _scale('mood'),
                  _scale('energy', marker: ScaleMarker.square),
                ],
                projection: projection,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mood'), findsOneWidget);
      expect(find.text('Energy'), findsOneWidget);
      expect(_cell(tester, 'mood', 'minimum'), '0');
      expect(_cell(tester, 'mood', 'mean'), '0');
      expect(_cell(tester, 'mood', 'maximum'), '0');
      expect(_cell(tester, 'mood', 'range'), '—');
      expect(_cell(tester, 'mood', 'delta'), '—');

      for (final metric in ['minimum', 'mean', 'maximum', 'range', 'delta']) {
        expect(_cell(tester, 'energy', metric), '—', reason: metric);
      }
    },
  );

  testWidgets('ambiguous time delta is not guessed', (tester) async {
    final projection = DayReviewProjection.fromEntries(
      date: _day,
      entries: [
        _saved(1, _day, minute: 60, ratings: const {'mood': 3}),
        _saved(2, _day, ratings: const {'mood': 8}),
      ],
      selectedScaleIds: const ['mood'],
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SingleChildScrollView(
            child: DayReviewComparison(
              scales: [_scale('mood')],
              projection: projection,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(_cell(tester, 'mood', 'minimum'), '3');
    expect(_cell(tester, 'mood', 'maximum'), '8');
    expect(_cell(tester, 'mood', 'range'), '5');
    expect(_cell(tester, 'mood', 'delta'), _en.dayReviewAmbiguousDelta);
  });

  testWidgets(
    'horizontal metric drag scrolls table instead of paging and pins names',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = PageController();
      addTearDown(controller.dispose);
      final projection = DayReviewProjection.fromEntries(
        date: _day,
        entries: [
          for (final (index, value) in [3, 5, 8, 4, 7].indexed)
            _saved(
              index + 1,
              _day,
              minute: 60 * (index + 1),
              ratings: {'mood': value, 'energy': value},
            ),
        ],
        selectedScaleIds: const ['mood', 'energy'],
      );
      await tester.pumpWidget(
        _app(
          PageView(
            key: const ValueKey('page-view'),
            controller: controller,
            children: [
              Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: DayReviewComparison(
                    scales: [
                      _scale('mood', marker: ScaleMarker.diamond),
                      _scale('energy', marker: ScaleMarker.square),
                    ],
                    projection: projection,
                  ),
                ),
              ),
              const Scaffold(body: Center(child: Text('Other day'))),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollFinder = find.byKey(
        const ValueKey('day-review-comparison-scroll'),
      );
      final headerFinder = find.byKey(
        const ValueKey('day-review-scale-header'),
      );
      expect(scrollFinder, findsOneWidget);
      expect(headerFinder, findsOneWidget);
      final scroll = tester.widget<SingleChildScrollView>(scrollFinder);
      expect(scroll.controller!.position.maxScrollExtent, greaterThan(0));
      final headerX = tester.getTopLeft(headerFinder).dx;
      final deltaKey = const ValueKey('day-review-comparison-mood-delta');
      final deltaX = tester.getTopLeft(find.byKey(deltaKey)).dx;

      await tester.drag(scrollFinder, const Offset(-160, 0));
      await tester.pumpAndSettle();

      expect(scroll.controller!.offset, greaterThan(0));
      expect(controller.page, 0);
      expect(find.text('Other day'), findsNothing);
      expect(find.text(_en.dayReviewScaleHeader), findsOneWidget);
      expect(tester.getTopLeft(headerFinder).dx, headerX);
      expect(tester.getTopLeft(find.byKey(deltaKey)).dx, lessThan(deltaX));
    },
  );

  testWidgets('narrow Russian dark large text scrolls without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final projection = DayReviewProjection.fromEntries(
      date: _day,
      entries: [
        for (final (index, value) in [3, 5, 8, 4, 7].indexed)
          _saved(
            index + 1,
            _day,
            minute: 60 * (index + 1),
            ratings: {'mood': value},
          ),
      ],
      selectedScaleIds: const ['mood'],
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: DayReviewComparison(
              scales: [_scale('mood', marker: ScaleMarker.diamond)],
              projection: projection,
            ),
          ),
        ),
        locale: const Locale('ru'),
        theme: ThemeData.dark(),
        scaler: const TextScaler.linear(2),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(_ru.dayReviewComparisonTitle), findsOneWidget);
    expect(find.text(_ru.dayReviewScaleHeader), findsOneWidget);
    expect(find.text('Настроение'), findsOneWidget);
    expect(_cell(tester, 'mood', 'mean'), '5,4');

    final scrollFinder = find.byKey(
      const ValueKey('day-review-comparison-scroll'),
    );
    final headerFinder = find.byKey(const ValueKey('day-review-scale-header'));
    final scroll = tester.widget<SingleChildScrollView>(scrollFinder);
    expect(scroll.controller!.position.maxScrollExtent, greaterThan(0));
    final headerX = tester.getTopLeft(headerFinder).dx;
    await tester.drag(scrollFinder, const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(scroll.controller!.offset, greaterThan(0));
    expect(tester.getTopLeft(headerFinder).dx, headerX);
    expect(tester.takeException(), isNull);
  });
}
