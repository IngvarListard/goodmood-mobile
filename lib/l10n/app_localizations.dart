import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'GoodMood'**
  String get appTitle;

  /// No description provided for @history.
  ///
  /// In en, this message translates to:
  /// **'Diary'**
  String get history;

  /// No description provided for @newEntry.
  ///
  /// In en, this message translates to:
  /// **'New entry'**
  String get newEntry;

  /// No description provided for @editEntry.
  ///
  /// In en, this message translates to:
  /// **'Edit entry'**
  String get editEntry;

  /// No description provided for @empty.
  ///
  /// In en, this message translates to:
  /// **'No entries yet.'**
  String get empty;

  /// No description provided for @date.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get date;

  /// No description provided for @eventTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get eventTime;

  /// No description provided for @eventNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get eventNow;

  /// No description provided for @pastTimeRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a time for a past date.'**
  String get pastTimeRequired;

  /// No description provided for @futureTime.
  ///
  /// In en, this message translates to:
  /// **'Choose a time no later than the current minute.'**
  String get futureTime;

  /// No description provided for @eventMorning.
  ///
  /// In en, this message translates to:
  /// **'Morning · ≈09:00'**
  String get eventMorning;

  /// No description provided for @eventDay.
  ///
  /// In en, this message translates to:
  /// **'Day · ≈14:00'**
  String get eventDay;

  /// No description provided for @eventEvening.
  ///
  /// In en, this message translates to:
  /// **'Evening · ≈20:00'**
  String get eventEvening;

  /// No description provided for @mood.
  ///
  /// In en, this message translates to:
  /// **'Mood'**
  String get mood;

  /// No description provided for @energy.
  ///
  /// In en, this message translates to:
  /// **'Energy'**
  String get energy;

  /// No description provided for @anxiety.
  ///
  /// In en, this message translates to:
  /// **'Anxiety'**
  String get anxiety;

  /// No description provided for @focus.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get focus;

  /// No description provided for @aggression.
  ///
  /// In en, this message translates to:
  /// **'Aggression'**
  String get aggression;

  /// No description provided for @sleep.
  ///
  /// In en, this message translates to:
  /// **'Sleep'**
  String get sleep;

  /// No description provided for @sleepDuration.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String sleepDuration(int hours, int minutes);

  /// No description provided for @hours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get hours;

  /// No description provided for @minutes.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get minutes;

  /// No description provided for @note.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get note;

  /// No description provided for @entryNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get entryNext;

  /// No description provided for @activityTitle.
  ///
  /// In en, this message translates to:
  /// **'Activities'**
  String get activityTitle;

  /// No description provided for @activitySearch.
  ///
  /// In en, this message translates to:
  /// **'Search by name'**
  String get activitySearch;

  /// No description provided for @activityClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get activityClearSearch;

  /// No description provided for @activitySave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get activitySave;

  /// No description provided for @activitySelected.
  ///
  /// In en, this message translates to:
  /// **'selected'**
  String get activitySelected;

  /// No description provided for @activitySelectionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String activitySelectionCount(int count);

  /// No description provided for @activityReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load activities.'**
  String get activityReadError;

  /// No description provided for @activityEmpty.
  ///
  /// In en, this message translates to:
  /// **'No activities yet.'**
  String get activityEmpty;

  /// No description provided for @activityNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching activities.'**
  String get activityNoResults;

  /// No description provided for @activityGroupMovement.
  ///
  /// In en, this message translates to:
  /// **'Movement'**
  String get activityGroupMovement;

  /// No description provided for @activityGroupSocial.
  ///
  /// In en, this message translates to:
  /// **'Social'**
  String get activityGroupSocial;

  /// No description provided for @activityGroupTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get activityGroupTasks;

  /// No description provided for @activityGroupRest.
  ///
  /// In en, this message translates to:
  /// **'Rest'**
  String get activityGroupRest;

  /// No description provided for @activityWalk.
  ///
  /// In en, this message translates to:
  /// **'Walk'**
  String get activityWalk;

  /// No description provided for @activityGym.
  ///
  /// In en, this message translates to:
  /// **'Workout'**
  String get activityGym;

  /// No description provided for @activityBike.
  ///
  /// In en, this message translates to:
  /// **'Cycling'**
  String get activityBike;

  /// No description provided for @activityFamily.
  ///
  /// In en, this message translates to:
  /// **'Family'**
  String get activityFamily;

  /// No description provided for @activityFriends.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get activityFriends;

  /// No description provided for @activityMeet.
  ///
  /// In en, this message translates to:
  /// **'Meetup'**
  String get activityMeet;

  /// No description provided for @activityWork.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get activityWork;

  /// No description provided for @activityStudy.
  ///
  /// In en, this message translates to:
  /// **'Study'**
  String get activityStudy;

  /// No description provided for @activityHome.
  ///
  /// In en, this message translates to:
  /// **'Housework'**
  String get activityHome;

  /// No description provided for @activityRead.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get activityRead;

  /// No description provided for @activityMovie.
  ///
  /// In en, this message translates to:
  /// **'Movie or series'**
  String get activityMovie;

  /// No description provided for @activityGames.
  ///
  /// In en, this message translates to:
  /// **'Games'**
  String get activityGames;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get saveChanges;

  /// No description provided for @requiredScore.
  ///
  /// In en, this message translates to:
  /// **'Choose a number from 0 to 10'**
  String get requiredScore;

  /// No description provided for @optionalScore.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from 0 to 10 or leave empty'**
  String get optionalScore;

  /// No description provided for @invalidSleep.
  ///
  /// In en, this message translates to:
  /// **'Enter 0–24 hours and 0–59 minutes, up to 24 hours total'**
  String get invalidSleep;

  /// No description provided for @saveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save. Your input is still here. Please try again.'**
  String get saveError;

  /// No description provided for @historyError.
  ///
  /// In en, this message translates to:
  /// **'Could not open or read the diary. Your data was not deleted.'**
  String get historyError;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @discardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard this entry?'**
  String get discardTitle;

  /// No description provided for @discardMessage.
  ///
  /// In en, this message translates to:
  /// **'Your unsaved input will be lost.'**
  String get discardMessage;

  /// No description provided for @keepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get keepEditing;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @added.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get added;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @loadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMore;

  /// No description provided for @detail.
  ///
  /// In en, this message translates to:
  /// **'Entry'**
  String get detail;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @futureDate.
  ///
  /// In en, this message translates to:
  /// **'Choose today or a past date.'**
  String get futureDate;

  /// No description provided for @saveUnknown.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm whether the entry was saved. Check history before leaving this form. Saving again is disabled.'**
  String get saveUnknown;

  /// No description provided for @scoreUnset.
  ///
  /// In en, this message translates to:
  /// **'Not selected'**
  String get scoreUnset;

  /// No description provided for @checkHistory.
  ///
  /// In en, this message translates to:
  /// **'Check history'**
  String get checkHistory;

  /// No description provided for @historySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your entries, at your own pace'**
  String get historySubtitle;

  /// No description provided for @formTitle.
  ///
  /// In en, this message translates to:
  /// **'How are you right now?'**
  String get formTitle;

  /// No description provided for @formSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add ratings from 0 to 10, or leave them blank.'**
  String get formSubtitle;

  /// No description provided for @noteHint.
  ///
  /// In en, this message translates to:
  /// **'What would you like to remember?'**
  String get noteHint;

  /// No description provided for @trash.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get trash;

  /// No description provided for @trashEmpty.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty.'**
  String get trashEmpty;

  /// No description provided for @trashCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 entry} other{{count} entries}}'**
  String trashCount(int count);

  /// No description provided for @trashError.
  ///
  /// In en, this message translates to:
  /// **'Could not read trash. Please try again.'**
  String get trashError;

  /// No description provided for @cleanupError.
  ///
  /// In en, this message translates to:
  /// **'Could not clean expired trash. Please try again later.'**
  String get cleanupError;

  /// No description provided for @deleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Move entry to trash?'**
  String get deleteTitle;

  /// No description provided for @deleteMessage.
  ///
  /// In en, this message translates to:
  /// **'You can restore this entry for 30 days (720 hours). After that it is permanently deleted. Existing external copies are not deleted.'**
  String get deleteMessage;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @moveToTrash.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get moveToTrash;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @mutationError.
  ///
  /// In en, this message translates to:
  /// **'Could not confirm the change. Please check the diary and trash.'**
  String get mutationError;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @russian.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get russian;

  /// No description provided for @english.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get english;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @preferencesReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read settings.'**
  String get preferencesReadError;

  /// No description provided for @preferencesWriteError.
  ///
  /// In en, this message translates to:
  /// **'Could not save settings. The previous selection is still active.'**
  String get preferencesWriteError;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @reminderMorning.
  ///
  /// In en, this message translates to:
  /// **'Morning'**
  String get reminderMorning;

  /// No description provided for @reminderDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get reminderDay;

  /// No description provided for @reminderEvening.
  ///
  /// In en, this message translates to:
  /// **'Evening'**
  String get reminderEvening;

  /// No description provided for @reminderChooseTime.
  ///
  /// In en, this message translates to:
  /// **'Choose time'**
  String get reminderChooseTime;

  /// No description provided for @reminderUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Notifications are unavailable. Check notification permission and settings.'**
  String get reminderUnavailable;

  /// No description provided for @reminderError.
  ///
  /// In en, this message translates to:
  /// **'Could not load or change reminders. Please try again.'**
  String get reminderError;

  /// No description provided for @summary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get summary;

  /// No description provided for @summaryPreview.
  ///
  /// In en, this message translates to:
  /// **'State · 7 days'**
  String get summaryPreview;

  /// No description provided for @summaryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No data for the selected measures.'**
  String get summaryEmpty;

  /// No description provided for @summarySelect.
  ///
  /// In en, this message translates to:
  /// **'Select a measure to see your summary.'**
  String get summarySelect;

  /// No description provided for @summaryError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the summary.'**
  String get summaryError;

  /// No description provided for @summaryAverage.
  ///
  /// In en, this message translates to:
  /// **'Averages'**
  String get summaryAverage;

  /// No description provided for @summaryDays.
  ///
  /// In en, this message translates to:
  /// **'By day'**
  String get summaryDays;

  /// No description provided for @summaryNoData.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get summaryNoData;

  /// No description provided for @summarySleep.
  ///
  /// In en, this message translates to:
  /// **'Sleep'**
  String get summarySleep;

  /// No description provided for @summarySleepDuration.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String summarySleepDuration(int hours, String minutes);

  /// No description provided for @summarySleepMixedLegend.
  ///
  /// In en, this message translates to:
  /// **'Lines show scores; bars show sleep in hours. A dash at zero means 0 h.'**
  String get summarySleepMixedLegend;

  /// No description provided for @summarySleepOnlyLegend.
  ///
  /// In en, this message translates to:
  /// **'Sleep in hours. A dash at zero means 0 h.'**
  String get summarySleepOnlyLegend;

  /// No description provided for @summaryAxisRange.
  ///
  /// In en, this message translates to:
  /// **'Axis: 0–{maximum}.'**
  String summaryAxisRange(int maximum);

  /// No description provided for @summarySelectedDay.
  ///
  /// In en, this message translates to:
  /// **'Selected day: {date}'**
  String summarySelectedDay(String date);

  /// No description provided for @summaryWindow.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 day} other{{count} days}}'**
  String summaryWindow(int count);

  /// No description provided for @summaryMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get summaryMore;

  /// No description provided for @summaryToday.
  ///
  /// In en, this message translates to:
  /// **'Back to today'**
  String get summaryToday;

  /// No description provided for @summaryPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous window'**
  String get summaryPrevious;

  /// No description provided for @summaryNext.
  ///
  /// In en, this message translates to:
  /// **'Next window'**
  String get summaryNext;

  /// No description provided for @summaryEndDate.
  ///
  /// In en, this message translates to:
  /// **'End date'**
  String get summaryEndDate;

  /// No description provided for @summaryDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get summaryDuration;

  /// No description provided for @summaryDurationHint.
  ///
  /// In en, this message translates to:
  /// **'The end date will not change.'**
  String get summaryDurationHint;

  /// No description provided for @summaryCustomDays.
  ///
  /// In en, this message translates to:
  /// **'Custom duration (days)'**
  String get summaryCustomDays;

  /// No description provided for @summaryCustomHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number of at least 1.'**
  String get summaryCustomHint;

  /// No description provided for @summaryDurationOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'This duration starts before the earliest supported date.'**
  String get summaryDurationOutOfRange;

  /// No description provided for @summaryApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get summaryApply;

  /// No description provided for @summaryRangePreview.
  ///
  /// In en, this message translates to:
  /// **'On the chart: {range}'**
  String summaryRangePreview(String range);

  /// No description provided for @insightsTitle.
  ///
  /// In en, this message translates to:
  /// **'Insights'**
  String get insightsTitle;

  /// No description provided for @feedTitle.
  ///
  /// In en, this message translates to:
  /// **'Feed'**
  String get feedTitle;

  /// No description provided for @stateLabel.
  ///
  /// In en, this message translates to:
  /// **'State label (optional)'**
  String get stateLabel;

  /// No description provided for @stateNone.
  ///
  /// In en, this message translates to:
  /// **'No label'**
  String get stateNone;

  /// No description provided for @stateMixed.
  ///
  /// In en, this message translates to:
  /// **'Mixed'**
  String get stateMixed;

  /// No description provided for @stateAnxiety.
  ///
  /// In en, this message translates to:
  /// **'Anxiety'**
  String get stateAnxiety;

  /// No description provided for @stateUplift.
  ///
  /// In en, this message translates to:
  /// **'Uplift'**
  String get stateUplift;

  /// No description provided for @stateLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get stateLow;

  /// No description provided for @stateNeutral.
  ///
  /// In en, this message translates to:
  /// **'Neutral'**
  String get stateNeutral;

  /// No description provided for @stateSteady.
  ///
  /// In en, this message translates to:
  /// **'Steady'**
  String get stateSteady;

  /// No description provided for @reminderInsight.
  ///
  /// In en, this message translates to:
  /// **'Insight'**
  String get reminderInsight;

  /// No description provided for @portabilityData.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get portabilityData;

  /// No description provided for @portabilityImport.
  ///
  /// In en, this message translates to:
  /// **'Import legacy file'**
  String get portabilityImport;

  /// No description provided for @portabilityArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get portabilityArchive;

  /// No description provided for @portabilityChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose encrypted file'**
  String get portabilityChoose;

  /// No description provided for @portabilityPassword.
  ///
  /// In en, this message translates to:
  /// **'Transfer password'**
  String get portabilityPassword;

  /// No description provided for @portabilityOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get portabilityOpen;

  /// No description provided for @portabilityWarning.
  ///
  /// In en, this message translates to:
  /// **'The old system may not record prior deletions. Importing can restore data deleted there. Continue only if you accept this risk.'**
  String get portabilityWarning;

  /// No description provided for @portabilityConsent.
  ///
  /// In en, this message translates to:
  /// **'I understand and accept this risk'**
  String get portabilityConsent;

  /// No description provided for @portabilityConfirm.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get portabilityConfirm;

  /// No description provided for @portabilityDone.
  ///
  /// In en, this message translates to:
  /// **'Import completed.'**
  String get portabilityDone;

  /// No description provided for @portabilityError.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the operation. Check the diary and archive before retrying.'**
  String get portabilityError;

  /// No description provided for @portabilityInvalidData.
  ///
  /// In en, this message translates to:
  /// **'Import stopped: the file has invalid or unrecognized data. Nothing was imported.'**
  String get portabilityInvalidData;

  /// No description provided for @portabilityTransferAuth.
  ///
  /// In en, this message translates to:
  /// **'The password is incorrect or the file is damaged. Nothing was imported.'**
  String get portabilityTransferAuth;

  /// No description provided for @portabilityTransferVersion.
  ///
  /// In en, this message translates to:
  /// **'This transfer format version is not supported. Nothing was imported.'**
  String get portabilityTransferVersion;

  /// No description provided for @portabilityConflict.
  ///
  /// In en, this message translates to:
  /// **'Import blocked: an item in the source has changed.'**
  String get portabilityConflict;

  /// No description provided for @portabilityDeletedConflict.
  ///
  /// In en, this message translates to:
  /// **'Import blocked: an item was deleted on this device.'**
  String get portabilityDeletedConflict;

  /// No description provided for @portabilityTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The file or a text field exceeds the supported size. Nothing was imported.'**
  String get portabilityTooLarge;

  /// No description provided for @portabilityAuthError.
  ///
  /// In en, this message translates to:
  /// **'Device authentication is required or has expired. Unlock the device and try again.'**
  String get portabilityAuthError;

  /// No description provided for @portabilitySkipped.
  ///
  /// In en, this message translates to:
  /// **'Already imported'**
  String get portabilitySkipped;

  /// No description provided for @portabilityLocked.
  ///
  /// In en, this message translates to:
  /// **'Archive is locked. Authenticate with your device to open it.'**
  String get portabilityLocked;

  /// No description provided for @portabilityUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock archive'**
  String get portabilityUnlock;

  /// No description provided for @portabilityEmpty.
  ///
  /// In en, this message translates to:
  /// **'No archived items.'**
  String get portabilityEmpty;

  /// No description provided for @portabilityNull.
  ///
  /// In en, this message translates to:
  /// **'Not provided'**
  String get portabilityNull;

  /// No description provided for @portabilityUnresolved.
  ///
  /// In en, this message translates to:
  /// **'Source link unavailable'**
  String get portabilityUnresolved;

  /// No description provided for @portabilityDeleted.
  ///
  /// In en, this message translates to:
  /// **'Linked entry deleted'**
  String get portabilityDeleted;

  /// No description provided for @portabilityExcluded.
  ///
  /// In en, this message translates to:
  /// **'Unowned rows excluded'**
  String get portabilityExcluded;

  /// No description provided for @portabilityNegative.
  ///
  /// In en, this message translates to:
  /// **'Negative sleep values'**
  String get portabilityNegative;

  /// No description provided for @portabilityRows.
  ///
  /// In en, this message translates to:
  /// **'Rows'**
  String get portabilityRows;

  /// No description provided for @portabilityClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get portabilityClose;

  /// No description provided for @portabilityMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get portabilityMore;

  /// No description provided for @portabilityYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get portabilityYes;

  /// No description provided for @portabilityNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get portabilityNo;

  /// No description provided for @backupCreate.
  ///
  /// In en, this message translates to:
  /// **'Create backup'**
  String get backupCreate;

  /// No description provided for @backupRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore backup'**
  String get backupRestore;

  /// No description provided for @backupChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose and check backup file'**
  String get backupChoose;

  /// No description provided for @backupCleartextWarning.
  ///
  /// In en, this message translates to:
  /// **'This backup is not encrypted or password-protected. Anyone with the file can read your notes and archive, personal group, activity and scale names, activity choices, and scale ratings. Store it somewhere safe.'**
  String get backupCleartextWarning;

  /// No description provided for @backupSave.
  ///
  /// In en, this message translates to:
  /// **'Save backup'**
  String get backupSave;

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved.'**
  String get backupSaved;

  /// No description provided for @backupSummary.
  ///
  /// In en, this message translates to:
  /// **'Backup contents'**
  String get backupSummary;

  /// No description provided for @backupEntries.
  ///
  /// In en, this message translates to:
  /// **'Diary entries'**
  String get backupEntries;

  /// No description provided for @backupTrash.
  ///
  /// In en, this message translates to:
  /// **'Entries in trash'**
  String get backupTrash;

  /// No description provided for @backupInsights.
  ///
  /// In en, this message translates to:
  /// **'Insights'**
  String get backupInsights;

  /// No description provided for @backupPeriods.
  ///
  /// In en, this message translates to:
  /// **'Periods'**
  String get backupPeriods;

  /// No description provided for @backupArchive.
  ///
  /// In en, this message translates to:
  /// **'Archived items'**
  String get backupArchive;

  /// No description provided for @backupSafety.
  ///
  /// In en, this message translates to:
  /// **'Your current data needs a separate safety copy before replacement. Choose a different file; do not overwrite the backup to restore.'**
  String get backupSafety;

  /// No description provided for @backupSafetySave.
  ///
  /// In en, this message translates to:
  /// **'Save and verify safety copy'**
  String get backupSafetySave;

  /// No description provided for @backupSafetyReady.
  ///
  /// In en, this message translates to:
  /// **'Safety copy saved and verified.'**
  String get backupSafetyReady;

  /// No description provided for @backupConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace all current data?'**
  String get backupConfirmTitle;

  /// No description provided for @backupConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This replaces the current data rather than merging it. Earlier deletion history may be unknown, including on a clean installation, so previously deleted data could return. Reminders will be turned off.'**
  String get backupConfirmMessage;

  /// No description provided for @backupReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace data'**
  String get backupReplace;

  /// No description provided for @backupRestored.
  ///
  /// In en, this message translates to:
  /// **'Backup restored.'**
  String get backupRestored;

  /// No description provided for @backupReconcileWarning.
  ///
  /// In en, this message translates to:
  /// **'Data was restored, but reminders could not be reconciled. Check system notifications and reminder settings.'**
  String get backupReconcileWarning;

  /// No description provided for @backupInvalid.
  ///
  /// In en, this message translates to:
  /// **'The backup is invalid. No data was changed.'**
  String get backupInvalid;

  /// No description provided for @backupVersion.
  ///
  /// In en, this message translates to:
  /// **'This backup format version is not supported. No data was changed.'**
  String get backupVersion;

  /// No description provided for @backupSize.
  ///
  /// In en, this message translates to:
  /// **'The backup exceeds the supported size. No data was changed.'**
  String get backupSize;

  /// No description provided for @backupDeleted.
  ///
  /// In en, this message translates to:
  /// **'Restore blocked: this backup conflicts with a deletion on this device. No data was changed.'**
  String get backupDeleted;

  /// No description provided for @backupChanged.
  ///
  /// In en, this message translates to:
  /// **'Current data changed since the safety copy. Check the backup again and create a new safety copy.'**
  String get backupChanged;

  /// No description provided for @backupAuth.
  ///
  /// In en, this message translates to:
  /// **'Device authentication is required or was cancelled. No data was changed.'**
  String get backupAuth;

  /// No description provided for @backupFailure.
  ///
  /// In en, this message translates to:
  /// **'The operation could not be completed. No data was changed.'**
  String get backupFailure;

  /// No description provided for @backupVerifyFailed.
  ///
  /// In en, this message translates to:
  /// **'The safety copy could not be verified. No data was changed.'**
  String get backupVerifyFailed;

  /// No description provided for @backupDestination.
  ///
  /// In en, this message translates to:
  /// **'Choose a new, separate file. The selected destination already exists or is the source backup. No data was changed.'**
  String get backupDestination;

  /// No description provided for @backupIo.
  ///
  /// In en, this message translates to:
  /// **'The selected file could not be read or written. No data was changed.'**
  String get backupIo;

  /// No description provided for @backupArchiveError.
  ///
  /// In en, this message translates to:
  /// **'The protected archive key is unavailable or the archive could not be opened. No data was changed.'**
  String get backupArchiveError;

  /// No description provided for @activityEditorNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New activity'**
  String get activityEditorNewTitle;

  /// No description provided for @activityEditorEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit activity'**
  String get activityEditorEditTitle;

  /// No description provided for @activityEditorStep.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of 3'**
  String activityEditorStep(int step);

  /// No description provided for @activityEditorNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get activityEditorNameLabel;

  /// No description provided for @activityEditorNameHint.
  ///
  /// In en, this message translates to:
  /// **'What is the activity called?'**
  String get activityEditorNameHint;

  /// No description provided for @activityEditorNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an activity name.'**
  String get activityEditorNameRequired;

  /// No description provided for @activityEditorNameTaken.
  ///
  /// In en, this message translates to:
  /// **'This activity already exists (possibly in the archive).'**
  String get activityEditorNameTaken;

  /// No description provided for @activityEditorGroupLabel.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get activityEditorGroupLabel;

  /// No description provided for @activityEditorGroupHint.
  ///
  /// In en, this message translates to:
  /// **'Choose an existing group or create a new one.'**
  String get activityEditorGroupHint;

  /// No description provided for @activityEditorGroupRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a group.'**
  String get activityEditorGroupRequired;

  /// No description provided for @activityEditorNewGroup.
  ///
  /// In en, this message translates to:
  /// **'New group…'**
  String get activityEditorNewGroup;

  /// No description provided for @activityEditorGroupNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name for the new group.'**
  String get activityEditorGroupNameRequired;

  /// No description provided for @activityEditorGroupNameTaken.
  ///
  /// In en, this message translates to:
  /// **'This group already exists — choose it from the list.'**
  String get activityEditorGroupNameTaken;

  /// No description provided for @activityEditorGroupNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get activityEditorGroupNewTitle;

  /// No description provided for @activityEditorGroupRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get activityEditorGroupRenameTitle;

  /// No description provided for @activityEditorGroupNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get activityEditorGroupNameLabel;

  /// No description provided for @activityEditorIconLabel.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get activityEditorIconLabel;

  /// No description provided for @activityEditorIconHint.
  ///
  /// In en, this message translates to:
  /// **'A built-in icon or an emoji from the keyboard.'**
  String get activityEditorIconHint;

  /// No description provided for @activityEditorIconSearch.
  ///
  /// In en, this message translates to:
  /// **'Search icons'**
  String get activityEditorIconSearch;

  /// No description provided for @activityEditorIconSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching icons.'**
  String get activityEditorIconSearchEmpty;

  /// No description provided for @activityEditorEmojiLabel.
  ///
  /// In en, this message translates to:
  /// **'Or your own emoji:'**
  String get activityEditorEmojiLabel;

  /// No description provided for @activityEditorEmojiHint.
  ///
  /// In en, this message translates to:
  /// **'Paste an emoji 🙂'**
  String get activityEditorEmojiHint;

  /// No description provided for @activityEditorEmojiInvalid.
  ///
  /// In en, this message translates to:
  /// **'An emoji is required here — paste one from the keyboard or clear the field.'**
  String get activityEditorEmojiInvalid;

  /// No description provided for @activityEditorNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get activityEditorNext;

  /// No description provided for @activityEditorSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get activityEditorSave;

  /// No description provided for @activityEditorCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get activityEditorCancel;

  /// No description provided for @activityEditorWriteError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the activity. No data was changed.'**
  String get activityEditorWriteError;

  /// No description provided for @catalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage activities'**
  String get catalogTitle;

  /// No description provided for @catalogActiveTab.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get catalogActiveTab;

  /// No description provided for @catalogArchiveTab.
  ///
  /// In en, this message translates to:
  /// **'Archive ({count})'**
  String catalogArchiveTab(int count);

  /// No description provided for @catalogAdd.
  ///
  /// In en, this message translates to:
  /// **'Add activity'**
  String get catalogAdd;

  /// No description provided for @catalogActivityAdded.
  ///
  /// In en, this message translates to:
  /// **'Activity added to your selection.'**
  String get catalogActivityAdded;

  /// No description provided for @catalogUsed.
  ///
  /// In en, this message translates to:
  /// **'Used'**
  String get catalogUsed;

  /// No description provided for @catalogUnused.
  ///
  /// In en, this message translates to:
  /// **'Not used'**
  String get catalogUnused;

  /// No description provided for @catalogInEntry.
  ///
  /// In en, this message translates to:
  /// **'In entry'**
  String get catalogInEntry;

  /// No description provided for @catalogGroupLabel.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get catalogGroupLabel;

  /// No description provided for @catalogGroupEmpty.
  ///
  /// In en, this message translates to:
  /// **'The group is empty — you can delete it.'**
  String get catalogGroupEmpty;

  /// No description provided for @catalogArchiveHint.
  ///
  /// In en, this message translates to:
  /// **'Archived activities are hidden from the new selection, while past entries keep them.'**
  String get catalogArchiveHint;

  /// No description provided for @catalogArchiveEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive is empty'**
  String get catalogArchiveEmptyTitle;

  /// No description provided for @catalogArchiveEmptyText.
  ///
  /// In en, this message translates to:
  /// **'Activities you archive will appear here.'**
  String get catalogArchiveEmptyText;

  /// No description provided for @catalogMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get catalogMoveUp;

  /// No description provided for @catalogMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get catalogMoveDown;

  /// No description provided for @catalogRenameTooltip.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get catalogRenameTooltip;

  /// No description provided for @catalogChangeIconTooltip.
  ///
  /// In en, this message translates to:
  /// **'Change icon'**
  String get catalogChangeIconTooltip;

  /// No description provided for @catalogMoveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Move to another group'**
  String get catalogMoveTooltip;

  /// No description provided for @catalogRenameGroupTooltip.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get catalogRenameGroupTooltip;

  /// No description provided for @catalogDeleteGroupTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get catalogDeleteGroupTooltip;

  /// No description provided for @catalogArchiveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get catalogArchiveTooltip;

  /// No description provided for @catalogRestoreTooltip.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get catalogRestoreTooltip;

  /// No description provided for @catalogDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get catalogDeleteTooltip;

  /// No description provided for @catalogArchiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive \"{name}\"?'**
  String catalogArchiveTitle(String name);

  /// No description provided for @catalogArchiveText.
  ///
  /// In en, this message translates to:
  /// **'The activity disappears from the new selection, but entries that use it are kept. You can restore it from the archive.'**
  String get catalogArchiveText;

  /// No description provided for @catalogDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String catalogDeleteTitle(String name);

  /// No description provided for @catalogDeleteUnusedText.
  ///
  /// In en, this message translates to:
  /// **'The activity is not used in any entry, so it can be deleted permanently.'**
  String get catalogDeleteUnusedText;

  /// No description provided for @catalogDeleteUsedTitle.
  ///
  /// In en, this message translates to:
  /// **'Cannot delete \"{name}\"'**
  String catalogDeleteUsedTitle(String name);

  /// No description provided for @catalogDeleteUsedText.
  ///
  /// In en, this message translates to:
  /// **'This activity is used in diary entries, including entries in the trash until they are purged. Deleting it would break those entries, so only archiving is available.'**
  String get catalogDeleteUsedText;

  /// No description provided for @catalogUnderstood.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get catalogUnderstood;

  /// No description provided for @catalogDeleteGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete group \"{name}\"?'**
  String catalogDeleteGroupTitle(String name);

  /// No description provided for @catalogDeleteGroupText.
  ///
  /// In en, this message translates to:
  /// **'The group has no activities, so it can be deleted.'**
  String get catalogDeleteGroupText;

  /// No description provided for @catalogGroupNotEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Group \"{name}\" is not empty'**
  String catalogGroupNotEmptyTitle(String name);

  /// No description provided for @catalogGroupNotEmptyText.
  ///
  /// In en, this message translates to:
  /// **'Active activities: {active}, archived: {archived}. Move the active ones to another group and restore the archived ones first.'**
  String catalogGroupNotEmptyText(int active, int archived);

  /// No description provided for @catalogWriteErrorActivityInUse.
  ///
  /// In en, this message translates to:
  /// **'The activity is used in an entry, so it cannot be deleted.'**
  String get catalogWriteErrorActivityInUse;

  /// No description provided for @catalogWriteErrorGroupNotEmpty.
  ///
  /// In en, this message translates to:
  /// **'The group still has activities, so it cannot be deleted.'**
  String get catalogWriteErrorGroupNotEmpty;

  /// No description provided for @catalogWriteError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the change. No data was changed.'**
  String get catalogWriteError;

  /// No description provided for @activityArchivedBadge.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get activityArchivedBadge;

  /// No description provided for @entryActivitiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Activities ({count})'**
  String entryActivitiesTitle(int count);

  /// No description provided for @entryActivitiesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No activities.'**
  String get entryActivitiesEmpty;

  /// No description provided for @entryActivitiesArchivedHint.
  ///
  /// In en, this message translates to:
  /// **'Archived activities stay in this entry. You can keep or remove them when editing.'**
  String get entryActivitiesArchivedHint;

  /// No description provided for @entryEditActivities.
  ///
  /// In en, this message translates to:
  /// **'Edit activities'**
  String get entryEditActivities;

  /// No description provided for @entryActivitiesOverflow.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{+1} other{+{count}}}'**
  String entryActivitiesOverflow(int count);

  /// No description provided for @scaleCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'Diary scales'**
  String get scaleCatalogTitle;

  /// No description provided for @scaleCatalogSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose which scales to use, their order and appearance.'**
  String get scaleCatalogSubtitle;

  /// No description provided for @scaleActiveTab.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get scaleActiveTab;

  /// No description provided for @scaleDisabledTab.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get scaleDisabledTab;

  /// No description provided for @scaleAdd.
  ///
  /// In en, this message translates to:
  /// **'Add scale'**
  String get scaleAdd;

  /// No description provided for @scaleOrderHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the handle or tap it to move a scale.'**
  String get scaleOrderHint;

  /// No description provided for @scaleOrderHandle.
  ///
  /// In en, this message translates to:
  /// **'Change scale order'**
  String get scaleOrderHandle;

  /// No description provided for @scaleMoved.
  ///
  /// In en, this message translates to:
  /// **'Position {position} of {total}.'**
  String scaleMoved(int position, int total);

  /// No description provided for @scaleDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Disabled scales are hidden in new entries. Saved ratings are kept.'**
  String get scaleDisabledHint;

  /// No description provided for @scaleNoActive.
  ///
  /// In en, this message translates to:
  /// **'No active scales'**
  String get scaleNoActive;

  /// No description provided for @scaleNoActiveHint.
  ///
  /// In en, this message translates to:
  /// **'Add a scale or restore a disabled one.'**
  String get scaleNoActiveHint;

  /// No description provided for @scaleNoDisabled.
  ///
  /// In en, this message translates to:
  /// **'No disabled scales'**
  String get scaleNoDisabled;

  /// No description provided for @scaleNoDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Scales you disable will appear here.'**
  String get scaleNoDisabledHint;

  /// No description provided for @scaleRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get scaleRestore;

  /// No description provided for @scaleReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load scales.'**
  String get scaleReadError;

  /// No description provided for @scaleWriteError.
  ///
  /// In en, this message translates to:
  /// **'Could not save scale changes. Please try again.'**
  String get scaleWriteError;

  /// No description provided for @scaleNew.
  ///
  /// In en, this message translates to:
  /// **'New scale'**
  String get scaleNew;

  /// No description provided for @scaleEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit scale'**
  String get scaleEdit;

  /// No description provided for @scaleName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get scaleName;

  /// No description provided for @scaleNameExample.
  ///
  /// In en, this message translates to:
  /// **'For example, Concentration'**
  String get scaleNameExample;

  /// No description provided for @scaleNameError.
  ///
  /// In en, this message translates to:
  /// **'Enter a scale name.'**
  String get scaleNameError;

  /// No description provided for @scaleRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get scaleRequired;

  /// No description provided for @scaleOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get scaleOptional;

  /// No description provided for @scaleRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Required scale'**
  String get scaleRequiredTitle;

  /// No description provided for @scaleRequiredHint.
  ///
  /// In en, this message translates to:
  /// **'A rating is needed to save a new entry.'**
  String get scaleRequiredHint;

  /// No description provided for @scaleColor.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get scaleColor;

  /// No description provided for @scaleMarker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get scaleMarker;

  /// No description provided for @scaleGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get scaleGreen;

  /// No description provided for @scaleBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get scaleBlue;

  /// No description provided for @scalePurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get scalePurple;

  /// No description provided for @scalePink.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get scalePink;

  /// No description provided for @scaleTerracotta.
  ///
  /// In en, this message translates to:
  /// **'Terracotta'**
  String get scaleTerracotta;

  /// No description provided for @scaleOlive.
  ///
  /// In en, this message translates to:
  /// **'Olive'**
  String get scaleOlive;

  /// No description provided for @scaleCurrentColor.
  ///
  /// In en, this message translates to:
  /// **'Current color'**
  String get scaleCurrentColor;

  /// No description provided for @scaleCircle.
  ///
  /// In en, this message translates to:
  /// **'Circle'**
  String get scaleCircle;

  /// No description provided for @scaleTriangle.
  ///
  /// In en, this message translates to:
  /// **'Triangle'**
  String get scaleTriangle;

  /// No description provided for @scaleSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get scaleSquare;

  /// No description provided for @scaleDiamond.
  ///
  /// In en, this message translates to:
  /// **'Diamond'**
  String get scaleDiamond;

  /// No description provided for @scalePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get scalePreview;

  /// No description provided for @scalePreviewName.
  ///
  /// In en, this message translates to:
  /// **'Scale name'**
  String get scalePreviewName;

  /// No description provided for @scaleRange.
  ///
  /// In en, this message translates to:
  /// **'Fixed range: 0–10'**
  String get scaleRange;

  /// No description provided for @scaleContribution.
  ///
  /// In en, this message translates to:
  /// **'Contribution to the summary score'**
  String get scaleContribution;

  /// No description provided for @scaleContributionHint.
  ///
  /// In en, this message translates to:
  /// **'How this scale affects the summary score.'**
  String get scaleContributionHint;

  /// No description provided for @scaleDirect.
  ///
  /// In en, this message translates to:
  /// **'Higher is better'**
  String get scaleDirect;

  /// No description provided for @scaleDirectHint.
  ///
  /// In en, this message translates to:
  /// **'0 → 0, 10 → 10 in the formula.'**
  String get scaleDirectHint;

  /// No description provided for @scaleReverse.
  ///
  /// In en, this message translates to:
  /// **'Lower is better'**
  String get scaleReverse;

  /// No description provided for @scaleReverseHint.
  ///
  /// In en, this message translates to:
  /// **'0 → 10, 10 → 0 in the formula.'**
  String get scaleReverseHint;

  /// No description provided for @scaleNoContribution.
  ///
  /// In en, this message translates to:
  /// **'Do not include'**
  String get scaleNoContribution;

  /// No description provided for @scaleNoContributionHint.
  ///
  /// In en, this message translates to:
  /// **'Does not affect the summary score.'**
  String get scaleNoContributionHint;

  /// No description provided for @scaleContributionError.
  ///
  /// In en, this message translates to:
  /// **'Choose how this scale contributes.'**
  String get scaleContributionError;

  /// No description provided for @scaleRecalculate.
  ///
  /// In en, this message translates to:
  /// **'Recalculate past scores?'**
  String get scaleRecalculate;

  /// No description provided for @scaleRecalculateHint.
  ///
  /// In en, this message translates to:
  /// **'This change recalculates summary scores for past entries with this scale. The original ratings from 0 to 10 will not change.'**
  String get scaleRecalculateHint;

  /// No description provided for @scaleRecalculateAction.
  ///
  /// In en, this message translates to:
  /// **'Save and recalculate'**
  String get scaleRecalculateAction;

  /// No description provided for @scaleDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable scale'**
  String get scaleDisable;

  /// No description provided for @scaleDisableTitle.
  ///
  /// In en, this message translates to:
  /// **'Disable this scale?'**
  String get scaleDisableTitle;

  /// No description provided for @scaleDisableHint.
  ///
  /// In en, this message translates to:
  /// **'It will no longer appear in new entries. Saved ratings and their contribution to the summary score are kept.'**
  String get scaleDisableHint;

  /// No description provided for @summaryOverall.
  ///
  /// In en, this message translates to:
  /// **'State'**
  String get summaryOverall;

  /// No description provided for @summaryVisibilityError.
  ///
  /// In en, this message translates to:
  /// **'Could not save series visibility.'**
  String get summaryVisibilityError;

  /// No description provided for @entryRequiredLegend.
  ///
  /// In en, this message translates to:
  /// **'Required scales are marked with *.'**
  String get entryRequiredLegend;

  /// No description provided for @emptyDiaryEntry.
  ///
  /// In en, this message translates to:
  /// **'Add a rating, activity, sleep, or note before saving.'**
  String get emptyDiaryEntry;

  /// No description provided for @entryDisabledScale.
  ///
  /// In en, this message translates to:
  /// **'{name} (disabled)'**
  String entryDisabledScale(String name);

  /// No description provided for @entryScoreCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} scale used} other{{count} scales used}}'**
  String entryScoreCount(int count);

  /// No description provided for @entryScoreRule.
  ///
  /// In en, this message translates to:
  /// **'The score averages the ratings used. Reverse scales count as 10 minus the rating. Missing and excluded ratings do not count.'**
  String get entryScoreRule;

  /// No description provided for @conditionTitle.
  ///
  /// In en, this message translates to:
  /// **'Conditions'**
  String get conditionTitle;

  /// No description provided for @conditionIntro.
  ///
  /// In en, this message translates to:
  /// **'The thought will be suggested when all conditions match the latest entry.'**
  String get conditionIntro;

  /// No description provided for @conditionThoughtPreview.
  ///
  /// In en, this message translates to:
  /// **'Thought'**
  String get conditionThoughtPreview;

  /// No description provided for @conditionEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No conditions yet'**
  String get conditionEmptyTitle;

  /// No description provided for @conditionEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'No conditions yet. If you save now, the thought will have no hint.'**
  String get conditionEmptyHint;

  /// No description provided for @conditionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add condition'**
  String get conditionAdd;

  /// No description provided for @conditionAddScale.
  ///
  /// In en, this message translates to:
  /// **'Add scale'**
  String get conditionAddScale;

  /// No description provided for @conditionCloseScalePicker.
  ///
  /// In en, this message translates to:
  /// **'Close scale picker'**
  String get conditionCloseScalePicker;

  /// No description provided for @conditionAllScalesAdded.
  ///
  /// In en, this message translates to:
  /// **'All scales are already added.'**
  String get conditionAllScalesAdded;

  /// No description provided for @conditionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove condition “{name}”'**
  String conditionRemove(String name);

  /// No description provided for @conditionPresets.
  ///
  /// In en, this message translates to:
  /// **'Presets for “{name}”'**
  String conditionPresets(String name);

  /// No description provided for @conditionRangeText.
  ///
  /// In en, this message translates to:
  /// **'from {from} to {to}'**
  String conditionRangeText(int from, int to);

  /// No description provided for @conditionRangeSemantics.
  ///
  /// In en, this message translates to:
  /// **'“{name}” range from 0 to 10'**
  String conditionRangeSemantics(String name);

  /// No description provided for @conditionSave.
  ///
  /// In en, this message translates to:
  /// **'Save conditions'**
  String get conditionSave;

  /// No description provided for @conditionSaveWithout.
  ///
  /// In en, this message translates to:
  /// **'Save without conditions'**
  String get conditionSaveWithout;

  /// No description provided for @conditionBack.
  ///
  /// In en, this message translates to:
  /// **'Back without saving'**
  String get conditionBack;

  /// No description provided for @conditionSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Ranges from the entry of {date} (±1). This is a snapshot, not a link to the entry.'**
  String conditionSnapshot(String date);

  /// No description provided for @conditionSkippedOne.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is not rated — no condition added.'**
  String conditionSkippedOne(String name);

  /// No description provided for @conditionSkippedMany.
  ///
  /// In en, this message translates to:
  /// **'Not rated: {names} — no conditions added.'**
  String conditionSkippedMany(String names);

  /// No description provided for @conditionUndoSubstitution.
  ///
  /// In en, this message translates to:
  /// **'Restore previous'**
  String get conditionUndoSubstitution;

  /// No description provided for @conditionSourceTitle.
  ///
  /// In en, this message translates to:
  /// **'Use an entry'**
  String get conditionSourceTitle;

  /// No description provided for @conditionSourceNote.
  ///
  /// In en, this message translates to:
  /// **'Entry ratings with a ±1 margin. The thought\'s link will not change.'**
  String get conditionSourceNote;

  /// No description provided for @conditionSourceEmpty.
  ///
  /// In en, this message translates to:
  /// **'No entries yet. Set ranges manually or with presets.'**
  String get conditionSourceEmpty;

  /// No description provided for @conditionLatestEntry.
  ///
  /// In en, this message translates to:
  /// **'From latest entry'**
  String get conditionLatestEntry;

  /// No description provided for @conditionOtherEntry.
  ///
  /// In en, this message translates to:
  /// **'Another entry'**
  String get conditionOtherEntry;

  /// No description provided for @conditionEntriesError.
  ///
  /// In en, this message translates to:
  /// **'Could not read entries. Please try again.'**
  String get conditionEntriesError;

  /// No description provided for @conditionChooseEntry.
  ///
  /// In en, this message translates to:
  /// **'Choose an entry'**
  String get conditionChooseEntry;

  /// No description provided for @conditionNoNote.
  ///
  /// In en, this message translates to:
  /// **'No note'**
  String get conditionNoNote;

  /// No description provided for @conditionLatestBadge.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get conditionLatestBadge;

  /// No description provided for @presetLowNeuter.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get presetLowNeuter;

  /// No description provided for @presetLowFeminine.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get presetLowFeminine;

  /// No description provided for @presetLowMasculine.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get presetLowMasculine;

  /// No description provided for @presetMidNeuter.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get presetMidNeuter;

  /// No description provided for @presetMidFeminine.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get presetMidFeminine;

  /// No description provided for @presetMidMasculine.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get presetMidMasculine;

  /// No description provided for @presetHighNeuter.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get presetHighNeuter;

  /// No description provided for @presetHighFeminine.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get presetHighFeminine;

  /// No description provided for @presetHighMasculine.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get presetHighMasculine;

  /// No description provided for @createMenuTooltip.
  ///
  /// In en, this message translates to:
  /// **'Create entry or insight'**
  String get createMenuTooltip;

  /// No description provided for @createMenuTitle.
  ///
  /// In en, this message translates to:
  /// **'What to add?'**
  String get createMenuTitle;

  /// No description provided for @createMenuHint.
  ///
  /// In en, this message translates to:
  /// **'Choose where to start. Input can be cancelled.'**
  String get createMenuHint;

  /// No description provided for @createMenuEntry.
  ///
  /// In en, this message translates to:
  /// **'Entry'**
  String get createMenuEntry;

  /// No description provided for @createMenuEntrySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Rate mood, energy and anxiety'**
  String get createMenuEntrySubtitle;

  /// No description provided for @createMenuInsight.
  ///
  /// In en, this message translates to:
  /// **'Insight'**
  String get createMenuInsight;

  /// No description provided for @createMenuInsightSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save a thought that will help later'**
  String get createMenuInsightSubtitle;

  /// No description provided for @createMenuClose.
  ///
  /// In en, this message translates to:
  /// **'Close menu'**
  String get createMenuClose;

  /// No description provided for @automaticInsights.
  ///
  /// In en, this message translates to:
  /// **'Show insights automatically'**
  String get automaticInsights;

  /// No description provided for @automaticInsightsDescription.
  ///
  /// In en, this message translates to:
  /// **'Show insight cards in Feed and notifications; + opens the entry form directly when off.'**
  String get automaticInsightsDescription;

  /// No description provided for @backToTop.
  ///
  /// In en, this message translates to:
  /// **'Back to top'**
  String get backToTop;

  /// No description provided for @libraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal insights'**
  String get libraryTitle;

  /// No description provided for @libraryNewThought.
  ///
  /// In en, this message translates to:
  /// **'New thought'**
  String get libraryNewThought;

  /// No description provided for @libraryOpenMatches.
  ///
  /// In en, this message translates to:
  /// **'Matches'**
  String get libraryOpenMatches;

  /// No description provided for @librarySearchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search thoughts'**
  String get librarySearchTooltip;

  /// No description provided for @libraryTrashTooltip.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get libraryTrashTooltip;

  /// No description provided for @libraryTrashBadgeSemantics.
  ///
  /// In en, this message translates to:
  /// **'Trash, thoughts: {count}'**
  String libraryTrashBadgeSemantics(int count);

  /// No description provided for @libraryTabAssigned.
  ///
  /// In en, this message translates to:
  /// **'With cue'**
  String get libraryTabAssigned;

  /// No description provided for @libraryTabUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Without cue'**
  String get libraryTabUnassigned;

  /// No description provided for @libraryAssignedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} thought with cue} other{{count} thoughts with cue}}'**
  String libraryAssignedCount(int count);

  /// No description provided for @libraryUnassignedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} thought without cue} other{{count} thoughts without cue}}'**
  String libraryUnassignedCount(int count);

  /// No description provided for @libraryUpdatedOn.
  ///
  /// In en, this message translates to:
  /// **'Updated {date}'**
  String libraryUpdatedOn(String date);

  /// No description provided for @libraryConditions.
  ///
  /// In en, this message translates to:
  /// **'Conditions'**
  String get libraryConditions;

  /// No description provided for @libraryHelped.
  ///
  /// In en, this message translates to:
  /// **'It helped me'**
  String get libraryHelped;

  /// No description provided for @libraryHelpedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} mark} other{{count} marks}}'**
  String libraryHelpedCount(int count);

  /// No description provided for @libraryHelpedRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove mark from {date}'**
  String libraryHelpedRemove(String date);

  /// No description provided for @libraryHelpedAdded.
  ///
  /// In en, this message translates to:
  /// **'Marked: the thought helped'**
  String get libraryHelpedAdded;

  /// No description provided for @libraryHelpedRemoved.
  ///
  /// In en, this message translates to:
  /// **'Mark removed'**
  String get libraryHelpedRemoved;

  /// No description provided for @libraryHelpedError.
  ///
  /// In en, this message translates to:
  /// **'Could not update marks. Please try again.'**
  String get libraryHelpedError;

  /// No description provided for @libraryReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read thoughts. Please try again.'**
  String get libraryReadError;

  /// No description provided for @libraryMutationError.
  ///
  /// In en, this message translates to:
  /// **'Could not change the thought. Please try again.'**
  String get libraryMutationError;

  /// No description provided for @libraryConditionsSaved.
  ///
  /// In en, this message translates to:
  /// **'Conditions saved'**
  String get libraryConditionsSaved;

  /// No description provided for @libraryConditionsCleared.
  ///
  /// In en, this message translates to:
  /// **'Thought is now without cue'**
  String get libraryConditionsCleared;

  /// No description provided for @libraryConditionsConfigured.
  ///
  /// In en, this message translates to:
  /// **'Cue configured'**
  String get libraryConditionsConfigured;

  /// No description provided for @libraryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No thoughts yet'**
  String get libraryEmptyTitle;

  /// No description provided for @libraryEmptyText.
  ///
  /// In en, this message translates to:
  /// **'Write down what helps you in a difficult moment. A couple of lines is enough — no title or categories.'**
  String get libraryEmptyText;

  /// No description provided for @libraryCreateThought.
  ///
  /// In en, this message translates to:
  /// **'Create a thought'**
  String get libraryCreateThought;

  /// No description provided for @libraryEmptyAssignedTitle.
  ///
  /// In en, this message translates to:
  /// **'No thoughts with a cue'**
  String get libraryEmptyAssignedTitle;

  /// No description provided for @libraryEmptyAssignedText.
  ///
  /// In en, this message translates to:
  /// **'Add conditions to a thought so it appears when the latest entry matches all scales.'**
  String get libraryEmptyAssignedText;

  /// No description provided for @libraryGoUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Go to thoughts without a cue'**
  String get libraryGoUnassigned;

  /// No description provided for @libraryEmptyUnassignedTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet'**
  String get libraryEmptyUnassignedTitle;

  /// No description provided for @libraryEmptyUnassignedText.
  ///
  /// In en, this message translates to:
  /// **'All thoughts already have conditions. Remove conditions from a thought or create a new one without a cue.'**
  String get libraryEmptyUnassignedText;

  /// No description provided for @libraryGoAssigned.
  ///
  /// In en, this message translates to:
  /// **'Go to thoughts with a cue'**
  String get libraryGoAssigned;

  /// No description provided for @libraryTrashIntro.
  ///
  /// In en, this message translates to:
  /// **'Deleted thoughts are excluded from matches and search. Open a thought to restore it.'**
  String get libraryTrashIntro;

  /// No description provided for @libraryTrashEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty'**
  String get libraryTrashEmptyTitle;

  /// No description provided for @libraryTrashEmptyText.
  ///
  /// In en, this message translates to:
  /// **'Deleted thoughts appear here. You can restore them with conditions and “It helped me” history.'**
  String get libraryTrashEmptyText;

  /// No description provided for @libraryBackToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Back to library'**
  String get libraryBackToLibrary;

  /// No description provided for @libraryTrashDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted {date}'**
  String libraryTrashDeleted(String date);

  /// No description provided for @libraryTrashBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Thought in trash'**
  String get libraryTrashBannerTitle;

  /// No description provided for @libraryTrashBannerText.
  ///
  /// In en, this message translates to:
  /// **'Deleted {date}. Conditions, link and “It helped me” history are kept after restore.'**
  String libraryTrashBannerText(String date);

  /// No description provided for @libraryTrashRestored.
  ///
  /// In en, this message translates to:
  /// **'Thought restored'**
  String get libraryTrashRestored;

  /// No description provided for @libraryTrashMoved.
  ///
  /// In en, this message translates to:
  /// **'Moved to trash'**
  String get libraryTrashMoved;

  /// No description provided for @libraryDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Move thought to trash?'**
  String get libraryDeleteTitle;

  /// No description provided for @libraryDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'You can restore it later. Conditions, linked entry and “It helped me” history will be kept.'**
  String get libraryDeleteMessage;

  /// No description provided for @libraryUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get libraryUndo;

  /// No description provided for @libraryDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Thought'**
  String get libraryDetailTitle;

  /// No description provided for @libraryDetailTrashedTitle.
  ///
  /// In en, this message translates to:
  /// **'Deleted thought'**
  String get libraryDetailTrashedTitle;

  /// No description provided for @libraryCreated.
  ///
  /// In en, this message translates to:
  /// **'Created {date}'**
  String libraryCreated(String date);

  /// No description provided for @libraryEditThought.
  ///
  /// In en, this message translates to:
  /// **'Edit thought'**
  String get libraryEditThought;

  /// No description provided for @libraryAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get libraryAdd;

  /// No description provided for @libraryChange.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get libraryChange;

  /// No description provided for @libraryNoConditions.
  ///
  /// In en, this message translates to:
  /// **'No conditions set. The thought stays in the library and search but does not appear in matches.'**
  String get libraryNoConditions;

  /// No description provided for @libraryNoConditionsTrashed.
  ///
  /// In en, this message translates to:
  /// **'No conditions — after restore the thought will be in “Without cue”.'**
  String get libraryNoConditionsTrashed;

  /// No description provided for @libraryLinkedEntry.
  ///
  /// In en, this message translates to:
  /// **'Linked entry'**
  String get libraryLinkedEntry;

  /// No description provided for @libraryLinkedEntryMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'Entry unavailable'**
  String get libraryLinkedEntryMissingTitle;

  /// No description provided for @libraryLinkedEntryMissingText.
  ///
  /// In en, this message translates to:
  /// **'The link is preserved, but the entry was not found. The thought and conditions are unchanged.'**
  String get libraryLinkedEntryMissingText;

  /// No description provided for @libraryLinkedEntryNote.
  ///
  /// In en, this message translates to:
  /// **'The link does not affect matching and remains even if the entry is deleted.'**
  String get libraryLinkedEntryNote;

  /// No description provided for @libraryLinkedEntryError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the linked entry.'**
  String get libraryLinkedEntryError;

  /// No description provided for @libraryNoNote.
  ///
  /// In en, this message translates to:
  /// **'No note'**
  String get libraryNoNote;

  /// No description provided for @libraryLegacyIdentity.
  ///
  /// In en, this message translates to:
  /// **'What I understood about myself'**
  String get libraryLegacyIdentity;

  /// No description provided for @libraryHelpedNote.
  ///
  /// In en, this message translates to:
  /// **'Mark when the thought helped you. This is only for you.'**
  String get libraryHelpedNote;

  /// No description provided for @libraryHelpedNoteTrashed.
  ///
  /// In en, this message translates to:
  /// **'Marks are kept after restore.'**
  String get libraryHelpedNoteTrashed;

  /// No description provided for @libraryHelpedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No marks yet.'**
  String get libraryHelpedEmpty;

  /// No description provided for @libraryUnlink.
  ///
  /// In en, this message translates to:
  /// **'Remove link'**
  String get libraryUnlink;

  /// No description provided for @libraryFormIntroNew.
  ///
  /// In en, this message translates to:
  /// **'In your own words. No title, categories or ratings needed.'**
  String get libraryFormIntroNew;

  /// No description provided for @libraryFormIntroEdit.
  ///
  /// In en, this message translates to:
  /// **'Conditions and “It helped me” history will be kept.'**
  String get libraryFormIntroEdit;

  /// No description provided for @libraryTextLabel.
  ///
  /// In en, this message translates to:
  /// **'Thought'**
  String get libraryTextLabel;

  /// No description provided for @libraryTextHint.
  ///
  /// In en, this message translates to:
  /// **'What helps you in a difficult moment?'**
  String get libraryTextHint;

  /// No description provided for @libraryTextRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the text of the thought. Only spaces and empty lines are not saved.'**
  String get libraryTextRequired;

  /// No description provided for @libraryConditionsOptionTitle.
  ///
  /// In en, this message translates to:
  /// **'Cue conditions'**
  String get libraryConditionsOptionTitle;

  /// No description provided for @libraryConditionsOptionSubAssigned.
  ///
  /// In en, this message translates to:
  /// **'Will be shown when all conditions match.'**
  String get libraryConditionsOptionSubAssigned;

  /// No description provided for @libraryConditionsOptionSubUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Optional. Without conditions the thought stays in the library.'**
  String get libraryConditionsOptionSubUnassigned;

  /// No description provided for @librarySetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up'**
  String get librarySetUp;

  /// No description provided for @libraryLinkOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional. Does not affect matching.'**
  String get libraryLinkOptional;

  /// No description provided for @libraryLinkEntrySheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Link to entry'**
  String get libraryLinkEntrySheetTitle;

  /// No description provided for @libraryLinkEntrySheetSub.
  ///
  /// In en, this message translates to:
  /// **'The link does not affect matching and remains even if the entry is deleted.'**
  String get libraryLinkEntrySheetSub;

  /// No description provided for @libraryChooseEntry.
  ///
  /// In en, this message translates to:
  /// **'Choose entry'**
  String get libraryChooseEntry;

  /// No description provided for @libraryEntriesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No entries yet.'**
  String get libraryEntriesEmpty;

  /// No description provided for @libraryEntriesError.
  ///
  /// In en, this message translates to:
  /// **'Could not read entries.'**
  String get libraryEntriesError;

  /// No description provided for @librarySaveThought.
  ///
  /// In en, this message translates to:
  /// **'Save thought'**
  String get librarySaveThought;

  /// No description provided for @libraryDiscardNewTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep writing?'**
  String get libraryDiscardNewTitle;

  /// No description provided for @libraryDiscardNewText.
  ///
  /// In en, this message translates to:
  /// **'The thought is not saved yet. Return to writing or discard the draft — text, conditions and link will be lost.'**
  String get libraryDiscardNewText;

  /// No description provided for @libraryDiscardEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Exit without saving?'**
  String get libraryDiscardEditTitle;

  /// No description provided for @libraryDiscardEditText.
  ///
  /// In en, this message translates to:
  /// **'Changes to text and link will not be saved. Conditions and “It helped me” history will stay as before.'**
  String get libraryDiscardEditText;

  /// No description provided for @libraryExitWithoutSaving.
  ///
  /// In en, this message translates to:
  /// **'Exit without saving'**
  String get libraryExitWithoutSaving;

  /// No description provided for @libraryThoughtSaved.
  ///
  /// In en, this message translates to:
  /// **'Thought saved'**
  String get libraryThoughtSaved;

  /// No description provided for @libraryChangesSaved.
  ///
  /// In en, this message translates to:
  /// **'Changes saved'**
  String get libraryChangesSaved;

  /// No description provided for @insightSearchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get insightSearchTitle;

  /// No description provided for @insightSearchPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'A word or phrase from a thought'**
  String get insightSearchPlaceholder;

  /// No description provided for @insightSearchPromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Search thoughts'**
  String get insightSearchPromptTitle;

  /// No description provided for @insightSearchPromptText.
  ///
  /// In en, this message translates to:
  /// **'Find a phrase from any thought. Search covers both tabs and does not show deleted thoughts.'**
  String get insightSearchPromptText;

  /// No description provided for @insightSearchNeedWordTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter a word to search'**
  String get insightSearchNeedWordTitle;

  /// No description provided for @insightSearchNeedWordText.
  ///
  /// In en, this message translates to:
  /// **'One word or a short phrase from a thought is enough.'**
  String get insightSearchNeedWordText;

  /// No description provided for @insightSearchEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing found'**
  String get insightSearchEmptyTitle;

  /// No description provided for @insightSearchEmptyText.
  ///
  /// In en, this message translates to:
  /// **'Try another word or a shorter fragment. Deleted thoughts are not included in search.'**
  String get insightSearchEmptyText;

  /// No description provided for @insightSearchFoundCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} thought found} other{{count} thoughts found}}'**
  String insightSearchFoundCount(int count);

  /// No description provided for @insightSearchClear.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get insightSearchClear;

  /// No description provided for @carouselTitle.
  ///
  /// In en, this message translates to:
  /// **'This might help now'**
  String get carouselTitle;

  /// No description provided for @carouselBasis.
  ///
  /// In en, this message translates to:
  /// **'Basis — latest entry: {when}'**
  String carouselBasis(String when);

  /// No description provided for @carouselAllMatches.
  ///
  /// In en, this message translates to:
  /// **'All matches'**
  String get carouselAllMatches;

  /// No description provided for @carouselHideBlock.
  ///
  /// In en, this message translates to:
  /// **'Hide block'**
  String get carouselHideBlock;

  /// Accessibility label for the close button on a carousel card.
  ///
  /// In en, this message translates to:
  /// **'Hide thought for today'**
  String get carouselHideCard;

  /// No description provided for @carouselReadMore.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get carouselReadMore;

  /// No description provided for @carouselCardHidden.
  ///
  /// In en, this message translates to:
  /// **'Thought hidden until tomorrow'**
  String get carouselCardHidden;

  /// No description provided for @carouselBlockHidden.
  ///
  /// In en, this message translates to:
  /// **'Block hidden until tomorrow'**
  String get carouselBlockHidden;

  /// No description provided for @carouselSemantics.
  ///
  /// In en, this message translates to:
  /// **'Exact matches with the latest entry'**
  String get carouselSemantics;

  /// No description provided for @matchTitle.
  ///
  /// In en, this message translates to:
  /// **'Matches'**
  String get matchTitle;

  /// No description provided for @matchOpenInsight.
  ///
  /// In en, this message translates to:
  /// **'Open thought'**
  String get matchOpenInsight;

  /// No description provided for @matchSourceLabel.
  ///
  /// In en, this message translates to:
  /// **'Match basis'**
  String get matchSourceLabel;

  /// No description provided for @matchBasisLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest entry · {when}'**
  String matchBasisLatest(String when);

  /// No description provided for @matchBasisNote.
  ///
  /// In en, this message translates to:
  /// **'Exact — all scales are inside ranges. Similar ones have one or more scores outside the bounds by one point. All selected scales are required.'**
  String get matchBasisNote;

  /// No description provided for @matchExactSection.
  ///
  /// In en, this message translates to:
  /// **'Exact matches'**
  String get matchExactSection;

  /// No description provided for @matchNearSection.
  ///
  /// In en, this message translates to:
  /// **'Similar'**
  String get matchNearSection;

  /// No description provided for @matchNearSubtitle.
  ///
  /// In en, this message translates to:
  /// **'One or more scores fall outside the bounds by one point. Shown only here, on request.'**
  String get matchNearSubtitle;

  /// No description provided for @matchExactEmpty.
  ///
  /// In en, this message translates to:
  /// **'No exact matches today.'**
  String get matchExactEmpty;

  /// No description provided for @matchNearEmpty.
  ///
  /// In en, this message translates to:
  /// **'No similar thoughts today.'**
  String get matchNearEmpty;

  /// No description provided for @matchNoSourceTitle.
  ///
  /// In en, this message translates to:
  /// **'Nothing to match yet'**
  String get matchNoSourceTitle;

  /// No description provided for @matchNoSourceText.
  ///
  /// In en, this message translates to:
  /// **'Matching relies on the latest entry. Create one and suitable thoughts will appear here.'**
  String get matchNoSourceText;

  /// No description provided for @matchReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load matches. Please try again.'**
  String get matchReadError;

  /// No description provided for @matchFootNote.
  ///
  /// In en, this message translates to:
  /// **'Thoughts missing data for matching stay in the library.'**
  String get matchFootNote;

  /// No description provided for @matchConditionInside.
  ///
  /// In en, this message translates to:
  /// **'{name} {value} ({from}–{to})'**
  String matchConditionInside(String name, int value, int from, int to);

  /// No description provided for @matchConditionOutside.
  ///
  /// In en, this message translates to:
  /// **'{name} {value} outside {from}–{to} · by {distance}'**
  String matchConditionOutside(
    String name,
    int value,
    int from,
    int to,
    int distance,
  );

  /// No description provided for @matchConditionMissing.
  ///
  /// In en, this message translates to:
  /// **'{name} — no score'**
  String matchConditionMissing(String name);

  /// No description provided for @matchDayToday.
  ///
  /// In en, this message translates to:
  /// **'today'**
  String get matchDayToday;

  /// No description provided for @matchDayYesterday.
  ///
  /// In en, this message translates to:
  /// **'yesterday'**
  String get matchDayYesterday;

  /// No description provided for @dayReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Day review'**
  String get dayReviewTitle;

  /// No description provided for @dayReviewPreviousDay.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get dayReviewPreviousDay;

  /// No description provided for @dayReviewNextDay.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get dayReviewNextDay;

  /// No description provided for @dayReviewChooseDate.
  ///
  /// In en, this message translates to:
  /// **'Choose date: {date}'**
  String dayReviewChooseDate(String date);

  /// No description provided for @dayReviewEntries.
  ///
  /// In en, this message translates to:
  /// **'Entries'**
  String get dayReviewEntries;

  /// No description provided for @dayReviewEntryCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{{count} entry} other{{count} entries}}'**
  String dayReviewEntryCount(int count);

  /// No description provided for @dayReviewEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No entries on this day'**
  String get dayReviewEmptyTitle;

  /// No description provided for @dayReviewEmptyText.
  ///
  /// In en, this message translates to:
  /// **'Entries are not added every day. Open a neighboring day or pick a date in the calendar.'**
  String get dayReviewEmptyText;

  /// No description provided for @dayReviewReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read this day. Please try again.'**
  String get dayReviewReadError;

  /// No description provided for @dayReviewScales.
  ///
  /// In en, this message translates to:
  /// **'Scales'**
  String get dayReviewScales;

  /// No description provided for @dayReviewNoActiveScales.
  ///
  /// In en, this message translates to:
  /// **'No active scales in the catalog.'**
  String get dayReviewNoActiveScales;

  /// No description provided for @dayReviewScaleSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the scale selection.'**
  String get dayReviewScaleSaveError;

  /// No description provided for @dayReviewChartTitle.
  ///
  /// In en, this message translates to:
  /// **'Ratings through the day'**
  String get dayReviewChartTitle;

  /// No description provided for @dayReviewChartHint.
  ///
  /// In en, this message translates to:
  /// **'Points are entries at their time. Missing ratings are not zero.'**
  String get dayReviewChartHint;

  /// No description provided for @dayReviewChartNoScales.
  ///
  /// In en, this message translates to:
  /// **'Select at least one scale to build the chart and summary.'**
  String get dayReviewChartNoScales;

  /// No description provided for @dayReviewChartNoTimed.
  ///
  /// In en, this message translates to:
  /// **'No ratings with an exact time to plot.'**
  String get dayReviewChartNoTimed;

  /// No description provided for @dayReviewChartSemantics.
  ///
  /// In en, this message translates to:
  /// **'{scales} for {date}: ratings from 0 to 10 through the day'**
  String dayReviewChartSemantics(String scales, String date);

  /// No description provided for @dayReviewComparisonTitle.
  ///
  /// In en, this message translates to:
  /// **'Scales summary'**
  String get dayReviewComparisonTitle;

  /// No description provided for @dayReviewScaleHeader.
  ///
  /// In en, this message translates to:
  /// **'Scale'**
  String get dayReviewScaleHeader;

  /// No description provided for @dayReviewMinimum.
  ///
  /// In en, this message translates to:
  /// **'Min'**
  String get dayReviewMinimum;

  /// No description provided for @dayReviewMean.
  ///
  /// In en, this message translates to:
  /// **'Mean'**
  String get dayReviewMean;

  /// No description provided for @dayReviewMaximum.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get dayReviewMaximum;

  /// No description provided for @dayReviewRange.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get dayReviewRange;

  /// No description provided for @dayReviewDeltaHint.
  ///
  /// In en, this message translates to:
  /// **'Δ is the change: last rating minus first. With one rating, range and Δ are “—”; with inexact times Δ is “—”.'**
  String get dayReviewDeltaHint;

  /// No description provided for @dayReviewAmbiguousDelta.
  ///
  /// In en, this message translates to:
  /// **'— (inexact time)'**
  String get dayReviewAmbiguousDelta;

  /// No description provided for @dayReviewTimelineTitle.
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get dayReviewTimelineTitle;

  /// No description provided for @dayReviewApproximateTime.
  ///
  /// In en, this message translates to:
  /// **'Approximate time'**
  String get dayReviewApproximateTime;

  /// No description provided for @dayReviewUnknownTime.
  ///
  /// In en, this message translates to:
  /// **'Time unknown'**
  String get dayReviewUnknownTime;

  /// No description provided for @dayReviewPeriodMorning.
  ///
  /// In en, this message translates to:
  /// **'Morning'**
  String get dayReviewPeriodMorning;

  /// No description provided for @dayReviewPeriodDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get dayReviewPeriodDay;

  /// No description provided for @dayReviewPeriodEvening.
  ///
  /// In en, this message translates to:
  /// **'Evening'**
  String get dayReviewPeriodEvening;

  /// No description provided for @dayReviewNoSelectedScores.
  ///
  /// In en, this message translates to:
  /// **'No ratings on the selected scales'**
  String get dayReviewNoSelectedScores;

  /// No description provided for @dayReviewOpenEntry.
  ///
  /// In en, this message translates to:
  /// **'Open entry'**
  String get dayReviewOpenEntry;

  /// No description provided for @dayReviewChooseEntry.
  ///
  /// In en, this message translates to:
  /// **'Choose entry'**
  String get dayReviewChooseEntry;

  /// No description provided for @dayReviewEntryMissingTitle.
  ///
  /// In en, this message translates to:
  /// **'Entry unavailable'**
  String get dayReviewEntryMissingTitle;

  /// No description provided for @dayReviewEntryMissingText.
  ///
  /// In en, this message translates to:
  /// **'This entry is no longer available. Return to the day to see current entries.'**
  String get dayReviewEntryMissingText;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
