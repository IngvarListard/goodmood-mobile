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

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save entry'**
  String get save;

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

  /// No description provided for @statsTab.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get statsTab;

  /// No description provided for @insightsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your advice to yourself'**
  String get insightsSubtitle;

  /// No description provided for @insightFromYours.
  ///
  /// In en, this message translates to:
  /// **'From your insights'**
  String get insightFromYours;

  /// No description provided for @insightOpen.
  ///
  /// In en, this message translates to:
  /// **'Open insight'**
  String get insightOpen;

  /// No description provided for @insightHideToday.
  ///
  /// In en, this message translates to:
  /// **'Hide for today'**
  String get insightHideToday;

  /// No description provided for @insightHidden.
  ///
  /// In en, this message translates to:
  /// **'Insight hidden for today'**
  String get insightHidden;

  /// No description provided for @insightDismissalError.
  ///
  /// In en, this message translates to:
  /// **'Could not update insight visibility. Please try again.'**
  String get insightDismissalError;

  /// No description provided for @insightNew.
  ///
  /// In en, this message translates to:
  /// **'New insight'**
  String get insightNew;

  /// No description provided for @insightSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get insightSave;

  /// No description provided for @insightEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit insight'**
  String get insightEdit;

  /// No description provided for @insightAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get insightAll;

  /// No description provided for @insightProductivity.
  ///
  /// In en, this message translates to:
  /// **'Productivity'**
  String get insightProductivity;

  /// No description provided for @insightCoping.
  ///
  /// In en, this message translates to:
  /// **'Coping'**
  String get insightCoping;

  /// No description provided for @insightIdentityCategory.
  ///
  /// In en, this message translates to:
  /// **'About me'**
  String get insightIdentityCategory;

  /// No description provided for @insightGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get insightGeneral;

  /// No description provided for @insightEmpty.
  ///
  /// In en, this message translates to:
  /// **'No insights yet. Create your first insight.'**
  String get insightEmpty;

  /// No description provided for @insightFilterEmpty.
  ///
  /// In en, this message translates to:
  /// **'No insights in this category.'**
  String get insightFilterEmpty;

  /// No description provided for @insightReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read insights. Please try again.'**
  String get insightReadError;

  /// No description provided for @insightContext.
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get insightContext;

  /// No description provided for @insightCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get insightCategory;

  /// No description provided for @insightAdvice.
  ///
  /// In en, this message translates to:
  /// **'Advice to myself'**
  String get insightAdvice;

  /// No description provided for @insightAddAdvice.
  ///
  /// In en, this message translates to:
  /// **'Add advice'**
  String get insightAddAdvice;

  /// No description provided for @insightRemoveAdvice.
  ///
  /// In en, this message translates to:
  /// **'Remove advice'**
  String get insightRemoveAdvice;

  /// No description provided for @insightIdentity.
  ///
  /// In en, this message translates to:
  /// **'What I understood about myself (optional)'**
  String get insightIdentity;

  /// No description provided for @insightEntry.
  ///
  /// In en, this message translates to:
  /// **'Linked entry (optional)'**
  String get insightEntry;

  /// No description provided for @insightChooseEntry.
  ///
  /// In en, this message translates to:
  /// **'Choose an entry'**
  String get insightChooseEntry;

  /// No description provided for @insightRemoveEntry.
  ///
  /// In en, this message translates to:
  /// **'Remove link'**
  String get insightRemoveEntry;

  /// No description provided for @insightEntryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Linked entry is unavailable.'**
  String get insightEntryUnavailable;

  /// No description provided for @insightEntryError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the linked entry.'**
  String get insightEntryError;

  /// No description provided for @insightEntriesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No more entries.'**
  String get insightEntriesEmpty;

  /// No description provided for @insightRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter some text.'**
  String get insightRequired;

  /// No description provided for @insightDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get insightDiscardTitle;

  /// No description provided for @insightDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Move insight to trash?'**
  String get insightDeleteTitle;

  /// No description provided for @insightDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'You can restore it later. The linked entry will not be deleted.'**
  String get insightDeleteMessage;

  /// No description provided for @insightMutationError.
  ///
  /// In en, this message translates to:
  /// **'Could not change the insight. Please try again.'**
  String get insightMutationError;

  /// No description provided for @insightEntryStateLabel.
  ///
  /// In en, this message translates to:
  /// **'Entry state label (optional)'**
  String get insightEntryStateLabel;

  /// No description provided for @insightPeriodLabel.
  ///
  /// In en, this message translates to:
  /// **'Period label (optional)'**
  String get insightPeriodLabel;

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

  /// No description provided for @periods.
  ///
  /// In en, this message translates to:
  /// **'Periods'**
  String get periods;

  /// No description provided for @periodAdd.
  ///
  /// In en, this message translates to:
  /// **'Add period'**
  String get periodAdd;

  /// No description provided for @periodEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit period'**
  String get periodEdit;

  /// No description provided for @periodsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No periods yet. Add a period.'**
  String get periodsEmpty;

  /// No description provided for @periodsReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read periods.'**
  String get periodsReadError;

  /// No description provided for @periodWriteError.
  ///
  /// In en, this message translates to:
  /// **'Could not change the period. Please try again.'**
  String get periodWriteError;

  /// No description provided for @periodStart.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get periodStart;

  /// No description provided for @periodEnd.
  ///
  /// In en, this message translates to:
  /// **'End date'**
  String get periodEnd;

  /// No description provided for @periodLabel.
  ///
  /// In en, this message translates to:
  /// **'State label'**
  String get periodLabel;

  /// No description provided for @periodInvalid.
  ///
  /// In en, this message translates to:
  /// **'Start date must not be after end date.'**
  String get periodInvalid;

  /// No description provided for @periodDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete period'**
  String get periodDelete;

  /// No description provided for @periodDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete period?'**
  String get periodDeleteTitle;

  /// No description provided for @periodDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'This deletes only the period, not your entries.'**
  String get periodDeleteMessage;

  /// No description provided for @periodOngoing.
  ///
  /// In en, this message translates to:
  /// **'Ongoing'**
  String get periodOngoing;

  /// No description provided for @periodConflict.
  ///
  /// In en, this message translates to:
  /// **'This period overlaps existing history. Edit the history to resolve it.'**
  String get periodConflict;

  /// No description provided for @periodCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current period'**
  String get periodCurrent;

  /// No description provided for @periodStartQuick.
  ///
  /// In en, this message translates to:
  /// **'Start period'**
  String get periodStartQuick;

  /// No description provided for @periodSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch period'**
  String get periodSwitch;

  /// No description provided for @periodFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish today'**
  String get periodFinish;

  /// No description provided for @periodRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove period'**
  String get periodRemove;

  /// No description provided for @periodUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get periodUndo;

  /// No description provided for @periodChooseLabel.
  ///
  /// In en, this message translates to:
  /// **'Choose a state label'**
  String get periodChooseLabel;

  /// No description provided for @periodOtherDate.
  ///
  /// In en, this message translates to:
  /// **'Choose another date'**
  String get periodOtherDate;

  /// No description provided for @periodFromEntries.
  ///
  /// In en, this message translates to:
  /// **'From entries: {date}'**
  String periodFromEntries(String date);

  /// No description provided for @periodSuggestionReadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the suggested date.'**
  String get periodSuggestionReadError;

  /// No description provided for @periodReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the current label?'**
  String get periodReplaceTitle;

  /// No description provided for @periodReplaceMessage.
  ///
  /// In en, this message translates to:
  /// **'The start date is the same. Replace the label instead?'**
  String get periodReplaceMessage;

  /// No description provided for @periodReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace label'**
  String get periodReplace;

  /// No description provided for @periodChanged.
  ///
  /// In en, this message translates to:
  /// **'Period changed'**
  String get periodChanged;

  /// No description provided for @periodRemoved.
  ///
  /// In en, this message translates to:
  /// **'Period removed'**
  String get periodRemoved;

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

  /// No description provided for @portabilityUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get portabilityUnknown;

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
  /// **'Add a rating, activity, sleep, note, or state tag before saving.'**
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
