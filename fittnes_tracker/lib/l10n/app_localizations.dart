import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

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
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @male.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get male;

  /// No description provided for @female.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get female;

  /// No description provided for @other.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get other;

  /// No description provided for @sedentary.
  ///
  /// In en, this message translates to:
  /// **'Sedentary'**
  String get sedentary;

  /// No description provided for @lightlyActive.
  ///
  /// In en, this message translates to:
  /// **'Lightly Active'**
  String get lightlyActive;

  /// No description provided for @moderatelyActive.
  ///
  /// In en, this message translates to:
  /// **'Moderately Active'**
  String get moderatelyActive;

  /// No description provided for @veryActive.
  ///
  /// In en, this message translates to:
  /// **'Very Active'**
  String get veryActive;

  /// No description provided for @extremelyActive.
  ///
  /// In en, this message translates to:
  /// **'Extremely Active'**
  String get extremelyActive;

  /// No description provided for @weightLoss.
  ///
  /// In en, this message translates to:
  /// **'Weight Loss'**
  String get weightLoss;

  /// No description provided for @muscleGain.
  ///
  /// In en, this message translates to:
  /// **'Muscle Gain'**
  String get muscleGain;

  /// No description provided for @maintenance.
  ///
  /// In en, this message translates to:
  /// **'Maintenance'**
  String get maintenance;

  /// No description provided for @dashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboard;

  /// The Dashboard tab in the bottom navigation bar. The bar caps its labels at 130% text, and at that size "Dashboard" is 80dp in a 72dp destination and broke into "Dashboa / rd".
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navDashboardShort;

  /// No description provided for @food.
  ///
  /// In en, this message translates to:
  /// **'Food'**
  String get food;

  /// No description provided for @gym.
  ///
  /// In en, this message translates to:
  /// **'Gym'**
  String get gym;

  /// The Gym tab in the bottom navigation bar. On a 360dp phone each of the five destinations has about 72dp, so this must stay one short word: the German "Fitnessstudio" wrapped onto two lines.
  ///
  /// In en, this message translates to:
  /// **'Gym'**
  String get navGymShort;

  /// No description provided for @progress.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get progress;

  /// The Progress tab in the bottom navigation bar: one word of at most about 55dp at normal text size, so it still fits a 72dp destination at 130% text (the German "Fortschritt" did not).
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get navProgressShort;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @quickAdd.
  ///
  /// In en, this message translates to:
  /// **'Quick add'**
  String get quickAdd;

  /// No description provided for @age.
  ///
  /// In en, this message translates to:
  /// **'Age'**
  String get age;

  /// No description provided for @heightCm.
  ///
  /// In en, this message translates to:
  /// **'Height (cm)'**
  String get heightCm;

  /// No description provided for @dailyCalorieGoal.
  ///
  /// In en, this message translates to:
  /// **'Daily Calorie Goal'**
  String get dailyCalorieGoal;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @saveCalorieGoal.
  ///
  /// In en, this message translates to:
  /// **'Calorie goal saved'**
  String get saveCalorieGoal;

  /// No description provided for @addFood.
  ///
  /// In en, this message translates to:
  /// **'{category}'**
  String addFood(Object category);

  /// No description provided for @scanBarcode.
  ///
  /// In en, this message translates to:
  /// **'Scan Barcode'**
  String get scanBarcode;

  /// No description provided for @nutritionProgress.
  ///
  /// In en, this message translates to:
  /// **'Nutrition Progress'**
  String get nutritionProgress;

  /// No description provided for @foodDetails.
  ///
  /// In en, this message translates to:
  /// **'Food Details'**
  String get foodDetails;

  /// No description provided for @searchFailed.
  ///
  /// In en, this message translates to:
  /// **'Search failed: {error}'**
  String searchFailed(Object error);

  /// No description provided for @pleaseEnterValidAgeAndHeight.
  ///
  /// In en, this message translates to:
  /// **'Please enter valid age and height'**
  String get pleaseEnterValidAgeAndHeight;

  /// No description provided for @pleaseEnterValidNumber.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid number'**
  String get pleaseEnterValidNumber;

  /// No description provided for @calculatedAndSavedCalorieGoal.
  ///
  /// In en, this message translates to:
  /// **'Calculated and saved calorie goal'**
  String get calculatedAndSavedCalorieGoal;

  /// No description provided for @failedToSaveProfile.
  ///
  /// In en, this message translates to:
  /// **'Failed to save profile: {error}'**
  String failedToSaveProfile(Object error);

  /// No description provided for @failedToUpdateCalorieGoal.
  ///
  /// In en, this message translates to:
  /// **'Failed to update calorie goal: {error}'**
  String failedToUpdateCalorieGoal(Object error);

  /// No description provided for @failedToLoadData.
  ///
  /// In en, this message translates to:
  /// **'Failed to load data: {error}'**
  String failedToLoadData(Object error);

  /// No description provided for @failedToSaveTrackedNutrients.
  ///
  /// In en, this message translates to:
  /// **'Failed to save tracked nutrients: {error}'**
  String failedToSaveTrackedNutrients(Object error);

  /// No description provided for @sex.
  ///
  /// In en, this message translates to:
  /// **'Sex'**
  String get sex;

  /// No description provided for @activity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activity;

  /// No description provided for @goal.
  ///
  /// In en, this message translates to:
  /// **'Goal'**
  String get goal;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @addCustomFood.
  ///
  /// In en, this message translates to:
  /// **'Add a custom food'**
  String get addCustomFood;

  /// No description provided for @foodName.
  ///
  /// In en, this message translates to:
  /// **'Food Name'**
  String get foodName;

  /// No description provided for @calories.
  ///
  /// In en, this message translates to:
  /// **'Calories'**
  String get calories;

  /// No description provided for @protein.
  ///
  /// In en, this message translates to:
  /// **'Protein (g)'**
  String get protein;

  /// No description provided for @carbs.
  ///
  /// In en, this message translates to:
  /// **'Carbs (g)'**
  String get carbs;

  /// No description provided for @fat.
  ///
  /// In en, this message translates to:
  /// **'Fat (g)'**
  String get fat;

  /// No description provided for @addedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'added successfully!'**
  String get addedSuccessfully;

  /// No description provided for @pleaseEnterAName.
  ///
  /// In en, this message translates to:
  /// **'Please enter a name'**
  String get pleaseEnterAName;

  /// No description provided for @pleaseEnterCalories.
  ///
  /// In en, this message translates to:
  /// **'Please enter calories'**
  String get pleaseEnterCalories;

  /// No description provided for @foodTracker.
  ///
  /// In en, this message translates to:
  /// **'Tracker'**
  String get foodTracker;

  /// No description provided for @proteinLabel.
  ///
  /// In en, this message translates to:
  /// **'Protein'**
  String get proteinLabel;

  /// No description provided for @carbsLabel.
  ///
  /// In en, this message translates to:
  /// **'Carbs'**
  String get carbsLabel;

  /// No description provided for @fatLabel.
  ///
  /// In en, this message translates to:
  /// **'Fat'**
  String get fatLabel;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @addFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to add'**
  String get addFailed;

  /// No description provided for @nutritionInformation.
  ///
  /// In en, this message translates to:
  /// **'Nutrition Information'**
  String get nutritionInformation;

  /// No description provided for @portionSize.
  ///
  /// In en, this message translates to:
  /// **'Portion size'**
  String get portionSize;

  /// No description provided for @foodAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get foodAmountLabel;

  /// The grams option in the food detail unit dropdown. The dropdown gets about 110dp on a 360dp phone, which "Quantity in grams" did not fit.
  ///
  /// In en, this message translates to:
  /// **'Grams'**
  String get portionUnitGrams;

  /// No description provided for @foodAmountMinError.
  ///
  /// In en, this message translates to:
  /// **'Amount must be at least 1 g'**
  String get foodAmountMinError;

  /// No description provided for @foodEntryTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Too much for one entry — log it as two'**
  String get foodEntryTooLarge;

  /// No description provided for @textAtMost.
  ///
  /// In en, this message translates to:
  /// **'At most {max} characters'**
  String textAtMost(int max);

  /// No description provided for @valueAtMost.
  ///
  /// In en, this message translates to:
  /// **'Must be at most {max}'**
  String valueAtMost(int max);

  /// No description provided for @mealCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get mealCategory;

  /// No description provided for @addToLogMeal.
  ///
  /// In en, this message translates to:
  /// **'Add to log · {meal}'**
  String addToLogMeal(String meal);

  /// No description provided for @addToLog.
  ///
  /// In en, this message translates to:
  /// **'Add to log'**
  String get addToLog;

  /// No description provided for @mealBreakfast.
  ///
  /// In en, this message translates to:
  /// **'Breakfast'**
  String get mealBreakfast;

  /// No description provided for @mealLunch.
  ///
  /// In en, this message translates to:
  /// **'Lunch'**
  String get mealLunch;

  /// No description provided for @mealDinner.
  ///
  /// In en, this message translates to:
  /// **'Dinner'**
  String get mealDinner;

  /// No description provided for @mealSnacks.
  ///
  /// In en, this message translates to:
  /// **'Snacks'**
  String get mealSnacks;

  /// No description provided for @searchForFood.
  ///
  /// In en, this message translates to:
  /// **'Search for food'**
  String get searchForFood;

  /// No description provided for @recentEatenAtThisMeal.
  ///
  /// In en, this message translates to:
  /// **'Eaten at this meal'**
  String get recentEatenAtThisMeal;

  /// No description provided for @recentOtherFoods.
  ///
  /// In en, this message translates to:
  /// **'Other foods'**
  String get recentOtherFoods;

  /// No description provided for @recentlyAdded.
  ///
  /// In en, this message translates to:
  /// **'Recently Added'**
  String get recentlyAdded;

  /// No description provided for @addedToRecentFoods.
  ///
  /// In en, this message translates to:
  /// **'{name} added to recent foods'**
  String addedToRecentFoods(Object name);

  /// No description provided for @noFoodAdded.
  ///
  /// In en, this message translates to:
  /// **'No foods added yet'**
  String get noFoodAdded;

  /// No description provided for @calculateAndSave.
  ///
  /// In en, this message translates to:
  /// **'Calculated and saved calorie goal'**
  String get calculateAndSave;

  /// No description provided for @workoutName.
  ///
  /// In en, this message translates to:
  /// **'Workout name'**
  String get workoutName;

  /// No description provided for @createWorkout.
  ///
  /// In en, this message translates to:
  /// **'Create Workout'**
  String get createWorkout;

  /// No description provided for @workoutSavedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Workout saved successfully'**
  String get workoutSavedSuccessfully;

  /// No description provided for @pleaseEnterWorkoutName.
  ///
  /// In en, this message translates to:
  /// **'Please enter a workout name'**
  String get pleaseEnterWorkoutName;

  /// No description provided for @pleaseEnterAtLeastOneWorkoutDay.
  ///
  /// In en, this message translates to:
  /// **'Please enter at least one workout day in the cycle'**
  String get pleaseEnterAtLeastOneWorkoutDay;

  /// No description provided for @pleaseSelectStartDate.
  ///
  /// In en, this message translates to:
  /// **'Please select a start date'**
  String get pleaseSelectStartDate;

  /// No description provided for @dayRestDay.
  ///
  /// In en, this message translates to:
  /// **'Day {day}: Rest Day'**
  String dayRestDay(int day);

  /// No description provided for @dayWorkout.
  ///
  /// In en, this message translates to:
  /// **'Day {day}: {workout}'**
  String dayWorkout(int day, String workout);

  /// No description provided for @noExercisesYet.
  ///
  /// In en, this message translates to:
  /// **'No exercises yet'**
  String get noExercisesYet;

  /// No description provided for @addWorkout.
  ///
  /// In en, this message translates to:
  /// **'Add Workout'**
  String get addWorkout;

  /// No description provided for @addRestDay.
  ///
  /// In en, this message translates to:
  /// **'Add Rest Day'**
  String get addRestDay;

  /// No description provided for @addWorkoutDay.
  ///
  /// In en, this message translates to:
  /// **'Add a day'**
  String get addWorkoutDay;

  /// No description provided for @workoutNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Workout Name'**
  String get workoutNameLabel;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @selectStartDate.
  ///
  /// In en, this message translates to:
  /// **'Select Start Date'**
  String get selectStartDate;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @next.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get next;

  /// No description provided for @stepXofY.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String stepXofY(int current, int total);

  /// No description provided for @noScheduledWorkouts.
  ///
  /// In en, this message translates to:
  /// **'No scheduled workouts'**
  String get noScheduledWorkouts;

  /// No description provided for @unknownWorkout.
  ///
  /// In en, this message translates to:
  /// **'Unknown Workout'**
  String get unknownWorkout;

  /// No description provided for @workouts.
  ///
  /// In en, this message translates to:
  /// **'Workouts'**
  String get workouts;

  /// No description provided for @seedWorkoutTemplates.
  ///
  /// In en, this message translates to:
  /// **'Seed workout templates (debug)'**
  String get seedWorkoutTemplates;

  /// No description provided for @seedingTemplates.
  ///
  /// In en, this message translates to:
  /// **'Seeding templates...'**
  String get seedingTemplates;

  /// No description provided for @seedingFailed.
  ///
  /// In en, this message translates to:
  /// **'Seeding failed: {error}'**
  String seedingFailed(Object error);

  /// No description provided for @createOrEditWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Create or edit workouts'**
  String get createOrEditWorkouts;

  /// No description provided for @newWorkout.
  ///
  /// In en, this message translates to:
  /// **'New Workout'**
  String get newWorkout;

  /// No description provided for @viewWorkouts.
  ///
  /// In en, this message translates to:
  /// **'View workouts'**
  String get viewWorkouts;

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String minutesShort(int minutes);

  /// No description provided for @noSetTemplates.
  ///
  /// In en, this message translates to:
  /// **'No sets configured'**
  String get noSetTemplates;

  /// No description provided for @setTemplatesCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 set} other{{count} sets}}'**
  String setTemplatesCount(int count);

  /// No description provided for @copyToAll.
  ///
  /// In en, this message translates to:
  /// **'Copy to all'**
  String get copyToAll;

  /// No description provided for @repsHelperText.
  ///
  /// In en, this message translates to:
  /// **'e.g., 8-12 or 10'**
  String get repsHelperText;

  /// No description provided for @addSet.
  ///
  /// In en, this message translates to:
  /// **'Add Set'**
  String get addSet;

  /// No description provided for @noSetsConfigured.
  ///
  /// In en, this message translates to:
  /// **'No sets configured'**
  String get noSetsConfigured;

  /// No description provided for @sets.
  ///
  /// In en, this message translates to:
  /// **'sets'**
  String get sets;

  /// No description provided for @reps.
  ///
  /// In en, this message translates to:
  /// **'Reps'**
  String get reps;

  /// A column heading over rep counts in a narrow table. German abbreviates it ("Wdh."): "Wiederholungen" broke mid-word at 115% text.
  ///
  /// In en, this message translates to:
  /// **'Reps'**
  String get repsShort;

  /// No description provided for @removeSet.
  ///
  /// In en, this message translates to:
  /// **'Remove Set'**
  String get removeSet;

  /// No description provided for @noSetsAddedYet.
  ///
  /// In en, this message translates to:
  /// **'No sets added yet'**
  String get noSetsAddedYet;

  /// No description provided for @weightChartNotEnoughData.
  ///
  /// In en, this message translates to:
  /// **'Log at least two weights to see the chart'**
  String get weightChartNotEnoughData;

  /// No description provided for @setLabel.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get setLabel;

  /// No description provided for @previous.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previous;

  /// No description provided for @kg.
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get kg;

  /// No description provided for @weight.
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get weight;

  /// No description provided for @noExercisesForWorkout.
  ///
  /// In en, this message translates to:
  /// **'No exercises configured for this workout'**
  String get noExercisesForWorkout;

  /// No description provided for @errorLoadingExercises.
  ///
  /// In en, this message translates to:
  /// **'Error loading exercises: {error}'**
  String errorLoadingExercises(Object error);

  /// No description provided for @target.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get target;

  /// No description provided for @saveWorkout.
  ///
  /// In en, this message translates to:
  /// **'Save workout'**
  String get saveWorkout;

  /// No description provided for @workoutSaved.
  ///
  /// In en, this message translates to:
  /// **'Workout has been saved.'**
  String get workoutSaved;

  /// No description provided for @restDay.
  ///
  /// In en, this message translates to:
  /// **'Rest day'**
  String get restDay;

  /// No description provided for @editWorkout.
  ///
  /// In en, this message translates to:
  /// **'Edit Workout'**
  String get editWorkout;

  /// No description provided for @editWorkoutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Workouts, exercises and sets'**
  String get editWorkoutSubtitle;

  /// No description provided for @workoutUpdatedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Workout updated successfully'**
  String get workoutUpdatedSuccessfully;

  /// No description provided for @addExercise.
  ///
  /// In en, this message translates to:
  /// **'Add Exercise'**
  String get addExercise;

  /// No description provided for @editSet.
  ///
  /// In en, this message translates to:
  /// **'Edit Set {setNumber}'**
  String editSet(int setNumber);

  /// No description provided for @noExercisesInWorkout.
  ///
  /// In en, this message translates to:
  /// **'No exercises in this workout'**
  String get noExercisesInWorkout;

  /// No description provided for @setsLabel.
  ///
  /// In en, this message translates to:
  /// **'Sets'**
  String get setsLabel;

  /// No description provided for @noSetsFound.
  ///
  /// In en, this message translates to:
  /// **'No sets found for this exercise'**
  String get noSetsFound;

  /// No description provided for @exerciseName.
  ///
  /// In en, this message translates to:
  /// **'Exercise Name'**
  String get exerciseName;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @duration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get duration;

  /// No description provided for @difficulty.
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get difficulty;

  /// No description provided for @repsLabel.
  ///
  /// In en, this message translates to:
  /// **'Reps'**
  String get repsLabel;

  /// No description provided for @weightLabel.
  ///
  /// In en, this message translates to:
  /// **'Weight'**
  String get weightLabel;

  /// No description provided for @unit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get unit;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @addButton.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addButton;

  /// No description provided for @saveButton.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveButton;

  /// No description provided for @exercises.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get exercises;

  /// No description provided for @noWorkoutsFound.
  ///
  /// In en, this message translates to:
  /// **'No workouts found'**
  String get noWorkoutsFound;

  /// No description provided for @createFirstWorkoutHint.
  ///
  /// In en, this message translates to:
  /// **'Build a plan once, then schedule it as often as you like.'**
  String get createFirstWorkoutHint;

  /// No description provided for @setWeightGoal.
  ///
  /// In en, this message translates to:
  /// **'Set Weight Goals'**
  String get setWeightGoal;

  /// No description provided for @calculateBMI.
  ///
  /// In en, this message translates to:
  /// **'Calculate BMI'**
  String get calculateBMI;

  /// No description provided for @currentWeight.
  ///
  /// In en, this message translates to:
  /// **'Current Weight'**
  String get currentWeight;

  /// No description provided for @weightProgress.
  ///
  /// In en, this message translates to:
  /// **'Weight Progress'**
  String get weightProgress;

  /// No description provided for @nutrition.
  ///
  /// In en, this message translates to:
  /// **'Nutrition'**
  String get nutrition;

  /// No description provided for @exerciseProgress.
  ///
  /// In en, this message translates to:
  /// **'Exercise Progress'**
  String get exerciseProgress;

  /// No description provided for @weightGoals.
  ///
  /// In en, this message translates to:
  /// **'Weight Goals'**
  String get weightGoals;

  /// No description provided for @startingWeight.
  ///
  /// In en, this message translates to:
  /// **'Starting Weight'**
  String get startingWeight;

  /// No description provided for @goalWeight.
  ///
  /// In en, this message translates to:
  /// **'Goal Weight'**
  String get goalWeight;

  /// No description provided for @enterStartingWeightHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 90'**
  String get enterStartingWeightHint;

  /// No description provided for @enterGoalWeightHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 75'**
  String get enterGoalWeightHint;

  /// No description provided for @pleaseEnterValidWeights.
  ///
  /// In en, this message translates to:
  /// **'Please enter valid weights'**
  String get pleaseEnterValidWeights;

  /// No description provided for @weightGoalsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Weight goals updated'**
  String get weightGoalsUpdated;

  /// No description provided for @saveWeightGoals.
  ///
  /// In en, this message translates to:
  /// **'Save Weight Goals'**
  String get saveWeightGoals;

  /// No description provided for @weightGoalsSaved.
  ///
  /// In en, this message translates to:
  /// **'Weight goals saved'**
  String get weightGoalsSaved;

  /// No description provided for @estimatedCompletion.
  ///
  /// In en, this message translates to:
  /// **'Estimated Completion'**
  String get estimatedCompletion;

  /// No description provided for @movingAwayFromGoal.
  ///
  /// In en, this message translates to:
  /// **'Moving away from goal'**
  String get movingAwayFromGoal;

  /// No description provided for @weightStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get weightStarting;

  /// No description provided for @weightCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get weightCurrent;

  /// No description provided for @weightToGo.
  ///
  /// In en, this message translates to:
  /// **'To Go'**
  String get weightToGo;

  /// No description provided for @weightComplete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get weightComplete;

  /// No description provided for @weightGained.
  ///
  /// In en, this message translates to:
  /// **'Gained'**
  String get weightGained;

  /// No description provided for @weightGoalLabel.
  ///
  /// In en, this message translates to:
  /// **'Goal'**
  String get weightGoalLabel;

  /// No description provided for @completionLessThanWeek.
  ///
  /// In en, this message translates to:
  /// **'Less than a week away!'**
  String get completionLessThanWeek;

  /// No description provided for @completionWeeks.
  ///
  /// In en, this message translates to:
  /// **'About {n} week(s) away'**
  String completionWeeks(int n);

  /// No description provided for @completionMonths.
  ///
  /// In en, this message translates to:
  /// **'About {n} month(s) away'**
  String completionMonths(int n);

  /// No description provided for @completionYears.
  ///
  /// In en, this message translates to:
  /// **'About {n} year(s) away'**
  String completionYears(int n);

  /// No description provided for @errorLoadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Error loading progress: {error}'**
  String errorLoadingProgress(Object error);

  /// No description provided for @addBreakfast.
  ///
  /// In en, this message translates to:
  /// **'Add Breakfast'**
  String get addBreakfast;

  /// No description provided for @addLunch.
  ///
  /// In en, this message translates to:
  /// **'Add Lunch'**
  String get addLunch;

  /// No description provided for @addDinner.
  ///
  /// In en, this message translates to:
  /// **'Add Dinner'**
  String get addDinner;

  /// No description provided for @addSnack.
  ///
  /// In en, this message translates to:
  /// **'Add Snack'**
  String get addSnack;

  /// No description provided for @addWeight.
  ///
  /// In en, this message translates to:
  /// **'Add Weight'**
  String get addWeight;

  /// No description provided for @hideFromRecents.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from recents'**
  String hideFromRecents(String name);

  /// No description provided for @quickAddFood.
  ///
  /// In en, this message translates to:
  /// **'Quick add {name}'**
  String quickAddFood(String name);

  /// No description provided for @createTemplateAction.
  ///
  /// In en, this message translates to:
  /// **'Create template'**
  String get createTemplateAction;

  /// No description provided for @allTime.
  ///
  /// In en, this message translates to:
  /// **'All Time'**
  String get allTime;

  /// No description provided for @dailyCalories.
  ///
  /// In en, this message translates to:
  /// **'Daily Calories'**
  String get dailyCalories;

  /// No description provided for @todaysWorkout.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Workout'**
  String get todaysWorkout;

  /// No description provided for @errorLoadingWorkout.
  ///
  /// In en, this message translates to:
  /// **'Error loading workout: {error}'**
  String errorLoadingWorkout(Object error);

  /// No description provided for @calorieTrend.
  ///
  /// In en, this message translates to:
  /// **'Calorie Trend'**
  String get calorieTrend;

  /// No description provided for @avgCalories.
  ///
  /// In en, this message translates to:
  /// **'Avg Calories'**
  String get avgCalories;

  /// No description provided for @calPerDay.
  ///
  /// In en, this message translates to:
  /// **'kcal/day'**
  String get calPerDay;

  /// No description provided for @noNutritionDataYet.
  ///
  /// In en, this message translates to:
  /// **'No nutrition data yet'**
  String get noNutritionDataYet;

  /// No description provided for @sevenDays.
  ///
  /// In en, this message translates to:
  /// **'7 Days'**
  String get sevenDays;

  /// No description provided for @thirtyDays.
  ///
  /// In en, this message translates to:
  /// **'30 Days'**
  String get thirtyDays;

  /// No description provided for @ninetyDays.
  ///
  /// In en, this message translates to:
  /// **'90 Days'**
  String get ninetyDays;

  /// No description provided for @timeRange.
  ///
  /// In en, this message translates to:
  /// **'Time Range'**
  String get timeRange;

  /// No description provided for @weeklyAverages.
  ///
  /// In en, this message translates to:
  /// **'Weekly Averages'**
  String get weeklyAverages;

  /// No description provided for @daysOnTarget.
  ///
  /// In en, this message translates to:
  /// **'Days on Target'**
  String get daysOnTarget;

  /// No description provided for @currentStreak.
  ///
  /// In en, this message translates to:
  /// **'Current Streak'**
  String get currentStreak;

  /// No description provided for @longestStreak.
  ///
  /// In en, this message translates to:
  /// **'Longest Streak'**
  String get longestStreak;

  /// No description provided for @logMealsProgress.
  ///
  /// In en, this message translates to:
  /// **'Log Meals'**
  String get logMealsProgress;

  /// No description provided for @completeWorkoutsProgress.
  ///
  /// In en, this message translates to:
  /// **'Complete Workouts'**
  String get completeWorkoutsProgress;

  /// No description provided for @summaryStatistics.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get summaryStatistics;

  /// No description provided for @myFoods.
  ///
  /// In en, this message translates to:
  /// **'My Foods'**
  String get myFoods;

  /// No description provided for @onlineResults.
  ///
  /// In en, this message translates to:
  /// **'Online Results'**
  String get onlineResults;

  /// No description provided for @editPortion.
  ///
  /// In en, this message translates to:
  /// **'Edit Portion'**
  String get editPortion;

  /// No description provided for @portionGrams.
  ///
  /// In en, this message translates to:
  /// **'Portion (g)'**
  String get portionGrams;

  /// No description provided for @updatePortion.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updatePortion;

  /// No description provided for @updateButton.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateButton;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @couldNotReachFoodDatabase.
  ///
  /// In en, this message translates to:
  /// **'Could not reach food database'**
  String get couldNotReachFoodDatabase;

  /// No description provided for @noResultsFor.
  ///
  /// In en, this message translates to:
  /// **'No results for \"{query}\"'**
  String noResultsFor(String query);

  /// No description provided for @barcodeNotSupportedOnWeb.
  ///
  /// In en, this message translates to:
  /// **'Barcode scanning not supported on web'**
  String get barcodeNotSupportedOnWeb;

  /// No description provided for @scan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get scan;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @mealTemplates.
  ///
  /// In en, this message translates to:
  /// **'Meal Templates'**
  String get mealTemplates;

  /// No description provided for @createTemplate.
  ///
  /// In en, this message translates to:
  /// **'Create Template'**
  String get createTemplate;

  /// No description provided for @createMealTemplate.
  ///
  /// In en, this message translates to:
  /// **'Create Meal Template'**
  String get createMealTemplate;

  /// No description provided for @deleteTemplate.
  ///
  /// In en, this message translates to:
  /// **'Delete Template'**
  String get deleteTemplate;

  /// No description provided for @deleteTemplateQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this template?'**
  String get deleteTemplateQuestion;

  /// No description provided for @noTemplatesFound.
  ///
  /// In en, this message translates to:
  /// **'No templates found'**
  String get noTemplatesFound;

  /// No description provided for @createTemplateHint.
  ///
  /// In en, this message translates to:
  /// **'Save a meal you log often and add it in one tap.'**
  String get createTemplateHint;

  /// No description provided for @saveTemplate.
  ///
  /// In en, this message translates to:
  /// **'Save Template'**
  String get saveTemplate;

  /// No description provided for @templateName.
  ///
  /// In en, this message translates to:
  /// **'Template Name'**
  String get templateName;

  /// No description provided for @pleaseAddAtLeastOneFood.
  ///
  /// In en, this message translates to:
  /// **'Please add at least one food'**
  String get pleaseAddAtLeastOneFood;

  /// No description provided for @templateCreatedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Template created successfully'**
  String get templateCreatedSuccessfully;

  /// No description provided for @addedToTemplate.
  ///
  /// In en, this message translates to:
  /// **'Added {name} to template'**
  String addedToTemplate(String name);

  /// No description provided for @templateApplied.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" applied to {category}'**
  String templateApplied(String name, String category);

  /// No description provided for @errorApplyingTemplate.
  ///
  /// In en, this message translates to:
  /// **'Error applying template: {error}'**
  String errorApplyingTemplate(Object error);

  /// No description provided for @errorCreatingTemplate.
  ///
  /// In en, this message translates to:
  /// **'Error creating template: {error}'**
  String errorCreatingTemplate(Object error);

  /// No description provided for @errorScanningBarcode.
  ///
  /// In en, this message translates to:
  /// **'Error scanning barcode: {error}'**
  String errorScanningBarcode(Object error);

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @applyTemplate.
  ///
  /// In en, this message translates to:
  /// **'Apply Template'**
  String get applyTemplate;

  /// No description provided for @applyTemplateQuestion.
  ///
  /// In en, this message translates to:
  /// **'Apply this template?'**
  String get applyTemplateQuestion;

  /// No description provided for @addToTemplate.
  ///
  /// In en, this message translates to:
  /// **'Add to Template'**
  String get addToTemplate;

  /// No description provided for @addWeightRecord.
  ///
  /// In en, this message translates to:
  /// **'Add Weight Record'**
  String get addWeightRecord;

  /// No description provided for @addWeightRecordTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Weight'**
  String get addWeightRecordTitle;

  /// No description provided for @editWeightRecord.
  ///
  /// In en, this message translates to:
  /// **'Edit Weight Record'**
  String get editWeightRecord;

  /// No description provided for @deleteWeightRecord.
  ///
  /// In en, this message translates to:
  /// **'Delete Weight Record'**
  String get deleteWeightRecord;

  /// No description provided for @deleteWeightRecordConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this weight record?'**
  String get deleteWeightRecordConfirm;

  /// No description provided for @noWeightRecordsYet.
  ///
  /// In en, this message translates to:
  /// **'No weight records yet'**
  String get noWeightRecordsYet;

  /// No description provided for @weightNoGoalSet.
  ///
  /// In en, this message translates to:
  /// **'No goal set yet. Tap edit to add one.'**
  String get weightNoGoalSet;

  /// No description provided for @logWeightFirst.
  ///
  /// In en, this message translates to:
  /// **'Log your weight first, then calculate a target.'**
  String get logWeightFirst;

  /// No description provided for @invalidWeight.
  ///
  /// In en, this message translates to:
  /// **'Invalid weight'**
  String get invalidWeight;

  /// No description provided for @weightCalorieCorrelation.
  ///
  /// In en, this message translates to:
  /// **'Weight & Calorie Correlation'**
  String get weightCalorieCorrelation;

  /// No description provided for @maxWeight.
  ///
  /// In en, this message translates to:
  /// **'Max Weight'**
  String get maxWeight;

  /// No description provided for @workoutProgress.
  ///
  /// In en, this message translates to:
  /// **'Workout Progress'**
  String get workoutProgress;

  /// No description provided for @workoutComplete.
  ///
  /// In en, this message translates to:
  /// **'Workout Complete!'**
  String get workoutComplete;

  /// No description provided for @workoutNotes.
  ///
  /// In en, this message translates to:
  /// **'Workout Notes'**
  String get workoutNotes;

  /// No description provided for @coachNote.
  ///
  /// In en, this message translates to:
  /// **'Coach\'s note'**
  String get coachNote;

  /// No description provided for @workoutDayHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Monday'**
  String get workoutDayHint;

  /// No description provided for @workoutSummaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Workout Summary'**
  String get workoutSummaryLabel;

  /// No description provided for @workoutHasNoExercises.
  ///
  /// In en, this message translates to:
  /// **'This workout has no exercises'**
  String get workoutHasNoExercises;

  /// No description provided for @workoutFrequency.
  ///
  /// In en, this message translates to:
  /// **'Workout Frequency'**
  String get workoutFrequency;

  /// No description provided for @workoutDeleted.
  ///
  /// In en, this message translates to:
  /// **'Workout deleted'**
  String get workoutDeleted;

  /// No description provided for @workoutDetailsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Workout details updated'**
  String get workoutDetailsUpdated;

  /// No description provided for @workoutPlanSetActive.
  ///
  /// In en, this message translates to:
  /// **'Plan set as active'**
  String get workoutPlanSetActive;

  /// No description provided for @workoutPlanNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. My 5-Day Split'**
  String get workoutPlanNameHint;

  /// No description provided for @workoutAddedToPlan.
  ///
  /// In en, this message translates to:
  /// **'Workout added to plan'**
  String get workoutAddedToPlan;

  /// No description provided for @workoutRemovedFromPlan.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" removed from plan'**
  String workoutRemovedFromPlan(String name);

  /// No description provided for @workoutRenamedTo.
  ///
  /// In en, this message translates to:
  /// **'Workout renamed to \"{name}\"'**
  String workoutRenamedTo(String name);

  /// No description provided for @workoutPostponedTo.
  ///
  /// In en, this message translates to:
  /// **'Workout postponed to {date}'**
  String workoutPostponedTo(String date);

  /// No description provided for @deleteWorkoutConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteWorkoutConfirmation(String name);

  /// No description provided for @deleteWorkout.
  ///
  /// In en, this message translates to:
  /// **'Delete Workout'**
  String get deleteWorkout;

  /// No description provided for @editWorkoutName.
  ///
  /// In en, this message translates to:
  /// **'Edit Workout Name'**
  String get editWorkoutName;

  /// No description provided for @editWorkoutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Workouts'**
  String get editWorkoutsTitle;

  /// No description provided for @editWorkoutDetailsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit workout details'**
  String get editWorkoutDetailsTooltip;

  /// No description provided for @manageWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Manage Workouts'**
  String get manageWorkouts;

  /// No description provided for @createFirstWorkout.
  ///
  /// In en, this message translates to:
  /// **'Create your first workout'**
  String get createFirstWorkout;

  /// No description provided for @noWorkoutsAddedYet.
  ///
  /// In en, this message translates to:
  /// **'No workouts added yet'**
  String get noWorkoutsAddedYet;

  /// No description provided for @noWorkoutsAvailableToAdd.
  ///
  /// In en, this message translates to:
  /// **'No workouts available to add'**
  String get noWorkoutsAvailableToAdd;

  /// No description provided for @noWorkoutsInPlanYet.
  ///
  /// In en, this message translates to:
  /// **'No workouts in this plan yet'**
  String get noWorkoutsInPlanYet;

  /// No description provided for @noWorkoutPlansFound.
  ///
  /// In en, this message translates to:
  /// **'No workout plans found'**
  String get noWorkoutPlansFound;

  /// No description provided for @noWorkoutDataYet.
  ///
  /// In en, this message translates to:
  /// **'No workout data yet'**
  String get noWorkoutDataYet;

  /// No description provided for @addWorkoutToPlanTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Workout to Plan'**
  String get addWorkoutToPlanTitle;

  /// No description provided for @addWorkoutsToBuildCycle.
  ///
  /// In en, this message translates to:
  /// **'Add workouts to build your cycle'**
  String get addWorkoutsToBuildCycle;

  /// No description provided for @removeWorkoutFromPlan.
  ///
  /// In en, this message translates to:
  /// **'Remove from Plan'**
  String get removeWorkoutFromPlan;

  /// No description provided for @removeWorkoutFromPlanTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove workout from plan'**
  String get removeWorkoutFromPlanTooltip;

  /// No description provided for @removeWorkoutFromPlanConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove \"{name}\" from plan?'**
  String removeWorkoutFromPlanConfirm(String name);

  /// No description provided for @failedToRemoveWorkoutFromPlan.
  ///
  /// In en, this message translates to:
  /// **'Failed to remove workout from plan: {error}'**
  String failedToRemoveWorkoutFromPlan(Object error);

  /// No description provided for @openPlanEditor.
  ///
  /// In en, this message translates to:
  /// **'Open Plan Editor'**
  String get openPlanEditor;

  /// No description provided for @deletePlanTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete plan'**
  String get deletePlanTooltip;

  /// No description provided for @setActive.
  ///
  /// In en, this message translates to:
  /// **'Set Active'**
  String get setActive;

  /// No description provided for @activatePlan.
  ///
  /// In en, this message translates to:
  /// **'Activate Plan'**
  String get activatePlan;

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// No description provided for @activePlanBadge.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get activePlanBadge;

  /// No description provided for @noWorkoutDataYetLabel.
  ///
  /// In en, this message translates to:
  /// **'No data yet'**
  String get noWorkoutDataYetLabel;

  /// No description provided for @nameYourWorkoutPlan.
  ///
  /// In en, this message translates to:
  /// **'Name Your Workout Plan'**
  String get nameYourWorkoutPlan;

  /// No description provided for @chooseMemorableName.
  ///
  /// In en, this message translates to:
  /// **'Choose a memorable name'**
  String get chooseMemorableName;

  /// No description provided for @workoutPlanNameHintAlt.
  ///
  /// In en, this message translates to:
  /// **'e.g. Summer Shred'**
  String get workoutPlanNameHintAlt;

  /// No description provided for @buildYourCycle.
  ///
  /// In en, this message translates to:
  /// **'Build Your Cycle'**
  String get buildYourCycle;

  /// No description provided for @stepStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get stepStart;

  /// No description provided for @stepCycle.
  ///
  /// In en, this message translates to:
  /// **'Cycle'**
  String get stepCycle;

  /// No description provided for @stepName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get stepName;

  /// No description provided for @whenToBeginProgram.
  ///
  /// In en, this message translates to:
  /// **'When to Begin Program'**
  String get whenToBeginProgram;

  /// No description provided for @chooseStartDate.
  ///
  /// In en, this message translates to:
  /// **'Choose a start date'**
  String get chooseStartDate;

  /// No description provided for @weightEntryDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get weightEntryDateLabel;

  /// No description provided for @startDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Start Date'**
  String get startDateLabel;

  /// No description provided for @scheduledWorkoutLabel.
  ///
  /// In en, this message translates to:
  /// **'Scheduled Workout'**
  String get scheduledWorkoutLabel;

  /// No description provided for @planScheduledForWeeks.
  ///
  /// In en, this message translates to:
  /// **'Sessions are scheduled for {weeks, plural, =1{1 week} other{{weeks} weeks}} from this date.'**
  String planScheduledForWeeks(int weeks);

  /// No description provided for @upcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get upcoming;

  /// No description provided for @skipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get skipped;

  /// No description provided for @jumpTo.
  ///
  /// In en, this message translates to:
  /// **'Jump To'**
  String get jumpTo;

  /// No description provided for @postponeWorkout.
  ///
  /// In en, this message translates to:
  /// **'Postpone Workout'**
  String get postponeWorkout;

  /// No description provided for @move.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get move;

  /// No description provided for @skipWorkout.
  ///
  /// In en, this message translates to:
  /// **'Skip Workout'**
  String get skipWorkout;

  /// No description provided for @viewLabel.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get viewLabel;

  /// No description provided for @dayCycleLength.
  ///
  /// In en, this message translates to:
  /// **'{n}-day cycle'**
  String dayCycleLength(int n);

  /// No description provided for @exerciseFeelingHint.
  ///
  /// In en, this message translates to:
  /// **'How did it feel?'**
  String get exerciseFeelingHint;

  /// No description provided for @exerciseNotes.
  ///
  /// In en, this message translates to:
  /// **'Exercise Notes'**
  String get exerciseNotes;

  /// No description provided for @exerciseRemovedFromWorkout.
  ///
  /// In en, this message translates to:
  /// **'Exercise removed'**
  String get exerciseRemovedFromWorkout;

  /// No description provided for @exercisesSummary.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get exercisesSummary;

  /// No description provided for @noExercisesCount.
  ///
  /// In en, this message translates to:
  /// **'No exercises'**
  String get noExercisesCount;

  /// No description provided for @noPreviousDataForSet.
  ///
  /// In en, this message translates to:
  /// **'No previous data for this set'**
  String get noPreviousDataForSet;

  /// No description provided for @prevExercise.
  ///
  /// In en, this message translates to:
  /// **'Previous Exercise'**
  String get prevExercise;

  /// No description provided for @nextExercise.
  ///
  /// In en, this message translates to:
  /// **'Next Exercise'**
  String get nextExercise;

  /// No description provided for @nextSet.
  ///
  /// In en, this message translates to:
  /// **'Next Set'**
  String get nextSet;

  /// No description provided for @currentSetLabel.
  ///
  /// In en, this message translates to:
  /// **'Current Set'**
  String get currentSetLabel;

  /// No description provided for @restTimer.
  ///
  /// In en, this message translates to:
  /// **'Rest Timer'**
  String get restTimer;

  /// No description provided for @restTimerSetting.
  ///
  /// In en, this message translates to:
  /// **'Rest Timer'**
  String get restTimerSetting;

  /// No description provided for @restTimerSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-start after completing a set'**
  String get restTimerSettingSubtitle;

  /// No description provided for @setTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Set type'**
  String get setTypeLabel;

  /// No description provided for @setTypeNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get setTypeNormal;

  /// No description provided for @setTypeWarmup.
  ///
  /// In en, this message translates to:
  /// **'Warm-up'**
  String get setTypeWarmup;

  /// No description provided for @setTypeDropset.
  ///
  /// In en, this message translates to:
  /// **'Drop set'**
  String get setTypeDropset;

  /// No description provided for @setTypeFailure.
  ///
  /// In en, this message translates to:
  /// **'Failure'**
  String get setTypeFailure;

  /// No description provided for @sideLabel.
  ///
  /// In en, this message translates to:
  /// **'Side'**
  String get sideLabel;

  /// No description provided for @sideBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get sideBoth;

  /// No description provided for @sideLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get sideLeft;

  /// No description provided for @sideRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get sideRight;

  /// No description provided for @rpeTrackingSetting.
  ///
  /// In en, this message translates to:
  /// **'Track RPE'**
  String get rpeTrackingSetting;

  /// No description provided for @rpeTrackingSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Log Rate of Perceived Exertion (6–10) for each set'**
  String get rpeTrackingSettingSubtitle;

  /// No description provided for @rpeLabel.
  ///
  /// In en, this message translates to:
  /// **'RPE'**
  String get rpeLabel;

  /// No description provided for @lastTime.
  ///
  /// In en, this message translates to:
  /// **'Last Time'**
  String get lastTime;

  /// No description provided for @planBest.
  ///
  /// In en, this message translates to:
  /// **'Best in This Plan'**
  String get planBest;

  /// No description provided for @workoutBest.
  ///
  /// In en, this message translates to:
  /// **'Best in This Workout'**
  String get workoutBest;

  /// No description provided for @allTimeBest.
  ///
  /// In en, this message translates to:
  /// **'All-Time Best'**
  String get allTimeBest;

  /// No description provided for @actual.
  ///
  /// In en, this message translates to:
  /// **'Actual'**
  String get actual;

  /// No description provided for @tapButtonToAddExercises.
  ///
  /// In en, this message translates to:
  /// **'Tap + to add exercises'**
  String get tapButtonToAddExercises;

  /// No description provided for @addExercisesToTemplate.
  ///
  /// In en, this message translates to:
  /// **'Add Exercises to Template'**
  String get addExercisesToTemplate;

  /// No description provided for @templateWorkoutLabel.
  ///
  /// In en, this message translates to:
  /// **'Template Workout'**
  String get templateWorkoutLabel;

  /// No description provided for @removeExerciseTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove Exercise'**
  String get removeExerciseTitle;

  /// No description provided for @removeExerciseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove exercise'**
  String get removeExerciseTooltip;

  /// No description provided for @setRemovedFromExercise.
  ///
  /// In en, this message translates to:
  /// **'Set removed'**
  String get setRemovedFromExercise;

  /// No description provided for @setAddedToExercise.
  ///
  /// In en, this message translates to:
  /// **'Set added'**
  String get setAddedToExercise;

  /// No description provided for @moreOptions.
  ///
  /// In en, this message translates to:
  /// **'More Options'**
  String get moreOptions;

  /// No description provided for @editName.
  ///
  /// In en, this message translates to:
  /// **'Edit Name'**
  String get editName;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @goBack.
  ///
  /// In en, this message translates to:
  /// **'Go Back'**
  String get goBack;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// No description provided for @custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// No description provided for @category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// No description provided for @streakDayCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String streakDayCount(int count);

  /// No description provided for @noteOptional.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get noteOptional;

  /// No description provided for @descriptionOptional.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get descriptionOptional;

  /// No description provided for @overallWorkoutHint.
  ///
  /// In en, this message translates to:
  /// **'Overall workout feel?'**
  String get overallWorkoutHint;

  /// No description provided for @completedWorkout.
  ///
  /// In en, this message translates to:
  /// **'Workout completed!'**
  String get completedWorkout;

  /// No description provided for @ageOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Age must be between {min} and {max}'**
  String ageOutOfRange(int min, int max);

  /// No description provided for @heightOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Height must be between {min} and {max} cm'**
  String heightOutOfRange(int min, int max);

  /// No description provided for @calorieGoalOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Calorie goal must be between {min} and {max} kcal'**
  String calorieGoalOutOfRange(int min, int max);

  /// No description provided for @weightOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Weight must be between {min} and {max} kg'**
  String weightOutOfRange(int min, int max);

  /// No description provided for @finishWorkout.
  ///
  /// In en, this message translates to:
  /// **'Finish workout'**
  String get finishWorkout;

  /// No description provided for @workoutDone.
  ///
  /// In en, this message translates to:
  /// **'Workout done'**
  String get workoutDone;

  /// No description provided for @startWorkout.
  ///
  /// In en, this message translates to:
  /// **'Start Workout'**
  String get startWorkout;

  /// No description provided for @bmiComingSoon.
  ///
  /// In en, this message translates to:
  /// **'BMI coming soon'**
  String get bmiComingSoon;

  /// No description provided for @importButton.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get importButton;

  /// No description provided for @importOptions.
  ///
  /// In en, this message translates to:
  /// **'Import Options'**
  String get importOptions;

  /// No description provided for @importFitNotes.
  ///
  /// In en, this message translates to:
  /// **'Import FitNotes'**
  String get importFitNotes;

  /// No description provided for @importFitNotesHint.
  ///
  /// In en, this message translates to:
  /// **'Import from FitNotes CSV export'**
  String get importFitNotesHint;

  /// No description provided for @verifiedFoodBadge.
  ///
  /// In en, this message translates to:
  /// **'Verified'**
  String get verifiedFoodBadge;

  /// No description provided for @adaptiveTdeeTitle.
  ///
  /// In en, this message translates to:
  /// **'Adaptive calorie target'**
  String get adaptiveTdeeTitle;

  /// No description provided for @adaptiveTdeeEstimate.
  ///
  /// In en, this message translates to:
  /// **'Estimated daily expenditure'**
  String get adaptiveTdeeEstimate;

  /// No description provided for @adaptiveTdeeRecommended.
  ///
  /// In en, this message translates to:
  /// **'Recommended daily target'**
  String get adaptiveTdeeRecommended;

  /// No description provided for @adaptiveTdeeBasis.
  ///
  /// In en, this message translates to:
  /// **'Based on {days} days of weight and food logs'**
  String adaptiveTdeeBasis(int days);

  /// No description provided for @adaptiveTdeeInsufficient.
  ///
  /// In en, this message translates to:
  /// **'Log your weight and food for at least 2 weeks to unlock an adaptive calorie target.'**
  String get adaptiveTdeeInsufficient;

  /// No description provided for @adaptiveTdeeUncertainty.
  ///
  /// In en, this message translates to:
  /// **'Estimate quality depends on logging consistency — under-logging inflates it.'**
  String get adaptiveTdeeUncertainty;

  /// No description provided for @adaptiveTdeeNotMedicalAdvice.
  ///
  /// In en, this message translates to:
  /// **'ForgeForm is not medical advice. Talk to a doctor before large changes to your diet or training, especially if you are pregnant, have a health condition or have had an eating disorder.'**
  String get adaptiveTdeeNotMedicalAdvice;

  /// No description provided for @adaptiveTdeeApply.
  ///
  /// In en, this message translates to:
  /// **'Apply as daily goal'**
  String get adaptiveTdeeApply;

  /// No description provided for @adaptiveTdeeApplied.
  ///
  /// In en, this message translates to:
  /// **'Daily calorie goal updated to {kcal} kcal'**
  String adaptiveTdeeApplied(int kcal);

  /// No description provided for @exportSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Data export'**
  String get exportSectionLabel;

  /// No description provided for @exportWorkoutsCsv.
  ///
  /// In en, this message translates to:
  /// **'Export workouts (CSV)'**
  String get exportWorkoutsCsv;

  /// No description provided for @exportWeightCsv.
  ///
  /// In en, this message translates to:
  /// **'Export weight history (CSV)'**
  String get exportWeightCsv;

  /// No description provided for @exportNutritionCsv.
  ///
  /// In en, this message translates to:
  /// **'Export nutrition (CSV)'**
  String get exportNutritionCsv;

  /// No description provided for @exportFullJson.
  ///
  /// In en, this message translates to:
  /// **'Export all data (JSON)'**
  String get exportFullJson;

  /// No description provided for @exportFullJsonHint.
  ///
  /// In en, this message translates to:
  /// **'Complete backup of your local data'**
  String get exportFullJsonHint;

  /// No description provided for @exportSaved.
  ///
  /// In en, this message translates to:
  /// **'Export saved'**
  String get exportSaved;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed'**
  String get exportFailed;

  /// No description provided for @importingWorkoutHistory.
  ///
  /// In en, this message translates to:
  /// **'Importing workout history...'**
  String get importingWorkoutHistory;

  /// No description provided for @importComplete.
  ///
  /// In en, this message translates to:
  /// **'Import Complete'**
  String get importComplete;

  /// No description provided for @readyToImport.
  ///
  /// In en, this message translates to:
  /// **'Ready to Import'**
  String get readyToImport;

  /// No description provided for @noValidDataInFile.
  ///
  /// In en, this message translates to:
  /// **'No valid data found in file'**
  String get noValidDataInFile;

  /// No description provided for @selectCsvFile.
  ///
  /// In en, this message translates to:
  /// **'Select CSV File'**
  String get selectCsvFile;

  /// No description provided for @csvSelectFileButton.
  ///
  /// In en, this message translates to:
  /// **'Select File'**
  String get csvSelectFileButton;

  /// No description provided for @csvImportExercisesButton.
  ///
  /// In en, this message translates to:
  /// **'Import Exercises'**
  String get csvImportExercisesButton;

  /// No description provided for @csvFormatTitle.
  ///
  /// In en, this message translates to:
  /// **'CSV Format'**
  String get csvFormatTitle;

  /// No description provided for @csvFormatDescription.
  ///
  /// In en, this message translates to:
  /// **'Import exercises from a CSV file'**
  String get csvFormatDescription;

  /// No description provided for @csvCreateWorkoutHint.
  ///
  /// In en, this message translates to:
  /// **'Create workout from CSV'**
  String get csvCreateWorkoutHint;

  /// No description provided for @csvPleaseSelectFile.
  ///
  /// In en, this message translates to:
  /// **'Please select a file'**
  String get csvPleaseSelectFile;

  /// No description provided for @csvImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing...'**
  String get csvImporting;

  /// No description provided for @totalWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Total Workouts'**
  String get totalWorkouts;

  /// No description provided for @avgSets.
  ///
  /// In en, this message translates to:
  /// **'Avg Sets'**
  String get avgSets;

  /// No description provided for @avgPerWeek.
  ///
  /// In en, this message translates to:
  /// **'Avg / Week'**
  String get avgPerWeek;

  /// No description provided for @uniqueExercisesLabel.
  ///
  /// In en, this message translates to:
  /// **'Unique Exercises'**
  String get uniqueExercisesLabel;

  /// No description provided for @unknownExercise.
  ///
  /// In en, this message translates to:
  /// **'Unknown Exercise'**
  String get unknownExercise;

  /// No description provided for @exerciseXofY.
  ///
  /// In en, this message translates to:
  /// **'Exercise {x} of {y}'**
  String exerciseXofY(int x, int y);

  /// No description provided for @exerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 exercise} other{{n} exercises}}'**
  String exerciseCount(int n);

  /// No description provided for @setCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 set} other{{n} sets}}'**
  String setCount(int n);

  /// No description provided for @exercisesAndSets.
  ///
  /// In en, this message translates to:
  /// **'{exercises, plural, =1{1 exercise} other{{exercises} exercises}}, {sets, plural, =1{1 set} other{{sets} sets}}'**
  String exercisesAndSets(int exercises, int sets);

  /// No description provided for @exerciseAddedToWorkout.
  ///
  /// In en, this message translates to:
  /// **'{name} added to workout'**
  String exerciseAddedToWorkout(String name);

  /// No description provided for @failedToAddExercise.
  ///
  /// In en, this message translates to:
  /// **'Failed to add exercise: {error}'**
  String failedToAddExercise(Object error);

  /// No description provided for @failedToAddSet.
  ///
  /// In en, this message translates to:
  /// **'Failed to add set: {error}'**
  String failedToAddSet(Object error);

  /// No description provided for @failedToRemoveExercise.
  ///
  /// In en, this message translates to:
  /// **'Failed to remove exercise: {error}'**
  String failedToRemoveExercise(Object error);

  /// No description provided for @errorCompletingWorkout.
  ///
  /// In en, this message translates to:
  /// **'Error completing workout: {error}'**
  String errorCompletingWorkout(Object error);

  /// No description provided for @errorUpdatingDetails.
  ///
  /// In en, this message translates to:
  /// **'Error updating details: {error}'**
  String errorUpdatingDetails(Object error);

  /// No description provided for @errorUpdatingName.
  ///
  /// In en, this message translates to:
  /// **'Error updating name: {error}'**
  String errorUpdatingName(Object error);

  /// No description provided for @createdExercises.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 exercise created} other{{n} exercises created}}'**
  String createdExercises(int n);

  /// No description provided for @importedSessions.
  ///
  /// In en, this message translates to:
  /// **'{n} session(s) imported'**
  String importedSessions(int n);

  /// No description provided for @importedSets.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 set imported} other{{n} sets imported}}'**
  String importedSets(int n);

  /// No description provided for @importedWorkoutsCreated.
  ///
  /// In en, this message translates to:
  /// **'{n} workout(s) created'**
  String importedWorkoutsCreated(int n);

  /// No description provided for @newExercisesWillBeCreated.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 new exercise will be created} other{{n} new exercises will be created}}'**
  String newExercisesWillBeCreated(int n);

  /// No description provided for @sessionsCount.
  ///
  /// In en, this message translates to:
  /// **'{n} session(s)'**
  String sessionsCount(int n);

  /// No description provided for @setsCount.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 set} other{{n} sets}}'**
  String setsCount(int n);

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String importFailed(Object error);

  /// No description provided for @csvExercisesAdded.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 exercise added} other{{n} exercises added}}'**
  String csvExercisesAdded(int n);

  /// No description provided for @csvExercisesSkipped.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 exercise skipped} other{{n} exercises skipped}}'**
  String csvExercisesSkipped(int n);

  /// No description provided for @nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// No description provided for @goodMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning!'**
  String get goodMorning;

  /// No description provided for @goodAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon!'**
  String get goodAfternoon;

  /// No description provided for @goodEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening!'**
  String get goodEvening;

  /// No description provided for @onboardingWelcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your personal fitness companion'**
  String get onboardingWelcomeSubtitle;

  /// No description provided for @onboardingCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get onboardingCreateAccount;

  /// No description provided for @profileSetupSkip.
  ///
  /// In en, this message translates to:
  /// **'Set up later'**
  String get profileSetupSkip;

  /// "Sign in" is joined by a no-break space, so a narrow line breaks after the question instead of leaving "in" alone.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get onboardingAlreadyHaveAccount;

  /// No description provided for @onboardingWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Track your nutrition, workouts and weight all in one place.'**
  String get onboardingWelcomeBody;

  /// No description provided for @onboardingFeatureWeight.
  ///
  /// In en, this message translates to:
  /// **'Weight Tracking'**
  String get onboardingFeatureWeight;

  /// No description provided for @onboardingProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'About You'**
  String get onboardingProfileTitle;

  /// No description provided for @onboardingProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'We\'ll use this to personalise your experience'**
  String get onboardingProfileSubtitle;

  /// No description provided for @onboardingGoalsTitle.
  ///
  /// In en, this message translates to:
  /// **'Your Goals'**
  String get onboardingGoalsTitle;

  /// No description provided for @onboardingGoalsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Tell us what you\'re working towards'**
  String get onboardingGoalsSubtitle;

  /// No description provided for @onboardingSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'You\'re all set!'**
  String get onboardingSummaryTitle;

  /// No description provided for @onboardingSummaryCaloriesLabel.
  ///
  /// In en, this message translates to:
  /// **'Estimated daily calorie target'**
  String get onboardingSummaryCaloriesLabel;

  /// No description provided for @onboardingGetStarted.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get onboardingGetStarted;

  /// No description provided for @undoSkip.
  ///
  /// In en, this message translates to:
  /// **'Undo Skip'**
  String get undoSkip;

  /// No description provided for @replaceExercise.
  ///
  /// In en, this message translates to:
  /// **'Replace Exercise'**
  String get replaceExercise;

  /// No description provided for @resumeWorkoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Resume workout?'**
  String get resumeWorkoutTitle;

  /// No description provided for @resumeWorkoutBody.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" was interrupted. Resume where you left off?'**
  String resumeWorkoutBody(String name);

  /// No description provided for @resumeWorkout.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resumeWorkout;

  /// No description provided for @discardWorkout.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discardWorkout;

  /// No description provided for @removeSupersetLink.
  ///
  /// In en, this message translates to:
  /// **'Remove from superset'**
  String get removeSupersetLink;

  /// No description provided for @superset.
  ///
  /// In en, this message translates to:
  /// **'Superset'**
  String get superset;

  /// No description provided for @supersetPickHint.
  ///
  /// In en, this message translates to:
  /// **'Select exercises for the superset'**
  String get supersetPickHint;

  /// No description provided for @targetReps.
  ///
  /// In en, this message translates to:
  /// **'Target Reps'**
  String get targetReps;

  /// No description provided for @targetRepsHint.
  ///
  /// In en, this message translates to:
  /// **'e.g., 8-12'**
  String get targetRepsHint;

  /// No description provided for @targetRepsHintLong.
  ///
  /// In en, this message translates to:
  /// **'e.g. 8 - 12'**
  String get targetRepsHintLong;

  /// No description provided for @targetWeightKg.
  ///
  /// In en, this message translates to:
  /// **'Target weight (kg)'**
  String get targetWeightKg;

  /// No description provided for @targetWeightHint.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get targetWeightHint;

  /// No description provided for @targetWeightOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a weight above 0 and up to {max} kg'**
  String targetWeightOutOfRange(int max);

  /// No description provided for @createWorkoutPlan.
  ///
  /// In en, this message translates to:
  /// **'Create Workout Plan'**
  String get createWorkoutPlan;

  /// No description provided for @planName.
  ///
  /// In en, this message translates to:
  /// **'Plan Name'**
  String get planName;

  /// No description provided for @planNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g., Beginner Strength Program'**
  String get planNameHint;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @foods.
  ///
  /// In en, this message translates to:
  /// **'Foods'**
  String get foods;

  /// No description provided for @addFromScheduledWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Add from Scheduled Workouts'**
  String get addFromScheduledWorkouts;

  /// No description provided for @importCsvWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Import CSV Workouts'**
  String get importCsvWorkouts;

  /// No description provided for @startTimer.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get startTimer;

  /// No description provided for @pauseTimer.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pauseTimer;

  /// No description provided for @resetTimer.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get resetTimer;

  /// No description provided for @stopTimer.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopTimer;

  /// No description provided for @restTimeComplete.
  ///
  /// In en, this message translates to:
  /// **'Rest time complete! 💪'**
  String get restTimeComplete;

  /// No description provided for @selectFood.
  ///
  /// In en, this message translates to:
  /// **'Select Food'**
  String get selectFood;

  /// No description provided for @doneCount.
  ///
  /// In en, this message translates to:
  /// **'Done ({count})'**
  String doneCount(int count);

  /// No description provided for @searchFoods.
  ///
  /// In en, this message translates to:
  /// **'Search Foods'**
  String get searchFoods;

  /// No description provided for @noLocalFoodsFound.
  ///
  /// In en, this message translates to:
  /// **'No local foods found'**
  String get noLocalFoodsFound;

  /// No description provided for @enterSearchTermsOnline.
  ///
  /// In en, this message translates to:
  /// **'Enter search terms to find foods online'**
  String get enterSearchTermsOnline;

  /// No description provided for @noResultsFoundSearch.
  ///
  /// In en, this message translates to:
  /// **'No results found for this search'**
  String get noResultsFoundSearch;

  /// No description provided for @tryUsingMoreGeneralTerms.
  ///
  /// In en, this message translates to:
  /// **'Try using more general terms or check spelling'**
  String get tryUsingMoreGeneralTerms;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try Again'**
  String get tryAgain;

  /// No description provided for @noFoodsAdded.
  ///
  /// In en, this message translates to:
  /// **'No foods added yet'**
  String get noFoodsAdded;

  /// No description provided for @saveChanges.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChanges;

  /// No description provided for @pleaseEnterName.
  ///
  /// In en, this message translates to:
  /// **'Please enter a name'**
  String get pleaseEnterName;

  /// No description provided for @barcodeNotSupportedMobile.
  ///
  /// In en, this message translates to:
  /// **'Barcode scanning is only supported on mobile devices.'**
  String get barcodeNotSupportedMobile;

  /// No description provided for @barcodeNotSupportedWeb.
  ///
  /// In en, this message translates to:
  /// **'Barcode scanning is not supported on web'**
  String get barcodeNotSupportedWeb;

  /// No description provided for @selectWorkoutDates.
  ///
  /// In en, this message translates to:
  /// **'Select Workout Dates'**
  String get selectWorkoutDates;

  /// No description provided for @useSelectedDates.
  ///
  /// In en, this message translates to:
  /// **'Use selected dates'**
  String get useSelectedDates;

  /// No description provided for @searchExercises.
  ///
  /// In en, this message translates to:
  /// **'Search exercises'**
  String get searchExercises;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @torchOn.
  ///
  /// In en, this message translates to:
  /// **'Turn flashlight on'**
  String get torchOn;

  /// No description provided for @torchOff.
  ///
  /// In en, this message translates to:
  /// **'Turn flashlight off'**
  String get torchOff;

  /// No description provided for @invalidAgeHeight.
  ///
  /// In en, this message translates to:
  /// **'Please enter valid age and height'**
  String get invalidAgeHeight;

  /// No description provided for @searchOnlineTab.
  ///
  /// In en, this message translates to:
  /// **'Search Online'**
  String get searchOnlineTab;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get login;

  /// No description provided for @register.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get register;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get confirmPassword;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @firstName.
  ///
  /// In en, this message translates to:
  /// **'First Name'**
  String get firstName;

  /// No description provided for @lastName.
  ///
  /// In en, this message translates to:
  /// **'Last Name'**
  String get lastName;

  /// No description provided for @dateOfBirth.
  ///
  /// In en, this message translates to:
  /// **'Date of Birth'**
  String get dateOfBirth;

  /// No description provided for @selectDateOfBirth.
  ///
  /// In en, this message translates to:
  /// **'Select Date of Birth'**
  String get selectDateOfBirth;

  /// No description provided for @loginToYourAccount.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get loginToYourAccount;

  /// No description provided for @createYourAccount.
  ///
  /// In en, this message translates to:
  /// **'Create your account'**
  String get createYourAccount;

  /// No description provided for @noAccountQuestion.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get noAccountQuestion;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDoNotMatch;

  /// No description provided for @pleaseSelectDateOfBirth.
  ///
  /// In en, this message translates to:
  /// **'Please select a date of birth'**
  String get pleaseSelectDateOfBirth;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get fieldRequired;

  /// No description provided for @invalidEmailFormat.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get invalidEmailFormat;

  /// No description provided for @passwordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters'**
  String get passwordTooShort;

  /// No description provided for @minimumAgeRequired.
  ///
  /// In en, this message translates to:
  /// **'You must be at least 16 years old'**
  String get minimumAgeRequired;

  /// No description provided for @freeChoiceMode.
  ///
  /// In en, this message translates to:
  /// **'Free Choice Mode'**
  String get freeChoiceMode;

  /// No description provided for @freeChoiceModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pick workouts manually for each day'**
  String get freeChoiceModeSubtitle;

  /// No description provided for @cycleModeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Workouts follow a repeating cycle'**
  String get cycleModeSubtitle;

  /// No description provided for @switchToFreeChoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to Free Choice?'**
  String get switchToFreeChoiceTitle;

  /// No description provided for @switchToFreeChoiceBody.
  ///
  /// In en, this message translates to:
  /// **'All future scheduled workouts for this plan will be removed. You can pick workouts day by day.'**
  String get switchToFreeChoiceBody;

  /// No description provided for @switchToCyclePlanTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to Cycle Plan?'**
  String get switchToCyclePlanTitle;

  /// No description provided for @switchToCyclePlanBody.
  ///
  /// In en, this message translates to:
  /// **'Your cycle carries on after the last workout you did. Choose how long it runs.'**
  String get switchToCyclePlanBody;

  /// No description provided for @cycleResumesWith.
  ///
  /// In en, this message translates to:
  /// **'Starts with {workout} on {date}'**
  String cycleResumesWith(String workout, String date);

  /// No description provided for @switchToCycle.
  ///
  /// In en, this message translates to:
  /// **'Switch to cycle'**
  String get switchToCycle;

  /// No description provided for @editCycleHint.
  ///
  /// In en, this message translates to:
  /// **'Choose its days, their order and how long it runs.'**
  String get editCycleHint;

  /// No description provided for @cycleDayOneOn.
  ///
  /// In en, this message translates to:
  /// **'Day 1 is {date}. The days repeat in this order.'**
  String cycleDayOneOn(String date);

  /// No description provided for @cycleRunsUntil.
  ///
  /// In en, this message translates to:
  /// **'Runs until {date}'**
  String cycleRunsUntil(String date);

  /// No description provided for @cycleNeedsAWorkout.
  ///
  /// In en, this message translates to:
  /// **'Add a workout to this plan first, then build its cycle.'**
  String get cycleNeedsAWorkout;

  /// No description provided for @saveCycleTitle.
  ///
  /// In en, this message translates to:
  /// **'Save this cycle?'**
  String get saveCycleTitle;

  /// No description provided for @saveCycleBody.
  ///
  /// In en, this message translates to:
  /// **'From {date} your plan follows this cycle. Workouts from that day on that you haven\'t started are replaced. Today\'s workout and everything you\'ve done stay.'**
  String saveCycleBody(String date);

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @addWorkoutForDate.
  ///
  /// In en, this message translates to:
  /// **'Add workout for {date}'**
  String addWorkoutForDate(String date);

  /// No description provided for @pickWorkoutForDate.
  ///
  /// In en, this message translates to:
  /// **'Pick workout for {date}'**
  String pickWorkoutForDate(String date);

  /// No description provided for @freeChoiceAddHint.
  ///
  /// In en, this message translates to:
  /// **'Add workout templates to choose from each day'**
  String get freeChoiceAddHint;

  /// No description provided for @cyclePattern.
  ///
  /// In en, this message translates to:
  /// **'Cycle Pattern'**
  String get cyclePattern;

  /// No description provided for @freeChoiceLabel.
  ///
  /// In en, this message translates to:
  /// **'Free Choice'**
  String get freeChoiceLabel;

  /// No description provided for @accountSettings.
  ///
  /// In en, this message translates to:
  /// **'Account Settings'**
  String get accountSettings;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @security.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get security;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current Password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get newPassword;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOut;

  /// No description provided for @signOutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to sign out?'**
  String get signOutConfirm;

  /// No description provided for @signOutUnsyncedTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsynced changes'**
  String get signOutUnsyncedTitle;

  /// No description provided for @signOutUnsyncedBody.
  ///
  /// In en, this message translates to:
  /// **'{count} changes haven\'t reached the server yet. Signing out clears this device\'s copy of your account, so they would be lost — including any exercises you deleted, which would come back.'**
  String signOutUnsyncedBody(int count);

  /// No description provided for @signOutAnyway.
  ///
  /// In en, this message translates to:
  /// **'Sign out anyway'**
  String get signOutAnyway;

  /// No description provided for @createExercise.
  ///
  /// In en, this message translates to:
  /// **'Create Exercise'**
  String get createExercise;

  /// No description provided for @editExercise.
  ///
  /// In en, this message translates to:
  /// **'Edit Exercise'**
  String get editExercise;

  /// No description provided for @createCustomExercise.
  ///
  /// In en, this message translates to:
  /// **'Create custom exercise'**
  String get createCustomExercise;

  /// No description provided for @exerciseType.
  ///
  /// In en, this message translates to:
  /// **'Exercise Type'**
  String get exerciseType;

  /// No description provided for @muscleGroupsLabel.
  ///
  /// In en, this message translates to:
  /// **'Muscle Groups'**
  String get muscleGroupsLabel;

  /// No description provided for @exerciseSaved.
  ///
  /// In en, this message translates to:
  /// **'Exercise saved'**
  String get exerciseSaved;

  /// No description provided for @exerciseUpdated.
  ///
  /// In en, this message translates to:
  /// **'Exercise updated'**
  String get exerciseUpdated;

  /// No description provided for @exerciseCreated.
  ///
  /// In en, this message translates to:
  /// **'Exercise created'**
  String get exerciseCreated;

  /// No description provided for @exerciseDeleted.
  ///
  /// In en, this message translates to:
  /// **'Exercise deleted'**
  String get exerciseDeleted;

  /// No description provided for @deleteExercise.
  ///
  /// In en, this message translates to:
  /// **'Delete Exercise'**
  String get deleteExercise;

  /// No description provided for @deleteExerciseConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String deleteExerciseConfirmation(String name);

  /// No description provided for @selectAtLeastOneMuscleGroup.
  ///
  /// In en, this message translates to:
  /// **'Please select at least one muscle group'**
  String get selectAtLeastOneMuscleGroup;

  /// No description provided for @exerciseTypeStrength.
  ///
  /// In en, this message translates to:
  /// **'Strength'**
  String get exerciseTypeStrength;

  /// No description provided for @exerciseTypeCardio.
  ///
  /// In en, this message translates to:
  /// **'Cardio'**
  String get exerciseTypeCardio;

  /// No description provided for @exerciseTypeFlexibility.
  ///
  /// In en, this message translates to:
  /// **'Flexibility'**
  String get exerciseTypeFlexibility;

  /// No description provided for @exerciseTypeCalisthenics.
  ///
  /// In en, this message translates to:
  /// **'Calisthenics'**
  String get exerciseTypeCalisthenics;

  /// No description provided for @customBadge.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get customBadge;

  /// No description provided for @saveChangesButton.
  ///
  /// In en, this message translates to:
  /// **'Save Changes'**
  String get saveChangesButton;

  /// No description provided for @errorSavingExercise.
  ///
  /// In en, this message translates to:
  /// **'Error saving exercise: {error}'**
  String errorSavingExercise(Object error);

  /// No description provided for @errorDeletingExercise.
  ///
  /// In en, this message translates to:
  /// **'Error deleting exercise: {error}'**
  String errorDeletingExercise(Object error);

  /// No description provided for @newExercise.
  ///
  /// In en, this message translates to:
  /// **'New Exercise'**
  String get newExercise;

  /// No description provided for @noExercisesFoundForQuery.
  ///
  /// In en, this message translates to:
  /// **'No exercises found matching \"{query}\"'**
  String noExercisesFoundForQuery(String query);

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @muscleGroupChest.
  ///
  /// In en, this message translates to:
  /// **'Chest'**
  String get muscleGroupChest;

  /// No description provided for @muscleGroupBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get muscleGroupBack;

  /// No description provided for @muscleGroupShoulders.
  ///
  /// In en, this message translates to:
  /// **'Shoulders'**
  String get muscleGroupShoulders;

  /// No description provided for @muscleGroupBiceps.
  ///
  /// In en, this message translates to:
  /// **'Biceps'**
  String get muscleGroupBiceps;

  /// No description provided for @muscleGroupTriceps.
  ///
  /// In en, this message translates to:
  /// **'Triceps'**
  String get muscleGroupTriceps;

  /// No description provided for @muscleGroupLegs.
  ///
  /// In en, this message translates to:
  /// **'Legs'**
  String get muscleGroupLegs;

  /// No description provided for @muscleGroupAbs.
  ///
  /// In en, this message translates to:
  /// **'Abs'**
  String get muscleGroupAbs;

  /// No description provided for @muscleGroupFullBody.
  ///
  /// In en, this message translates to:
  /// **'Full Body'**
  String get muscleGroupFullBody;

  /// No description provided for @exercisesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Browse, create & edit exercises'**
  String get exercisesSubtitle;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get themeSystem;

  /// No description provided for @darkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get darkMode;

  /// No description provided for @lightMode.
  ///
  /// In en, this message translates to:
  /// **'Light mode'**
  String get lightMode;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageGerman.
  ///
  /// In en, this message translates to:
  /// **'Deutsch'**
  String get languageGerman;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @selectTrainingDays.
  ///
  /// In en, this message translates to:
  /// **'Select Training Days'**
  String get selectTrainingDays;

  /// No description provided for @daysSelected.
  ///
  /// In en, this message translates to:
  /// **'{n} days selected'**
  String daysSelected(int n);

  /// No description provided for @manageExercises.
  ///
  /// In en, this message translates to:
  /// **'Manage Exercises'**
  String get manageExercises;

  /// No description provided for @noResultsFoundForSearch.
  ///
  /// In en, this message translates to:
  /// **'No results found for this search'**
  String get noResultsFoundForSearch;

  /// No description provided for @tryMoreGeneralTerms.
  ///
  /// In en, this message translates to:
  /// **'Try using more general terms or check spelling'**
  String get tryMoreGeneralTerms;

  /// No description provided for @doneWithCount.
  ///
  /// In en, this message translates to:
  /// **'Done ({count})'**
  String doneWithCount(int count);

  /// No description provided for @addingFoodToYours.
  ///
  /// In en, this message translates to:
  /// **'Adding {name} to your foods...'**
  String addingFoodToYours(String name);

  /// No description provided for @foodAddedToYours.
  ///
  /// In en, this message translates to:
  /// **'{name} added to your foods'**
  String foodAddedToYours(String name);

  /// No description provided for @errorAddingFood.
  ///
  /// In en, this message translates to:
  /// **'Error adding food: {error}'**
  String errorAddingFood(Object error);

  /// No description provided for @brandLabel.
  ///
  /// In en, this message translates to:
  /// **'Brand: {brand}'**
  String brandLabel(String brand);

  /// No description provided for @editMealTemplate.
  ///
  /// In en, this message translates to:
  /// **'Edit Meal Template'**
  String get editMealTemplate;

  /// No description provided for @templateUpdatedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Template updated successfully'**
  String get templateUpdatedSuccessfully;

  /// No description provided for @barcodeScanningMobileOnly.
  ///
  /// In en, this message translates to:
  /// **'Barcode scanning is only supported on mobile devices.'**
  String get barcodeScanningMobileOnly;

  /// No description provided for @barcodeScanningWebNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Barcode scanning is not supported on web'**
  String get barcodeScanningWebNotSupported;

  /// No description provided for @setUpdated.
  ///
  /// In en, this message translates to:
  /// **'Set updated'**
  String get setUpdated;

  /// No description provided for @failedToRemoveSet.
  ///
  /// In en, this message translates to:
  /// **'Failed to remove set: {error}'**
  String failedToRemoveSet(Object error);

  /// No description provided for @failedToUpdateSet.
  ///
  /// In en, this message translates to:
  /// **'Failed to update set: {error}'**
  String failedToUpdateSet(Object error);

  /// No description provided for @workoutPlanCreated.
  ///
  /// In en, this message translates to:
  /// **'Workout plan \"{name}\" created'**
  String workoutPlanCreated(String name);

  /// No description provided for @failedToCreatePlan.
  ///
  /// In en, this message translates to:
  /// **'Failed to create workout plan: {error}'**
  String failedToCreatePlan(Object error);

  /// No description provided for @failedToAddWorkout.
  ///
  /// In en, this message translates to:
  /// **'Failed to add workout: {error}'**
  String failedToAddWorkout(Object error);

  /// No description provided for @deletedWorkoutPlan.
  ///
  /// In en, this message translates to:
  /// **'Deleted workout plan \"{name}\"'**
  String deletedWorkoutPlan(String name);

  /// No description provided for @failedToDeletePlan.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete plan: {error}'**
  String failedToDeletePlan(Object error);

  /// No description provided for @cannotAddExerciseToUnsavedWorkout.
  ///
  /// In en, this message translates to:
  /// **'Cannot add exercise to unsaved workout'**
  String get cannotAddExerciseToUnsavedWorkout;

  /// No description provided for @removeExerciseConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove \"{name}\" from this workout?'**
  String removeExerciseConfirmBody(String name);

  /// No description provided for @replaceExerciseConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Replacing \"{name}\" discards the sets you\'ve entered for it in this workout.'**
  String replaceExerciseConfirmBody(String name);

  /// No description provided for @removeSetConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove set {setNumber} from \"{exerciseName}\"?'**
  String removeSetConfirmBody(int setNumber, String exerciseName);

  /// No description provided for @deletePlanConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete \"{name}\"? This will remove the plan but keep the workouts.'**
  String deletePlanConfirmBody(String name);

  /// No description provided for @pleaseEnterDuration.
  ///
  /// In en, this message translates to:
  /// **'Please enter duration'**
  String get pleaseEnterDuration;

  /// No description provided for @pleaseEnterValidDuration.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid duration'**
  String get pleaseEnterValidDuration;

  /// No description provided for @minutesSuffix.
  ///
  /// In en, this message translates to:
  /// **'minutes'**
  String get minutesSuffix;

  /// No description provided for @selectMuscleGroup.
  ///
  /// In en, this message translates to:
  /// **'Select Muscle Group'**
  String get selectMuscleGroup;

  /// No description provided for @selectExercise.
  ///
  /// In en, this message translates to:
  /// **'Select Exercise'**
  String get selectExercise;

  /// No description provided for @extendedNutrientsTitle.
  ///
  /// In en, this message translates to:
  /// **'Detailed Nutrition'**
  String get extendedNutrientsTitle;

  /// No description provided for @extendedNutrientsMacrosSection.
  ///
  /// In en, this message translates to:
  /// **'Macros Detail'**
  String get extendedNutrientsMacrosSection;

  /// No description provided for @extendedNutrientsVitaminsSection.
  ///
  /// In en, this message translates to:
  /// **'Vitamins'**
  String get extendedNutrientsVitaminsSection;

  /// No description provided for @extendedNutrientsMineralsSection.
  ///
  /// In en, this message translates to:
  /// **'Minerals'**
  String get extendedNutrientsMineralsSection;

  /// No description provided for @nutrientFiber.
  ///
  /// In en, this message translates to:
  /// **'Fibre'**
  String get nutrientFiber;

  /// No description provided for @nutrientSugar.
  ///
  /// In en, this message translates to:
  /// **'Sugar'**
  String get nutrientSugar;

  /// No description provided for @nutrientSaturatedFat.
  ///
  /// In en, this message translates to:
  /// **'Saturated Fat'**
  String get nutrientSaturatedFat;

  /// No description provided for @nutrientSalt.
  ///
  /// In en, this message translates to:
  /// **'Salt'**
  String get nutrientSalt;

  /// No description provided for @nutrientSodium.
  ///
  /// In en, this message translates to:
  /// **'Sodium'**
  String get nutrientSodium;

  /// No description provided for @nutrientVitaminA.
  ///
  /// In en, this message translates to:
  /// **'Vitamin A'**
  String get nutrientVitaminA;

  /// No description provided for @nutrientVitaminC.
  ///
  /// In en, this message translates to:
  /// **'Vitamin C'**
  String get nutrientVitaminC;

  /// No description provided for @nutrientVitaminD.
  ///
  /// In en, this message translates to:
  /// **'Vitamin D'**
  String get nutrientVitaminD;

  /// No description provided for @nutrientVitaminE.
  ///
  /// In en, this message translates to:
  /// **'Vitamin E'**
  String get nutrientVitaminE;

  /// No description provided for @nutrientVitaminK.
  ///
  /// In en, this message translates to:
  /// **'Vitamin K'**
  String get nutrientVitaminK;

  /// No description provided for @nutrientVitaminB1.
  ///
  /// In en, this message translates to:
  /// **'Vitamin B1 (Thiamine)'**
  String get nutrientVitaminB1;

  /// No description provided for @nutrientVitaminB2.
  ///
  /// In en, this message translates to:
  /// **'Vitamin B2 (Riboflavin)'**
  String get nutrientVitaminB2;

  /// No description provided for @nutrientVitaminB3.
  ///
  /// In en, this message translates to:
  /// **'Vitamin B3 (Niacin)'**
  String get nutrientVitaminB3;

  /// No description provided for @nutrientVitaminB6.
  ///
  /// In en, this message translates to:
  /// **'Vitamin B6'**
  String get nutrientVitaminB6;

  /// No description provided for @nutrientVitaminB9.
  ///
  /// In en, this message translates to:
  /// **'Vitamin B9 (Folate)'**
  String get nutrientVitaminB9;

  /// No description provided for @nutrientVitaminB12.
  ///
  /// In en, this message translates to:
  /// **'Vitamin B12'**
  String get nutrientVitaminB12;

  /// No description provided for @nutrientCalcium.
  ///
  /// In en, this message translates to:
  /// **'Calcium'**
  String get nutrientCalcium;

  /// No description provided for @nutrientIron.
  ///
  /// In en, this message translates to:
  /// **'Iron'**
  String get nutrientIron;

  /// No description provided for @nutrientMagnesium.
  ///
  /// In en, this message translates to:
  /// **'Magnesium'**
  String get nutrientMagnesium;

  /// No description provided for @nutrientPotassium.
  ///
  /// In en, this message translates to:
  /// **'Potassium'**
  String get nutrientPotassium;

  /// No description provided for @nutrientZinc.
  ///
  /// In en, this message translates to:
  /// **'Zinc'**
  String get nutrientZinc;

  /// No description provided for @unitMg.
  ///
  /// In en, this message translates to:
  /// **'mg'**
  String get unitMg;

  /// No description provided for @unitUg.
  ///
  /// In en, this message translates to:
  /// **'µg'**
  String get unitUg;

  /// No description provided for @unitG.
  ///
  /// In en, this message translates to:
  /// **'g'**
  String get unitG;

  /// No description provided for @nutrientGroupCarbohydrate.
  ///
  /// In en, this message translates to:
  /// **'Carbohydrate'**
  String get nutrientGroupCarbohydrate;

  /// No description provided for @nutrientGroupFat.
  ///
  /// In en, this message translates to:
  /// **'Fat'**
  String get nutrientGroupFat;

  /// No description provided for @nutrientGroupMineral.
  ///
  /// In en, this message translates to:
  /// **'Mineral'**
  String get nutrientGroupMineral;

  /// No description provided for @nutrientGroupVitamin.
  ///
  /// In en, this message translates to:
  /// **'Vitamin'**
  String get nutrientGroupVitamin;

  /// No description provided for @trackedNutrients.
  ///
  /// In en, this message translates to:
  /// **'Tracked nutrients'**
  String get trackedNutrients;

  /// No description provided for @micronutrients.
  ///
  /// In en, this message translates to:
  /// **'Micronutrients'**
  String get micronutrients;

  /// No description provided for @chooseNutrients.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get chooseNutrients;

  /// No description provided for @tapToPinNutrients.
  ///
  /// In en, this message translates to:
  /// **'Tap to pin the nutrients that matter'**
  String get tapToPinNutrients;

  /// No description provided for @nutrientOfTarget.
  ///
  /// In en, this message translates to:
  /// **'of {target} {unit}'**
  String nutrientOfTarget(String target, String unit);

  /// No description provided for @nutrientLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get nutrientLow;

  /// No description provided for @nutrientOver.
  ///
  /// In en, this message translates to:
  /// **'Over'**
  String get nutrientOver;

  /// No description provided for @mealTotal.
  ///
  /// In en, this message translates to:
  /// **'Meal total'**
  String get mealTotal;

  /// No description provided for @noFoodLogged.
  ///
  /// In en, this message translates to:
  /// **'No food added yet'**
  String get noFoodLogged;

  /// No description provided for @mealNotLoggedYet.
  ///
  /// In en, this message translates to:
  /// **'Not logged yet'**
  String get mealNotLoggedYet;

  /// No description provided for @selectMealForDetail.
  ///
  /// In en, this message translates to:
  /// **'Select a meal for detail'**
  String get selectMealForDetail;

  /// No description provided for @trackedNutrientsSubtitleTrainer.
  ///
  /// In en, this message translates to:
  /// **'What {name} is prioritising beyond macros'**
  String trackedNutrientsSubtitleTrainer(String name);

  /// No description provided for @trackedNutrientsSubtitleTrainee.
  ///
  /// In en, this message translates to:
  /// **'What your coach is tracking, beyond macros'**
  String get trackedNutrientsSubtitleTrainee;

  /// No description provided for @trackedNutrientsEmptyTrainer.
  ///
  /// In en, this message translates to:
  /// **'Pin the nutrients you want to keep an eye on for this client.'**
  String get trackedNutrientsEmptyTrainer;

  /// No description provided for @trackedNutrientsEmptyTrainee.
  ///
  /// In en, this message translates to:
  /// **'Your coach hasn\'t pinned any nutrients yet.'**
  String get trackedNutrientsEmptyTrainee;

  /// No description provided for @micronutrientsMealCaption.
  ///
  /// In en, this message translates to:
  /// **'In this meal · bars show share of daily target'**
  String get micronutrientsMealCaption;

  /// No description provided for @micronutrientsNoData.
  ///
  /// In en, this message translates to:
  /// **'No data logged today'**
  String get micronutrientsNoData;

  /// No description provided for @nutrientBarSemantics.
  ///
  /// In en, this message translates to:
  /// **'{label}, {value}, {ofTarget}{state}'**
  String nutrientBarSemantics(
    String label,
    String value,
    String ofTarget,
    String state,
  );

  /// No description provided for @nutrientBarSemanticsLow.
  ///
  /// In en, this message translates to:
  /// **', low'**
  String get nutrientBarSemanticsLow;

  /// No description provided for @nutrientBarSemanticsOver.
  ///
  /// In en, this message translates to:
  /// **', over target'**
  String get nutrientBarSemanticsOver;

  /// No description provided for @premiumFeatureTitle.
  ///
  /// In en, this message translates to:
  /// **'Premium Feature'**
  String get premiumFeatureTitle;

  /// No description provided for @premiumFeatureBody.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to Premium to see detailed nutrition data including vitamins and minerals.'**
  String get premiumFeatureBody;

  /// No description provided for @premiumBadge.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get premiumBadge;

  /// No description provided for @upgradeToPremium.
  ///
  /// In en, this message translates to:
  /// **'Upgrade to Premium'**
  String get upgradeToPremium;

  /// No description provided for @goPremiumBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Go Premium'**
  String get goPremiumBannerTitle;

  /// No description provided for @goPremiumBannerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unlimited plans, full history & analytics'**
  String get goPremiumBannerSubtitle;

  /// No description provided for @goPremiumBannerButton.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get goPremiumBannerButton;

  /// No description provided for @paywallUnlockPotential.
  ///
  /// In en, this message translates to:
  /// **'Unlock your full potential'**
  String get paywallUnlockPotential;

  /// No description provided for @paywallNoPlans.
  ///
  /// In en, this message translates to:
  /// **'No plans available.'**
  String get paywallNoPlans;

  /// No description provided for @paywallBuyInAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Get Pro in the app'**
  String get paywallBuyInAppTitle;

  /// No description provided for @paywallBuyInAppBody.
  ///
  /// In en, this message translates to:
  /// **'Pro is sold in the ForgeForm app for Android. Buy it there, signed in to this account, and it unlocks here too.'**
  String get paywallBuyInAppBody;

  /// No description provided for @paywallRestorePurchases.
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get paywallRestorePurchases;

  /// No description provided for @paywallError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong loading the paywall. Please try again.'**
  String get paywallError;

  /// No description provided for @noActivePurchasesFound.
  ///
  /// In en, this message translates to:
  /// **'No active purchases found for this account.'**
  String get noActivePurchasesFound;

  /// No description provided for @paywallFinePrint.
  ///
  /// In en, this message translates to:
  /// **'Cancel anytime. Subscription auto-renews until cancelled.'**
  String get paywallFinePrint;

  /// No description provided for @paywallFreeTrial.
  ///
  /// In en, this message translates to:
  /// **'{duration} free trial'**
  String paywallFreeTrial(String duration);

  /// No description provided for @paywallIntroPrice.
  ///
  /// In en, this message translates to:
  /// **'{price} for {duration}'**
  String paywallIntroPrice(String price, String duration);

  /// No description provided for @paywallTrialThen.
  ///
  /// In en, this message translates to:
  /// **'After the trial: {price} ({plan}). Cancel before it ends and you won\'t be charged.'**
  String paywallTrialThen(String price, String plan);

  /// No description provided for @paywallPeriodDay.
  ///
  /// In en, this message translates to:
  /// **'day'**
  String get paywallPeriodDay;

  /// No description provided for @paywallPeriodDays.
  ///
  /// In en, this message translates to:
  /// **'days'**
  String get paywallPeriodDays;

  /// No description provided for @paywallPeriodWeek.
  ///
  /// In en, this message translates to:
  /// **'week'**
  String get paywallPeriodWeek;

  /// No description provided for @paywallPeriodWeeks.
  ///
  /// In en, this message translates to:
  /// **'weeks'**
  String get paywallPeriodWeeks;

  /// No description provided for @paywallPeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'month'**
  String get paywallPeriodMonth;

  /// No description provided for @paywallPeriodMonths.
  ///
  /// In en, this message translates to:
  /// **'months'**
  String get paywallPeriodMonths;

  /// No description provided for @paywallPeriodYear.
  ///
  /// In en, this message translates to:
  /// **'year'**
  String get paywallPeriodYear;

  /// No description provided for @paywallPeriodYears.
  ///
  /// In en, this message translates to:
  /// **'years'**
  String get paywallPeriodYears;

  /// No description provided for @paywallPlanAnnual.
  ///
  /// In en, this message translates to:
  /// **'Annual'**
  String get paywallPlanAnnual;

  /// No description provided for @paywallPlanSixMonth.
  ///
  /// In en, this message translates to:
  /// **'6 Months'**
  String get paywallPlanSixMonth;

  /// No description provided for @paywallPlanThreeMonth.
  ///
  /// In en, this message translates to:
  /// **'3 Months'**
  String get paywallPlanThreeMonth;

  /// No description provided for @paywallPlanTwoMonth.
  ///
  /// In en, this message translates to:
  /// **'2 Months'**
  String get paywallPlanTwoMonth;

  /// No description provided for @paywallPlanMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get paywallPlanMonthly;

  /// No description provided for @paywallPlanWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get paywallPlanWeekly;

  /// No description provided for @paywallPlanLifetime.
  ///
  /// In en, this message translates to:
  /// **'Lifetime'**
  String get paywallPlanLifetime;

  /// No description provided for @paywallFeatureProgress.
  ///
  /// In en, this message translates to:
  /// **'All-time history & custom date ranges'**
  String get paywallFeatureProgress;

  /// No description provided for @paywallFeaturePersonalBest.
  ///
  /// In en, this message translates to:
  /// **'Personal bests — all-time and per training plan, for every exercise'**
  String get paywallFeaturePersonalBest;

  /// No description provided for @paywallFeaturePlans.
  ///
  /// In en, this message translates to:
  /// **'Unlimited workout plans'**
  String get paywallFeaturePlans;

  /// No description provided for @paywallFeatureTemplates.
  ///
  /// In en, this message translates to:
  /// **'Unlimited meal templates'**
  String get paywallFeatureTemplates;

  /// No description provided for @paywallFeatureCorrelation.
  ///
  /// In en, this message translates to:
  /// **'Weight & calorie correlation chart'**
  String get paywallFeatureCorrelation;

  /// No description provided for @paywallFeatureGraphs.
  ///
  /// In en, this message translates to:
  /// **'Exercise progress graphs'**
  String get paywallFeatureGraphs;

  /// No description provided for @paywallFeatureNutrition.
  ///
  /// In en, this message translates to:
  /// **'Detailed nutrition breakdown — vitamins & minerals'**
  String get paywallFeatureNutrition;

  /// No description provided for @paywallFeatureLongPlans.
  ///
  /// In en, this message translates to:
  /// **'Plans up to a year without re-extending'**
  String get paywallFeatureLongPlans;

  /// No description provided for @paywallFeatureFreeChoice.
  ///
  /// In en, this message translates to:
  /// **'Free choice workout mode — schedule any workout on any day'**
  String get paywallFeatureFreeChoice;

  /// No description provided for @deleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete Account'**
  String get deleteAccount;

  /// No description provided for @deleteAccountWarning.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes your account and everything in it: workouts, meals, weight, measurements, progress photos, check-ins and chats. Trainer relationships end, and a trainer plan is cancelled. A Premium subscription from Google Play or the App Store must be cancelled there. This cannot be undone.'**
  String get deleteAccountWarning;

  /// No description provided for @deleteAccountError.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete account. Please check your password and try again.'**
  String get deleteAccountError;

  /// No description provided for @accountDeleted.
  ///
  /// In en, this message translates to:
  /// **'Your account has been deleted.'**
  String get accountDeleted;

  /// No description provided for @planDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Plan Duration'**
  String get planDurationLabel;

  /// No description provided for @nWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count} weeks'**
  String nWeeks(int count);

  /// No description provided for @forgotPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Forgot Password'**
  String get forgotPasswordTitle;

  /// No description provided for @resetYourPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset your password'**
  String get resetYourPassword;

  /// No description provided for @forgotPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter the email address linked to your account and we\'ll send you a reset link.'**
  String get forgotPasswordDescription;

  /// No description provided for @sendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send Reset Link'**
  String get sendResetLink;

  /// No description provided for @checkYourEmail.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get checkYourEmail;

  /// No description provided for @resetLinkSentBody.
  ///
  /// In en, this message translates to:
  /// **'If an account is linked to {email}, you\'ll receive a reset link shortly.'**
  String resetLinkSentBody(String email);

  /// No description provided for @backToLogin.
  ///
  /// In en, this message translates to:
  /// **'Back to Login'**
  String get backToLogin;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @syncNowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Send your changes and fetch what changed elsewhere'**
  String get syncNowSubtitle;

  /// No description provided for @syncComplete.
  ///
  /// In en, this message translates to:
  /// **'Sync complete'**
  String get syncComplete;

  /// No description provided for @syncAlreadyRunning.
  ///
  /// In en, this message translates to:
  /// **'A sync is already running. Try again in a moment.'**
  String get syncAlreadyRunning;

  /// No description provided for @syncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed: {error}'**
  String syncFailed(Object error);

  /// No description provided for @restoreFromServer.
  ///
  /// In en, this message translates to:
  /// **'Restore from server'**
  String get restoreFromServer;

  /// No description provided for @restoreFromServerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Download server data to this device'**
  String get restoreFromServerSubtitle;

  /// No description provided for @restoreComplete.
  ///
  /// In en, this message translates to:
  /// **'Restore complete'**
  String get restoreComplete;

  /// No description provided for @restoreCouldNotCheck.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check your purchases. Try again.'**
  String get restoreCouldNotCheck;

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore failed: {error}'**
  String restoreFailed(Object error);

  /// No description provided for @premiumUpgradeMultiplePlans.
  ///
  /// In en, this message translates to:
  /// **'Premium — upgrade to create unlimited plans'**
  String get premiumUpgradeMultiplePlans;

  /// No description provided for @freeTemplateLimitReached.
  ///
  /// In en, this message translates to:
  /// **'Free limit reached — upgrade to create more than 10 templates'**
  String get freeTemplateLimitReached;

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String itemsCount(int count);

  /// No description provided for @sortResults.
  ///
  /// In en, this message translates to:
  /// **'Sort results'**
  String get sortResults;

  /// No description provided for @sortTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sortTooltip;

  /// No description provided for @sortRelevance.
  ///
  /// In en, this message translates to:
  /// **'Relevance'**
  String get sortRelevance;

  /// No description provided for @sortHighestProtein.
  ///
  /// In en, this message translates to:
  /// **'Highest protein'**
  String get sortHighestProtein;

  /// No description provided for @sortLowestCalories.
  ///
  /// In en, this message translates to:
  /// **'Lowest calories'**
  String get sortLowestCalories;

  /// No description provided for @sortLowestCarbs.
  ///
  /// In en, this message translates to:
  /// **'Lowest carbs'**
  String get sortLowestCarbs;

  /// No description provided for @sortLowestFat.
  ///
  /// In en, this message translates to:
  /// **'Lowest fat'**
  String get sortLowestFat;

  /// No description provided for @sortLowestFirst.
  ///
  /// In en, this message translates to:
  /// **'Lowest first'**
  String get sortLowestFirst;

  /// No description provided for @sortHighestFirst.
  ///
  /// In en, this message translates to:
  /// **'Highest first'**
  String get sortHighestFirst;

  /// No description provided for @tooManyRequests.
  ///
  /// In en, this message translates to:
  /// **'Too many requests — please wait a moment and try again.'**
  String get tooManyRequests;

  /// No description provided for @couldNotFetchProductData.
  ///
  /// In en, this message translates to:
  /// **'Could not fetch product data. Please try again.'**
  String get couldNotFetchProductData;

  /// No description provided for @unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get unknown;

  /// No description provided for @requestedPlanNotFound.
  ///
  /// In en, this message translates to:
  /// **'Requested plan not found and no plans exist'**
  String get requestedPlanNotFound;

  /// No description provided for @requestedPlanNotFoundShowingAll.
  ///
  /// In en, this message translates to:
  /// **'Requested plan not found — showing all plans'**
  String get requestedPlanNotFoundShowingAll;

  /// No description provided for @foundTemplateWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Found {count} template workout(s) from your scheduled workouts that can be added to this plan.'**
  String foundTemplateWorkouts(int count);

  /// No description provided for @addWorkoutsToPlanHint.
  ///
  /// In en, this message translates to:
  /// **'To add workouts to this plan:\n\n1. Import workout templates using the CSV import button\n2. Use the + button to add imported workouts to this plan\n3. Scheduled workouts are separate from plan templates'**
  String get addWorkoutsToPlanHint;

  /// No description provided for @syncSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncSectionLabel;

  /// No description provided for @showMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get showMore;

  /// No description provided for @showLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get showLess;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @resetPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get resetPasswordTitle;

  /// No description provided for @resetPasswordDescription.
  ///
  /// In en, this message translates to:
  /// **'Enter and confirm your new password below.'**
  String get resetPasswordDescription;

  /// No description provided for @resetPasswordButton.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get resetPasswordButton;

  /// No description provided for @passwordResetSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password updated successfully. You can now log in.'**
  String get passwordResetSuccess;

  /// No description provided for @passwordResetExpired.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or has already been used.'**
  String get passwordResetExpired;

  /// No description provided for @templateBatchWeight.
  ///
  /// In en, this message translates to:
  /// **'Total batch weight (g)'**
  String get templateBatchWeight;

  /// No description provided for @templateBatchWeightHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. weigh your full pot / tray after cooking'**
  String get templateBatchWeightHint;

  /// No description provided for @templateBatchBadge.
  ///
  /// In en, this message translates to:
  /// **'{weight} g batch'**
  String templateBatchBadge(int weight);

  /// No description provided for @templateFullBatch.
  ///
  /// In en, this message translates to:
  /// **'Full batch: {weight} g • {calories} kcal'**
  String templateFullBatch(String weight, String calories);

  /// No description provided for @templatePortionLabel.
  ///
  /// In en, this message translates to:
  /// **'Your portion (g)'**
  String get templatePortionLabel;

  /// No description provided for @templateLogFull.
  ///
  /// In en, this message translates to:
  /// **'Log Full Template'**
  String get templateLogFull;

  /// No description provided for @templateLogPortion.
  ///
  /// In en, this message translates to:
  /// **'Log Portion'**
  String get templateLogPortion;

  /// No description provided for @coachChat.
  ///
  /// In en, this message translates to:
  /// **'Your coach'**
  String get coachChat;

  /// No description provided for @coachChatSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Message your trainer'**
  String get coachChatSubtitle;

  /// No description provided for @coachChatNoCoach.
  ///
  /// In en, this message translates to:
  /// **'No coach yet'**
  String get coachChatNoCoach;

  /// No description provided for @coachChatNoCoachBody.
  ///
  /// In en, this message translates to:
  /// **'When a trainer adds you to their roster you can message them here.'**
  String get coachChatNoCoachBody;

  /// No description provided for @coachChatEmpty.
  ///
  /// In en, this message translates to:
  /// **'No messages yet'**
  String get coachChatEmpty;

  /// No description provided for @coachChatEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Ask your coach anything — they will see it right away.'**
  String get coachChatEmptyBody;

  /// A chat thread's day divider for messages sent yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get chatYesterday;

  /// When a chat message was sent, read out by a screen reader and shown as the time's tooltip: "Today at 09:07".
  ///
  /// In en, this message translates to:
  /// **'{day} at {time}'**
  String chatDayAtTime(String day, String time);

  /// No description provided for @coachChatLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load this conversation.'**
  String get coachChatLoadError;

  /// No description provided for @chatComposerHint.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get chatComposerHint;

  /// No description provided for @chatSendMessage.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get chatSendMessage;

  /// No description provided for @chatSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get chatSending;

  /// No description provided for @chatFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Failed to send — tap to retry'**
  String get chatFailedRetry;

  /// No description provided for @chatUndecryptable.
  ///
  /// In en, this message translates to:
  /// **'Message can\'t be decrypted on this device'**
  String get chatUndecryptable;

  /// No description provided for @chatNewMessage.
  ///
  /// In en, this message translates to:
  /// **'New message'**
  String get chatNewMessage;

  /// No description provided for @chatReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get chatReconnecting;

  /// No description provided for @chatOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get chatOffline;

  /// No description provided for @chatLastMessageSemantics.
  ///
  /// In en, this message translates to:
  /// **'last message: {preview}'**
  String chatLastMessageSemantics(String preview);

  /// No description provided for @chatUnreadCount.
  ///
  /// In en, this message translates to:
  /// **'{count} unread'**
  String chatUnreadCount(Object count);

  /// No description provided for @chatSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Message not sent. Check your connection and try again.'**
  String get chatSendFailed;

  /// No description provided for @chatDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get chatDismiss;

  /// No description provided for @chatKeyChanged.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s security code changed. This happens when they reinstall or use a new device.'**
  String chatKeyChanged(String name);

  /// No description provided for @chatKeyChangedHeld.
  ///
  /// In en, this message translates to:
  /// **'Your new messages wait until you accept.'**
  String get chatKeyChangedHeld;

  /// No description provided for @chatKeyCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare codes'**
  String get chatKeyCompare;

  /// No description provided for @chatKeyAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get chatKeyAccept;

  /// No description provided for @chatSecurityCode.
  ///
  /// In en, this message translates to:
  /// **'Security code'**
  String get chatSecurityCode;

  /// No description provided for @chatSecurityCodeBody.
  ///
  /// In en, this message translates to:
  /// **'Compare this code with {name} in person or on a call. A match means you both see the same keys. Before you accept a new code, ask {name} whether they reinstalled or added a device.'**
  String chatSecurityCodeBody(String name);

  /// No description provided for @chatSecurityCodeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The security code isn\'t available yet. Open the chat again once you\'re online.'**
  String get chatSecurityCodeUnavailable;

  /// No description provided for @chatSecurityCodeAcceptNew.
  ///
  /// In en, this message translates to:
  /// **'Accept new code'**
  String get chatSecurityCodeAcceptNew;

  /// No description provided for @chatSecurityCodeDigits.
  ///
  /// In en, this message translates to:
  /// **'Security code: {code}'**
  String chatSecurityCodeDigits(String code);

  /// No description provided for @chatAttachmentsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Attachments are not available yet'**
  String get chatAttachmentsUnavailable;

  /// No description provided for @chatOpenAttachMenu.
  ///
  /// In en, this message translates to:
  /// **'Add attachment'**
  String get chatOpenAttachMenu;

  /// No description provided for @chatAttachPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get chatAttachPhoto;

  /// No description provided for @chatAttachCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get chatAttachCamera;

  /// No description provided for @chatAttachDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get chatAttachDocument;

  /// No description provided for @chatAttachmentTooLarge.
  ///
  /// In en, this message translates to:
  /// **'File is too large to attach'**
  String get chatAttachmentTooLarge;

  /// No description provided for @chatPhotoLabel.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get chatPhotoLabel;

  /// No description provided for @chatDocumentLabel.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get chatDocumentLabel;

  /// No description provided for @chatUnsupportedAttachment.
  ///
  /// In en, this message translates to:
  /// **'This attachment isn\'t supported on this device yet'**
  String get chatUnsupportedAttachment;

  /// No description provided for @chatAttachmentUploading.
  ///
  /// In en, this message translates to:
  /// **'uploading'**
  String get chatAttachmentUploading;

  /// No description provided for @chatAttachmentUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'upload failed, double tap to retry'**
  String get chatAttachmentUploadFailed;

  /// No description provided for @chatAttachmentDownloading.
  ///
  /// In en, this message translates to:
  /// **'downloading'**
  String get chatAttachmentDownloading;

  /// No description provided for @chatAttachmentDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'could not be downloaded, double tap to retry'**
  String get chatAttachmentDownloadFailed;

  /// No description provided for @chatAttachmentExpired.
  ///
  /// In en, this message translates to:
  /// **'No longer available'**
  String get chatAttachmentExpired;

  /// No description provided for @chatAttachmentTapToDownload.
  ///
  /// In en, this message translates to:
  /// **'tap to download'**
  String get chatAttachmentTapToDownload;

  /// No description provided for @chatAttachmentOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get chatAttachmentOpen;

  /// No description provided for @chatAttachmentCloseViewer.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get chatAttachmentCloseViewer;

  /// No description provided for @chatAttachmentExpandHint.
  ///
  /// In en, this message translates to:
  /// **'double tap to open'**
  String get chatAttachmentExpandHint;

  /// No description provided for @chatAttachmentNoAppToOpen.
  ///
  /// In en, this message translates to:
  /// **'No app on this device can open this file'**
  String get chatAttachmentNoAppToOpen;

  /// No description provided for @chatAttachmentOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this file'**
  String get chatAttachmentOpenFailed;

  /// No description provided for @chatVoiceNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Voice message'**
  String get chatVoiceNoteLabel;

  /// No description provided for @chatAudioLabel.
  ///
  /// In en, this message translates to:
  /// **'Audio'**
  String get chatAudioLabel;

  /// No description provided for @chatAttachmentPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get chatAttachmentPlay;

  /// No description provided for @chatAttachmentPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get chatAttachmentPause;

  /// No description provided for @chatAttachVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Voice note'**
  String get chatAttachVoiceNote;

  /// No description provided for @chatAttachAudio.
  ///
  /// In en, this message translates to:
  /// **'Audio file'**
  String get chatAttachAudio;

  /// No description provided for @chatRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get chatRecording;

  /// No description provided for @chatRecordingCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel recording'**
  String get chatRecordingCancel;

  /// No description provided for @chatMicUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Microphone access was denied'**
  String get chatMicUnavailable;

  /// No description provided for @chatSendVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Send voice note'**
  String get chatSendVoiceNote;

  /// No description provided for @chatVideoLabel.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get chatVideoLabel;

  /// No description provided for @chatAttachVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get chatAttachVideo;

  /// No description provided for @chatStorageTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat storage'**
  String get chatStorageTitle;

  /// No description provided for @chatStorageLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading storage usage'**
  String get chatStorageLoading;

  /// No description provided for @chatStorageLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load storage usage.'**
  String get chatStorageLoadError;

  /// No description provided for @chatStorageEmpty.
  ///
  /// In en, this message translates to:
  /// **'No chat media stored'**
  String get chatStorageEmpty;

  /// No description provided for @chatStorageEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Photos, videos and files you\'ve received will appear here once downloaded.'**
  String get chatStorageEmptyBody;

  /// No description provided for @chatStorageTotalUsed.
  ///
  /// In en, this message translates to:
  /// **'Total used'**
  String get chatStorageTotalUsed;

  /// No description provided for @chatStorageByThread.
  ///
  /// In en, this message translates to:
  /// **'By conversation'**
  String get chatStorageByThread;

  /// No description provided for @chatStorageClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get chatStorageClearAll;

  /// No description provided for @chatStorageClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get chatStorageClear;

  /// No description provided for @chatStorageClearThreadTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear this conversation\'s media?'**
  String get chatStorageClearThreadTitle;

  /// No description provided for @chatStorageClearThreadBody.
  ///
  /// In en, this message translates to:
  /// **'This removes downloaded photos, videos and files for {name} from this device. They can be downloaded again if still available.'**
  String chatStorageClearThreadBody(String name);

  /// No description provided for @chatStorageClearAllTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear all chat media?'**
  String get chatStorageClearAllTitle;

  /// No description provided for @chatStorageClearAllBody.
  ///
  /// In en, this message translates to:
  /// **'This removes every downloaded photo, video and file from this device across all conversations. They can be downloaded again if still available.'**
  String get chatStorageClearAllBody;

  /// No description provided for @chatUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Messaging is unavailable'**
  String get chatUnavailable;

  /// No description provided for @chatUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'Chat could not start on this device. Restart the app, and if it keeps happening let support know.'**
  String get chatUnavailableBody;

  /// No description provided for @trainerConsole.
  ///
  /// In en, this message translates to:
  /// **'Trainer Console'**
  String get trainerConsole;

  /// No description provided for @trainerConsoleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage your clients'**
  String get trainerConsoleSubtitle;

  /// No description provided for @consoleNavDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get consoleNavDashboard;

  /// No description provided for @consoleNavMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get consoleNavMessages;

  /// No description provided for @consoleNavBuilder.
  ///
  /// In en, this message translates to:
  /// **'Workout Builder'**
  String get consoleNavBuilder;

  /// No description provided for @consoleNavNutrition.
  ///
  /// In en, this message translates to:
  /// **'Nutrition'**
  String get consoleNavNutrition;

  /// No description provided for @consoleNavSessionReview.
  ///
  /// In en, this message translates to:
  /// **'Session Review'**
  String get consoleNavSessionReview;

  /// No description provided for @consoleNavDashboardShort.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get consoleNavDashboardShort;

  /// No description provided for @consoleNavMessagesShort.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get consoleNavMessagesShort;

  /// No description provided for @consoleNavBuilderShort.
  ///
  /// In en, this message translates to:
  /// **'Workouts'**
  String get consoleNavBuilderShort;

  /// No description provided for @consoleNavNutritionShort.
  ///
  /// In en, this message translates to:
  /// **'Nutrition'**
  String get consoleNavNutritionShort;

  /// No description provided for @consoleNavSessionReviewShort.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get consoleNavSessionReviewShort;

  /// No description provided for @consoleMyTraining.
  ///
  /// In en, this message translates to:
  /// **'My training'**
  String get consoleMyTraining;

  /// No description provided for @consoleSwitchToMyTraining.
  ///
  /// In en, this message translates to:
  /// **'Switch to my training'**
  String get consoleSwitchToMyTraining;

  /// No description provided for @consoleLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get consoleLoading;

  /// No description provided for @trainerAccessOnly.
  ///
  /// In en, this message translates to:
  /// **'Trainer access only'**
  String get trainerAccessOnly;

  /// No description provided for @trainerAccessOnlyBody.
  ///
  /// In en, this message translates to:
  /// **'This area is for trainers managing clients. Trainer accounts are chosen when the account is created — an existing account can\'t be switched over.'**
  String get trainerAccessOnlyBody;

  /// No description provided for @accountType.
  ///
  /// In en, this message translates to:
  /// **'Account type'**
  String get accountType;

  /// No description provided for @accountTypeTrainee.
  ///
  /// In en, this message translates to:
  /// **'For myself'**
  String get accountTypeTrainee;

  /// No description provided for @accountTypeTrainer.
  ///
  /// In en, this message translates to:
  /// **'For clients'**
  String get accountTypeTrainer;

  /// No description provided for @accountTypeLockedNote.
  ///
  /// In en, this message translates to:
  /// **'A trainer account opens the Trainer Console. This can\'t be changed later — an existing account can\'t be switched over.'**
  String get accountTypeLockedNote;

  /// No description provided for @dashboardLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading dashboard'**
  String get dashboardLoading;

  /// No description provided for @rosterLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading clients'**
  String get rosterLoading;

  /// No description provided for @kpisLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading summary'**
  String get kpisLoading;

  /// Trainer Console: shown beside data that is still on screen when reading it again in the background failed. Paired with a Retry button.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t refresh'**
  String get consoleRefreshFailed;

  /// Trainer Console: screen-reader label for the 'Couldn't refresh' notice.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t refresh. What\'s shown may be out of date.'**
  String get consoleRefreshFailedDetail;

  /// No description provided for @clientsHeading.
  ///
  /// In en, this message translates to:
  /// **'Clients'**
  String get clientsHeading;

  /// No description provided for @kpiActiveClients.
  ///
  /// In en, this message translates to:
  /// **'Active clients'**
  String get kpiActiveClients;

  /// No description provided for @kpiAvgAdherence.
  ///
  /// In en, this message translates to:
  /// **'Avg adherence'**
  String get kpiAvgAdherence;

  /// No description provided for @kpiSessionsThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Sessions this week'**
  String get kpiSessionsThisWeek;

  /// No description provided for @rosterEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No clients yet'**
  String get rosterEmptyTitle;

  /// No description provided for @rosterEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Create an invite code and share it with your first client. They enter it under \"Join a trainer\".'**
  String get rosterEmptyBody;

  /// No description provided for @rosterGridView.
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get rosterGridView;

  /// No description provided for @rosterTableView.
  ///
  /// In en, this message translates to:
  /// **'Table view'**
  String get rosterTableView;

  /// No description provided for @rosterColumnClient.
  ///
  /// In en, this message translates to:
  /// **'CLIENT'**
  String get rosterColumnClient;

  /// No description provided for @rosterColumnProgram.
  ///
  /// In en, this message translates to:
  /// **'PROGRAM'**
  String get rosterColumnProgram;

  /// No description provided for @rosterColumnAdherence.
  ///
  /// In en, this message translates to:
  /// **'ADHERENCE'**
  String get rosterColumnAdherence;

  /// No description provided for @rosterColumnLastSession.
  ///
  /// In en, this message translates to:
  /// **'LAST SESSION'**
  String get rosterColumnLastSession;

  /// No description provided for @noActivePlan.
  ///
  /// In en, this message translates to:
  /// **'No active plan'**
  String get noActivePlan;

  /// No description provided for @noSessionsYet.
  ///
  /// In en, this message translates to:
  /// **'No sessions yet'**
  String get noSessionsYet;

  /// No description provided for @lastSessionOn.
  ///
  /// In en, this message translates to:
  /// **'Last: {date}'**
  String lastSessionOn(String date);

  /// No description provided for @noData.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get noData;

  /// No description provided for @invite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get invite;

  /// No description provided for @inviteAClient.
  ///
  /// In en, this message translates to:
  /// **'Invite a client'**
  String get inviteAClient;

  /// No description provided for @inviteSheetBody.
  ///
  /// In en, this message translates to:
  /// **'Send your client the link: it opens their app with the code filled in, or the store if they don\'t have the app yet. They can also enter the code under \"Join a trainer\".'**
  String get inviteSheetBody;

  /// No description provided for @createInviteCode.
  ///
  /// In en, this message translates to:
  /// **'Create invite code'**
  String get createInviteCode;

  /// No description provided for @createNewInviteCode.
  ///
  /// In en, this message translates to:
  /// **'Create a new invite code'**
  String get createNewInviteCode;

  /// No description provided for @copyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get copyCode;

  /// No description provided for @inviteCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Invite code copied'**
  String get inviteCodeCopied;

  /// No description provided for @copyInviteLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyInviteLink;

  /// No description provided for @inviteLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Invite link copied'**
  String get inviteLinkCopied;

  /// No description provided for @inviteCodeSemantics.
  ///
  /// In en, this message translates to:
  /// **'Invite code {code}'**
  String inviteCodeSemantics(String code);

  /// No description provided for @inviteExpiresInSevenDays.
  ///
  /// In en, this message translates to:
  /// **'Expires in 7 days.'**
  String get inviteExpiresInSevenDays;

  /// No description provided for @copyInviteCode.
  ///
  /// In en, this message translates to:
  /// **'Copy {code}'**
  String copyInviteCode(String code);

  /// No description provided for @withdrawInviteCode.
  ///
  /// In en, this message translates to:
  /// **'Withdraw {code}'**
  String withdrawInviteCode(String code);

  /// No description provided for @outstandingInvites.
  ///
  /// In en, this message translates to:
  /// **'Outstanding invites'**
  String get outstandingInvites;

  /// No description provided for @outstandingInvitesBody.
  ///
  /// In en, this message translates to:
  /// **'Each of these holds a seat until it is used or withdrawn.'**
  String get outstandingInvitesBody;

  /// No description provided for @inviteExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get inviteExpired;

  /// No description provided for @inviteExpiresToday.
  ///
  /// In en, this message translates to:
  /// **'Expires today'**
  String get inviteExpiresToday;

  /// No description provided for @inviteExpiresInDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Expires in 1 day} other{Expires in {days} days}}'**
  String inviteExpiresInDays(num days);

  /// No description provided for @withdrawInviteTitle.
  ///
  /// In en, this message translates to:
  /// **'Withdraw this invite?'**
  String get withdrawInviteTitle;

  /// No description provided for @withdrawInviteBody.
  ///
  /// In en, this message translates to:
  /// **'{code} will stop working and its seat is freed. Anyone you already sent it to will need a new code.'**
  String withdrawInviteBody(String code);

  /// No description provided for @keep.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get keep;

  /// No description provided for @withdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get withdraw;

  /// No description provided for @inviteBlockedLapsed.
  ///
  /// In en, this message translates to:
  /// **'Renew your licence to invite clients.'**
  String get inviteBlockedLapsed;

  /// No description provided for @inviteBlockedFull.
  ///
  /// In en, this message translates to:
  /// **'All {seats} seats are in use. Withdraw an invite or upgrade.'**
  String inviteBlockedFull(int seats);

  /// No description provided for @seatMeterUsage.
  ///
  /// In en, this message translates to:
  /// **'{used} of {limit} clients'**
  String seatMeterUsage(int used, int limit);

  /// No description provided for @seatMeterOverLimit.
  ///
  /// In en, this message translates to:
  /// **'Over your plan. Existing clients keep working; you can\'t add more.'**
  String get seatMeterOverLimit;

  /// No description provided for @seatMeterFull.
  ///
  /// In en, this message translates to:
  /// **'Plan full. Free a seat or upgrade to add more.'**
  String get seatMeterFull;

  /// No description provided for @seatMeterRemaining.
  ///
  /// In en, this message translates to:
  /// **'{seats, plural, =1{1 seat left} other{{seats} seats left}}'**
  String seatMeterRemaining(int seats);

  /// No description provided for @seatMeterSemantics.
  ///
  /// In en, this message translates to:
  /// **'{usage}. {caption}'**
  String seatMeterSemantics(String usage, String caption);

  /// No description provided for @seatChipSemantics.
  ///
  /// In en, this message translates to:
  /// **'{used} of {limit} client seats used. {tier} plan. Open plan settings.'**
  String seatChipSemantics(int used, int limit, String tier);

  /// No description provided for @seatChipTooltip.
  ///
  /// In en, this message translates to:
  /// **'{tier} — {used}/{limit} clients'**
  String seatChipTooltip(String tier, int used, int limit);

  /// No description provided for @licenceTierFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get licenceTierFree;

  /// No description provided for @licenceTierSolo.
  ///
  /// In en, this message translates to:
  /// **'Solo'**
  String get licenceTierSolo;

  /// No description provided for @licenceTierPro.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get licenceTierPro;

  /// No description provided for @licenceTierStudio.
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get licenceTierStudio;

  /// No description provided for @licenceStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get licenceStatusActive;

  /// No description provided for @licenceStatusTrialing.
  ///
  /// In en, this message translates to:
  /// **'Trial'**
  String get licenceStatusTrialing;

  /// No description provided for @licenceStatusPastDue.
  ///
  /// In en, this message translates to:
  /// **'Payment failed'**
  String get licenceStatusPastDue;

  /// No description provided for @licenceStatusCanceled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get licenceStatusCanceled;

  /// No description provided for @licenceLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your plan…'**
  String get licenceLoading;

  /// No description provided for @licenceLoadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Loading your plan'**
  String get licenceLoadingLabel;

  /// No description provided for @yourPlan.
  ///
  /// In en, this message translates to:
  /// **'Your plan'**
  String get yourPlan;

  /// No description provided for @yourPlanSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Seats, billing and invites'**
  String get yourPlanSubtitle;

  /// No description provided for @changePlan.
  ///
  /// In en, this message translates to:
  /// **'Change plan'**
  String get changePlan;

  /// No description provided for @planLadderFootnote.
  ///
  /// In en, this message translates to:
  /// **'Paid plans include ForgeForm Pro for you and every client on your roster. The free plan covers {seats} clients without Pro.'**
  String planLadderFootnote(int seats);

  /// No description provided for @tierPlanTitle.
  ///
  /// In en, this message translates to:
  /// **'{tier} plan'**
  String tierPlanTitle(String tier);

  /// No description provided for @proIncluded.
  ///
  /// In en, this message translates to:
  /// **'Pro included for you and every client'**
  String get proIncluded;

  /// No description provided for @proNotIncluded.
  ///
  /// In en, this message translates to:
  /// **'Pro not included — upgrade to cover your clients'**
  String get proNotIncluded;

  /// No description provided for @manageBilling.
  ///
  /// In en, this message translates to:
  /// **'Manage billing'**
  String get manageBilling;

  /// No description provided for @statusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String statusLabel(String status);

  /// No description provided for @tierSeatsAndPro.
  ///
  /// In en, this message translates to:
  /// **'Up to {seats} clients, Pro included'**
  String tierSeatsAndPro(int seats);

  /// No description provided for @planCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get planCurrent;

  /// No description provided for @licenceLapsedBanner.
  ///
  /// In en, this message translates to:
  /// **'Your licence has lapsed. Your clients are still here, but you can\'t change their plans and they\'ve lost Pro.'**
  String get licenceLapsedBanner;

  /// No description provided for @licenceRenew.
  ///
  /// In en, this message translates to:
  /// **'Renew'**
  String get licenceRenew;

  /// No description provided for @licenceGraceBanner.
  ///
  /// In en, this message translates to:
  /// **'Payment failed. Everything keeps working until {date} — after that your clients lose Pro.'**
  String licenceGraceBanner(String date);

  /// No description provided for @licenceFixPayment.
  ///
  /// In en, this message translates to:
  /// **'Fix payment'**
  String get licenceFixPayment;

  /// No description provided for @licenceOverLimitBanner.
  ///
  /// In en, this message translates to:
  /// **'You have {used} clients on a {limit}-seat plan. Nobody is removed, but you can\'t add more.'**
  String licenceOverLimitBanner(int used, int limit);

  /// No description provided for @licenceUpgrade.
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get licenceUpgrade;

  /// No description provided for @licenceFullBanner.
  ///
  /// In en, this message translates to:
  /// **'All {limit} seats on your {tier} plan are in use.'**
  String licenceFullBanner(int limit, String tier);

  /// No description provided for @traineeProLapsingBanner.
  ///
  /// In en, this message translates to:
  /// **'Pro through your trainer ends {date}. Your data stays put — Pro features just lock.'**
  String traineeProLapsingBanner(String date);

  /// No description provided for @traineeKeepPro.
  ///
  /// In en, this message translates to:
  /// **'Keep Pro'**
  String get traineeKeepPro;

  /// No description provided for @inviteFailureSeatLimitReached.
  ///
  /// In en, this message translates to:
  /// **'Your plan is full. Upgrade or free up a seat to invite another client.'**
  String get inviteFailureSeatLimitReached;

  /// No description provided for @inviteFailureLicenceLapsed.
  ///
  /// In en, this message translates to:
  /// **'Your licence has lapsed. Renew it to take on new clients.'**
  String get inviteFailureLicenceLapsed;

  /// No description provided for @inviteFailureNotATrainer.
  ///
  /// In en, this message translates to:
  /// **'Only a trainer account can invite clients.'**
  String get inviteFailureNotATrainer;

  /// No description provided for @inviteFailureInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That code doesn\'t match an invite. Check it and try again.'**
  String get inviteFailureInvalidCode;

  /// No description provided for @inviteFailureExpiredCode.
  ///
  /// In en, this message translates to:
  /// **'That invite has expired. Ask your trainer for a new code.'**
  String get inviteFailureExpiredCode;

  /// No description provided for @inviteFailureSelfInvite.
  ///
  /// In en, this message translates to:
  /// **'That\'s your own invite code.'**
  String get inviteFailureSelfInvite;

  /// No description provided for @inviteFailureTrainerAtSeatLimit.
  ///
  /// In en, this message translates to:
  /// **'Your trainer\'s plan is full. Ask them to free up a seat.'**
  String get inviteFailureTrainerAtSeatLimit;

  /// No description provided for @inviteFailureTrainerNotEntitled.
  ///
  /// In en, this message translates to:
  /// **'Your trainer\'s plan isn\'t active. Ask them to renew it.'**
  String get inviteFailureTrainerNotEntitled;

  /// No description provided for @inviteFailureNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach ForgeForm. Check your connection and try again.'**
  String get inviteFailureNetwork;

  /// No description provided for @authFailureInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid username or password.'**
  String get authFailureInvalidCredentials;

  /// No description provided for @authFailureRegistrationFailed.
  ///
  /// In en, this message translates to:
  /// **'That username or email is already taken.'**
  String get authFailureRegistrationFailed;

  /// No description provided for @authFailureUnknownAccountType.
  ///
  /// In en, this message translates to:
  /// **'That account type isn\'t recognised. Choose one of the options and try again.'**
  String get authFailureUnknownAccountType;

  /// No description provided for @authFailureNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach ForgeForm. Check your connection and try again.'**
  String get authFailureNetwork;

  /// No description provided for @authFailureUnknown.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get authFailureUnknown;

  /// No description provided for @resetFailureLinkNoLongerValid.
  ///
  /// In en, this message translates to:
  /// **'This link has expired or has already been used.'**
  String get resetFailureLinkNoLongerValid;

  /// No description provided for @inviteFailureSeatLimitReachedDetailed.
  ///
  /// In en, this message translates to:
  /// **'Your plan covers {seatLimit} clients and all {seatsUsed} are in use. Upgrade or free up a seat.'**
  String inviteFailureSeatLimitReachedDetailed(int seatsUsed, int seatLimit);

  /// No description provided for @errorLoadRoster.
  ///
  /// In en, this message translates to:
  /// **'Could not load your clients.'**
  String get errorLoadRoster;

  /// No description provided for @errorLoadDashboard.
  ///
  /// In en, this message translates to:
  /// **'Could not load your dashboard.'**
  String get errorLoadDashboard;

  /// No description provided for @errorLoadClientDetail.
  ///
  /// In en, this message translates to:
  /// **'Could not load this client’s details.'**
  String get errorLoadClientDetail;

  /// No description provided for @errorLoadNutrition.
  ///
  /// In en, this message translates to:
  /// **'Could not load this client’s nutrition.'**
  String get errorLoadNutrition;

  /// No description provided for @errorLoadSessions.
  ///
  /// In en, this message translates to:
  /// **'Could not load this client’s sessions.'**
  String get errorLoadSessions;

  /// No description provided for @errorLoadLicence.
  ///
  /// In en, this message translates to:
  /// **'Could not load your plan.'**
  String get errorLoadLicence;

  /// No description provided for @errorLoadWorkoutPlans.
  ///
  /// In en, this message translates to:
  /// **'Could not load workout plans.'**
  String get errorLoadWorkoutPlans;

  /// No description provided for @errorPlanNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Give the plan a name.'**
  String get errorPlanNameRequired;

  /// No description provided for @errorCreatePlan.
  ///
  /// In en, this message translates to:
  /// **'Could not create the plan.'**
  String get errorCreatePlan;

  /// No description provided for @errorCreateInvite.
  ///
  /// In en, this message translates to:
  /// **'Could not create an invite. Try again.'**
  String get errorCreateInvite;

  /// No description provided for @errorWithdrawInvite.
  ///
  /// In en, this message translates to:
  /// **'Could not withdraw that invite. Try again.'**
  String get errorWithdrawInvite;

  /// No description provided for @errorOpenCheckout.
  ///
  /// In en, this message translates to:
  /// **'Could not open checkout. Try again.'**
  String get errorOpenCheckout;

  /// No description provided for @errorOpenBilling.
  ///
  /// In en, this message translates to:
  /// **'Could not open billing. Try again.'**
  String get errorOpenBilling;

  /// No description provided for @errorSaveNutrientPins.
  ///
  /// In en, this message translates to:
  /// **'Could not save your nutrient selection. Try again.'**
  String get errorSaveNutrientPins;

  /// No description provided for @clientDetailLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading client details'**
  String get clientDetailLoading;

  /// No description provided for @adherence.
  ///
  /// In en, this message translates to:
  /// **'Adherence'**
  String get adherence;

  /// No description provided for @clientCurrentWeight.
  ///
  /// In en, this message translates to:
  /// **'Current weight'**
  String get clientCurrentWeight;

  /// No description provided for @change.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get change;

  /// No description provided for @planStartedOn.
  ///
  /// In en, this message translates to:
  /// **'Started {date}'**
  String planStartedOn(String date);

  /// No description provided for @weightTrend.
  ///
  /// In en, this message translates to:
  /// **'Weight trend'**
  String get weightTrend;

  /// No description provided for @weightTrendEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Not enough weight data'**
  String get weightTrendEmptyTitle;

  /// No description provided for @weightTrendEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Two or more logged weigh-ins are needed to show a trend.'**
  String get weightTrendEmptyBody;

  /// No description provided for @entryCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 entry} other{{count} entries}}'**
  String entryCount(num count);

  /// No description provided for @weightTrendSemantics.
  ///
  /// In en, this message translates to:
  /// **'Weight from {from} to {to} kilograms'**
  String weightTrendSemantics(String from, String to);

  /// No description provided for @attendanceEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No attendance data'**
  String get attendanceEmptyTitle;

  /// No description provided for @attendanceEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Attendance appears once sessions are scheduled.'**
  String get attendanceEmptyBody;

  /// No description provided for @attendanceByWeek.
  ///
  /// In en, this message translates to:
  /// **'Attendance by week'**
  String get attendanceByWeek;

  /// No description provided for @attendanceWeekSemantics.
  ///
  /// In en, this message translates to:
  /// **'Week of {date}: {completed} of {planned} sessions'**
  String attendanceWeekSemantics(String date, int completed, int planned);

  /// No description provided for @strengthEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No strength data'**
  String get strengthEmptyTitle;

  /// No description provided for @strengthEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Progression appears once completed sets are logged.'**
  String get strengthEmptyBody;

  /// No description provided for @strengthProgression.
  ///
  /// In en, this message translates to:
  /// **'Strength progression'**
  String get strengthProgression;

  /// No description provided for @exercise.
  ///
  /// In en, this message translates to:
  /// **'Exercise'**
  String get exercise;

  /// No description provided for @todaysMacros.
  ///
  /// In en, this message translates to:
  /// **'Today’s macros'**
  String get todaysMacros;

  /// No description provided for @caloriesOfGoal.
  ///
  /// In en, this message translates to:
  /// **'{eaten} / {goal} kcal'**
  String caloriesOfGoal(int eaten, int goal);

  /// No description provided for @macroSummaryNone.
  ///
  /// In en, this message translates to:
  /// **'No macros logged'**
  String get macroSummaryNone;

  /// No description provided for @macroSummarySemantics.
  ///
  /// In en, this message translates to:
  /// **'Protein {protein}g, carbs {carbs}g, fat {fat}g'**
  String macroSummarySemantics(String protein, String carbs, String fat);

  /// No description provided for @switchClientSemantics.
  ///
  /// In en, this message translates to:
  /// **'Switch client. Currently {name}'**
  String switchClientSemantics(String name);

  /// No description provided for @switchClientHeading.
  ///
  /// In en, this message translates to:
  /// **'SWITCH CLIENT'**
  String get switchClientHeading;

  /// No description provided for @conversationsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading conversations'**
  String get conversationsLoading;

  /// No description provided for @conversationsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load your conversations.'**
  String get conversationsLoadError;

  /// No description provided for @conversationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No conversations yet'**
  String get conversationsEmpty;

  /// No description provided for @conversationsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Once a client accepts your invite you can message them here.'**
  String get conversationsEmptyBody;

  /// No description provided for @backToConversations.
  ///
  /// In en, this message translates to:
  /// **'Back to conversations'**
  String get backToConversations;

  /// No description provided for @pickAConversation.
  ///
  /// In en, this message translates to:
  /// **'Pick a conversation'**
  String get pickAConversation;

  /// No description provided for @pickAConversationBody.
  ///
  /// In en, this message translates to:
  /// **'Choose a client on the left to see your messages.'**
  String get pickAConversationBody;

  /// No description provided for @messagesLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading messages'**
  String get messagesLoading;

  /// No description provided for @trainerThreadEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Say hello — this is the start of your conversation.'**
  String get trainerThreadEmptyBody;

  /// No description provided for @clientStatsElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Client stats appear on the dashboard and client detail screens.'**
  String get clientStatsElsewhere;

  /// No description provided for @nutritionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Daily intake and 7-day trend'**
  String get nutritionSubtitle;

  /// No description provided for @nutritionSubtitleNoClient.
  ///
  /// In en, this message translates to:
  /// **'Select a client to review their intake'**
  String get nutritionSubtitleNoClient;

  /// No description provided for @previousDay.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get previousDay;

  /// No description provided for @nextDay.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get nextDay;

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @nutritionLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading nutrition'**
  String get nutritionLoading;

  /// No description provided for @nutritionNoClientsBody.
  ///
  /// In en, this message translates to:
  /// **'Invite your first client to monitor their nutrition.'**
  String get nutritionNoClientsBody;

  /// No description provided for @nothingLogged.
  ///
  /// In en, this message translates to:
  /// **'Nothing logged'**
  String get nothingLogged;

  /// No description provided for @nothingLoggedBody.
  ///
  /// In en, this message translates to:
  /// **'{name} didn’t log any meals on this day.'**
  String nothingLoggedBody(String name);

  /// No description provided for @mealsLogged.
  ///
  /// In en, this message translates to:
  /// **'Meals logged'**
  String get mealsLogged;

  /// No description provided for @meal.
  ///
  /// In en, this message translates to:
  /// **'Meal'**
  String get meal;

  /// No description provided for @noTrendYet.
  ///
  /// In en, this message translates to:
  /// **'No trend yet'**
  String get noTrendYet;

  /// No description provided for @noTrendYetBody.
  ///
  /// In en, this message translates to:
  /// **'Once meals are logged, the 7-day trend appears here.'**
  String get noTrendYetBody;

  /// No description provided for @caloriesVsTarget.
  ///
  /// In en, this message translates to:
  /// **'Calories vs. target'**
  String get caloriesVsTarget;

  /// No description provided for @withinTarget.
  ///
  /// In en, this message translates to:
  /// **'Within target'**
  String get withinTarget;

  /// No description provided for @overTarget.
  ///
  /// In en, this message translates to:
  /// **'Over target'**
  String get overTarget;

  /// No description provided for @targetCalories.
  ///
  /// In en, this message translates to:
  /// **'Target {goal} kcal'**
  String targetCalories(int goal);

  /// No description provided for @trendBarSemantics.
  ///
  /// In en, this message translates to:
  /// **'{day}: {calories} kcal'**
  String trendBarSemantics(String day, int calories);

  /// No description provided for @trendBarSemanticsOver.
  ///
  /// In en, this message translates to:
  /// **'{day}: {calories} kcal, over target'**
  String trendBarSemanticsOver(String day, int calories);

  /// No description provided for @builderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Create and assign a plan'**
  String get builderSubtitle;

  /// No description provided for @builderSubtitleNoClient.
  ///
  /// In en, this message translates to:
  /// **'Select a client to build a plan'**
  String get builderSubtitleNoClient;

  /// No description provided for @newPlan.
  ///
  /// In en, this message translates to:
  /// **'New plan'**
  String get newPlan;

  /// No description provided for @builderLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading workout builder'**
  String get builderLoading;

  /// No description provided for @builderNoClientsBody.
  ///
  /// In en, this message translates to:
  /// **'Invite your first client to build them a plan.'**
  String get builderNoClientsBody;

  /// No description provided for @planAssignedTo.
  ///
  /// In en, this message translates to:
  /// **'Plan assigned to {name}'**
  String planAssignedTo(String name);

  /// No description provided for @builderPlanName.
  ///
  /// In en, this message translates to:
  /// **'Plan name'**
  String get builderPlanName;

  /// No description provided for @builderPlanNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Push / Pull / Legs'**
  String get builderPlanNameHint;

  /// No description provided for @planNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Give the plan a name'**
  String get planNameRequired;

  /// No description provided for @planDescriptionOptional.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get planDescriptionOptional;

  /// No description provided for @assignTo.
  ///
  /// In en, this message translates to:
  /// **'Assign to {name}'**
  String assignTo(String name);

  /// No description provided for @noActivePlanTitle.
  ///
  /// In en, this message translates to:
  /// **'No active plan'**
  String get noActivePlanTitle;

  /// No description provided for @noActivePlanBody.
  ///
  /// In en, this message translates to:
  /// **'{name} isn’t on a plan yet.'**
  String noActivePlanBody(String name);

  /// No description provided for @createAPlan.
  ///
  /// In en, this message translates to:
  /// **'Create a plan'**
  String get createAPlan;

  /// No description provided for @planActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get planActive;

  /// No description provided for @sessionReviewSubtitleNoClient.
  ///
  /// In en, this message translates to:
  /// **'Select a client to review their sessions'**
  String get sessionReviewSubtitleNoClient;

  /// No description provided for @sessionReviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What {name} actually logged'**
  String sessionReviewSubtitle(String name);

  /// No description provided for @sessionReviewSubtitleWithCounts.
  ///
  /// In en, this message translates to:
  /// **'What {name} actually logged — {total} sessions, {done} completed, {missed} missed'**
  String sessionReviewSubtitleWithCounts(
    String name,
    int total,
    int done,
    int missed,
  );

  /// No description provided for @sessionsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading sessions'**
  String get sessionsLoading;

  /// No description provided for @sessionReviewNoClientsBody.
  ///
  /// In en, this message translates to:
  /// **'Invite your first client to start reviewing their sessions.'**
  String get sessionReviewNoClientsBody;

  /// No description provided for @noSessionsLoggedTitle.
  ///
  /// In en, this message translates to:
  /// **'No sessions logged yet'**
  String get noSessionsLoggedTitle;

  /// No description provided for @noSessionsLoggedBody.
  ///
  /// In en, this message translates to:
  /// **'{name} hasn’t recorded a workout yet.'**
  String noSessionsLoggedBody(String name);

  /// No description provided for @sessionCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get sessionCompleted;

  /// No description provided for @sessionPartial.
  ///
  /// In en, this message translates to:
  /// **'Partial'**
  String get sessionPartial;

  /// No description provided for @sessionMissed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get sessionMissed;

  /// No description provided for @sessionPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get sessionPlanned;

  /// No description provided for @sessionSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get sessionSkipped;

  /// No description provided for @dateToday.
  ///
  /// In en, this message translates to:
  /// **'Today · {date}'**
  String dateToday(String date);

  /// No description provided for @dateYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday · {date}'**
  String dateYesterday(String date);

  /// No description provided for @sessionHistory.
  ///
  /// In en, this message translates to:
  /// **'Session history'**
  String get sessionHistory;

  /// No description provided for @workout.
  ///
  /// In en, this message translates to:
  /// **'Workout'**
  String get workout;

  /// No description provided for @noWorkoutLoggedTitle.
  ///
  /// In en, this message translates to:
  /// **'No workout logged'**
  String get noWorkoutLoggedTitle;

  /// No description provided for @noWorkoutLoggedBody.
  ///
  /// In en, this message translates to:
  /// **'{name} didn’t record this session.'**
  String noWorkoutLoggedBody(String name);

  /// No description provided for @noWorkoutPlannedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not started yet'**
  String get noWorkoutPlannedTitle;

  /// No description provided for @noWorkoutPlannedBody.
  ///
  /// In en, this message translates to:
  /// **'{name} can still train this session today.'**
  String noWorkoutPlannedBody(String name);

  /// No description provided for @newPr.
  ///
  /// In en, this message translates to:
  /// **'NEW PR'**
  String get newPr;

  /// No description provided for @pr.
  ///
  /// In en, this message translates to:
  /// **'PR'**
  String get pr;

  /// No description provided for @volume.
  ///
  /// In en, this message translates to:
  /// **'Volume'**
  String get volume;

  /// No description provided for @avgRpe.
  ///
  /// In en, this message translates to:
  /// **'Avg RPE'**
  String get avgRpe;

  /// No description provided for @clientNote.
  ///
  /// In en, this message translates to:
  /// **'CLIENT NOTE'**
  String get clientNote;

  /// No description provided for @prescribedSummary.
  ///
  /// In en, this message translates to:
  /// **'Prescribed {summary}'**
  String prescribedSummary(String summary);

  /// No description provided for @setColumn.
  ///
  /// In en, this message translates to:
  /// **'SET'**
  String get setColumn;

  /// No description provided for @repsColumn.
  ///
  /// In en, this message translates to:
  /// **'REPS'**
  String get repsColumn;

  /// No description provided for @weightColumn.
  ///
  /// In en, this message translates to:
  /// **'WEIGHT'**
  String get weightColumn;

  /// No description provided for @rpeColumn.
  ///
  /// In en, this message translates to:
  /// **'RPE'**
  String get rpeColumn;

  /// No description provided for @setNumber.
  ///
  /// In en, this message translates to:
  /// **'Set {number}'**
  String setNumber(int number);

  /// No description provided for @repsCount.
  ///
  /// In en, this message translates to:
  /// **'{reps} reps'**
  String repsCount(int reps);

  /// No description provided for @bodyweight.
  ///
  /// In en, this message translates to:
  /// **'bodyweight'**
  String get bodyweight;

  /// No description provided for @rpeValue.
  ///
  /// In en, this message translates to:
  /// **'RPE {value}'**
  String rpeValue(String value);

  /// No description provided for @underTarget.
  ///
  /// In en, this message translates to:
  /// **'under target'**
  String get underTarget;

  /// No description provided for @joinATrainer.
  ///
  /// In en, this message translates to:
  /// **'Join a trainer'**
  String get joinATrainer;

  /// No description provided for @joinATrainerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the code your trainer gave you'**
  String get joinATrainerSubtitle;

  /// No description provided for @joinTrainerTitle.
  ///
  /// In en, this message translates to:
  /// **'Join a Trainer'**
  String get joinTrainerTitle;

  /// No description provided for @joinTrainerPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter the code your trainer gave you.'**
  String get joinTrainerPrompt;

  /// No description provided for @trainerCode.
  ///
  /// In en, this message translates to:
  /// **'Trainer Code'**
  String get trainerCode;

  /// No description provided for @joinTrainerAction.
  ///
  /// In en, this message translates to:
  /// **'Join Trainer'**
  String get joinTrainerAction;

  /// No description provided for @joinTrainerDisclosure.
  ///
  /// In en, this message translates to:
  /// **'Your trainer will be able to see: your workouts and session history, including the notes you write on exercises; your weight and body measurements; your progress photos, including those taken before you joined; your food log with nutrients; your weekly check-ins, with sleep and energy scores; and your chat with them. They can also set your calorie targets, plans and meals. If their plan includes Pro, you get it while you are on their roster. You can leave at any time in Settings.'**
  String get joinTrainerDisclosure;

  /// No description provided for @joinTrainerCodeMissing.
  ///
  /// In en, this message translates to:
  /// **'Enter the 12-character code from your trainer.'**
  String get joinTrainerCodeMissing;

  /// No description provided for @joinTrainerCodeMalformed.
  ///
  /// In en, this message translates to:
  /// **'Codes are 12 characters, digits and letters A–F.'**
  String get joinTrainerCodeMalformed;

  /// No description provided for @joinTrainerConnected.
  ///
  /// In en, this message translates to:
  /// **'You\'re connected to your trainer.'**
  String get joinTrainerConnected;

  /// No description provided for @somethingWentWrongRetry.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get somethingWentWrongRetry;

  /// No description provided for @dismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismiss;

  /// No description provided for @searchOnline.
  ///
  /// In en, this message translates to:
  /// **'Search Online'**
  String get searchOnline;

  /// No description provided for @resetEmailFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to send reset email. Please try again.'**
  String get resetEmailFailed;

  /// No description provided for @kcal.
  ///
  /// In en, this message translates to:
  /// **'kcal'**
  String get kcal;

  /// No description provided for @calorieRingNoGoal.
  ///
  /// In en, this message translates to:
  /// **'{kcal} kcal logged, no goal set'**
  String calorieRingNoGoal(int kcal);

  /// No description provided for @calorieRingOver.
  ///
  /// In en, this message translates to:
  /// **'{eaten} of {goal} kcal, over by {over}'**
  String calorieRingOver(int eaten, int goal, int over);

  /// No description provided for @calorieRingRemaining.
  ///
  /// In en, this message translates to:
  /// **'{eaten} of {goal} kcal, {remaining} remaining'**
  String calorieRingRemaining(int eaten, int goal, int remaining);

  /// No description provided for @calorieRingGoal.
  ///
  /// In en, this message translates to:
  /// **'/ {goal} kcal'**
  String calorieRingGoal(int goal);

  /// No description provided for @calorieRingOverBy.
  ///
  /// In en, this message translates to:
  /// **'over by {over}'**
  String calorieRingOverBy(int over);

  /// No description provided for @calorieRingLeft.
  ///
  /// In en, this message translates to:
  /// **'{remaining} left'**
  String calorieRingLeft(int remaining);

  /// No description provided for @proteinShort.
  ///
  /// In en, this message translates to:
  /// **'P'**
  String get proteinShort;

  /// No description provided for @carbsShort.
  ///
  /// In en, this message translates to:
  /// **'C'**
  String get carbsShort;

  /// No description provided for @fatShort.
  ///
  /// In en, this message translates to:
  /// **'F'**
  String get fatShort;

  /// No description provided for @gramsShort.
  ///
  /// In en, this message translates to:
  /// **'{grams} g'**
  String gramsShort(int grams);

  /// A food list row's macro line with the amount it is for, e.g. 'Per 100 g: 379 kcal · P 13 g · C 68 g · F 7 g'.
  ///
  /// In en, this message translates to:
  /// **'Per {amount}: {macros}'**
  String macrosPerAmount(String amount, String macros);

  /// No description provided for @foodCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 food} other{{count} foods}}'**
  String foodCount(num count);

  /// No description provided for @mealDetailSemantics.
  ///
  /// In en, this message translates to:
  /// **'{meal}, {calories} kcal. Open to see every food logged.'**
  String mealDetailSemantics(String meal, int calories);

  /// No description provided for @foodRowSemantics.
  ///
  /// In en, this message translates to:
  /// **'{name}, {grams} grams, {calories} kcal, protein {protein}g, carbs {carbs}g, fat {fat}g'**
  String foodRowSemantics(
    String name,
    int grams,
    int calories,
    int protein,
    int carbs,
    int fat,
  );

  /// No description provided for @foodRowSemanticsNoWeight.
  ///
  /// In en, this message translates to:
  /// **'{name}, {calories} kcal, protein {protein}g, carbs {carbs}g, fat {fat}g'**
  String foodRowSemanticsNoWeight(
    String name,
    int calories,
    int protein,
    int carbs,
    int fat,
  );

  /// No description provided for @editFoodEntry.
  ///
  /// In en, this message translates to:
  /// **'Edit {food}'**
  String editFoodEntry(String food);

  /// No description provided for @deleteFoodEntry.
  ///
  /// In en, this message translates to:
  /// **'Delete {food}'**
  String deleteFoodEntry(String food);

  /// No description provided for @saveMealAsTemplate.
  ///
  /// In en, this message translates to:
  /// **'Save {category} as a template'**
  String saveMealAsTemplate(String category);

  /// No description provided for @addFoodToCategory.
  ///
  /// In en, this message translates to:
  /// **'Add food to {category}'**
  String addFoodToCategory(String category);

  /// No description provided for @pickDate.
  ///
  /// In en, this message translates to:
  /// **'Choose a date'**
  String get pickDate;

  /// No description provided for @noCalorieTarget.
  ///
  /// In en, this message translates to:
  /// **'No target set'**
  String get noCalorieTarget;

  /// No description provided for @kpiAvgAdherenceThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Avg adherence, this week'**
  String get kpiAvgAdherenceThisWeek;

  /// No description provided for @rosterColumnAdherence28d.
  ///
  /// In en, this message translates to:
  /// **'ADHERENCE (28D)'**
  String get rosterColumnAdherence28d;

  /// No description provided for @adherence28d.
  ///
  /// In en, this message translates to:
  /// **'Adherence, last 28 days'**
  String get adherence28d;

  /// No description provided for @couldNotLoad.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your data'**
  String get couldNotLoad;

  /// No description provided for @couldNotLoadBody.
  ///
  /// In en, this message translates to:
  /// **'Check your connection and try again.'**
  String get couldNotLoadBody;

  /// No description provided for @errorWorkoutNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Give the day a name.'**
  String get errorWorkoutNameRequired;

  /// No description provided for @errorLoadClientWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Could not load this client’s workouts.'**
  String get errorLoadClientWorkouts;

  /// No description provided for @errorLoadExerciseLibrary.
  ///
  /// In en, this message translates to:
  /// **'Could not load the exercise library.'**
  String get errorLoadExerciseLibrary;

  /// No description provided for @errorExerciseNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Give the exercise a name.'**
  String get errorExerciseNameRequired;

  /// No description provided for @errorCreateExercise.
  ///
  /// In en, this message translates to:
  /// **'Could not create the exercise.'**
  String get errorCreateExercise;

  /// No description provided for @errorSaveWorkout.
  ///
  /// In en, this message translates to:
  /// **'Could not save this day.'**
  String get errorSaveWorkout;

  /// No description provided for @errorDeleteWorkout.
  ///
  /// In en, this message translates to:
  /// **'Could not delete this day.'**
  String get errorDeleteWorkout;

  /// No description provided for @errorWorkoutHasHistory.
  ///
  /// In en, this message translates to:
  /// **'This day has logged sessions and can’t be deleted.'**
  String get errorWorkoutHasHistory;

  /// No description provided for @errorUnknownExercise.
  ///
  /// In en, this message translates to:
  /// **'One of the exercises in this day couldn’t be prescribed. Try removing and re-adding it.'**
  String get errorUnknownExercise;

  /// No description provided for @errorScheduleWorkoutPlan.
  ///
  /// In en, this message translates to:
  /// **'Could not schedule this plan.'**
  String get errorScheduleWorkoutPlan;

  /// No description provided for @errorDeletePlan.
  ///
  /// In en, this message translates to:
  /// **'Could not delete this plan.'**
  String get errorDeletePlan;

  /// No description provided for @errorActivatePlan.
  ///
  /// In en, this message translates to:
  /// **'Could not set this plan active.'**
  String get errorActivatePlan;

  /// No description provided for @builderDays.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get builderDays;

  /// No description provided for @builderNewDay.
  ///
  /// In en, this message translates to:
  /// **'New day'**
  String get builderNewDay;

  /// No description provided for @builderDayName.
  ///
  /// In en, this message translates to:
  /// **'Day name'**
  String get builderDayName;

  /// No description provided for @builderDayNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Push Day'**
  String get builderDayNameHint;

  /// No description provided for @builderDifficulty.
  ///
  /// In en, this message translates to:
  /// **'Difficulty'**
  String get builderDifficulty;

  /// No description provided for @builderDifficultyBeginner.
  ///
  /// In en, this message translates to:
  /// **'Beginner'**
  String get builderDifficultyBeginner;

  /// No description provided for @builderDifficultyIntermediate.
  ///
  /// In en, this message translates to:
  /// **'Intermediate'**
  String get builderDifficultyIntermediate;

  /// No description provided for @builderDifficultyAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get builderDifficultyAdvanced;

  /// No description provided for @builderDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'Duration (minutes)'**
  String get builderDurationMinutes;

  /// No description provided for @builderExercises.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get builderExercises;

  /// No description provided for @builderNoExercisesYetTitle.
  ///
  /// In en, this message translates to:
  /// **'No exercises yet'**
  String get builderNoExercisesYetTitle;

  /// No description provided for @builderNoExercisesYetBody.
  ///
  /// In en, this message translates to:
  /// **'Add exercises to build out this day.'**
  String get builderNoExercisesYetBody;

  /// No description provided for @builderAddExercise.
  ///
  /// In en, this message translates to:
  /// **'Add exercise'**
  String get builderAddExercise;

  /// No description provided for @builderRemoveExercise.
  ///
  /// In en, this message translates to:
  /// **'Remove exercise'**
  String get builderRemoveExercise;

  /// No description provided for @builderMoveExerciseUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get builderMoveExerciseUp;

  /// No description provided for @builderMoveExerciseDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get builderMoveExerciseDown;

  /// No description provided for @builderSets.
  ///
  /// In en, this message translates to:
  /// **'Sets'**
  String get builderSets;

  /// No description provided for @builderAddSet.
  ///
  /// In en, this message translates to:
  /// **'Add set'**
  String get builderAddSet;

  /// No description provided for @builderRemoveSet.
  ///
  /// In en, this message translates to:
  /// **'Remove set'**
  String get builderRemoveSet;

  /// No description provided for @builderExpandDayDetails.
  ///
  /// In en, this message translates to:
  /// **'Show day details'**
  String get builderExpandDayDetails;

  /// No description provided for @builderCollapseDayDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide day details'**
  String get builderCollapseDayDetails;

  /// No description provided for @builderTargetRepsLabel.
  ///
  /// In en, this message translates to:
  /// **'Target reps'**
  String get builderTargetRepsLabel;

  /// No description provided for @builderTargetRepsHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 8-12'**
  String get builderTargetRepsHint;

  /// No description provided for @builderCoachNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Coach’s note'**
  String get builderCoachNoteLabel;

  /// No description provided for @builderCoachNoteHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Keep elbows tucked, RPE 8'**
  String get builderCoachNoteHint;

  /// No description provided for @builderSaveDay.
  ///
  /// In en, this message translates to:
  /// **'Save day'**
  String get builderSaveDay;

  /// No description provided for @builderDeleteDay.
  ///
  /// In en, this message translates to:
  /// **'Delete day'**
  String get builderDeleteDay;

  /// No description provided for @builderDeleteDayConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this day?'**
  String get builderDeleteDayConfirmTitle;

  /// No description provided for @builderDeleteDayConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'{name} will be removed from this plan. This can’t be undone.'**
  String builderDeleteDayConfirmBody(String name);

  /// No description provided for @builderDiscardChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get builderDiscardChangesTitle;

  /// No description provided for @builderDiscardChangesBody.
  ///
  /// In en, this message translates to:
  /// **'You have unsaved changes to this day.'**
  String get builderDiscardChangesBody;

  /// No description provided for @builderDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get builderDiscard;

  /// No description provided for @builderKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get builderKeepEditing;

  /// No description provided for @builderNoWorkoutsTitle.
  ///
  /// In en, this message translates to:
  /// **'No days yet'**
  String get builderNoWorkoutsTitle;

  /// No description provided for @builderNoWorkoutsBody.
  ///
  /// In en, this message translates to:
  /// **'Add the first day to {name}’s plan.'**
  String builderNoWorkoutsBody(String name);

  /// No description provided for @builderPickExerciseTitle.
  ///
  /// In en, this message translates to:
  /// **'Add an exercise'**
  String get builderPickExerciseTitle;

  /// No description provided for @builderSearchExercisesHint.
  ///
  /// In en, this message translates to:
  /// **'Search exercises'**
  String get builderSearchExercisesHint;

  /// No description provided for @builderNoExercisesFound.
  ///
  /// In en, this message translates to:
  /// **'No exercises match your search.'**
  String get builderNoExercisesFound;

  /// No description provided for @builderNewExerciseAction.
  ///
  /// In en, this message translates to:
  /// **'New exercise'**
  String get builderNewExerciseAction;

  /// No description provided for @builderNewExerciseTitle.
  ///
  /// In en, this message translates to:
  /// **'New exercise'**
  String get builderNewExerciseTitle;

  /// No description provided for @builderExerciseNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Exercise name'**
  String get builderExerciseNameLabel;

  /// No description provided for @builderTrainerOwnedTag.
  ///
  /// In en, this message translates to:
  /// **'Yours — prescribing this shares a copy with the client'**
  String get builderTrainerOwnedTag;

  /// No description provided for @builderDaySavedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'{name} saved'**
  String builderDaySavedConfirmation(String name);

  /// No description provided for @builderDayDeletedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted'**
  String builderDayDeletedConfirmation(String name);

  /// No description provided for @builderDeletePlan.
  ///
  /// In en, this message translates to:
  /// **'Delete plan'**
  String get builderDeletePlan;

  /// No description provided for @builderDeletePlanConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this plan?'**
  String get builderDeletePlanConfirmTitle;

  /// No description provided for @builderDeletePlanConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'{name} will be removed. Its days stay with the client — this only removes the grouping, and can’t be undone.'**
  String builderDeletePlanConfirmBody(String name);

  /// No description provided for @builderPlanDeletedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'{name} deleted'**
  String builderPlanDeletedConfirmation(String name);

  /// No description provided for @builderSwitchPlan.
  ///
  /// In en, this message translates to:
  /// **'Switch plan'**
  String get builderSwitchPlan;

  /// No description provided for @builderSetPlanActive.
  ///
  /// In en, this message translates to:
  /// **'Set active'**
  String get builderSetPlanActive;

  /// No description provided for @builderPlanActivatedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'{name} is now active'**
  String builderPlanActivatedConfirmation(String name);

  /// No description provided for @builderUnsavedChangesBadge.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get builderUnsavedChangesBadge;

  /// No description provided for @builderDayExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String builderDayExerciseCount(int count);

  /// No description provided for @builderEditDay.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String builderEditDay(String name);

  /// No description provided for @builderDayDetails.
  ///
  /// In en, this message translates to:
  /// **'Day details'**
  String get builderDayDetails;

  /// No description provided for @builderChooseDayTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a day'**
  String get builderChooseDayTitle;

  /// No description provided for @builderChooseDayBody.
  ///
  /// In en, this message translates to:
  /// **'Pick a day on the left to edit it, or add a new one.'**
  String get builderChooseDayBody;

  /// No description provided for @builderDayNoLongerInPlan.
  ///
  /// In en, this message translates to:
  /// **'{name} is no longer in this plan.'**
  String builderDayNoLongerInPlan(String name);

  /// No description provided for @builderCreateExercise.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get builderCreateExercise;

  /// No description provided for @builderDurationRange.
  ///
  /// In en, this message translates to:
  /// **'Must be between 1 and 1440 minutes.'**
  String get builderDurationRange;

  /// No description provided for @setByYourTrainer.
  ///
  /// In en, this message translates to:
  /// **'Set by your trainer'**
  String get setByYourTrainer;

  /// No description provided for @trainingDay.
  ///
  /// In en, this message translates to:
  /// **'Training day'**
  String get trainingDay;

  /// No description provided for @ofTargetGrams.
  ///
  /// In en, this message translates to:
  /// **'of {grams}'**
  String ofTargetGrams(String grams);

  /// No description provided for @gramsOfTarget.
  ///
  /// In en, this message translates to:
  /// **'{grams} / {target} {unit}'**
  String gramsOfTarget(String grams, String target, String unit);

  /// No description provided for @profileSaved.
  ///
  /// In en, this message translates to:
  /// **'Profile saved'**
  String get profileSaved;

  /// No description provided for @ownGoalUnderTrainerTargets.
  ///
  /// In en, this message translates to:
  /// **'Your trainer has set your targets. This stays your own goal for when they hand it back.'**
  String get ownGoalUnderTrainerTargets;

  /// No description provided for @fromYourTrainer.
  ///
  /// In en, this message translates to:
  /// **'From your trainer'**
  String get fromYourTrainer;

  /// No description provided for @nutritionTargetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Targets'**
  String get nutritionTargetsTitle;

  /// No description provided for @nutritionTargetsEveryDay.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get nutritionTargetsEveryDay;

  /// No description provided for @nutritionTargetsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No targets set'**
  String get nutritionTargetsEmptyTitle;

  /// No description provided for @nutritionTargetsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'{name} is on their own calorie goal.'**
  String nutritionTargetsEmptyBody(String name);

  /// No description provided for @nutritionTargetsSet.
  ///
  /// In en, this message translates to:
  /// **'Set targets'**
  String get nutritionTargetsSet;

  /// No description provided for @nutritionTargetsSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Targets for {name}'**
  String nutritionTargetsSheetTitle(String name);

  /// No description provided for @nutritionTargetsSheetBody.
  ///
  /// In en, this message translates to:
  /// **'Calories, plus protein, carbs and fat in grams. Leave a macro empty for no target. These replace the client\'s own goal until you clear them.'**
  String get nutritionTargetsSheetBody;

  /// No description provided for @nutritionTargetsSeparateRestDay.
  ///
  /// In en, this message translates to:
  /// **'Different targets on rest days'**
  String get nutritionTargetsSeparateRestDay;

  /// No description provided for @nutritionTargetsSeparateRestDayHint.
  ///
  /// In en, this message translates to:
  /// **'A training day has a workout in the client\'s plan.'**
  String get nutritionTargetsSeparateRestDayHint;

  /// No description provided for @nutritionTargetsCaloriesError.
  ///
  /// In en, this message translates to:
  /// **'Enter calories between {min} and {max}.'**
  String nutritionTargetsCaloriesError(String min, String max);

  /// No description provided for @nutritionTargetsGramsError.
  ///
  /// In en, this message translates to:
  /// **'Enter up to {max} g, or leave it empty.'**
  String nutritionTargetsGramsError(String max);

  /// No description provided for @nutritionTargetsMacroSum.
  ///
  /// In en, this message translates to:
  /// **'Macros add up to {kcal}'**
  String nutritionTargetsMacroSum(String kcal);

  /// No description provided for @nutritionTargetsMacroSumOff.
  ///
  /// In en, this message translates to:
  /// **'Over 10% off the calorie target'**
  String get nutritionTargetsMacroSumOff;

  /// No description provided for @nutritionTargetsClear.
  ///
  /// In en, this message translates to:
  /// **'Clear targets'**
  String get nutritionTargetsClear;

  /// No description provided for @nutritionTargetsClearTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear these targets?'**
  String get nutritionTargetsClearTitle;

  /// No description provided for @nutritionTargetsClearBody.
  ///
  /// In en, this message translates to:
  /// **'{name} goes back to their own calorie goal.'**
  String nutritionTargetsClearBody(String name);

  /// No description provided for @sendMealTemplateCardBody.
  ///
  /// In en, this message translates to:
  /// **'Send {name} a meal from your template library. They get a copy to log from.'**
  String sendMealTemplateCardBody(String name);

  /// No description provided for @sendMealTemplateAction.
  ///
  /// In en, this message translates to:
  /// **'Send a template'**
  String get sendMealTemplateAction;

  /// No description provided for @sendMealTemplateTitle.
  ///
  /// In en, this message translates to:
  /// **'Send to {name}'**
  String sendMealTemplateTitle(String name);

  /// No description provided for @sendMealTemplateBody.
  ///
  /// In en, this message translates to:
  /// **'Your meal template library. The client gets a copy marked as from you.'**
  String get sendMealTemplateBody;

  /// No description provided for @sendMealTemplateLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your meal templates'**
  String get sendMealTemplateLoading;

  /// No description provided for @sendMealTemplateEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No meal templates yet'**
  String get sendMealTemplateEmptyTitle;

  /// No description provided for @sendMealTemplateEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Build a meal here, then send it to any client. It stays separate from your own food diary.'**
  String get sendMealTemplateEmptyBody;

  /// No description provided for @sendMealTemplateSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get sendMealTemplateSend;

  /// No description provided for @sendMealTemplateSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get sendMealTemplateSent;

  /// No description provided for @sendMealTemplateNew.
  ///
  /// In en, this message translates to:
  /// **'New template'**
  String get sendMealTemplateNew;

  /// No description provided for @sendMealTemplateActions.
  ///
  /// In en, this message translates to:
  /// **'Template actions'**
  String get sendMealTemplateActions;

  /// No description provided for @mealTemplateDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this template?'**
  String get mealTemplateDeleteConfirmTitle;

  /// No description provided for @mealTemplateDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is removed from your library. Clients who already got it keep their copy.'**
  String mealTemplateDeleteConfirmBody(String name);

  /// No description provided for @errorSaveMealTemplate.
  ///
  /// In en, this message translates to:
  /// **'Could not save the template. Try again.'**
  String get errorSaveMealTemplate;

  /// No description provided for @errorDeleteMealTemplate.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the template. Try again.'**
  String get errorDeleteMealTemplate;

  /// No description provided for @errorSaveNutritionTargets.
  ///
  /// In en, this message translates to:
  /// **'Could not save the targets. Try again.'**
  String get errorSaveNutritionTargets;

  /// No description provided for @errorClearNutritionTargets.
  ///
  /// In en, this message translates to:
  /// **'Could not clear the targets. Try again.'**
  String get errorClearNutritionTargets;

  /// No description provided for @errorLoadMealTemplates.
  ///
  /// In en, this message translates to:
  /// **'Could not load your meal templates.'**
  String get errorLoadMealTemplates;

  /// No description provided for @errorSendMealTemplate.
  ///
  /// In en, this message translates to:
  /// **'Could not send the template. Try again.'**
  String get errorSendMealTemplate;

  /// No description provided for @errorLicenceLapsedWrite.
  ///
  /// In en, this message translates to:
  /// **'Your licence has lapsed, so the console is read-only. Renew it to make changes.'**
  String get errorLicenceLapsedWrite;

  /// No description provided for @consoleNavProgrammes.
  ///
  /// In en, this message translates to:
  /// **'Programmes'**
  String get consoleNavProgrammes;

  /// No description provided for @consoleNavProgrammesShort.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get consoleNavProgrammesShort;

  /// No description provided for @programmesTitle.
  ///
  /// In en, this message translates to:
  /// **'Programme library'**
  String get programmesTitle;

  /// No description provided for @programmeNew.
  ///
  /// In en, this message translates to:
  /// **'New programme'**
  String get programmeNew;

  /// No description provided for @programmesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No programmes yet'**
  String get programmesEmptyTitle;

  /// No description provided for @programmesEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Build a programme once, then assign it to as many clients as you like.'**
  String get programmesEmptyBody;

  /// No description provided for @programmeSelectTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a programme'**
  String get programmeSelectTitle;

  /// No description provided for @programmeSelectBody.
  ///
  /// In en, this message translates to:
  /// **'Pick a programme on the left to edit it, or build a new one.'**
  String get programmeSelectBody;

  /// No description provided for @programmeNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Programme name'**
  String get programmeNameLabel;

  /// No description provided for @programmeDayCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String programmeDayCount(int count);

  /// No description provided for @programmeEditDetails.
  ///
  /// In en, this message translates to:
  /// **'Edit details'**
  String get programmeEditDetails;

  /// No description provided for @programmeSaveDetails.
  ///
  /// In en, this message translates to:
  /// **'Save details'**
  String get programmeSaveDetails;

  /// No description provided for @programmeDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete programme'**
  String get programmeDelete;

  /// No description provided for @programmeDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this programme?'**
  String get programmeDeleteConfirmTitle;

  /// No description provided for @programmeDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'“{name}” is removed from your library. Clients who already have it keep their copy.'**
  String programmeDeleteConfirmBody(String name);

  /// No description provided for @programmeDeletedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'“{name}” deleted'**
  String programmeDeletedConfirmation(String name);

  /// No description provided for @programmeCreatedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'“{name}” created'**
  String programmeCreatedConfirmation(String name);

  /// No description provided for @programmeSavedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'“{name}” saved'**
  String programmeSavedConfirmation(String name);

  /// No description provided for @programmeAssign.
  ///
  /// In en, this message translates to:
  /// **'Assign to clients'**
  String get programmeAssign;

  /// No description provided for @programmeAssignTitle.
  ///
  /// In en, this message translates to:
  /// **'Assign “{name}”'**
  String programmeAssignTitle(String name);

  /// No description provided for @programmeAssignHint.
  ///
  /// In en, this message translates to:
  /// **'Each client gets their own copy. Later changes to this programme don’t reach clients who already have it.'**
  String get programmeAssignHint;

  /// No description provided for @programmeMakeCurrent.
  ///
  /// In en, this message translates to:
  /// **'Make it their current plan'**
  String get programmeMakeCurrent;

  /// No description provided for @programmeAssignButton.
  ///
  /// In en, this message translates to:
  /// **'Assign'**
  String get programmeAssignButton;

  /// No description provided for @programmeAssignNoClients.
  ///
  /// In en, this message translates to:
  /// **'You have no active clients to assign to yet.'**
  String get programmeAssignNoClients;

  /// No description provided for @programmeAssigned.
  ///
  /// In en, this message translates to:
  /// **'Assigned'**
  String get programmeAssigned;

  /// No description provided for @programmeAssignedToClient.
  ///
  /// In en, this message translates to:
  /// **'“{name}” assigned to {client}'**
  String programmeAssignedToClient(String name, String client);

  /// No description provided for @programmeExerciseMissingName.
  ///
  /// In en, this message translates to:
  /// **'Deleted exercise'**
  String get programmeExerciseMissingName;

  /// No description provided for @programmeExerciseMissing.
  ///
  /// In en, this message translates to:
  /// **'Swap it before assigning'**
  String get programmeExerciseMissing;

  /// No description provided for @programmeNoDaysTitle.
  ///
  /// In en, this message translates to:
  /// **'No days yet'**
  String get programmeNoDaysTitle;

  /// No description provided for @programmeNoDaysBody.
  ///
  /// In en, this message translates to:
  /// **'Add the first day of this programme.'**
  String get programmeNoDaysBody;

  /// No description provided for @builderNoProgrammes.
  ///
  /// In en, this message translates to:
  /// **'No programmes yet. Build one under Programmes to start from it here.'**
  String get builderNoProgrammes;

  /// No description provided for @errorLoadProgrammes.
  ///
  /// In en, this message translates to:
  /// **'Could not load your programmes. Try again.'**
  String get errorLoadProgrammes;

  /// No description provided for @errorSaveProgramme.
  ///
  /// In en, this message translates to:
  /// **'Could not save the programme. Try again.'**
  String get errorSaveProgramme;

  /// No description provided for @errorDeleteProgramme.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the programme. Try again.'**
  String get errorDeleteProgramme;

  /// No description provided for @errorAssignProgramme.
  ///
  /// In en, this message translates to:
  /// **'Could not assign the programme. Try again.'**
  String get errorAssignProgramme;

  /// No description provided for @errorProgrammeNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Give the programme a name.'**
  String get errorProgrammeNameRequired;

  /// No description provided for @errorProgrammeMissingExercise.
  ///
  /// In en, this message translates to:
  /// **'A day uses an exercise that no longer exists. Swap it, then assign again.'**
  String get errorProgrammeMissingExercise;

  /// No description provided for @builderStartFromProgramme.
  ///
  /// In en, this message translates to:
  /// **'Start from a programme'**
  String get builderStartFromProgramme;

  /// No description provided for @programmeCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get programmeCreate;

  /// No description provided for @bodyMeasurements.
  ///
  /// In en, this message translates to:
  /// **'Body measurements'**
  String get bodyMeasurements;

  /// No description provided for @addMeasurement.
  ///
  /// In en, this message translates to:
  /// **'Add measurements'**
  String get addMeasurement;

  /// No description provided for @editMeasurement.
  ///
  /// In en, this message translates to:
  /// **'Edit measurements'**
  String get editMeasurement;

  /// No description provided for @deleteMeasurement.
  ///
  /// In en, this message translates to:
  /// **'Delete measurements'**
  String get deleteMeasurement;

  /// No description provided for @deleteMeasurementConfirm.
  ///
  /// In en, this message translates to:
  /// **'This entry will be removed from your history.'**
  String get deleteMeasurementConfirm;

  /// No description provided for @measurementsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No measurements yet'**
  String get measurementsEmptyTitle;

  /// No description provided for @measurementsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Track your waist, hips and more to see progress the scale can\'t show.'**
  String get measurementsEmptyBody;

  /// No description provided for @measurementsPremiumTooltip.
  ///
  /// In en, this message translates to:
  /// **'Body measurements are a Premium feature'**
  String get measurementsPremiumTooltip;

  /// No description provided for @measurementsEmptyLockedBody.
  ///
  /// In en, this message translates to:
  /// **'Body measurements are part of Premium. Unlock them to start tracking.'**
  String get measurementsEmptyLockedBody;

  /// No description provided for @measureWaist.
  ///
  /// In en, this message translates to:
  /// **'Waist'**
  String get measureWaist;

  /// No description provided for @measureHips.
  ///
  /// In en, this message translates to:
  /// **'Hips'**
  String get measureHips;

  /// No description provided for @measureChest.
  ///
  /// In en, this message translates to:
  /// **'Chest'**
  String get measureChest;

  /// No description provided for @measureUpperArm.
  ///
  /// In en, this message translates to:
  /// **'Upper arm'**
  String get measureUpperArm;

  /// No description provided for @measureThigh.
  ///
  /// In en, this message translates to:
  /// **'Thigh'**
  String get measureThigh;

  /// No description provided for @measureBodyFat.
  ///
  /// In en, this message translates to:
  /// **'Body fat'**
  String get measureBodyFat;

  /// No description provided for @measurementOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'{label} must be between {min} and {max} {unit}'**
  String measurementOutOfRange(String label, int min, int max, String unit);

  /// No description provided for @measurementNotANumber.
  ///
  /// In en, this message translates to:
  /// **'Enter {label} as a number, like {example}'**
  String measurementNotANumber(String label, String example);

  /// No description provided for @measurementNeedsOne.
  ///
  /// In en, this message translates to:
  /// **'Enter at least one measurement.'**
  String get measurementNeedsOne;

  /// No description provided for @measurementChartNotEnoughData.
  ///
  /// In en, this message translates to:
  /// **'Add two readings to see a trend.'**
  String get measurementChartNotEnoughData;

  /// No description provided for @measurementsLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest'**
  String get measurementsLatest;

  /// No description provided for @measurementsChangeSinceFirst.
  ///
  /// In en, this message translates to:
  /// **'Since first entry'**
  String get measurementsChangeSinceFirst;

  /// No description provided for @measurementsChartSemantics.
  ///
  /// In en, this message translates to:
  /// **'{measure} from {from} to {to}'**
  String measurementsChartSemantics(String measure, String from, String to);

  /// No description provided for @exportMeasurementsCsv.
  ///
  /// In en, this message translates to:
  /// **'Export body measurements (CSV)'**
  String get exportMeasurementsCsv;

  /// No description provided for @paywallFeatureMeasurements.
  ///
  /// In en, this message translates to:
  /// **'Body measurements — waist, hips, chest, arm, thigh and body fat'**
  String get paywallFeatureMeasurements;

  /// No description provided for @paywallFeatureAdaptiveTdee.
  ///
  /// In en, this message translates to:
  /// **'Adaptive calorie target — estimated from your weight and food logs'**
  String get paywallFeatureAdaptiveTdee;

  /// No description provided for @consoleMeasurementsLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Measurements are locked'**
  String get consoleMeasurementsLockedTitle;

  /// No description provided for @consoleMeasurementsLockedBody.
  ///
  /// In en, this message translates to:
  /// **'Body measurements are part of Premium. They open when the client has Premium, or when you are on a paid plan.'**
  String get consoleMeasurementsLockedBody;

  /// No description provided for @consoleMeasurementsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'This client hasn\'t recorded any measurements yet.'**
  String get consoleMeasurementsEmptyBody;

  /// No description provided for @consoleMeasurementsErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load measurements'**
  String get consoleMeasurementsErrorTitle;

  /// No description provided for @consoleMeasurementsErrorBody.
  ///
  /// In en, this message translates to:
  /// **'The rest of this client\'s picture is up to date. Try again.'**
  String get consoleMeasurementsErrorBody;

  /// No description provided for @consoleMeasurementsSelectorLabel.
  ///
  /// In en, this message translates to:
  /// **'Measure shown in the chart'**
  String get consoleMeasurementsSelectorLabel;

  /// No description provided for @progressPhotos.
  ///
  /// In en, this message translates to:
  /// **'Progress photos'**
  String get progressPhotos;

  /// No description provided for @progressPhotosEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No progress photos yet'**
  String get progressPhotosEmptyTitle;

  /// No description provided for @progressPhotosEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Add a photo now and then to see how you change over time. Only you and your trainer, if you have one, can see them.'**
  String get progressPhotosEmptyBody;

  /// No description provided for @progressPhotosUnavailableBody.
  ///
  /// In en, this message translates to:
  /// **'Photos can\'t be stored on this server right now.'**
  String get progressPhotosUnavailableBody;

  /// No description provided for @addProgressPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get addProgressPhoto;

  /// No description provided for @progressPhotoTake.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get progressPhotoTake;

  /// No description provided for @progressPhotoChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose from gallery'**
  String get progressPhotoChoose;

  /// No description provided for @progressPhotoUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading photo'**
  String get progressPhotoUploading;

  /// No description provided for @progressPhotoUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get progressPhotoUploadFailed;

  /// No description provided for @progressPhotoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This photo is too large to upload.'**
  String get progressPhotoTooLarge;

  /// No description provided for @progressPhotoPickFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the camera or gallery. Check the app\'s permissions.'**
  String get progressPhotoPickFailed;

  /// No description provided for @progressPhotoSemantics.
  ///
  /// In en, this message translates to:
  /// **'Progress photo from {date}. Open'**
  String progressPhotoSemantics(String date);

  /// No description provided for @progressPhotoLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'This photo couldn\'t be loaded'**
  String get progressPhotoLoadFailed;

  /// No description provided for @progressPhotoPosition.
  ///
  /// In en, this message translates to:
  /// **'Photo {position} of {total}'**
  String progressPhotoPosition(int position, int total);

  /// No description provided for @progressPhotoPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous photo'**
  String get progressPhotoPrevious;

  /// No description provided for @progressPhotoNext.
  ///
  /// In en, this message translates to:
  /// **'Next photo'**
  String get progressPhotoNext;

  /// No description provided for @deleteProgressPhoto.
  ///
  /// In en, this message translates to:
  /// **'Delete photo'**
  String get deleteProgressPhoto;

  /// No description provided for @deleteProgressPhotoConfirm.
  ///
  /// In en, this message translates to:
  /// **'This deletes the photo for good. Your trainer can no longer see it either.'**
  String get deleteProgressPhotoConfirm;

  /// No description provided for @progressPhotoDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the photo. Try again.'**
  String get progressPhotoDeleteFailed;

  /// No description provided for @photoCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String photoCount(num count);

  /// No description provided for @consolePhotosEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'This client hasn\'t added any progress photos yet.'**
  String get consolePhotosEmptyBody;

  /// No description provided for @consolePhotosErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load progress photos'**
  String get consolePhotosErrorTitle;

  /// No description provided for @consolePhotosErrorBody.
  ///
  /// In en, this message translates to:
  /// **'The rest of this client\'s picture is up to date. Try again.'**
  String get consolePhotosErrorBody;

  /// No description provided for @trackedNutrientsManagedByCoach.
  ///
  /// In en, this message translates to:
  /// **'Your coach chooses your tracked nutrients.'**
  String get trackedNutrientsManagedByCoach;

  /// No description provided for @trackedNutrientsNeedsPremium.
  ///
  /// In en, this message translates to:
  /// **'Choosing your own tracked nutrients needs Premium.'**
  String get trackedNutrientsNeedsPremium;

  /// No description provided for @startFromTemplate.
  ///
  /// In en, this message translates to:
  /// **'Start from a template'**
  String get startFromTemplate;

  /// No description provided for @templateDaysAndDescription.
  ///
  /// In en, this message translates to:
  /// **'{days} days · {description}'**
  String templateDaysAndDescription(int days, String description);

  /// No description provided for @demoVideoTitle.
  ///
  /// In en, this message translates to:
  /// **'Demo video'**
  String get demoVideoTitle;

  /// No description provided for @demoVideoAdd.
  ///
  /// In en, this message translates to:
  /// **'Add demo video'**
  String get demoVideoAdd;

  /// No description provided for @demoVideoView.
  ///
  /// In en, this message translates to:
  /// **'Demo video'**
  String get demoVideoView;

  /// No description provided for @demoVideoAddFor.
  ///
  /// In en, this message translates to:
  /// **'Add demo video for {exercise}'**
  String demoVideoAddFor(String exercise);

  /// No description provided for @demoVideoViewFor.
  ///
  /// In en, this message translates to:
  /// **'Demo video for {exercise}'**
  String demoVideoViewFor(String exercise);

  /// No description provided for @demoVideoLockedFor.
  ///
  /// In en, this message translates to:
  /// **'Demo video for {exercise}, needs a paid plan'**
  String demoVideoLockedFor(String exercise);

  /// No description provided for @demoVideoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shown to all your clients for this exercise.'**
  String get demoVideoSubtitle;

  /// No description provided for @demoVideoEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No demo yet'**
  String get demoVideoEmptyTitle;

  /// No description provided for @demoVideoEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Your clients see it when they train this exercise.'**
  String get demoVideoEmptyBody;

  /// No description provided for @demoVideoLimits.
  ///
  /// In en, this message translates to:
  /// **'MP4 or MOV, up to {seconds} s and {size}. 1080p at 30 fps is plenty.'**
  String demoVideoLimits(String seconds, String size);

  /// No description provided for @demoVideoChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose video'**
  String get demoVideoChoose;

  /// No description provided for @demoVideoRecord.
  ///
  /// In en, this message translates to:
  /// **'Record video'**
  String get demoVideoRecord;

  /// No description provided for @demoVideoReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get demoVideoReplace;

  /// No description provided for @demoVideoRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove this demo?'**
  String get demoVideoRemoveTitle;

  /// No description provided for @demoVideoRemoveBody.
  ///
  /// In en, this message translates to:
  /// **'Your clients will no longer see it. This can\'t be undone.'**
  String get demoVideoRemoveBody;

  /// No description provided for @demoVideoChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the video…'**
  String get demoVideoChecking;

  /// No description provided for @demoVideoUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading… {percent}'**
  String demoVideoUploading(String percent);

  /// No description provided for @demoVideoConfirming.
  ///
  /// In en, this message translates to:
  /// **'Finishing up…'**
  String get demoVideoConfirming;

  /// No description provided for @demoVideoCuesLabel.
  ///
  /// In en, this message translates to:
  /// **'Coaching cues'**
  String get demoVideoCuesLabel;

  /// No description provided for @demoVideoCuesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Brace first, then lower slowly'**
  String get demoVideoCuesHint;

  /// No description provided for @demoVideoLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Demo videos come with a paid plan'**
  String get demoVideoLockedTitle;

  /// No description provided for @demoVideoLockedBody.
  ///
  /// In en, this message translates to:
  /// **'Solo, Pro and Studio plans let you attach your own demonstration videos.'**
  String get demoVideoLockedBody;

  /// No description provided for @demoVideoSeePlans.
  ///
  /// In en, this message translates to:
  /// **'See plans'**
  String get demoVideoSeePlans;

  /// No description provided for @demoVideoLapsedNote.
  ///
  /// In en, this message translates to:
  /// **'Your plan has lapsed. Your clients can still watch this demo; renew to change it.'**
  String get demoVideoLapsedNote;

  /// No description provided for @demoVideoMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get demoVideoMute;

  /// No description provided for @demoVideoUnmute.
  ///
  /// In en, this message translates to:
  /// **'Turn sound on'**
  String get demoVideoUnmute;

  /// No description provided for @demoVideoBadge.
  ///
  /// In en, this message translates to:
  /// **'Has a demo video'**
  String get demoVideoBadge;

  /// No description provided for @demoErrorUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Use an MP4 or MOV file.'**
  String get demoErrorUnsupported;

  /// No description provided for @demoErrorTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This video is {size}. Demos can be up to {max}. Export it at 1080p and 30 fps.'**
  String demoErrorTooLarge(String size, String max);

  /// No description provided for @demoErrorTooLong.
  ///
  /// In en, this message translates to:
  /// **'This video is {seconds} s long. Demos can be up to {max} s.'**
  String demoErrorTooLong(String seconds, String max);

  /// No description provided for @demoErrorUnplayable.
  ///
  /// In en, this message translates to:
  /// **'This device can\'t play that file. Export it as MP4 (H.264). On iPhone: Settings, Camera, Formats, Most Compatible.'**
  String get demoErrorUnplayable;

  /// No description provided for @demoErrorUpload.
  ///
  /// In en, this message translates to:
  /// **'The upload didn\'t finish. Check your connection and try again.'**
  String get demoErrorUpload;

  /// No description provided for @demoErrorPaidPlan.
  ///
  /// In en, this message translates to:
  /// **'Demo videos come with Solo, Pro and Studio.'**
  String get demoErrorPaidPlan;

  /// No description provided for @demoErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'That exercise can\'t have a demo.'**
  String get demoErrorNotFound;

  /// No description provided for @demoErrorDisabled.
  ///
  /// In en, this message translates to:
  /// **'Demo videos aren\'t available right now.'**
  String get demoErrorDisabled;

  /// No description provided for @demoErrorLoad.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your demo videos.'**
  String get demoErrorLoad;

  /// No description provided for @demoErrorSaveCues.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the cues. Try again.'**
  String get demoErrorSaveCues;

  /// No description provided for @demoErrorRemove.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove the demo. Try again.'**
  String get demoErrorRemove;

  /// No description provided for @demoErrorPreview.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the preview.'**
  String get demoErrorPreview;

  /// No description provided for @demoVideosIncluded.
  ///
  /// In en, this message translates to:
  /// **'Demo videos included'**
  String get demoVideosIncluded;

  /// No description provided for @demoVideosNotIncluded.
  ///
  /// In en, this message translates to:
  /// **'Demo videos not included — upgrade to attach your own'**
  String get demoVideosNotIncluded;

  /// No description provided for @demoWatch.
  ///
  /// In en, this message translates to:
  /// **'Watch demo'**
  String get demoWatch;

  /// No description provided for @demoWatchWithLength.
  ///
  /// In en, this message translates to:
  /// **'Watch demo · {length}'**
  String demoWatchWithLength(String length);

  /// No description provided for @demoWatchFor.
  ///
  /// In en, this message translates to:
  /// **'Watch demo for {exercise}'**
  String demoWatchFor(String exercise);

  /// The demo button's label in the corner of the active workout's exercise card. Keep it one short word: the exercise name shares the row.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
  String get demoShort;

  /// No description provided for @demoFromCoach.
  ///
  /// In en, this message translates to:
  /// **'From your coach'**
  String get demoFromCoach;

  /// No description provided for @demoLoadingVideo.
  ///
  /// In en, this message translates to:
  /// **'Loading the video…'**
  String get demoLoadingVideo;

  /// No description provided for @demoPlayError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the video. Check your connection and try again.'**
  String get demoPlayError;

  /// No description provided for @demoGone.
  ///
  /// In en, this message translates to:
  /// **'This demo is no longer available.'**
  String get demoGone;

  /// No description provided for @checkInTitle.
  ///
  /// In en, this message translates to:
  /// **'Weekly check-in'**
  String get checkInTitle;

  /// No description provided for @checkInDueCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Weekly check-in due'**
  String get checkInDueCardTitle;

  /// No description provided for @checkInDueCardBody.
  ///
  /// In en, this message translates to:
  /// **'{trainer} is waiting for your week. It takes a minute.'**
  String checkInDueCardBody(String trainer);

  /// No description provided for @checkInSentCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Check-in sent'**
  String get checkInSentCardTitle;

  /// No description provided for @checkInSentCardBody.
  ///
  /// In en, this message translates to:
  /// **'{trainer} will look at your week.'**
  String checkInSentCardBody(String trainer);

  /// No description provided for @checkInReviewedCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Your coach reviewed your check-in'**
  String get checkInReviewedCardTitle;

  /// No description provided for @checkInNextOn.
  ///
  /// In en, this message translates to:
  /// **'Next check-in: {day}'**
  String checkInNextOn(String day);

  /// No description provided for @checkInOpen.
  ///
  /// In en, this message translates to:
  /// **'Open check-in'**
  String get checkInOpen;

  /// No description provided for @checkInWeekRange.
  ///
  /// In en, this message translates to:
  /// **'Week {from} – {to}'**
  String checkInWeekRange(String from, String to);

  /// No description provided for @checkInYourWeek.
  ///
  /// In en, this message translates to:
  /// **'Your week'**
  String get checkInYourWeek;

  /// No description provided for @checkInSessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get checkInSessions;

  /// No description provided for @checkInOfValue.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total}'**
  String checkInOfValue(int done, int total);

  /// No description provided for @checkInAvgCalories.
  ///
  /// In en, this message translates to:
  /// **'Avg. calories'**
  String get checkInAvgCalories;

  /// No description provided for @checkInCaloriesValue.
  ///
  /// In en, this message translates to:
  /// **'{average} / {target}'**
  String checkInCaloriesValue(String average, String target);

  /// No description provided for @checkInNoMeals.
  ///
  /// In en, this message translates to:
  /// **'No meals logged'**
  String get checkInNoMeals;

  /// No description provided for @checkInProteinOnTarget.
  ///
  /// In en, this message translates to:
  /// **'Protein on target'**
  String get checkInProteinOnTarget;

  /// No description provided for @checkInCarbsOnTarget.
  ///
  /// In en, this message translates to:
  /// **'Carbs on target'**
  String get checkInCarbsOnTarget;

  /// No description provided for @checkInFatOnTarget.
  ///
  /// In en, this message translates to:
  /// **'Fat on target'**
  String get checkInFatOnTarget;

  /// No description provided for @checkInDaysValue.
  ///
  /// In en, this message translates to:
  /// **'{hit} of {logged} days'**
  String checkInDaysValue(int hit, int logged);

  /// No description provided for @checkInNoMacroTarget.
  ///
  /// In en, this message translates to:
  /// **'No target'**
  String get checkInNoMacroTarget;

  /// No description provided for @checkInWeightTrend.
  ///
  /// In en, this message translates to:
  /// **'Weight trend'**
  String get checkInWeightTrend;

  /// No description provided for @checkInWeightVsLastWeek.
  ///
  /// In en, this message translates to:
  /// **'Weight vs last week'**
  String get checkInWeightVsLastWeek;

  /// No description provided for @checkInNoWeighIns.
  ///
  /// In en, this message translates to:
  /// **'No weigh-ins'**
  String get checkInNoWeighIns;

  /// No description provided for @checkInEnergyQuestion.
  ///
  /// In en, this message translates to:
  /// **'How was your energy this week?'**
  String get checkInEnergyQuestion;

  /// No description provided for @checkInSleepQuestion.
  ///
  /// In en, this message translates to:
  /// **'How did you sleep this week?'**
  String get checkInSleepQuestion;

  /// No description provided for @checkInNoteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Anything your coach should know?'**
  String get checkInNoteQuestion;

  /// No description provided for @checkInNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get checkInNoteHint;

  /// No description provided for @checkInRatingScale.
  ///
  /// In en, this message translates to:
  /// **'1 = poor · 5 = great'**
  String get checkInRatingScale;

  /// No description provided for @checkInRatingSemantics.
  ///
  /// In en, this message translates to:
  /// **'{rating} of 5'**
  String checkInRatingSemantics(int rating);

  /// No description provided for @checkInRatingShort.
  ///
  /// In en, this message translates to:
  /// **'{rating}/5'**
  String checkInRatingShort(int rating);

  /// No description provided for @checkInPickRating.
  ///
  /// In en, this message translates to:
  /// **'Choose 1 to 5'**
  String get checkInPickRating;

  /// No description provided for @checkInNoteTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep it under {max} characters'**
  String checkInNoteTooLong(int max);

  /// No description provided for @checkInSend.
  ///
  /// In en, this message translates to:
  /// **'Send check-in'**
  String get checkInSend;

  /// No description provided for @checkInSentTo.
  ///
  /// In en, this message translates to:
  /// **'Check-in sent to {trainer}'**
  String checkInSentTo(String trainer);

  /// No description provided for @checkInAlreadySent.
  ///
  /// In en, this message translates to:
  /// **'This week\'s check-in was already sent.'**
  String get checkInAlreadySent;

  /// No description provided for @checkInWeekClosed.
  ///
  /// In en, this message translates to:
  /// **'This week\'s check-in has closed.'**
  String get checkInWeekClosed;

  /// No description provided for @checkInSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send. Check your connection and try again.'**
  String get checkInSendFailed;

  /// No description provided for @checkInLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your check-in.'**
  String get checkInLoadFailed;

  /// No description provided for @checkInLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your week'**
  String get checkInLoading;

  /// No description provided for @checkInNotScheduledTitle.
  ///
  /// In en, this message translates to:
  /// **'No check-ins yet'**
  String get checkInNotScheduledTitle;

  /// No description provided for @checkInNotScheduledBody.
  ///
  /// In en, this message translates to:
  /// **'{trainer} hasn\'t set a check-in day.'**
  String checkInNotScheduledBody(String trainer);

  /// No description provided for @checkInUpcomingBody.
  ///
  /// In en, this message translates to:
  /// **'Your first check-in opens {day}.'**
  String checkInUpcomingBody(String day);

  /// No description provided for @checkInYourAnswers.
  ///
  /// In en, this message translates to:
  /// **'Your answers'**
  String get checkInYourAnswers;

  /// No description provided for @checkInAnswers.
  ///
  /// In en, this message translates to:
  /// **'Answers'**
  String get checkInAnswers;

  /// No description provided for @checkInEnergy.
  ///
  /// In en, this message translates to:
  /// **'Energy'**
  String get checkInEnergy;

  /// No description provided for @checkInSleep.
  ///
  /// In en, this message translates to:
  /// **'Sleep'**
  String get checkInSleep;

  /// No description provided for @checkInNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get checkInNote;

  /// No description provided for @checkInReminderTitle.
  ///
  /// In en, this message translates to:
  /// **'Weekly check-in'**
  String get checkInReminderTitle;

  /// No description provided for @checkInReminderBody.
  ///
  /// In en, this message translates to:
  /// **'{trainer} is waiting for your week.'**
  String checkInReminderBody(String trainer);

  /// No description provided for @consoleNavCheckIns.
  ///
  /// In en, this message translates to:
  /// **'Check-ins'**
  String get consoleNavCheckIns;

  /// No description provided for @consoleNavCheckInsShort.
  ///
  /// In en, this message translates to:
  /// **'Check-ins'**
  String get consoleNavCheckInsShort;

  /// No description provided for @consoleNavMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get consoleNavMore;

  /// No description provided for @kpiCheckInsToReview.
  ///
  /// In en, this message translates to:
  /// **'Check-ins to review'**
  String get kpiCheckInsToReview;

  /// No description provided for @checkInsToReviewCount.
  ///
  /// In en, this message translates to:
  /// **'{count} to review'**
  String checkInsToReviewCount(int count);

  /// No description provided for @checkInStatusDue.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get checkInStatusDue;

  /// No description provided for @checkInStatusMissed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get checkInStatusMissed;

  /// No description provided for @checkInStatusSubmitted.
  ///
  /// In en, this message translates to:
  /// **'To review'**
  String get checkInStatusSubmitted;

  /// No description provided for @checkInStatusReviewed.
  ///
  /// In en, this message translates to:
  /// **'Reviewed'**
  String get checkInStatusReviewed;

  /// No description provided for @checkInStatusNotScheduled.
  ///
  /// In en, this message translates to:
  /// **'No day set'**
  String get checkInStatusNotScheduled;

  /// No description provided for @checkInStatusUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get checkInStatusUpcoming;

  /// No description provided for @checkInInboxSubtitle.
  ///
  /// In en, this message translates to:
  /// **'This week, client by client'**
  String get checkInInboxSubtitle;

  /// No description provided for @checkInInboxLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading check-ins'**
  String get checkInInboxLoading;

  /// No description provided for @checkInCardLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading check-in'**
  String get checkInCardLoading;

  /// No description provided for @errorLoadCheckIns.
  ///
  /// In en, this message translates to:
  /// **'Could not load check-ins.'**
  String get errorLoadCheckIns;

  /// No description provided for @errorLoadCheckIn.
  ///
  /// In en, this message translates to:
  /// **'Could not load this check-in.'**
  String get errorLoadCheckIn;

  /// No description provided for @errorSaveCheckInSettings.
  ///
  /// In en, this message translates to:
  /// **'Could not save the check-in settings. Try again.'**
  String get errorSaveCheckInSettings;

  /// No description provided for @errorMarkReviewed.
  ///
  /// In en, this message translates to:
  /// **'Could not mark it reviewed. Try again.'**
  String get errorMarkReviewed;

  /// No description provided for @checkInSettingsSummary.
  ///
  /// In en, this message translates to:
  /// **'{day} · {macro}'**
  String checkInSettingsSummary(String day, String macro);

  /// No description provided for @checkInEditSettings.
  ///
  /// In en, this message translates to:
  /// **'Edit check-in settings'**
  String get checkInEditSettings;

  /// No description provided for @checkInSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Check-in settings'**
  String get checkInSettingsTitle;

  /// No description provided for @checkInDayLabel.
  ///
  /// In en, this message translates to:
  /// **'Check-in day'**
  String get checkInDayLabel;

  /// No description provided for @checkInDayOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get checkInDayOff;

  /// No description provided for @checkInMacroLabel.
  ///
  /// In en, this message translates to:
  /// **'Count days on target for'**
  String get checkInMacroLabel;

  /// No description provided for @checkInMacroProtein.
  ///
  /// In en, this message translates to:
  /// **'Protein'**
  String get checkInMacroProtein;

  /// No description provided for @checkInMacroCarbs.
  ///
  /// In en, this message translates to:
  /// **'Carbs'**
  String get checkInMacroCarbs;

  /// No description provided for @checkInMacroFat.
  ///
  /// In en, this message translates to:
  /// **'Fat'**
  String get checkInMacroFat;

  /// No description provided for @checkInSetDayTitle.
  ///
  /// In en, this message translates to:
  /// **'No check-in day set'**
  String get checkInSetDayTitle;

  /// No description provided for @checkInSetDayBody.
  ///
  /// In en, this message translates to:
  /// **'Pick a day and {name} gets a weekly check-in with their week already filled in.'**
  String checkInSetDayBody(String name);

  /// No description provided for @checkInSetDay.
  ///
  /// In en, this message translates to:
  /// **'Set check-in day'**
  String get checkInSetDay;

  /// No description provided for @checkInMarkReviewed.
  ///
  /// In en, this message translates to:
  /// **'Mark reviewed'**
  String get checkInMarkReviewed;

  /// No description provided for @checkInMessageClient.
  ///
  /// In en, this message translates to:
  /// **'Message {name}'**
  String checkInMessageClient(String name);

  /// No description provided for @checkInWaitingFor.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name}\'s answers'**
  String checkInWaitingFor(String name);

  /// No description provided for @checkInNotSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Not submitted'**
  String get checkInNotSubmitted;

  /// No description provided for @checkInPreviousWeek.
  ///
  /// In en, this message translates to:
  /// **'Previous week'**
  String get checkInPreviousWeek;

  /// No description provided for @checkInNextWeek.
  ///
  /// In en, this message translates to:
  /// **'Next week'**
  String get checkInNextWeek;

  /// No description provided for @checkInNextClient.
  ///
  /// In en, this message translates to:
  /// **'Next client'**
  String get checkInNextClient;

  /// No description provided for @checkInQueuePosition.
  ///
  /// In en, this message translates to:
  /// **'{position} of {total}'**
  String checkInQueuePosition(int position, int total);

  /// No description provided for @checkInSubmittedOn.
  ///
  /// In en, this message translates to:
  /// **'Sent {date}'**
  String checkInSubmittedOn(String date);

  /// No description provided for @healthConsentCheckbox.
  ///
  /// In en, this message translates to:
  /// **'I agree that ForgeForm processes the health data I enter (weight, body measurements, body fat, photos, food log, check-ins) to provide the app. I can withdraw this at any time in Settings.'**
  String get healthConsentCheckbox;

  /// No description provided for @healthConsentNeededToRegister.
  ///
  /// In en, this message translates to:
  /// **'Please agree to the processing of your health data to create an account.'**
  String get healthConsentNeededToRegister;

  /// No description provided for @authFailureHealthConsentRequired.
  ///
  /// In en, this message translates to:
  /// **'Your agreement to the processing of your health data is needed to continue. Tick the box and try again.'**
  String get authFailureHealthConsentRequired;

  /// No description provided for @healthConsentGateTitle.
  ///
  /// In en, this message translates to:
  /// **'Your health data'**
  String get healthConsentGateTitle;

  /// No description provided for @healthConsentGateBody.
  ///
  /// In en, this message translates to:
  /// **'ForgeForm stores your weight, body measurements, photos, meals and check-ins. That is health data, and we process it only with your explicit consent. We ask once; you can withdraw it any time in Settings.'**
  String get healthConsentGateBody;

  /// No description provided for @healthConsentAgree.
  ///
  /// In en, this message translates to:
  /// **'Agree and continue'**
  String get healthConsentAgree;

  /// No description provided for @healthConsentSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your consent. Check your connection and try again.'**
  String get healthConsentSaveFailed;

  /// No description provided for @healthConsentWithdrawTitle.
  ///
  /// In en, this message translates to:
  /// **'Withdraw health-data consent'**
  String get healthConsentWithdrawTitle;

  /// No description provided for @healthConsentWithdrawSubtitle.
  ///
  /// In en, this message translates to:
  /// **'ForgeForm can\'t work without it'**
  String get healthConsentWithdrawSubtitle;

  /// No description provided for @healthConsentWithdrawBody.
  ///
  /// In en, this message translates to:
  /// **'ForgeForm can\'t work without your consent to process health data. Withdrawing it means deleting your account and everything stored with it.'**
  String get healthConsentWithdrawBody;

  /// No description provided for @healthConsentWithdrawContinue.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get healthConsentWithdrawContinue;

  /// No description provided for @joinTrainerConsentCheckbox.
  ///
  /// In en, this message translates to:
  /// **'I agree that my trainer can see and use all of this.'**
  String get joinTrainerConsentCheckbox;

  /// No description provided for @joinTrainerConsentNeeded.
  ///
  /// In en, this message translates to:
  /// **'Tick the box to agree before you join.'**
  String get joinTrainerConsentNeeded;

  /// No description provided for @inviteFailureConsentRequired.
  ///
  /// In en, this message translates to:
  /// **'Your agreement to share your data with your trainer is needed to join. Tick the box and try again.'**
  String get inviteFailureConsentRequired;

  /// No description provided for @leaveTrainer.
  ///
  /// In en, this message translates to:
  /// **'Leave trainer'**
  String get leaveTrainer;

  /// No description provided for @leaveTrainerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing your data with {trainer}'**
  String leaveTrainerSubtitle(String trainer);

  /// No description provided for @leaveTrainerConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave your trainer?'**
  String get leaveTrainerConfirmTitle;

  /// No description provided for @leaveTrainerConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'{trainer} will no longer see your workouts, meals, photos or check-ins, and targets they set for you are removed. Your own data stays. You can join again with a new code.'**
  String leaveTrainerConfirmBody(String trainer);

  /// No description provided for @leaveTrainerDone.
  ///
  /// In en, this message translates to:
  /// **'You left your trainer.'**
  String get leaveTrainerDone;

  /// No description provided for @leaveTrainerFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t leave your trainer. Check your connection and try again.'**
  String get leaveTrainerFailed;

  /// No description provided for @legalImprint.
  ///
  /// In en, this message translates to:
  /// **'Imprint'**
  String get legalImprint;

  /// No description provided for @legalPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get legalPrivacy;

  /// No description provided for @legalTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms'**
  String get legalTerms;

  /// No description provided for @legalWithdrawal.
  ///
  /// In en, this message translates to:
  /// **'Right of withdrawal'**
  String get legalWithdrawal;

  /// No description provided for @legalCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel contracts here'**
  String get legalCancel;

  /// The paywall's buy button. Says the next step is the store's order sheet, where the order is placed (§312j BGB).
  ///
  /// In en, this message translates to:
  /// **'Continue to purchase · {price}'**
  String paywallContinueToPurchase(String price);

  /// No description provided for @paywallContinueToTrial.
  ///
  /// In en, this message translates to:
  /// **'Continue to {duration} trial'**
  String paywallContinueToTrial(String duration);

  /// No description provided for @paywallPricePerYear.
  ///
  /// In en, this message translates to:
  /// **'{price} / year'**
  String paywallPricePerYear(String price);

  /// No description provided for @paywallPricePerMonth.
  ///
  /// In en, this message translates to:
  /// **'{price} / month'**
  String paywallPricePerMonth(String price);

  /// No description provided for @paywallPricePerWeek.
  ///
  /// In en, this message translates to:
  /// **'{price} / week'**
  String paywallPricePerWeek(String price);

  /// No description provided for @paywallPricePerMonths.
  ///
  /// In en, this message translates to:
  /// **'{price} / {count} months'**
  String paywallPricePerMonths(String price, int count);

  /// No description provided for @paywallPriceOnce.
  ///
  /// In en, this message translates to:
  /// **'{price} once'**
  String paywallPriceOnce(String price);

  /// No description provided for @paywallSellerGooglePlay.
  ///
  /// In en, this message translates to:
  /// **'Sold by ForgeForm. Google Play takes the payment.'**
  String get paywallSellerGooglePlay;

  /// No description provided for @paywallWebTitle.
  ///
  /// In en, this message translates to:
  /// **'Get ForgeForm Pro'**
  String get paywallWebTitle;

  /// No description provided for @paywallWebBody.
  ///
  /// In en, this message translates to:
  /// **'On the next page you choose a plan and pay. It is run by our payment provider RevenueCat and shows the price with its billing period before you order. Pro then unlocks here and in the Android app.'**
  String get paywallWebBody;

  /// No description provided for @paywallWebContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue to checkout'**
  String get paywallWebContinue;

  /// No description provided for @paywallSellerWeb.
  ///
  /// In en, this message translates to:
  /// **'Sold by ForgeForm. RevenueCat and Stripe handle the payment.'**
  String get paywallSellerWeb;

  /// No description provided for @deleteAccountSubscriptionError.
  ///
  /// In en, this message translates to:
  /// **'Your subscription couldn\'t be cancelled, so nothing was deleted. Please try again later.'**
  String get deleteAccountSubscriptionError;

  /// No description provided for @scheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get scheduleTitle;

  /// No description provided for @scheduleFreeChoice.
  ///
  /// In en, this message translates to:
  /// **'Free choice'**
  String get scheduleFreeChoice;

  /// No description provided for @scheduleCycle.
  ///
  /// In en, this message translates to:
  /// **'Cycle'**
  String get scheduleCycle;

  /// No description provided for @scheduleFreeChoiceHint.
  ///
  /// In en, this message translates to:
  /// **'The client picks a workout for each day they train.'**
  String get scheduleFreeChoiceHint;

  /// No description provided for @scheduleCycleHint.
  ///
  /// In en, this message translates to:
  /// **'You set which day comes when. It repeats until the plan ends.'**
  String get scheduleCycleHint;

  /// No description provided for @scheduleCycleSummary.
  ///
  /// In en, this message translates to:
  /// **'Cycle · {days, plural, =1{1 day} other{{days} days}} · {weeks} wk from {date}'**
  String scheduleCycleSummary(int days, int weeks, String date);

  /// No description provided for @scheduleCycleNotLaidOut.
  ///
  /// In en, this message translates to:
  /// **'Cycle · add days, then set the cycle'**
  String get scheduleCycleNotLaidOut;

  /// No description provided for @scheduleDayNumber.
  ///
  /// In en, this message translates to:
  /// **'Day {number}'**
  String scheduleDayNumber(int number);

  /// No description provided for @scheduleAddDay.
  ///
  /// In en, this message translates to:
  /// **'Add day'**
  String get scheduleAddDay;

  /// No description provided for @scheduleRemoveDay.
  ///
  /// In en, this message translates to:
  /// **'Remove day {number}'**
  String scheduleRemoveDay(int number);

  /// No description provided for @scheduleStartsOn.
  ///
  /// In en, this message translates to:
  /// **'Starts {date}'**
  String scheduleStartsOn(String date);

  /// No description provided for @scheduleWeeksLabel.
  ///
  /// In en, this message translates to:
  /// **'Weeks'**
  String get scheduleWeeksLabel;

  /// No description provided for @scheduleWeeksOption.
  ///
  /// In en, this message translates to:
  /// **'{weeks} wk'**
  String scheduleWeeksOption(int weeks);

  /// No description provided for @scheduleApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get scheduleApply;

  /// No description provided for @scheduleUseForAll.
  ///
  /// In en, this message translates to:
  /// **'Use for all selected'**
  String get scheduleUseForAll;

  /// No description provided for @scheduleChange.
  ///
  /// In en, this message translates to:
  /// **'Change schedule'**
  String get scheduleChange;

  /// No description provided for @scheduleSetCycle.
  ///
  /// In en, this message translates to:
  /// **'Set cycle'**
  String get scheduleSetCycle;

  /// No description provided for @scheduleNeedsAWorkout.
  ///
  /// In en, this message translates to:
  /// **'Pick a workout for at least one day.'**
  String get scheduleNeedsAWorkout;

  /// No description provided for @scheduleConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Change the schedule?'**
  String get scheduleConfirmTitle;

  /// No description provided for @scheduleConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Sessions from {date} that haven’t been trained, skipped or logged are replaced. Everything already done stays.'**
  String scheduleConfirmBody(String date);

  /// No description provided for @scheduleSaved.
  ///
  /// In en, this message translates to:
  /// **'Schedule updated'**
  String get scheduleSaved;

  /// No description provided for @builderCustomPlanTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom plan'**
  String get builderCustomPlanTitle;

  /// No description provided for @builderCustomPlanBody.
  ///
  /// In en, this message translates to:
  /// **'Built for {name} only. It isn’t added to your programme library.'**
  String builderCustomPlanBody(String name);

  /// No description provided for @builderCustomCycleLater.
  ///
  /// In en, this message translates to:
  /// **'You lay out the cycle once the plan has days.'**
  String get builderCustomCycleLater;

  /// No description provided for @fromYourCoach.
  ///
  /// In en, this message translates to:
  /// **'From your trainer'**
  String get fromYourCoach;

  /// No description provided for @fromYourCoachScheduleHint.
  ///
  /// In en, this message translates to:
  /// **'Your trainer sets this plan’s schedule. You can still postpone a session.'**
  String get fromYourCoachScheduleHint;

  /// No description provided for @planEndsIn.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Plan ends today} =1{Plan ends tomorrow} other{Plan ends in {days} days}}'**
  String planEndsIn(int days);

  /// No description provided for @planEnded.
  ///
  /// In en, this message translates to:
  /// **'Plan ended'**
  String get planEnded;

  /// No description provided for @scheduleExtend.
  ///
  /// In en, this message translates to:
  /// **'Extend'**
  String get scheduleExtend;

  /// No description provided for @extendPlanTitle.
  ///
  /// In en, this message translates to:
  /// **'Extend {name}'**
  String extendPlanTitle(String name);

  /// No description provided for @extendPlanBody.
  ///
  /// In en, this message translates to:
  /// **'Adds weeks to the end of the cycle. Days already scheduled stay as they are.'**
  String get extendPlanBody;

  /// No description provided for @planEndReminderTitle.
  ///
  /// In en, this message translates to:
  /// **'Your workout plan is ending soon'**
  String get planEndReminderTitle;

  /// No description provided for @planEndReminderBody.
  ///
  /// In en, this message translates to:
  /// **'\"{planName}\" has its last session in {days} days. Open the app to extend it.'**
  String planEndReminderBody(String planName, int days);

  /// No description provided for @yourPlanEndsIn.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Your plan ends today} =1{Your plan ends tomorrow} other{Your plan ends in {days} days}}'**
  String yourPlanEndsIn(int days);

  /// No description provided for @yourPlanEnded.
  ///
  /// In en, this message translates to:
  /// **'Your plan has ended'**
  String get yourPlanEnded;

  /// No description provided for @planExtendedBy.
  ///
  /// In en, this message translates to:
  /// **'{weeks, plural, =1{Plan extended by 1 week} other{Plan extended by {weeks} weeks}}'**
  String planExtendedBy(int weeks);

  /// No description provided for @exerciseImageStart.
  ///
  /// In en, this message translates to:
  /// **'Start position'**
  String get exerciseImageStart;

  /// No description provided for @exerciseImageEnd.
  ///
  /// In en, this message translates to:
  /// **'End position'**
  String get exerciseImageEnd;

  /// No description provided for @checkInYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get checkInYes;

  /// No description provided for @checkInNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get checkInNo;

  /// No description provided for @checkInPickYesNo.
  ///
  /// In en, this message translates to:
  /// **'Choose yes or no'**
  String get checkInPickYesNo;

  /// No description provided for @checkInQuestionsChanged.
  ///
  /// In en, this message translates to:
  /// **'Your coach changed the questions. Check them and send again.'**
  String get checkInQuestionsChanged;

  /// No description provided for @checkInKindLabel.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get checkInKindLabel;

  /// No description provided for @checkInKindRating.
  ///
  /// In en, this message translates to:
  /// **'Rating 1–5'**
  String get checkInKindRating;

  /// No description provided for @checkInKindYesNo.
  ///
  /// In en, this message translates to:
  /// **'Yes or no'**
  String get checkInKindYesNo;

  /// No description provided for @checkInKindText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get checkInKindText;

  /// No description provided for @checkInQuestionLabel.
  ///
  /// In en, this message translates to:
  /// **'Question {number}'**
  String checkInQuestionLabel(int number);

  /// No description provided for @checkInQuestionEmpty.
  ///
  /// In en, this message translates to:
  /// **'Write the question'**
  String get checkInQuestionEmpty;

  /// No description provided for @checkInMoveQuestionUp.
  ///
  /// In en, this message translates to:
  /// **'Move question up'**
  String get checkInMoveQuestionUp;

  /// No description provided for @checkInMoveQuestionDown.
  ///
  /// In en, this message translates to:
  /// **'Move question down'**
  String get checkInMoveQuestionDown;

  /// No description provided for @checkInRemoveQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove question'**
  String get checkInRemoveQuestion;

  /// No description provided for @checkInAddQuestion.
  ///
  /// In en, this message translates to:
  /// **'Add question'**
  String get checkInAddQuestion;

  /// No description provided for @checkInQuestionsMax.
  ///
  /// In en, this message translates to:
  /// **'Up to {max} questions'**
  String checkInQuestionsMax(int max);

  /// No description provided for @checkInQuestionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Questions'**
  String get checkInQuestionsLabel;

  /// No description provided for @checkInQuestionsStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get checkInQuestionsStandard;

  /// No description provided for @checkInQuestionsCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get checkInQuestionsCustom;

  /// No description provided for @checkInQuestionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Check-in questions'**
  String get checkInQuestionsTitle;

  /// No description provided for @checkInQuestionsStandardBody.
  ///
  /// In en, this message translates to:
  /// **'Every client without their own questions is asked these.'**
  String get checkInQuestionsStandardBody;

  /// No description provided for @checkInQuestionsUsesStandard.
  ///
  /// In en, this message translates to:
  /// **'{name} is asked your standard questions, set under Check-ins.'**
  String checkInQuestionsUsesStandard(String name);

  /// No description provided for @checkInQuestionsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading check-in questions'**
  String get checkInQuestionsLoading;

  /// No description provided for @errorLoadCheckInQuestions.
  ///
  /// In en, this message translates to:
  /// **'Could not load your check-in questions.'**
  String get errorLoadCheckInQuestions;

  /// No description provided for @errorSaveCheckInQuestions.
  ///
  /// In en, this message translates to:
  /// **'Could not save the questions. Try again.'**
  String get errorSaveCheckInQuestions;

  /// No description provided for @emailChangeTitle.
  ///
  /// In en, this message translates to:
  /// **'Change email address'**
  String get emailChangeTitle;

  /// No description provided for @emailChangePasswordPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter your password to change your email to {email}. We send a link to the new address, and it changes once you open it.'**
  String emailChangePasswordPrompt(String email);

  /// No description provided for @emailChangeSendLink.
  ///
  /// In en, this message translates to:
  /// **'Send link'**
  String get emailChangeSendLink;

  /// No description provided for @emailChangeSent.
  ///
  /// In en, this message translates to:
  /// **'Open the link we sent to {email} to finish the change.'**
  String emailChangeSent(String email);

  /// No description provided for @emailChangeWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'That password is not correct.'**
  String get emailChangeWrongPassword;

  /// No description provided for @emailChangeTaken.
  ///
  /// In en, this message translates to:
  /// **'Another account already uses this email address.'**
  String get emailChangeTaken;

  /// No description provided for @emailChangeNotSent.
  ///
  /// In en, this message translates to:
  /// **'We couldn\'t send the confirmation email. Try again later.'**
  String get emailChangeNotSent;

  /// Banner while the account's email address is unconfirmed (issue #200).
  ///
  /// In en, this message translates to:
  /// **'Confirm your email address with the link we sent you.'**
  String get emailConfirmationBanner;

  /// Banner action: mail a new confirmation link.
  ///
  /// In en, this message translates to:
  /// **'Resend'**
  String get emailConfirmationResend;

  /// No description provided for @emailConfirmationSent.
  ///
  /// In en, this message translates to:
  /// **'Link sent. Check your inbox.'**
  String get emailConfirmationSent;

  /// No description provided for @emailConfirmationTooMany.
  ///
  /// In en, this message translates to:
  /// **'You\'ve asked for several links today. Try again tomorrow.'**
  String get emailConfirmationTooMany;

  /// No description provided for @profilePictureChange.
  ///
  /// In en, this message translates to:
  /// **'Change profile picture'**
  String get profilePictureChange;

  /// No description provided for @profilePictureRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove picture'**
  String get profilePictureRemove;

  /// No description provided for @profilePictureRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove your profile picture?'**
  String get profilePictureRemoveConfirm;

  /// No description provided for @profilePictureVisibility.
  ///
  /// In en, this message translates to:
  /// **'Your trainer or your clients see this picture.'**
  String get profilePictureVisibility;

  /// No description provided for @profilePictureSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving picture'**
  String get profilePictureSaving;

  /// No description provided for @profilePictureFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the picture. Check your connection and try again.'**
  String get profilePictureFailed;

  /// No description provided for @profilePictureRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t remove the picture. Check your connection and try again.'**
  String get profilePictureRemoveFailed;

  /// No description provided for @ownGoalsTitle.
  ///
  /// In en, this message translates to:
  /// **'Nutrition goals'**
  String get ownGoalsTitle;

  /// No description provided for @ownGoalsEdit.
  ///
  /// In en, this message translates to:
  /// **'Macro and rest-day goals'**
  String get ownGoalsEdit;

  /// No description provided for @ownGoalsSheetBody.
  ///
  /// In en, this message translates to:
  /// **'Calories, plus protein, carbs and fat in grams. Leave a macro empty for no goal.'**
  String get ownGoalsSheetBody;

  /// No description provided for @ownGoalsSeparateRestDay.
  ///
  /// In en, this message translates to:
  /// **'Different goals on rest days'**
  String get ownGoalsSeparateRestDay;

  /// No description provided for @ownGoalsSeparateRestDayHint.
  ///
  /// In en, this message translates to:
  /// **'A day with a workout scheduled or logged is a training day.'**
  String get ownGoalsSeparateRestDayHint;

  /// No description provided for @ownGoalsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your goals. Try again.'**
  String get ownGoalsSaveFailed;

  /// No description provided for @paywallFeatureRestDayGoals.
  ///
  /// In en, this message translates to:
  /// **'Different calorie and macro goals for training and rest days'**
  String get paywallFeatureRestDayGoals;

  /// No description provided for @adaptiveTdeeAppliedSplit.
  ///
  /// In en, this message translates to:
  /// **'Goals updated: {training} kcal on training days, {rest} kcal on rest days'**
  String adaptiveTdeeAppliedSplit(int training, int rest);

  /// No description provided for @pleaseSelectSex.
  ///
  /// In en, this message translates to:
  /// **'Please select your sex'**
  String get pleaseSelectSex;

  /// No description provided for @registerDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave sign-up?'**
  String get registerDiscardTitle;

  /// No description provided for @registerDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'What you\'ve entered so far won\'t be kept.'**
  String get registerDiscardBody;

  /// No description provided for @registerDiscardLeave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get registerDiscardLeave;

  /// No description provided for @registerKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get registerKeepEditing;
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
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
