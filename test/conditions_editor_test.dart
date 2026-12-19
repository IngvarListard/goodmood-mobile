// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/insights/conditions_editor.dart';
import 'package:goodmood_mobile/insights/insight_repository.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';
import 'package:goodmood_mobile/scales/diary_scale.dart';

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

const _mood = DiaryScale(
  id: 'mood',
  name: null,
  isRequired: true,
  color: 0xff3a7045,
  marker: ScaleMarker.circle,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 0,
);

const _energy = DiaryScale(
  id: 'energy',
  name: null,
  isRequired: true,
  color: 0xffa35d02,
  marker: ScaleMarker.triangle,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 1,
);

const _focus = DiaryScale(
  id: 'focus',
  name: null,
  isRequired: false,
  color: 0xff246b89,
  marker: ScaleMarker.square,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 2,
);

const _aggressionDisabled = DiaryScale(
  id: 'aggression',
  name: null,
  isRequired: false,
  color: 0xffa84343,
  marker: ScaleMarker.circle,
  contribution: ScaleContribution.reverse,
  isEnabled: false,
  position: 3,
);

const _energyDisabled = DiaryScale(
  id: 'energy',
  name: null,
  isRequired: true,
  color: 0xffa35d02,
  marker: ScaleMarker.triangle,
  contribution: ScaleContribution.direct,
  isEnabled: false,
  position: 4,
);

const _concentration = DiaryScale(
  id: 'custom-concentration',
  name: 'Concentration',
  isRequired: false,
  color: 0xff89529b,
  marker: ScaleMarker.diamond,
  contribution: ScaleContribution.direct,
  isEnabled: true,
  position: 5,
);

const _standardScales = [_overall, _mood, _energy, _focus];

SavedEntry _savedEntry(
  int id,
  DateTime date,
  Map<String, int> ratings, {
  String? note,
  int? eventMinuteOfDay,
  DateTime? createdAt,
}) => SavedEntry(
  id: id,
  createdAt: createdAt ?? DateTime.utc(2026, 1, id),
  entry: Entry(
    date: date,
    ratings: ratings,
    note: note,
    eventMinuteOfDay: eventMinuteOfDay,
  ),
);

class _Host extends StatefulWidget {
  const _Host({
    super.key,
    required this.initialConditions,
    required this.scales,
    required this.readEntries,
    this.previewText = '',
  });

  final List<InsightCondition> initialConditions;
  final List<DiaryScale> scales;
  final Future<List<SavedEntry>> Function() readEntries;
  final String previewText;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late List<InsightCondition> draft = List<InsightCondition>.of(
    widget.initialConditions,
  );
  late String tab = draft.isEmpty ? 'unassigned' : 'assigned';
  int? link = 42;

