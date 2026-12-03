// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_picker.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';

import 'widget_test.dart' as helpers;

void main() {
  testWidgets(
    'catalog read failure blocks save until retry keeps the selection',
    (tester) async {
      final catalog = helpers.FakeActivityCatalog()..readFailures = 1;
      var selection = <int>{};
      var saves = 0;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ActivityPicker(
              catalog: catalog,
              selection: selection,
              onSelectionChanged: (next) => selection = next,
              onSave: () => saves++,
              onBack: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load activities.'), findsOneWidget);
      final blocked = tester.widget<FilledButton>(helpers.activitiesSave);
      expect(blocked.onPressed, isNull);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(helpers.activityButton(1), findsOneWidget);
      final ready = tester.widget<FilledButton>(helpers.activitiesSave);
      expect(ready.onPressed, isNotNull);

      await tester.tap(helpers.activityButton(1));
      await tester.pump();
      expect(selection, {1});

      await tester.tap(helpers.activitiesSave);
      expect(saves, 1);
    },
  );
}
