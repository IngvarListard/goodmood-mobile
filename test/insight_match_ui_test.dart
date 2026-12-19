// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/insights/insight_carousel.dart';
import 'package:goodmood_mobile/insights/insight_matches_screen.dart';
import 'package:goodmood_mobile/insights/insight_matching.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';

import 'support/insight_fakes.dart';

const _mood = InsightCondition('mood', 5, 7);
const _energy = InsightCondition('energy', 3, 7);
const _nearEnergy = InsightCondition('energy', 5, 8);

class _Harness {
  _Harness({
    required this.entries,
    required this.insights,
    required this.dismissals,
    required this.service,
    required this.now,
  });

  final FakeEntryStore entries;
  final FakeInsightStore insights;
  final FakeDismissalStore dismissals;
  final InsightMatchService service;
  final DateTime now;
}

_Harness _harness({
  List<SavedInsight>? insights,
  int? latestMinute = 580,
  Map<String, int> ratings = const {'mood': 6, 'energy': 4},
}) {
  final now = DateTime(2024, 4, 10, 10);
  final entries = FakeEntryStore()
    ..latest = makeEntry(
      id: 1,
      date: DateTime(2024, 4, 10),
      minute: latestMinute,
      ratings: ratings,
    );
  final store = FakeInsightStore(
    insights ??
        [
          makeInsight(id: 1, conditions: const [_mood]),
          makeInsight(id: 2, conditions: const [_mood, _energy]),
          makeInsight(id: 3, conditions: const [_mood, _nearEnergy]),
        ],
  );
  final dismissals = FakeDismissalStore();
  final service = makeService(
    entries: entries,
    insights: store,
    dismissals: dismissals,
    clock: () => now,
  );
  return _Harness(
    entries: entries,
    insights: store,
    dismissals: dismissals,
    service: service,
    now: now,
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(brightness: brightness, useMaterial3: true),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'carousel shows exact only in rotation order and exposes actions',
    (tester) async {
      final h = _harness();
      final matches = await h.service.readMatches(now: h.now);
      final firstShown = <int>[];
      final hidden = <int>[];
      var blockHidden = 0;
      var allOpened = 0;
      final opened = <int>[];
      var changed = 0;
      await _pump(
        tester,
        SingleChildScrollView(
          child: InsightCarousel(
            matches: matches,
            scales: const [],
            store: h.insights,
            onOpenInsight: (insight) => opened.add(insight.id),
            onOpenMatches: () => allOpened++,
            onHideCard: (insight) => hidden.add(insight.id),
            onHideBlock: () => blockHidden++,
            onFirstShown: (insight) => firstShown.add(insight.id),
            onChanged: () async => changed++,
          ),
        ),
      );

      expect(find.byKey(const ValueKey('insight-carousel')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('insight-carousel-card-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-carousel-card-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-carousel-card-3')),
        findsNothing,
      );
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey('insight-carousel-card-2')))
            .dx,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('insight-carousel-card-1')))
              .dx,
        ),
      );
      expect(find.textContaining('09:40'), findsOneWidget);
      expect(firstShown, [2]);

      await tester.tap(find.byKey(const ValueKey('insight-carousel-hide-2')));
      await tester.pumpAndSettle();
      expect(hidden, [2]);

      await tester.tap(find.byKey(const ValueKey('insight-carousel-all')));
      await tester.pumpAndSettle();
      expect(allOpened, 1);

      await tester.tap(
        find.byKey(const ValueKey('insight-carousel-hide-block')),
      );
      await tester.pumpAndSettle();
      expect(blockHidden, 1);

      await tester.tap(find.byKey(const ValueKey('insight-carousel-helped-2')));
      await tester.pumpAndSettle();
      expect(
        h.insights.items.firstWhere((item) => item.id == 2).helpedEvents,
        hasLength(1),
      );
      expect(changed, greaterThan(0));
      expect(opened, isEmpty);

      await tester.tap(find.byKey(const ValueKey('insight-carousel-card-1')));
      await tester.pumpAndSettle();
      expect(opened, [1]);
    },
  );

  testWidgets('carousel is absent for near-only, hidden block, or no source', (
    tester,
  ) async {
    final nearOnly = _harness(
      insights: [
        makeInsight(id: 1, conditions: const [_mood, _nearEnergy]),
      ],
    );
    var firstShown = 0;
    Future<void> pumpCarousel(_Harness h) async {
      final matches = await h.service.readMatches(now: h.now);
      await _pump(
        tester,
        SingleChildScrollView(
          child: InsightCarousel(
            matches: matches,
            onOpenInsight: (_) {},
            onOpenMatches: () {},
            onHideCard: (_) {},
            onHideBlock: () {},
            onFirstShown: (_) => firstShown++,
          ),
        ),
      );
    }

    await pumpCarousel(nearOnly);
    expect(find.byKey(const ValueKey('insight-carousel')), findsNothing);
    expect(firstShown, 0);

    final hiddenBlock = _harness();
    await hiddenBlock.service.hideBlock(hiddenBlock.now);
    await pumpCarousel(hiddenBlock);
    expect(find.byKey(const ValueKey('insight-carousel')), findsNothing);
    expect(firstShown, 0);

    final stale = _harness(latestMinute: null);
    await pumpCarousel(stale);
    expect(find.byKey(const ValueKey('insight-carousel')), findsNothing);
    expect(firstShown, 0);

    final pinned = _harness();
    pinned.insights.rotation['2024-04-10'] = 2;
    await pumpCarousel(pinned);
    expect(find.byKey(const ValueKey('insight-carousel')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('insight-carousel-card-2')),
      findsOneWidget,
    );
    expect(firstShown, 0);
  });

  testWidgets(
    'matches screen lists exact then near, helps, and opens full view',
    (tester) async {
      final h = _harness();
      var changed = 0;
      await _pump(
        tester,
        InsightMatchesScreen(
          service: h.service,
          store: h.insights,
          entries: h.entries,
          openEntry: (_) {},
          now: () => h.now,
          onChanged: () => changed++,
        ),
      );

      expect(
        find.byKey(const ValueKey('insight-matches-screen')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-matches-basis')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-matches-exact')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-matches-near')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-matches-card-exact-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-matches-card-exact-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('insight-matches-card-near-3')),
        findsOneWidget,
      );
      expect(find.textContaining('09:40'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('insight-matches-helped-1')));
      await tester.pumpAndSettle();
      expect(
        h.insights.items.firstWhere((item) => item.id == 1).helpedEvents,
        hasLength(1),
      );
      expect(changed, greaterThan(0));

      await tester.tap(
        find.byKey(const ValueKey('insight-matches-card-exact-1')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('insight-detail-screen')),
        findsOneWidget,
      );
      expect(find.text('Thought 1'), findsWidgets);
    },
  );

  testWidgets('matches list applies card and block hides to exact and near', (
    tester,
  ) async {
    final h = _harness();
    final changes = ValueNotifier<int>(0);
    addTearDown(changes.dispose);
    await _pump(
      tester,
      InsightMatchesScreen(
        service: h.service,
        store: h.insights,
        entries: h.entries,
        openEntry: (_) {},
        entryChanges: changes,
        now: () => h.now,
      ),
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-2')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-near-3')),
      findsOneWidget,
    );

    await h.service.hideCard(2, h.now);
    await h.service.hideCard(3, h.now);
    changes.value++;
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-2')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-near-3')),
      findsNothing,
    );
    expect(find.text('No similar thoughts today.'), findsOneWidget);

    await h.service.unhideCard(2, h.now);
    await h.service.unhideCard(3, h.now);
    await h.service.hideBlock(h.now);
    changes.value++;
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-2')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-1')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-near-3')),
      findsNothing,
    );
    expect(find.text('No exact matches today.'), findsOneWidget);
    expect(find.text('No similar thoughts today.'), findsOneWidget);
  });

  testWidgets('carousel records first card only when actually visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final h = _harness(
      insights: [
        makeInsight(id: 1, conditions: const [_mood]),
      ],
    );
    final matches = await h.service.readMatches(now: h.now);
    final firstShown = <int>[];
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await _pump(
      tester,
      SingleChildScrollView(
        controller: controller,
        child: Column(
          children: [
            const SizedBox(height: 900),
            InsightCarousel(
              matches: matches,
              onOpenInsight: (_) {},
              onOpenMatches: () {},
              onHideCard: (_) {},
              onHideBlock: () {},
              onFirstShown: (insight) => firstShown.add(insight.id),
            ),
          ],
        ),
      ),
    );
    expect(firstShown, isEmpty);

    // Scheduled callback sees the carousel offscreen again and does not record.
    controller.jumpTo(controller.position.maxScrollExtent);
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(firstShown, isEmpty);

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(firstShown, [1]);
  });

  testWidgets('carousel does not record while its tab or route is hidden', (
    tester,
  ) async {
    final h = _harness(
      insights: [
        makeInsight(id: 1, conditions: const [_mood]),
      ],
    );
    final matches = await h.service.readMatches(now: h.now);
    final firstShown = <int>[];
    InsightCarousel buildCarousel() => InsightCarousel(
      matches: matches,
      onOpenInsight: (_) {},
      onOpenMatches: () {},
      onHideCard: (_) {},
      onHideBlock: () {},
      onFirstShown: (insight) => firstShown.add(insight.id),
    );

    var index = 1;
    late StateSetter setHostState;
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          setHostState = setState;
          return IndexedStack(
            index: index,
            children: [
              SingleChildScrollView(child: buildCarousel()),
              const Center(child: Text('Other tab')),
            ],
          );
        },
      ),
    );
    expect(firstShown, isEmpty);
    setHostState(() => index = 0);
    await tester.pumpAndSettle();
    expect(firstShown, [1]);

    // A fresh carousel built behind an already-open route must wait for pop.
    final routeFirstShown = <int>[];
    InsightCarousel routeCarousel() => InsightCarousel(
      matches: matches,
      onOpenInsight: (_) {},
      onOpenMatches: () {},
      onHideCard: (_) {},
      onHideBlock: () {},
      onFirstShown: (insight) => routeFirstShown.add(insight.id),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('route-behind'),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        initialRoute: '/top',
        home: Scaffold(body: SingleChildScrollView(child: routeCarousel())),
        routes: {
          '/top': (_) => const Scaffold(body: Center(child: Text('Top route'))),
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Top route'), findsOneWidget);
    expect(routeFirstShown, isEmpty);
    Navigator.of(tester.element(find.text('Top route'))).pop();
    await tester.pumpAndSettle();
    expect(routeFirstShown, [1]);
  });

  testWidgets('matches retry, stale empty, and new entry callback', (
    tester,
  ) async {
    final h = _harness();
    h.entries.failLatest = true;
    await _pump(
      tester,
      InsightMatchesScreen(
        service: h.service,
        store: h.insights,
        entries: h.entries,
        openEntry: (_) {},
        now: () => h.now,
      ),
    );
    expect(find.byKey(const ValueKey('insight-matches-retry')), findsOneWidget);
    h.entries.failLatest = false;
    await tester.tap(find.byKey(const ValueKey('insight-matches-retry')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-2')),
      findsOneWidget,
    );

    final stale = _harness(latestMinute: null);
    var newEntry = 0;
    await _pump(
      tester,
      InsightMatchesScreen(
        service: stale.service,
        store: stale.insights,
        entries: stale.entries,
        openEntry: (_) {},
        now: () => stale.now,
        onNewEntry: () => newEntry++,
      ),
    );
    expect(find.byKey(const ValueKey('insight-matches-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('insight-matches-basis')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('insight-matches-new-entry')));
    await tester.pumpAndSettle();
    expect(newEntry, 1);
  });

  testWidgets('_refresh on changed entry does not write rotation', (
    tester,
  ) async {
    final h = _harness();
    final changed = ValueNotifier<int>(0);
    addTearDown(changed.dispose);
    await _pump(
      tester,
      InsightMatchesScreen(
        service: h.service,
        store: h.insights,
        entries: h.entries,
        openEntry: (_) {},
        entryChanges: changed,
        now: () => h.now,
      ),
    );
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-2')),
      findsOneWidget,
    );
    changed.value++;
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('insight-matches-card-exact-2')),
      findsOneWidget,
    );
    expect(h.insights.recordCalls, 0);
  });

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    testWidgets('helped action fits with count at 320dp $locale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final h = _harness(
        insights: [
          makeInsight(
            id: 1,
            conditions: const [_mood, _energy],
            text:
                'Synthetic advice that occupies three lines on a narrow screen '
                'and still leaves the actions fully readable.',
            helpedEvents: [
              for (var index = 0; index < 12; index++)
                InsightHelpedEvent(
                  id: index + 1,
                  insightId: 1,
                  at: DateTime.utc(2024, 4, 1, 10, index),
                ),
            ],
          ),
        ],
      );
      final matches = await h.service.readMatches(now: h.now);
      final l = lookupAppLocalizations(locale);
      await _pump(
        tester,
        SingleChildScrollView(
          child: InsightCarousel(
            matches: matches,
            store: h.insights,
            onOpenInsight: (_) {},
            onOpenMatches: () {},
            onHideCard: (_) {},
            onHideBlock: () {},
            onFirstShown: (_) {},
          ),
        ),
        locale: locale,
      );
      final label = find.text(l.libraryHelped);
      expect(label, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
      );
      expect(find.text('12'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        InsightMatchesScreen(
          service: h.service,
          store: h.insights,
          entries: h.entries,
          openEntry: (_) {},
          now: () => h.now,
        ),
        locale: locale,
      );
      final listLabel = find.text(l.libraryHelped);
      expect(listLabel, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(listLabel).didExceedMaxLines,
        isFalse,
      );
      expect(find.text('12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  for (final locale in [const Locale('en'), const Locale('ru')]) {
    for (final brightness in Brightness.values) {
      testWidgets('carousel and matches 320dp $locale $brightness', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final h = _harness();
        final matches = await h.service.readMatches(now: h.now);
        await _pump(
          tester,
          SingleChildScrollView(
            child: InsightCarousel(
              matches: matches,
              onOpenInsight: (_) {},
              onOpenMatches: () {},
              onHideCard: (_) {},
              onHideBlock: () {},
              onFirstShown: (_) {},
            ),
          ),
          locale: locale,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
        await _pump(
          tester,
          InsightMatchesScreen(
            service: h.service,
            store: h.insights,
            entries: h.entries,
            openEntry: (_) {},
            now: () => h.now,
          ),
          locale: locale,
          brightness: brightness,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