  Future<void> openEditor() async {
    final result = await Navigator.of(context).push<List<InsightCondition>>(
      MaterialPageRoute(
        builder: (_) => ConditionsEditor(
          initialConditions: draft,
          scales: widget.scales,
          readEntries: widget.readEntries,
          previewText: widget.previewText,
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      draft = List<InsightCondition>.of(result);
      tab = result.isEmpty ? 'unassigned' : 'assigned';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Text(tab, key: const ValueKey('host-tab')),
        Text(
          draft
              .map((condition) =>
                  '${condition.scaleId}:${condition.from}-${condition.to}')
              .join(','),
          key: const ValueKey('host-draft'),
        ),
        Text('${link ?? 'none'}', key: const ValueKey('host-link')),
        FilledButton(
          key: const ValueKey('host-open'),
          onPressed: openEditor,
          child: const Text('Edit conditions'),
        ),
      ],
    ),
  );
}

Future<GlobalKey<_HostState>> _pumpHost(
  WidgetTester tester, {
  required List<InsightCondition> initialConditions,
  required List<DiaryScale> scales,
  required Future<List<SavedEntry>> Function() readEntries,
  String previewText = '',
  Locale locale = const Locale('en'),
}) async {
  final key = GlobalKey<_HostState>();
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(useMaterial3: true),
      home: _Host(
        key: key,
        initialConditions: initialConditions,
        scales: scales,
        readEntries: readEntries,
        previewText: previewText,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return key;
}

Future<AppLocalizations> _openEditor(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('host-open')));
  await tester.pumpAndSettle();
  return AppLocalizations.of(tester.element(find.byType(ConditionsEditor)))!;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _set320Surface(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('scale then preset edits range in two choices and saves assigned', (
    tester,
  ) async {
    final host = await _pumpHost(
      tester,
      initialConditions: const [],
      scales: _standardScales,
      readEntries: () async => [],
    );
    final l = await _openEditor(tester);

    expect(find.text(l.conditionEmptyTitle), findsOneWidget);
    expect(find.text(l.conditionSaveWithout), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('condition-add')));
    expect(find.byKey(const ValueKey('condition-scale-picker')), findsOneWidget);
    expect(find.byKey(const ValueKey('condition-scale-overall')), findsNothing);

    await _tap(tester, find.byKey(const ValueKey('condition-scale-mood')));
    expect(find.text(l.conditionRangeText(4, 6)), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('condition-preset-mood-high')));
    expect(find.text(l.conditionRangeText(7, 10)), findsOneWidget);
    expect(find.text(l.conditionSave), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(find.byType(ConditionsEditor), findsNothing);
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 7, 10),
    ]);
    expect(host.currentState!.tab, 'assigned');
  });

  testWidgets('custom scale is selectable and disabled condition is preserved', (
    tester,
  ) async {
    final host = await _pumpHost(
      tester,
      initialConditions: const [InsightCondition('aggression', 2, 4)],
      scales: const [
        _overall,
        _mood,
        _energyDisabled,
        _aggressionDisabled,
        _concentration,
      ],
      readEntries: () async => [],
    );
    final l = await _openEditor(tester);

    expect(find.text(l.entryDisabledScale('Aggression')), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('condition-add')));
    expect(find.byKey(const ValueKey('condition-scale-energy')), findsNothing);
    expect(
      find.byKey(const ValueKey('condition-scale-aggression')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('condition-scale-custom-concentration')),
      findsOneWidget,
    );

    await _tap(
      tester,
      find.byKey(const ValueKey('condition-scale-custom-concentration')),
    );
    expect(find.text(l.conditionRangeText(4, 6)), findsOneWidget);
    await _tap(
      tester,
      find.byKey(const ValueKey('condition-preset-custom-concentration-low')),
    );
    expect(find.text(l.conditionRangeText(0, 3)), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(host.currentState!.draft, [
      const InsightCondition('aggression', 2, 4),
      const InsightCondition('custom-concentration', 0, 3),
    ]);
    expect(host.currentState!.tab, 'assigned');
  });

  testWidgets('slider edits both bounds and clamps to 0..10', (tester) async {
    final host = await _pumpHost(
      tester,
      initialConditions: const [InsightCondition('mood', 4, 6)],
      scales: _standardScales,
      readEntries: () async => [],
    );
    final l = await _openEditor(tester);
    final rangeFinder = find.byKey(const ValueKey('condition-range-mood'));
    expect(rangeFinder, findsOneWidget);

    final slider = tester.widget<RangeSlider>(rangeFinder);
    slider.onChanged!(const RangeValues(1, 9));
    await tester.pump();
    expect(find.text(l.conditionRangeText(1, 9)), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 1, 9),
    ]);
  });

  testWidgets('latest entry snapshot clamps, skips gaps and stays independent', (
    tester,
  ) async {
    final entries = <SavedEntry>[
      _savedEntry(
        2,
        DateTime(2026, 12, 19),
        const {'mood': 0, 'energy': 10},
        note: 'Synthetic latest',
        eventMinuteOfDay: 600,
      ),
      _savedEntry(
        1,
        DateTime(2026, 12, 18),
        const {'mood': 5, 'energy': 5, 'focus': 5},
      ),
    ];
    final host = await _pumpHost(
      tester,
      initialConditions: const [InsightCondition('mood', 5, 7)],
      scales: _standardScales,
      readEntries: () async => List<SavedEntry>.of(entries),
    );
    final l = await _openEditor(tester);

    await _tap(tester, find.byKey(const ValueKey('condition-source-latest')));
    expect(find.text(l.conditionRangeText(0, 1)), findsOneWidget);
    expect(find.text(l.conditionRangeText(9, 10)), findsOneWidget);
    expect(find.byKey(const ValueKey('condition-row-focus')), findsNothing);
    expect(find.text(l.conditionSkippedOne('Focus')), findsOneWidget);
    expect(find.textContaining('±1'), findsWidgets);

    await _tap(tester, find.byKey(const ValueKey('condition-remove-energy')));
    final slider = tester.widget<RangeSlider>(
      find.byKey(const ValueKey('condition-range-mood')),
    );
    slider.onChanged!(const RangeValues(0, 0));
    await tester.pump();
    expect(find.text(l.conditionRangeText(0, 0)), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 0, 0),
    ]);
    expect(host.currentState!.link, 42);

    entries
      ..clear()
      ..add(
        _savedEntry(
          3,
          DateTime(2026, 12, 20),
          const {'mood': 5},
          eventMinuteOfDay: 500,
        ),
      );
    final reopened = await _openEditor(tester);
    expect(find.text(reopened.conditionRangeText(0, 0)), findsOneWidget);
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 0, 0),
    ]);
    expect(host.currentState!.link, 42);
    expect(find.text(reopened.conditionRangeText(5, 5)), findsNothing);
  });

  testWidgets('chosen entry snapshot can be undone and saved', (tester) async {
    final entries = [
      _savedEntry(
        2,
        DateTime(2026, 12, 19),
        const {'mood': 5},
        eventMinuteOfDay: 500,
        createdAt: DateTime.utc(2026, 1, 3),
      ),
      _savedEntry(
        3,
        DateTime(2026, 12, 19),
        const {'mood': 8},
        eventMinuteOfDay: 700,
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      _savedEntry(
        1,
        DateTime(2026, 12, 18),
        const {'mood': 2},
        eventMinuteOfDay: 600,
      ),
    ];
    final host = await _pumpHost(
      tester,
      initialConditions: const [InsightCondition('mood', 4, 6)],
      scales: _standardScales,
      readEntries: () async => entries,
    );
    final l = await _openEditor(tester);

    await _tap(tester, find.byKey(const ValueKey('condition-source-other')));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('condition-entry-3')),
        matching: find.text(l.conditionLatestBadge),
      ),
      findsOneWidget,
    );
    await _tap(tester, find.byKey(const ValueKey('condition-entry-1')));
    expect(find.text(l.conditionRangeText(1, 3)), findsOneWidget);
    expect(find.textContaining('±1'), findsWidgets);

    await _tap(
      tester,
      find.byKey(const ValueKey('condition-undo-substitution')),
    );
    expect(find.text(l.conditionRangeText(4, 6)), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('condition-source-latest')));
    expect(find.text(l.conditionRangeText(7, 9)), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 7, 9),
    ]);
    expect(host.currentState!.link, 42);
  });

  testWidgets('cancel and back keep previous conditions, tab and link', (
    tester,
  ) async {
    final host = await _pumpHost(
      tester,
      initialConditions: const [InsightCondition('mood', 5, 7)],
      scales: _standardScales,
      readEntries: () async => [],
    );
    final l = await _openEditor(tester);
    await _tap(tester, find.byKey(const ValueKey('condition-remove-mood')));
    expect(find.text(l.conditionEmptyTitle), findsOneWidget);
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 5, 7),
    ]);

    await _tap(tester, find.byKey(const ValueKey('condition-cancel')));
    expect(find.byType(ConditionsEditor), findsNothing);
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 5, 7),
    ]);
    expect(host.currentState!.tab, 'assigned');
    expect(host.currentState!.link, 42);

    await _openEditor(tester);
    await _tap(tester, find.byKey(const ValueKey('condition-remove-mood')));
    await _tap(tester, find.byKey(const ValueKey('condition-back')));
    expect(find.byType(ConditionsEditor), findsNothing);
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 5, 7),
    ]);
    expect(host.currentState!.tab, 'assigned');
  });

  testWidgets('removing the last condition saves empty and switches tabs', (
    tester,
  ) async {
    final host = await _pumpHost(
      tester,
      initialConditions: const [InsightCondition('mood', 4, 6)],
      scales: _standardScales,
      readEntries: () async => [],
    );
    final l = await _openEditor(tester);
    await _tap(tester, find.byKey(const ValueKey('condition-remove-mood')));
    expect(find.text(l.conditionSaveWithout), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(host.currentState!.draft, isEmpty);
    expect(host.currentState!.tab, 'unassigned');

    await _openEditor(tester);
    await _tap(tester, find.byKey(const ValueKey('condition-add')));
    await _tap(tester, find.byKey(const ValueKey('condition-scale-focus')));
    await _tap(tester, find.byKey(const ValueKey('condition-preset-focus-low')));
    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(host.currentState!.draft, [
      const InsightCondition('focus', 0, 3),
    ]);
    expect(host.currentState!.tab, 'assigned');
  });

  testWidgets('entry read failure does not block manual conditions and retries', (
    tester,
  ) async {
    var calls = 0;
    final host = await _pumpHost(
      tester,
      initialConditions: const [],
      scales: _standardScales,
      readEntries: () async {
        calls++;
        if (calls == 1) throw StateError('synthetic read failure');
        return [
          _savedEntry(
            1,
            DateTime(2026, 12, 19),
            const {'mood': 6},
            eventMinuteOfDay: 540,
          ),
        ];
      },
    );
    final l = await _openEditor(tester);
    expect(find.text(l.conditionEntriesError), findsOneWidget);
    await _tap(tester, find.byKey(const ValueKey('condition-add')));
    await _tap(tester, find.byKey(const ValueKey('condition-scale-mood')));
    await _tap(tester, find.byKey(const ValueKey('condition-entries-retry')));
    expect(find.byKey(const ValueKey('condition-source-latest')), findsOneWidget);
    expect(calls, 2);

    await _tap(tester, find.byKey(const ValueKey('condition-save')));
    expect(host.currentState!.draft, [
      const InsightCondition('mood', 4, 6),
    ]);
  });

  testWidgets('shows preview text and fits 320 dp in RU and EN', (
    tester,
  ) async {
    for (final locale in const [Locale('en'), Locale('ru')]) {
      _set320Surface(tester);
      final preview = 'Synthetic thought preview for a narrow phone screen.';
      final entries = [
        _savedEntry(
          1,
          DateTime(2026, 12, 19),
          const {'mood': 5, 'energy': 7},
          note: 'Synthetic note with enough words to wrap on a narrow screen.',
          eventMinuteOfDay: 540,
        ),
      ];
      final host = await _pumpHost(
        tester,
        initialConditions: const [],
        scales: const [
          _overall,
          _mood,
          _energy,
          _focus,
          _aggressionDisabled,
          _concentration,
        ],
        readEntries: () async => entries,
        previewText: preview,
        locale: locale,
      );
      final l = await _openEditor(tester);
      expect(find.text(preview), findsOneWidget);
      expect(find.text(l.conditionSaveWithout), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(const ValueKey('condition-cancel')));

      await _openEditor(tester);
      await _tap(tester, find.byKey(const ValueKey('condition-add')));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(const ValueKey('condition-scale-mood')));
      await _tap(tester, find.byKey(const ValueKey('condition-preset-mood-low')));
      await _tap(tester, find.byKey(const ValueKey('condition-preset-mood-high')));
      await _tap(tester, find.byKey(const ValueKey('condition-remove-mood')));
      expect(tester.takeException(), isNull);
      await _tap(tester, find.byKey(const ValueKey('condition-source-latest')));
      expect(tester.takeException(), isNull);
      expect(host.currentState!.draft, isEmpty);
      await _tap(tester, find.byKey(const ValueKey('condition-cancel')));
    }
  });
}
