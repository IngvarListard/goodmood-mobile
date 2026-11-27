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
  String get editEntry => 'Edit entry';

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
  String get saveChanges => 'Save changes';

  @override
  String get requiredScore => 'Choose a number from 0 to 10';

  @override
  String get optionalScore => 'Enter a number from 0 to 10 or leave empty';

  @override
  String get invalidSleep =>
      'Enter 0–24 hours and 0–59 minutes, up to 24 hours total';

  @override
  String get saveError =>
      'Could not save. Your input is still here. Please try again.';

  @override
  String get historyError =>
      'Could not open or read the diary. Your data was not deleted.';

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
  String get edit => 'Edit';

  @override
  String get futureDate => 'Choose today or a past date.';

  @override
  String get saveUnknown =>
      'Could not confirm whether the entry was saved. Check history before leaving this form. Saving again is disabled.';

  @override
  String get scoreUnset => 'Not selected';

  @override
  String get checkHistory => 'Check history';

  @override
  String get historySubtitle => 'Your entries, at your own pace';

  @override
  String get formTitle => 'How are you right now?';

  @override
  String get formSubtitle =>
      'Mood, energy, and anxiety are required. The rest is optional.';

  @override
  String get noteHint => 'What would you like to remember?';

  @override
  String get trash => 'Trash';

  @override
  String get trashEmpty => 'Trash is empty.';

  @override
  String trashCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries',
      one: '1 entry',
    );
    return '$_temp0';
  }

  @override
  String get trashError => 'Could not read trash. Please try again.';

  @override
  String get cleanupError =>
      'Could not clean expired trash. Please try again later.';

  @override
  String get deleteTitle => 'Move entry to trash?';

  @override
  String get deleteMessage =>
      'You can restore this entry for 30 days (720 hours). After that it is permanently deleted. Existing external copies are not deleted.';

  @override
  String get cancel => 'Cancel';

  @override
  String get moveToTrash => 'Move to trash';

  @override
  String get restore => 'Restore';

  @override
  String get mutationError =>
      'Could not confirm the change. Please check the diary and trash.';

  @override
  String get settings => 'Settings';

  @override
  String get language => 'Language';

  @override
  String get theme => 'Theme';

  @override
  String get system => 'System';

  @override
  String get russian => 'Russian';

  @override
  String get english => 'English';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get preferencesReadError => 'Could not read settings.';

  @override
  String get preferencesWriteError =>
      'Could not save settings. The previous selection is still active.';

  @override
  String get summary => 'Summary';

  @override
  String get summaryPreview => 'Mood · 7 days';

  @override
  String get summaryEmpty => 'No data for the selected measures.';

  @override
  String get summarySelect => 'Select a measure to see your summary.';

  @override
  String get summaryError => 'Could not read the summary.';

  @override
  String get summaryAverage => 'Averages';

  @override
  String get summaryDays => 'By day';

  @override
  String get summaryNoData => 'No data';

  @override
  String summaryWindow(int count) {
    return '$count days';
  }

  @override
  String get insightsTitle => 'Insights';

  @override
  String get feedTitle => 'Feed';

  @override
  String get insightsSubtitle => 'Your advice to yourself';

  @override
  String get insightFromYours => 'From your insights';

  @override
  String get insightOpen => 'Open insight';

  @override
  String get insightHideToday => 'Hide for today';

  @override
  String get insightHidden => 'Insight hidden for today';

  @override
  String get insightDismissalError =>
      'Could not update insight visibility. Please try again.';

  @override
  String get insightNew => 'New insight';

  @override
  String get insightSave => 'Save';

  @override
  String get insightEdit => 'Edit insight';

  @override
  String get insightAll => 'All';

  @override
  String get insightProductivity => 'Productivity';

  @override
  String get insightCoping => 'Coping';

  @override
  String get insightIdentityCategory => 'About me';

  @override
  String get insightGeneral => 'General';

  @override
  String get insightEmpty => 'No insights yet. Create your first insight.';

  @override
  String get insightFilterEmpty => 'No insights in this category.';

  @override
  String get insightReadError => 'Could not read insights. Please try again.';

  @override
  String get insightContext => 'Context';

  @override
  String get insightCategory => 'Category';

  @override
  String get insightAdvice => 'Advice to myself';

  @override
  String get insightAddAdvice => 'Add advice';

  @override
  String get insightRemoveAdvice => 'Remove advice';

  @override
  String get insightIdentity => 'What I understood about myself (optional)';

  @override
  String get insightEntry => 'Linked entry (optional)';

  @override
  String get insightChooseEntry => 'Choose an entry';

  @override
  String get insightRemoveEntry => 'Remove link';

  @override
  String get insightEntryUnavailable => 'Linked entry is unavailable.';

  @override
  String get insightEntryError => 'Could not read the linked entry.';

  @override
  String get insightEntriesEmpty => 'No more entries.';

  @override
  String get insightRequired => 'Please enter some text.';

  @override
  String get insightDiscardTitle => 'Discard changes?';

  @override
  String get insightDeleteTitle => 'Move insight to trash?';

  @override
  String get insightDeleteMessage =>
      'You can restore it later. The linked entry will not be deleted.';

  @override
  String get insightMutationError =>
      'Could not change the insight. Please try again.';

  @override
  String get insightEntryStateLabel => 'Entry state label (optional)';

  @override
  String get insightPeriodLabel => 'Period label (optional)';

  @override
  String get stateLabel => 'State label (optional)';

  @override
  String get stateNone => 'No label';

  @override
  String get stateMixed => 'Mixed';

  @override
  String get stateAnxiety => 'Anxiety';

  @override
  String get stateUplift => 'Uplift';

  @override
  String get stateLow => 'Low';

  @override
  String get stateNeutral => 'Neutral';

  @override
  String get stateSteady => 'Steady';

  @override
  String get periods => 'Periods';

  @override
  String get periodAdd => 'Add period';

  @override
  String get periodEdit => 'Edit period';

  @override
  String get periodsEmpty => 'No periods yet. Add a period.';

  @override
  String get periodsReadError => 'Could not read periods.';

  @override
  String get periodWriteError =>
      'Could not change the period. Please try again.';

  @override
  String get periodStart => 'Start date';

  @override
  String get periodEnd => 'End date';

  @override
  String get periodLabel => 'State label';

  @override
  String get periodInvalid => 'Start date must not be after end date.';

  @override
  String get periodDelete => 'Delete period';

  @override
  String get periodDeleteTitle => 'Delete period?';

  @override
  String get periodDeleteMessage =>
      'This deletes only the period, not your entries.';

  @override
  String get periodOngoing => 'Ongoing';

  @override
  String get periodConflict =>
      'This period overlaps existing history. Edit the history to resolve it.';

  @override
  String get periodCurrent => 'Current period';

  @override
  String get periodStartQuick => 'Start period';

  @override
  String get periodSwitch => 'Switch period';

  @override
  String get periodFinish => 'Finish today';

  @override
  String get periodRemove => 'Remove period';

  @override
  String get periodUndo => 'Undo';

  @override
  String get periodChooseLabel => 'Choose a state label';

  @override
  String get periodOtherDate => 'Choose another date';

  @override
  String periodFromEntries(String date) {
    return 'From entries: $date';
  }

  @override
  String get periodSuggestionReadError => 'Could not read the suggested date.';

  @override
  String get periodReplaceTitle => 'Replace the current label?';

  @override
  String get periodReplaceMessage =>
      'The start date is the same. Replace the label instead?';

  @override
  String get periodReplace => 'Replace label';

  @override
  String get periodChanged => 'Period changed';

  @override
  String get periodRemoved => 'Period removed';

  @override
  String get reminderInsight => 'Insight';

  @override
  String get portabilityData => 'Data';

  @override
  String get portabilityImport => 'Import legacy file';

  @override
  String get portabilityArchive => 'Archive';

  @override
  String get portabilityChoose => 'Choose encrypted file';

  @override
  String get portabilityPassword => 'Transfer password';

  @override
  String get portabilityOpen => 'Open';

  @override
  String get portabilityWarning =>
      'The old system may not record prior deletions. Importing can restore data deleted there. Continue only if you accept this risk.';

  @override
  String get portabilityConsent => 'I understand and accept this risk';

  @override
  String get portabilityConfirm => 'Import';

  @override
  String get portabilityDone => 'Import completed.';

  @override
  String get portabilityError =>
      'Could not complete the operation. Check the diary and archive before retrying.';

  @override
  String get portabilityInvalidData =>
      'Import stopped: the file has invalid or unrecognized data. Nothing was imported.';

  @override
  String get portabilityTransferAuth =>
      'The password is incorrect or the file is damaged. Nothing was imported.';

  @override
  String get portabilityTransferVersion =>
      'This transfer format version is not supported. Nothing was imported.';

  @override
  String get portabilityConflict =>
      'Import blocked: an item in the source has changed.';

  @override
  String get portabilityDeletedConflict =>
      'Import blocked: an item was deleted on this device.';

  @override
  String get portabilityTooLarge =>
      'The file or a text field exceeds the supported size. Nothing was imported.';

  @override
  String get portabilityAuthError =>
      'Device authentication is required or has expired. Unlock the device and try again.';

  @override
  String get portabilitySkipped => 'Already imported';

  @override
  String get portabilityLocked =>
      'Archive is locked. Authenticate with your device to open it.';

  @override
  String get portabilityUnlock => 'Unlock archive';

  @override
  String get portabilityEmpty => 'No archived items.';

  @override
  String get portabilityNull => 'Not provided';

  @override
  String get portabilityUnresolved => 'Source link unavailable';

  @override
  String get portabilityDeleted => 'Linked entry deleted';

  @override
  String get portabilityExcluded => 'Unowned rows excluded';

  @override
  String get portabilityNegative => 'Negative sleep values';

  @override
  String get portabilityRows => 'Rows';

  @override
  String get portabilityClose => 'Close';

  @override
  String get portabilityMore => 'Load more';

  @override
  String get portabilityUnknown => 'Unknown';

  @override
  String get portabilityYes => 'Yes';

  @override
  String get portabilityNo => 'No';

  @override
  String get backupCreate => 'Create backup';

  @override
  String get backupRestore => 'Restore backup';

  @override
  String get backupChoose => 'Choose and check backup file';

  @override
  String get backupCleartextWarning =>
      'This backup is not encrypted or password-protected. Anyone with the file can read your notes and archive. Store it somewhere safe.';

  @override
  String get backupSave => 'Save backup';

  @override
  String get backupSaved => 'Backup saved.';

  @override
  String get backupSummary => 'Backup contents';

  @override
  String get backupEntries => 'Diary entries';

  @override
  String get backupTrash => 'Entries in trash';

  @override
  String get backupInsights => 'Insights';

  @override
  String get backupPeriods => 'Periods';

  @override
  String get backupArchive => 'Archived items';

  @override
  String get backupSafety =>
      'Your current data needs a separate safety copy before replacement. Choose a different file; do not overwrite the backup to restore.';

  @override
  String get backupSafetySave => 'Save and verify safety copy';

  @override
  String get backupSafetyReady => 'Safety copy saved and verified.';

  @override
  String get backupConfirmTitle => 'Replace all current data?';

  @override
  String get backupConfirmMessage =>
      'This replaces the current data rather than merging it. Earlier deletion history may be unknown, including on a clean installation, so previously deleted data could return. Reminders will be turned off.';

  @override
  String get backupReplace => 'Replace data';

  @override
  String get backupRestored => 'Backup restored.';

  @override
  String get backupReconcileWarning =>
      'Data was restored, but reminders could not be reconciled. Check system notifications and reminder settings.';

  @override
  String get backupInvalid => 'The backup is invalid. No data was changed.';

  @override
  String get backupVersion =>
      'This backup format version is not supported. No data was changed.';

  @override
  String get backupSize =>
      'The backup exceeds the supported size. No data was changed.';

  @override
  String get backupDeleted =>
      'Restore blocked: this backup conflicts with a deletion on this device. No data was changed.';

  @override
  String get backupChanged =>
      'Current data changed since the safety copy. Check the backup again and create a new safety copy.';

  @override
  String get backupAuth =>
      'Device authentication is required or was cancelled. No data was changed.';

  @override
  String get backupFailure =>
      'The operation could not be completed. No data was changed.';

  @override
  String get backupVerifyFailed =>
      'The safety copy could not be verified. No data was changed.';

  @override
  String get backupDestination =>
      'Choose a new, separate file. The selected destination already exists or is the source backup. No data was changed.';

  @override
  String get backupIo =>
      'The selected file could not be read or written. No data was changed.';

  @override
  String get backupArchiveError =>
      'The protected archive key is unavailable or the archive could not be opened. No data was changed.';
}
