import 'package:flutter/widgets.dart';
import 'package:goodmood_mobile/main.dart' as app;

import 'reminder_fixture.dart';

/// Optional test-only standalone launcher.
///
/// Build a debug APK with:
///   flutter build apk --debug -t integration_test/reminder_fixture_main.dart \
///     --dart-define=reminderSeed=exact
///
/// The first launch after clearing app data seeds the synthetic fixture and
/// schedules slot 3, then starts the real production [app.main]. Later
/// launches (including a cold notification tap) detect the synthetic marker and
/// start the production app without seeding. Without a valid `reminderSeed`
/// define this entrypoint simply runs the production app.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (reminderSeedValues.contains(reminderSeed)) {
    try {
      await bootstrapReminderFixture(reminderSeed);
    } catch (_) {
      // Never block the production app launch on the test-only fixture.
    }
  }
  app.main();
}
