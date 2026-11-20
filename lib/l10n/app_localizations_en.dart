// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'GoodMood';

  @override
  String get history => 'Diary';

  @override
  String get newEntry => 'New entry';

  @override
  String get empty => 'No entries yet.';

  @override
  String get date => 'Date';

  @override
  String get mood => 'Mood';

  @override
  String get energy => 'Energy';

  @override
  String get anxiety => 'Anxiety';

  @override
  String get focus => 'Focus';

  @override
  String get aggression => 'Aggression';

  @override
  String get sleep => 'Sleep';

  @override
  String sleepDuration(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get hours => 'Hours';

  @override
  String get minutes => 'Minutes';

  @override
  String get note => 'Note';

  @override
  String get save => 'Save entry';

  @override
  String get requiredScore => 'Choose a number from 0 to 10';

  @override
  String get optionalScore => 'Enter a number from 0 to 10 or leave empty';

  @override
  String get invalidSleep => 'Enter 0–24 hours and 0–59 minutes, up to 24 hours total';

  @override
  String get saveError => 'Could not save. Your input is still here. Please try again.';

  @override
  String get historyError => 'Could not open or read the diary. Your data was not deleted.';

  @override
  String get retry => 'Retry';

  @override
  String get discardTitle => 'Discard this entry?';

  @override
  String get discardMessage => 'Your unsaved input will be lost.';

  @override
  String get keepEditing => 'Keep editing';

  @override
  String get discard => 'Discard';

  @override
  String get added => 'Added';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get loadMore => 'Load more';

  @override
  String get detail => 'Entry';

  @override
  String get futureDate => 'Choose today or a past date.';

  @override
  String get saveUnknown => 'Could not confirm whether the entry was saved. Check history before leaving this form. Saving again is disabled.';

  @override
  String get scoreUnset => 'Not selected';

  @override
  String get checkHistory => 'Check history';

  @override
  String get historySubtitle => 'Your entries, at your own pace';

  @override
  String get formTitle => 'How are you right now?';

  @override
  String get formSubtitle => 'Mood, energy, and anxiety are required. The rest is optional.';

  @override
  String get noteHint => 'What would you like to remember?';
}
