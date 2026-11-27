import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/main.dart';
import 'package:integration_test/integration_test.dart';

// Две фазы одного доказательства: seed пишет через UI в боевой путь БД,
// read запускается после force-stop и офлайн и обязан увидеть ту же запись.
const phase = String.fromEnvironment('restartPhase');
const note = '<synthetic> restart offline keeps this entry';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('diary entry survives a full offline restart ($phase)', (
    tester,
  ) async {
    // Без --dart-define=restartPhase тест не имеет доказательной силы: две фазы
    // запускаются вручную, с force-stop и офлайн между ними.
    if (phase.isEmpty) {
      markTestSkipped('Run with --dart-define=restartPhase=seed then read.');
      return;
    }
    await tester.pumpWidget(const GoodMoodApp());
    await tester.pumpAndSettle();

    if (phase == 'read') {
      expect(find.text(note), findsOneWidget);
      expect(find.text('No entries yet.'), findsNothing);
      return;
    }

    expect(phase, 'seed');
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    final scroll = find
        .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
        .first;
    for (final pair in [
      ('Mood (0–10)', '3'),
      ('Energy (0–10)', '7'),
      ('Anxiety (0–10)', '4'),
    ]) {
      final field = find.byKey(ValueKey(pair.$1));
      await tester.scrollUntilVisible(field, 150, scrollable: scroll);
      await tester.enterText(field, pair.$2);
    }
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('Note')),
      250,
      scrollable: scroll,
    );
    await tester.enterText(find.byKey(const ValueKey('Note')), note);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save entry');
    await tester.scrollUntilVisible(save, 250, scrollable: scroll);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.text(note), findsOneWidget);
  });
}
