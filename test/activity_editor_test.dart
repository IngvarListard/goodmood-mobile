import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goodmood_mobile/activities/activity.dart';
import 'package:goodmood_mobile/activities/activity_catalog_screen.dart';
import 'package:goodmood_mobile/l10n/app_localizations.dart';

import 'widget_test.dart' as helpers;

class _BlockingCatalog extends helpers.FakeActivityCatalog {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<int> createActivity({
    required int groupId,
    required String name,
    required ActivityIcon icon,
  }) async {
    started.complete();
    await release.future;
    return super.createActivity(groupId: groupId, name: name, icon: icon);
  }
}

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

  testWidgets('system back walks steps and keeps the entered name', (
    tester,
  ) async {
    helpers.tallSurface(tester);
    final catalog = helpers.FakeActivityCatalog();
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
    await tester.enterText(helpers.editorNameField, 'Synthetic back');
    await tester.tap(helpers.editorNext);
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 3'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(
      tester.widget<TextField>(helpers.editorNameField).controller!.text,
      'Synthetic back',
    );

    await tester.tap(helpers.editorNext);
    await tester.pumpAndSettle();
    await tester.tap(helpers.editorNext);
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 3'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(
      (await catalog.readCatalog()).activities.where(
        (activity) => activity.name == 'Synthetic back',
      ),
      isEmpty,
    );
  });

  testWidgets('system back is blocked while the activity save is in flight', (
    tester,
  ) async {
    helpers.tallSurface(tester);
    final catalog = _BlockingCatalog();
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
    await tester.enterText(helpers.editorNameField, 'Synthetic slow');
    await tester.tap(helpers.editorNext);
    await tester.pumpAndSettle();
    await tester.tap(helpers.editorNext);
    await tester.pumpAndSettle();
    await tester.tap(helpers.editorSave);
    await tester.pump();
    expect(catalog.started.isCompleted, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Step 3 of 3'), findsOneWidget);
    expect(tester.widget<FilledButton>(helpers.editorSave).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    catalog.release.complete();
    await tester.pumpAndSettle();
    expect(find.byType(ActivityCatalogScreen), findsOneWidget);
    expect(
      (await catalog.readCatalog()).activities.where(
        (activity) => activity.name == 'Synthetic slow',
      ),
      hasLength(1),
    );
  });
}
