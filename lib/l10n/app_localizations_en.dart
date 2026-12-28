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
  String get eventTime => 'Time';

  @override
  String get eventNow => 'Now';

  @override
  String get pastTimeRequired => 'Choose a time for a past date.';

  @override
  String get futureTime => 'Choose a time no later than the current minute.';

  @override
  String get eventMorning => 'Morning · ≈09:00';

  @override
  String get eventDay => 'Day · ≈14:00';

  @override
  String get eventEvening => 'Evening · ≈20:00';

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
  String get entryNext => 'Next';

  @override
  String get activityTitle => 'Activities';

  @override
  String get activitySearch => 'Search by name';

  @override
  String get activityClearSearch => 'Clear search';

  @override
  String get activitySave => 'Save';

  @override
  String get activitySelected => 'selected';

  @override
  String activitySelectionCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString selected';
  }

  @override
  String get activityReadError => 'Could not load activities.';

  @override
  String get activityEmpty => 'No activities yet.';

  @override
  String get activityNoResults => 'No matching activities.';

  @override
  String get activityGroupMovement => 'Movement';

  @override
  String get activityGroupSocial => 'Social';

  @override
  String get activityGroupTasks => 'Tasks';

  @override
  String get activityGroupRest => 'Rest';

  @override
  String get activityWalk => 'Walk';

  @override
  String get activityGym => 'Workout';

  @override
  String get activityBike => 'Cycling';

  @override
  String get activityFamily => 'Family';

  @override
  String get activityFriends => 'Friends';

  @override
  String get activityMeet => 'Meetup';

  @override
  String get activityWork => 'Work';

  @override
  String get activityStudy => 'Study';

  @override
  String get activityHome => 'Housework';

  @override
  String get activityRead => 'Reading';

  @override
  String get activityMovie => 'Movie or series';

  @override
  String get activityGames => 'Games';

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
  String get formSubtitle => 'Add ratings from 0 to 10, or leave them blank.';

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
  String get notifications => 'Notifications';

  @override
  String get reminderMorning => 'Morning';

  @override
  String get reminderDay => 'Day';

  @override
  String get reminderEvening => 'Evening';

  @override
  String get reminderChooseTime => 'Choose time';

  @override
  String get reminderUnavailable =>
      'Notifications are unavailable. Check notification permission and settings.';

  @override
  String get reminderError =>
      'Could not load or change reminders. Please try again.';

  @override
  String get summary => 'Summary';

  @override
  String get summaryPreview => 'State · 7 days';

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
  String get summarySleep => 'Sleep';

  @override
  String summarySleepDuration(int hours, String minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get summarySleepMixedLegend =>
      'Lines show scores; bars show sleep in hours. A dash at zero means 0 h.';

  @override
  String get summarySleepOnlyLegend =>
      'Sleep in hours. A dash at zero means 0 h.';

  @override
  String summaryAxisRange(int maximum) {
    return 'Axis: 0–$maximum.';
  }

  @override
  String summarySelectedDay(String date) {
    return 'Selected day: $date';
  }

  @override
  String summaryWindow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get summaryMore => 'More';

  @override
  String get summaryToday => 'Back to today';

  @override
  String get summaryPrevious => 'Previous window';

  @override
  String get summaryNext => 'Next window';

  @override
  String get summaryEndDate => 'End date';

  @override
  String get summaryDuration => 'Duration';

  @override
  String get summaryDurationHint => 'The end date will not change.';

  @override
  String get summaryCustomDays => 'Custom duration (days)';

  @override
  String get summaryCustomHint => 'Enter a whole number of at least 1.';

  @override
  String get summaryDurationOutOfRange =>
      'This duration starts before the earliest supported date.';

  @override
  String get summaryApply => 'Apply';

  @override
  String summaryRangePreview(String range) {
    return 'On the chart: $range';
  }

  @override
  String get insightsTitle => 'Insights';

  @override
  String get feedTitle => 'Feed';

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
      'This backup is not encrypted or password-protected. Anyone with the file can read your notes and archive, personal group, activity and scale names, activity choices, and scale ratings. Store it somewhere safe.';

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

  @override
  String get activityEditorNewTitle => 'New activity';

  @override
  String get activityEditorEditTitle => 'Edit activity';

  @override
  String activityEditorStep(int step) {
    return 'Step $step of 3';
  }

  @override
  String get activityEditorNameLabel => 'Name';

  @override
  String get activityEditorNameHint => 'What is the activity called?';

  @override
  String get activityEditorNameRequired => 'Enter an activity name.';

  @override
  String get activityEditorNameTaken =>
      'This activity already exists (possibly in the archive).';

  @override
  String get activityEditorGroupLabel => 'Group';

  @override
  String get activityEditorGroupHint =>
      'Choose an existing group or create a new one.';

  @override
  String get activityEditorGroupRequired => 'Choose a group.';

  @override
  String get activityEditorNewGroup => 'New group…';

  @override
  String get activityEditorGroupNameRequired =>
      'Enter a name for the new group.';

  @override
  String get activityEditorGroupNameTaken =>
      'This group already exists — choose it from the list.';

  @override
  String get activityEditorGroupNewTitle => 'New group';

  @override
  String get activityEditorGroupRenameTitle => 'Rename group';

  @override
  String get activityEditorGroupNameLabel => 'Group name';

  @override
  String get activityEditorIconLabel => 'Icon';

  @override
  String get activityEditorIconHint =>
      'A built-in icon or an emoji from the keyboard.';

  @override
  String get activityEditorIconSearch => 'Search icons';

  @override
  String get activityEditorIconSearchEmpty => 'No matching icons.';

  @override
  String get activityEditorEmojiLabel => 'Or your own emoji:';

  @override
  String get activityEditorEmojiHint => 'Paste an emoji 🙂';

  @override
  String get activityEditorEmojiInvalid =>
      'An emoji is required here — paste one from the keyboard or clear the field.';

  @override
  String get activityEditorNext => 'Next';

  @override
  String get activityEditorSave => 'Save';

  @override
  String get activityEditorCancel => 'Cancel';

  @override
  String get activityEditorWriteError =>
      'Could not save the activity. No data was changed.';

  @override
  String get catalogTitle => 'Manage activities';

  @override
  String get catalogActiveTab => 'Active';

  @override
  String catalogArchiveTab(int count) {
    return 'Archive ($count)';
  }

  @override
  String get catalogAdd => 'Add activity';

  @override
  String get catalogActivityAdded => 'Activity added to your selection.';

  @override
  String get catalogUsed => 'Used';

  @override
  String get catalogUnused => 'Not used';

  @override
  String get catalogInEntry => 'In entry';

  @override
  String get catalogGroupLabel => 'Group';

  @override
  String get catalogGroupEmpty => 'The group is empty — you can delete it.';

  @override
  String get catalogArchiveHint =>
      'Archived activities are hidden from the new selection, while past entries keep them.';

  @override
  String get catalogArchiveEmptyTitle => 'Archive is empty';

  @override
  String get catalogArchiveEmptyText =>
      'Activities you archive will appear here.';

  @override
  String get catalogMoveUp => 'Move up';

  @override
  String get catalogMoveDown => 'Move down';

  @override
  String get catalogRenameTooltip => 'Rename';

  @override
  String get catalogChangeIconTooltip => 'Change icon';

  @override
  String get catalogMoveTooltip => 'Move to another group';

  @override
  String get catalogRenameGroupTooltip => 'Rename group';

  @override
  String get catalogDeleteGroupTooltip => 'Delete group';

  @override
  String get catalogArchiveTooltip => 'Archive';

  @override
  String get catalogRestoreTooltip => 'Restore';

  @override
  String get catalogDeleteTooltip => 'Delete';

  @override
  String catalogArchiveTitle(String name) {
    return 'Archive \"$name\"?';
  }

  @override
  String get catalogArchiveText =>
      'The activity disappears from the new selection, but entries that use it are kept. You can restore it from the archive.';

  @override
  String catalogDeleteTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get catalogDeleteUnusedText =>
      'The activity is not used in any entry, so it can be deleted permanently.';

  @override
  String catalogDeleteUsedTitle(String name) {
    return 'Cannot delete \"$name\"';
  }

  @override
  String get catalogDeleteUsedText =>
      'This activity is used in diary entries, including entries in the trash until they are purged. Deleting it would break those entries, so only archiving is available.';

  @override
  String get catalogUnderstood => 'Got it';

  @override
  String catalogDeleteGroupTitle(String name) {
    return 'Delete group \"$name\"?';
  }

  @override
  String get catalogDeleteGroupText =>
      'The group has no activities, so it can be deleted.';

  @override
  String catalogGroupNotEmptyTitle(String name) {
    return 'Group \"$name\" is not empty';
  }

  @override
  String catalogGroupNotEmptyText(int active, int archived) {
    return 'Active activities: $active, archived: $archived. Move the active ones to another group and restore the archived ones first.';
  }

  @override
  String get catalogWriteErrorActivityInUse =>
      'The activity is used in an entry, so it cannot be deleted.';

  @override
  String get catalogWriteErrorGroupNotEmpty =>
      'The group still has activities, so it cannot be deleted.';

  @override
  String get catalogWriteError =>
      'Could not save the change. No data was changed.';

  @override
  String get activityArchivedBadge => 'Archived';

  @override
  String entryActivitiesTitle(int count) {
    return 'Activities ($count)';
  }

  @override
  String get entryActivitiesEmpty => 'No activities.';

  @override
  String get entryActivitiesArchivedHint =>
      'Archived activities stay in this entry. You can keep or remove them when editing.';

  @override
  String get entryEditActivities => 'Edit activities';

  @override
  String entryActivitiesOverflow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count',
      one: '+1',
    );
    return '$_temp0';
  }

  @override
  String get scaleCatalogTitle => 'Diary scales';

  @override
  String get scaleCatalogSubtitle =>
      'Choose which scales to use, their order and appearance.';

  @override
  String get scaleActiveTab => 'Active';

  @override
  String get scaleDisabledTab => 'Disabled';

  @override
  String get scaleAdd => 'Add scale';

  @override
  String get scaleOrderHint => 'Drag the handle or tap it to move a scale.';

  @override
  String get scaleOrderHandle => 'Change scale order';

  @override
  String scaleMoved(int position, int total) {
    return 'Position $position of $total.';
  }

  @override
  String get scaleDisabledHint =>
      'Disabled scales are hidden in new entries. Saved ratings are kept.';

  @override
  String get scaleNoActive => 'No active scales';

  @override
  String get scaleNoActiveHint => 'Add a scale or restore a disabled one.';

  @override
  String get scaleNoDisabled => 'No disabled scales';

  @override
  String get scaleNoDisabledHint => 'Scales you disable will appear here.';

  @override
  String get scaleRestore => 'Restore';

  @override
  String get scaleReadError => 'Could not load scales.';

  @override
  String get scaleWriteError =>
      'Could not save scale changes. Please try again.';

  @override
  String get scaleNew => 'New scale';

  @override
  String get scaleEdit => 'Edit scale';

  @override
  String get scaleName => 'Name';

  @override
  String get scaleNameExample => 'For example, Concentration';

  @override
  String get scaleNameError => 'Enter a scale name.';

  @override
  String get scaleRequired => 'Required';

  @override
  String get scaleOptional => 'Optional';

  @override
  String get scaleRequiredTitle => 'Required scale';

  @override
  String get scaleRequiredHint => 'A rating is needed to save a new entry.';

  @override
  String get scaleColor => 'Color';

  @override
  String get scaleMarker => 'Marker';

  @override
  String get scaleGreen => 'Green';

  @override
  String get scaleBlue => 'Blue';

  @override
  String get scalePurple => 'Purple';

  @override
  String get scalePink => 'Pink';

  @override
  String get scaleTerracotta => 'Terracotta';

  @override
  String get scaleOlive => 'Olive';

  @override
  String get scaleCurrentColor => 'Current color';

  @override
  String get scaleCircle => 'Circle';

  @override
  String get scaleTriangle => 'Triangle';

  @override
  String get scaleSquare => 'Square';

  @override
  String get scaleDiamond => 'Diamond';

  @override
  String get scalePreview => 'Preview';

  @override
  String get scalePreviewName => 'Scale name';

  @override
  String get scaleRange => 'Fixed range: 0–10';

  @override
  String get scaleContribution => 'Contribution to the summary score';

  @override
  String get scaleContributionHint =>
      'How this scale affects the summary score.';

  @override
  String get scaleDirect => 'Higher is better';

  @override
  String get scaleDirectHint => '0 → 0, 10 → 10 in the formula.';

  @override
  String get scaleReverse => 'Lower is better';

  @override
  String get scaleReverseHint => '0 → 10, 10 → 0 in the formula.';

  @override
  String get scaleNoContribution => 'Do not include';

  @override
  String get scaleNoContributionHint => 'Does not affect the summary score.';

  @override
  String get scaleContributionError => 'Choose how this scale contributes.';

  @override
  String get scaleRecalculate => 'Recalculate past scores?';

  @override
  String get scaleRecalculateHint =>
      'This change recalculates summary scores for past entries with this scale. The original ratings from 0 to 10 will not change.';

  @override
  String get scaleRecalculateAction => 'Save and recalculate';

  @override
  String get scaleDisable => 'Disable scale';

  @override
  String get scaleDisableTitle => 'Disable this scale?';

  @override
  String get scaleDisableHint =>
      'It will no longer appear in new entries. Saved ratings and their contribution to the summary score are kept.';

  @override
  String get summaryOverall => 'State';

  @override
  String get summaryVisibilityError => 'Could not save series visibility.';

  @override
  String get entryRequiredLegend => 'Required scales are marked with *.';

  @override
  String get emptyDiaryEntry =>
      'Add a rating, activity, sleep, or note before saving.';

  @override
  String entryDisabledScale(String name) {
    return '$name (disabled)';
  }

  @override
  String entryScoreCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scales used',
      one: '$count scale used',
    );
    return '$_temp0';
  }

  @override
  String get entryScoreRule =>
      'The score averages the ratings used. Reverse scales count as 10 minus the rating. Missing and excluded ratings do not count.';

  @override
  String get conditionTitle => 'Conditions';

  @override
  String get conditionIntro =>
      'The thought will be suggested when all conditions match the latest entry.';

  @override
  String get conditionThoughtPreview => 'Thought';

  @override
  String get conditionEmptyTitle => 'No conditions yet';

  @override
  String get conditionEmptyHint =>
      'No conditions yet. If you save now, the thought will have no hint.';

  @override
  String get conditionAdd => 'Add condition';

  @override
  String get conditionAddScale => 'Add scale';

  @override
  String get conditionCloseScalePicker => 'Close scale picker';

  @override
  String get conditionAllScalesAdded => 'All scales are already added.';

  @override
  String conditionRemove(String name) {
    return 'Remove condition “$name”';
  }

  @override
  String conditionPresets(String name) {
    return 'Presets for “$name”';
  }

  @override
  String conditionRangeText(int from, int to) {
    return 'from $from to $to';
  }

  @override
  String conditionRangeSemantics(String name) {
    return '“$name” range from 0 to 10';
  }

  @override
  String get conditionSave => 'Save conditions';

  @override
  String get conditionSaveWithout => 'Save without conditions';

  @override
  String get conditionBack => 'Back without saving';

  @override
  String conditionSnapshot(String date) {
    return 'Ranges from the entry of $date (±1). This is a snapshot, not a link to the entry.';
  }

  @override
  String conditionSkippedOne(String name) {
    return '“$name” is not rated — no condition added.';
  }

  @override
  String conditionSkippedMany(String names) {
    return 'Not rated: $names — no conditions added.';
  }

  @override
  String get conditionUndoSubstitution => 'Restore previous';

  @override
  String get conditionSourceTitle => 'Use an entry';

  @override
  String get conditionSourceNote =>
      'Entry ratings with a ±1 margin. The thought\'s link will not change.';

  @override
  String get conditionSourceEmpty =>
      'No entries yet. Set ranges manually or with presets.';

  @override
  String get conditionLatestEntry => 'From latest entry';

  @override
  String get conditionOtherEntry => 'Another entry';

  @override
  String get conditionEntriesError =>
      'Could not read entries. Please try again.';

  @override
  String get conditionChooseEntry => 'Choose an entry';

  @override
  String get conditionNoNote => 'No note';

  @override
  String get conditionLatestBadge => 'Latest';

  @override
  String get presetLowNeuter => 'Low';

  @override
  String get presetLowFeminine => 'Low';

  @override
  String get presetLowMasculine => 'Low';

  @override
  String get presetMidNeuter => 'Medium';

  @override
  String get presetMidFeminine => 'Medium';

  @override
  String get presetMidMasculine => 'Medium';

  @override
  String get presetHighNeuter => 'High';

  @override
  String get presetHighFeminine => 'High';

  @override
  String get presetHighMasculine => 'High';

  @override
  String get createMenuTooltip => 'Create entry or insight';

  @override
  String get createMenuTitle => 'What to add?';

  @override
  String get createMenuHint => 'Choose where to start. Input can be cancelled.';

  @override
  String get createMenuEntry => 'Entry';

  @override
  String get createMenuEntrySubtitle => 'Rate mood, energy and anxiety';

  @override
  String get createMenuInsight => 'Insight';

  @override
  String get createMenuInsightSubtitle => 'Save a thought that will help later';

  @override
  String get createMenuClose => 'Close menu';

  @override
  String get automaticInsights => 'Show insights automatically';

  @override
  String get automaticInsightsDescription =>
      'Show insight cards in Feed and notifications; + opens the entry form directly when off.';

  @override
  String get backToTop => 'Back to top';

  @override
  String get libraryTitle => 'Personal insights';

  @override
  String get libraryNewThought => 'New thought';

  @override
  String get libraryOpenMatches => 'Matches';

  @override
  String get librarySearchTooltip => 'Search thoughts';

  @override
  String get libraryTrashTooltip => 'Trash';

  @override
  String libraryTrashBadgeSemantics(int count) {
    return 'Trash, thoughts: $count';
  }

  @override
  String get libraryTabAssigned => 'With cue';

  @override
  String get libraryTabUnassigned => 'Without cue';

  @override
  String libraryAssignedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count thoughts with cue',
      one: '$count thought with cue',
    );
    return '$_temp0';
  }

  @override
  String libraryUnassignedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count thoughts without cue',
      one: '$count thought without cue',
    );
    return '$_temp0';
  }

  @override
  String libraryUpdatedOn(String date) {
    return 'Updated $date';
  }

  @override
  String get libraryConditions => 'Conditions';

  @override
  String get libraryHelped => 'It helped me';

  @override
  String libraryHelpedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count marks',
      one: '$count mark',
    );
    return '$_temp0';
  }

  @override
  String libraryHelpedRemove(String date) {
    return 'Remove mark from $date';
  }

  @override
  String get libraryHelpedAdded => 'Marked: the thought helped';

  @override
  String get libraryHelpedRemoved => 'Mark removed';

  @override
  String get libraryHelpedError => 'Could not update marks. Please try again.';

  @override
  String get libraryReadError => 'Could not read thoughts. Please try again.';

  @override
  String get libraryMutationError =>
      'Could not change the thought. Please try again.';

  @override
  String get libraryConditionsSaved => 'Conditions saved';

  @override
  String get libraryConditionsCleared => 'Thought is now without cue';

  @override
  String get libraryConditionsConfigured => 'Cue configured';

  @override
  String get libraryEmptyTitle => 'No thoughts yet';

  @override
  String get libraryEmptyText =>
      'Write down what helps you in a difficult moment. A couple of lines is enough — no title or categories.';

  @override
  String get libraryCreateThought => 'Create a thought';

  @override
  String get libraryEmptyAssignedTitle => 'No thoughts with a cue';

  @override
  String get libraryEmptyAssignedText =>
      'Add conditions to a thought so it appears when the latest entry matches all scales.';

  @override
  String get libraryGoUnassigned => 'Go to thoughts without a cue';

  @override
  String get libraryEmptyUnassignedTitle => 'Nothing here yet';

  @override
  String get libraryEmptyUnassignedText =>
      'All thoughts already have conditions. Remove conditions from a thought or create a new one without a cue.';

  @override
  String get libraryGoAssigned => 'Go to thoughts with a cue';

  @override
  String get libraryTrashIntro =>
      'Deleted thoughts are excluded from matches and search. Open a thought to restore it.';

  @override
  String get libraryTrashEmptyTitle => 'Trash is empty';

  @override
  String get libraryTrashEmptyText =>
      'Deleted thoughts appear here. You can restore them with conditions and “It helped me” history.';

  @override
  String get libraryBackToLibrary => 'Back to library';

  @override
  String libraryTrashDeleted(String date) {
    return 'Deleted $date';
  }

  @override
  String get libraryTrashBannerTitle => 'Thought in trash';

  @override
  String libraryTrashBannerText(String date) {
    return 'Deleted $date. Conditions, link and “It helped me” history are kept after restore.';
  }

  @override
  String get libraryTrashRestored => 'Thought restored';

  @override
  String get libraryTrashMoved => 'Moved to trash';

  @override
  String get libraryDeleteTitle => 'Move thought to trash?';

  @override
  String get libraryDeleteMessage =>
      'You can restore it later. Conditions, linked entry and “It helped me” history will be kept.';

  @override
  String get libraryUndo => 'Undo';

  @override
  String get libraryDetailTitle => 'Thought';

  @override
  String get libraryDetailTrashedTitle => 'Deleted thought';

  @override
  String libraryCreated(String date) {
    return 'Created $date';
  }

  @override
  String get libraryEditThought => 'Edit thought';

  @override
  String get libraryAdd => 'Add';

  @override
  String get libraryChange => 'Change';

  @override
  String get libraryNoConditions =>
      'No conditions set. The thought stays in the library and search but does not appear in matches.';

  @override
  String get libraryNoConditionsTrashed =>
      'No conditions — after restore the thought will be in “Without cue”.';

  @override
  String get libraryLinkedEntry => 'Linked entry';

  @override
  String get libraryLinkedEntryMissingTitle => 'Entry unavailable';

  @override
  String get libraryLinkedEntryMissingText =>
      'The link is preserved, but the entry was not found. The thought and conditions are unchanged.';

  @override
  String get libraryLinkedEntryNote =>
      'The link does not affect matching and remains even if the entry is deleted.';

  @override
  String get libraryLinkedEntryError => 'Could not read the linked entry.';

  @override
  String get libraryNoNote => 'No note';

  @override
  String get libraryLegacyIdentity => 'What I understood about myself';

  @override
  String get libraryHelpedNote =>
      'Mark when the thought helped you. This is only for you.';

  @override
  String get libraryHelpedNoteTrashed => 'Marks are kept after restore.';

  @override
  String get libraryHelpedEmpty => 'No marks yet.';

  @override
  String get libraryUnlink => 'Remove link';

  @override
  String get libraryFormIntroNew =>
      'In your own words. No title, categories or ratings needed.';

  @override
  String get libraryFormIntroEdit =>
      'Conditions and “It helped me” history will be kept.';

  @override
  String get libraryTextLabel => 'Thought';

  @override
  String get libraryTextHint => 'What helps you in a difficult moment?';

  @override
  String get libraryTextRequired =>
      'Enter the text of the thought. Only spaces and empty lines are not saved.';

  @override
  String get libraryConditionsOptionTitle => 'Cue conditions';

  @override
  String get libraryConditionsOptionSubAssigned =>
      'Will be shown when all conditions match.';

  @override
  String get libraryConditionsOptionSubUnassigned =>
      'Optional. Without conditions the thought stays in the library.';

  @override
  String get librarySetUp => 'Set up';

  @override
  String get libraryLinkOptional => 'Optional. Does not affect matching.';

  @override
  String get libraryLinkEntrySheetTitle => 'Link to entry';

  @override
  String get libraryLinkEntrySheetSub =>
      'The link does not affect matching and remains even if the entry is deleted.';

  @override
  String get libraryChooseEntry => 'Choose entry';

  @override
  String get libraryEntriesEmpty => 'No entries yet.';

  @override
  String get libraryEntriesError => 'Could not read entries.';

  @override
  String get librarySaveThought => 'Save thought';

  @override
  String get libraryDiscardNewTitle => 'Keep writing?';

  @override
  String get libraryDiscardNewText =>
      'The thought is not saved yet. Return to writing or discard the draft — text, conditions and link will be lost.';

  @override
  String get libraryDiscardEditTitle => 'Exit without saving?';

  @override
  String get libraryDiscardEditText =>
      'Changes to text and link will not be saved. Conditions and “It helped me” history will stay as before.';

  @override
  String get libraryExitWithoutSaving => 'Exit without saving';

  @override
  String get libraryThoughtSaved => 'Thought saved';

  @override
  String get libraryChangesSaved => 'Changes saved';

  @override
  String get insightSearchTitle => 'Search';

  @override
  String get insightSearchPlaceholder => 'A word or phrase from a thought';

  @override
  String get insightSearchPromptTitle => 'Search thoughts';

  @override
  String get insightSearchPromptText =>
      'Find a phrase from any thought. Search covers both tabs and does not show deleted thoughts.';

  @override
  String get insightSearchNeedWordTitle => 'Enter a word to search';

  @override
  String get insightSearchNeedWordText =>
      'One word or a short phrase from a thought is enough.';

  @override
  String get insightSearchEmptyTitle => 'Nothing found';

  @override
  String get insightSearchEmptyText =>
      'Try another word or a shorter fragment. Deleted thoughts are not included in search.';

  @override
  String insightSearchFoundCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count thoughts found',
      one: '$count thought found',
    );
    return '$_temp0';
  }

  @override
  String get insightSearchClear => 'Clear search';

  @override
  String get carouselTitle => 'This might help now';

  @override
  String carouselBasis(String when) {
    return 'Basis — latest entry: $when';
  }

  @override
  String get carouselAllMatches => 'All matches';

  @override
  String get carouselHideBlock => 'Hide block';

  @override
  String get carouselHideCard => 'Hide thought for today';

  @override
  String get carouselReadMore => 'Read';

  @override
  String get carouselCardHidden => 'Thought hidden until tomorrow';

  @override
  String get carouselBlockHidden => 'Block hidden until tomorrow';

  @override
  String get carouselSemantics => 'Exact matches with the latest entry';

  @override
  String get matchTitle => 'Matches';

  @override
  String get matchOpenInsight => 'Open thought';

  @override
  String get matchSourceLabel => 'Match basis';

  @override
  String matchBasisLatest(String when) {
    return 'Latest entry · $when';
  }

  @override
  String get matchBasisNote =>
      'Exact — all scales are inside ranges. Similar ones have one or more scores outside the bounds by one point. All selected scales are required.';

  @override
  String get matchExactSection => 'Exact matches';

  @override
  String get matchNearSection => 'Similar';

  @override
  String get matchNearSubtitle =>
      'One or more scores fall outside the bounds by one point. Shown only here, on request.';

  @override
  String get matchExactEmpty => 'No exact matches today.';

  @override
  String get matchNearEmpty => 'No similar thoughts today.';

  @override
  String get matchNoSourceTitle => 'Nothing to match yet';

  @override
  String get matchNoSourceText =>
      'Matching relies on the latest entry. Create one and suitable thoughts will appear here.';

  @override
  String get matchReadError => 'Could not load matches. Please try again.';

  @override
  String get matchFootNote =>
      'Thoughts missing data for matching stay in the library.';

  @override
  String matchConditionInside(String name, int value, int from, int to) {
    return '$name $value ($from–$to)';
  }

  @override
  String matchConditionOutside(
    String name,
    int value,
    int from,
    int to,
    int distance,
  ) {
    return '$name $value outside $from–$to · by $distance';
  }

  @override
  String matchConditionMissing(String name) {
    return '$name — no score';
  }

  @override
  String get matchDayToday => 'today';

  @override
  String get matchDayYesterday => 'yesterday';

  @override
  String get dayReviewTitle => 'Day review';

  @override
  String get dayReviewPreviousDay => 'Previous day';

  @override
  String get dayReviewNextDay => 'Next day';

  @override
  String dayReviewChooseDate(String date) {
    return 'Choose date: $date';
  }

  @override
  String get dayReviewEntries => 'Entries';

  @override
  String dayReviewEntryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries',
      one: '$count entry',
    );
    return '$_temp0';
  }

  @override
  String get dayReviewEmptyTitle => 'No entries on this day';

  @override
  String get dayReviewEmptyText =>
      'Entries are not added every day. Open a neighboring day or pick a date in the calendar.';

  @override
  String get dayReviewReadError => 'Could not read this day. Please try again.';

  @override
  String get dayReviewScales => 'Scales';

  @override
  String get dayReviewNoActiveScales => 'No active scales in the catalog.';

  @override
  String get dayReviewScaleSaveError => 'Could not save the scale selection.';

  @override
  String get dayReviewChartTitle => 'Ratings through the day';

  @override
  String get dayReviewChartHint =>
      'Points are entries at their time. Missing ratings are not zero.';

  @override
  String get dayReviewChartNoScales =>
      'Select at least one scale to build the chart and summary.';

  @override
  String get dayReviewChartNoTimed => 'No ratings with an exact time to plot.';

  @override
  String dayReviewChartSemantics(String scales, String date) {
    return '$scales for $date: ratings from 0 to 10 through the day';
  }

  @override
  String get dayReviewComparisonTitle => 'Scales summary';

  @override
  String get dayReviewScaleHeader => 'Scale';

  @override
  String get dayReviewMinimum => 'Min';

  @override
  String get dayReviewMean => 'Mean';

  @override
  String get dayReviewMaximum => 'Max';

  @override
  String get dayReviewRange => 'Range';

  @override
  String get dayReviewDeltaHint =>
      'Δ is the change: last rating minus first. With one rating, range and Δ are “—”; with inexact times Δ is “—”.';

  @override
  String get dayReviewAmbiguousDelta => '— (inexact time)';

  @override
  String get dayReviewTimelineTitle => 'Timeline';

  @override
  String get dayReviewApproximateTime => 'Approximate time';

  @override
  String get dayReviewUnknownTime => 'Time unknown';

  @override
  String get dayReviewPeriodMorning => 'Morning';

  @override
  String get dayReviewPeriodDay => 'Day';

  @override
  String get dayReviewPeriodEvening => 'Evening';

  @override
  String get dayReviewNoSelectedScores => 'No ratings on the selected scales';

  @override
  String get dayReviewOpenEntry => 'Open entry';

  @override
  String get dayReviewChooseEntry => 'Choose entry';

  @override
  String get dayReviewEntryMissingTitle => 'Entry unavailable';

  @override
  String get dayReviewEntryMissingText =>
      'This entry is no longer available. Return to the day to see current entries.';
}
