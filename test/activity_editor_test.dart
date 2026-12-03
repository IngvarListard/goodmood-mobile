// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity_catalog_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';

import 'widget_test.dart' as helpers;

void main() {
  testWidgets('partial wizard failure retries without duplicating the group', (
    tester,
  ) async {
    helpers.tallSurface(tester);
    final catalog = helpers.FakeActivityCatalog()..createActivityFailures = 1;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ActivityCatalogScreen(catalog: catalog),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('catalog-new-activity')));
    await tester.pumpAndSettle();
    await tester.enterText(helpers.editorNameField, 'Synthetic walk');
    await tester.tap(helpers.editorNext);
    await tester.pumpAndSettle();
    await tester.tap(helpers.newGroupTile);
    await tester.pumpAndSettle();
    await tester.enterText(helpers.groupNameField, 'Synthetic group');
    await tester.tap(helpers.groupSaveButton);
    await tester.pumpAndSettle();
    await tester.tap(helpers.editorNext);
    await tester.pumpAndSettle();

    await tester.tap(helpers.editorSave);
    await tester.pumpAndSettle();
    expect(helpers.editorSave, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(helpers.editorSave);
    await tester.pumpAndSettle();

    final snapshot = await catalog.readCatalog();
    expect(
      snapshot.groups.where((group) => group.name == 'Synthetic group'),
      hasLength(1),
    );
    expect(
      snapshot.activities.where(
        (activity) => activity.name == 'Synthetic walk',
      ),
      hasLength(1),
    );
  });
}
