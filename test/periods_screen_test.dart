// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/entries/entry.dart';
import 'package:goodmood_mobile/entries/periods_screen.dart';
import 'package:goodmood_mobile/entries/state_period.dart';
import 'package:goodmood_mobile/entries/current_period.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';

class _Periods implements PeriodStore {
  final items = <StatePeriod>[];
  bool failWrite = false;
  @override
  Future<List<StatePeriod>> readPeriods() async => List.of(items);
  @override
  Future<void> createPeriod(DateTime start, DateTime end, StateLabel label) async {
    if (failWrite) throw StateError('synthetic failure');
    items.add(StatePeriod(id: 1, start: start, end: end, label: label));
  }
  @override
  Future<void> updatePeriod(int id, DateTime start, DateTime end, StateLabel label) async {
    items[items.indexWhere((p) => p.id == id)] = StatePeriod(id: id, start: start, end: end, label: label);
  }
  @override
  Future<void> deletePeriod(int id) async { items.removeWhere((p) => p.id == id); }
  @override
  Future<StatePeriod?> readCurrentPeriod() async => items.where((p) => p.end == null).firstOrNull;
  @override
  Future<void> startPeriod(DateTime start, StateLabel label) async {
    if (failWrite) throw const PeriodConflict();
    items.add(StatePeriod(id: 2, start: start, end: null, label: label));
  }
  @override
  Future<void> switchPeriod(int currentId, DateTime start, StateLabel label) async {
    if (failWrite) throw const PeriodConflict();
    final index = items.indexWhere((p) => p.id == currentId);
    items[index] = StatePeriod(id: currentId, start: start, end: null, label: label);
  }
  @override
  Future<void> finishPeriod(int currentId, DateTime end) async {
    final index = items.indexWhere((p) => p.id == currentId);
    final p = items[index];
    items[index] = StatePeriod(id: p.id, start: p.start, end: end, label: p.label);
  }
  @override
  Future<void> restorePeriod(StatePeriod period) async { items.add(period); }
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

void main() {
  testWidgets('periods share a clipped strip', (tester) async {
    final days = [for (var i = 1; i <= 7; i++) DateTime(2025, 1, i)];
    await tester.pumpWidget(_app(Scaffold(body: Center(child: SizedBox(width: 400, child: PeriodBands(days: days, periods: [
      StatePeriod(id: 1, start: DateTime(2024, 12, 1), end: DateTime(2025, 1, 4), label: StateLabel.low),
      StatePeriod(id: 2, start: DateTime(2025, 1, 3), end: DateTime(2025, 2, 1), label: StateLabel.uplift),
      StatePeriod(id: 3, start: DateTime(2025, 2, 2), end: DateTime(2025, 2, 3), label: StateLabel.mixed),
    ]))))));
    final first = tester.getRect(find.byKey(const ValueKey('period-band-1')));
    final second = tester.getRect(find.byKey(const ValueKey('period-band-2')));
    expect(find.byKey(const ValueKey('period-band-3')), findsNothing);
    expect(first.top, second.top);
    expect(first.right, greaterThan(second.left));
    final bounds = tester.getRect(find.byType(PeriodBands));
    expect(first.left, greaterThanOrEqualTo(bounds.left));
    expect(second.right, lessThanOrEqualTo(bounds.right));
  });

  testWidgets('failed create retains input, retry creates and confirmed delete removes it', (tester) async {
    final store = _Periods()..failWrite = true;
    await tester.pumpWidget(_app(PeriodsScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('No periods yet. Add a period.'), findsOneWidget);
    await tester.tap(find.text('Add period'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Could not change the period. Please try again.'), findsOneWidget);
    expect(store.items, isEmpty);
    store.failWrite = false;
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(store.items, hasLength(1));
    await tester.tap(find.text('Mixed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete period'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.items, hasLength(1));
    await tester.tap(find.text('Delete period'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete period').last);
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
  });

  testWidgets('quick start requires a label and preserves it on conflict', (tester) async {
    final store = _Periods()..failWrite = true;
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    await tester.pumpWidget(_app(Scaffold(body: CurrentPeriod(store: store, refresh: refresh, onChanged: () {}))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start period'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a state label'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<StateLabel>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Low').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('This period overlaps existing history. Edit the history to resolve it.'), findsOneWidget);
    expect(find.text('Low'), findsOneWidget);
    expect(store.items, isEmpty);
    store.failWrite = false;
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(store.items.single.label, StateLabel.low);
  });

  testWidgets('same-day replacement and removal can be undone', (tester) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final store = _Periods()..items.add(StatePeriod(id: 7, start: today, end: null, label: StateLabel.low));
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    await tester.pumpWidget(_app(Scaffold(body: CurrentPeriod(store: store, refresh: refresh, onChanged: () {}))));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Current period'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<StateLabel>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Steady').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Replace the current label?'), findsOneWidget);
    await tester.tap(find.text('Replace label'));
    await tester.pumpAndSettle();
    expect(store.items.single.label, StateLabel.steady);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.items.single.label, StateLabel.low);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove period'));
    await tester.pumpAndSettle();
    expect(store.items, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.items.single.id, 7);
    await tester.tap(find.textContaining('Current period'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<StateLabel>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Steady').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Replace label'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
    expect(store.items.single.label, StateLabel.steady);
  });

  testWidgets('ongoing history is readable and finishing uses today', (tester) async {
    final store = _Periods()..items.add(StatePeriod(id: 9, start: DateTime(2025, 1, 1), end: null, label: StateLabel.low));
    await tester.pumpWidget(_app(PeriodsScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ongoing'), findsOneWidget);
    final refresh = ValueNotifier(0);
    addTearDown(refresh.dispose);
    await tester.pumpWidget(_app(Scaffold(body: CurrentPeriod(store: store, refresh: refresh, onChanged: () {}))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish today'));
    await tester.pumpAndSettle();
    expect(store.items.single.end, DateUtils.dateOnly(DateTime.now()));
  });
}
