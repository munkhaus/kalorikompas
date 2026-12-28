// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'KaloriKompas';

  @override
  String get appTagline =>
      'On-device AI calorie compass with guided meal Q&A, calendar & statistics';

  @override
  String get navToday => 'Today';

  @override
  String get navScan => 'Scan food';

  @override
  String get navCalendar => 'Calendar';

  @override
  String get navStats => 'Statistics';

  @override
  String get navSettings => 'Settings';

  @override
  String get onboardingWelcomeTitle => 'Welcome to KaloriKompas';

  @override
  String get onboardingWelcomeBody =>
      'Recognize meals locally on your phone, get honest calorie estimates with clarifying questions whenever AI is uncertain, and track goals with zero accounts or ads.';

  @override
  String get onboardingPrivacyPill =>
      '100% on-device AI — your photos never leave your phone';

  @override
  String get onboardingWellnessDisclaimer =>
      'For general wellness and informational purposes only — not a substitute for professional medical advice.';

  @override
  String get onboardingGoalTitle => 'What is your goal?';

  @override
  String get onboardingGoalSubtitle =>
      'We tailor your daily calorie and macro targets to your direction.';

  @override
  String get goalLose => 'Lose weight gently';

  @override
  String get goalLoseHint =>
      'Sustainable deficit with extra protein for satiety';

  @override
  String get goalMaintain => 'Maintain weight';

  @override
  String get goalMaintainHint =>
      'Steady energy balanced with your daily expenditure';

  @override
  String get goalGain => 'Build muscle';

  @override
  String get goalGainHint =>
      'Controlled surplus focused on protein and training fuel';

  @override
  String get onboardingProfileTitle => 'A bit about you';

  @override
  String get onboardingProfileSubtitle =>
      'Used strictly on-device to calculate your daily energy need (Mifflin-St Jeor).';

  @override
  String get sexLabel => 'Biological sex for calculation';

  @override
  String get sexFemale => 'Female';

  @override
  String get sexMale => 'Male';

  @override
  String get sexUnspecified => 'Neutral';

  @override
  String get ageLabel => 'Age (years)';

  @override
  String get heightLabel => 'Height (cm)';

  @override
  String get currentWeightLabel => 'Current weight (kg)';

  @override
  String get targetWeightLabel => 'Target weight (kg)';

  @override
  String get activityLabel => 'Activity level';

  @override
  String get activitySedentary => 'Sedentary';

  @override
  String get activityLight => 'Lightly active';

  @override
  String get activityModerate => 'Moderately active';

  @override
  String get activityActive => 'Active';

  @override
  String get activityVeryActive => 'Very active';

  @override
  String get paceLabel => 'Pace';

  @override
  String get paceGentle => 'Gentle (±250 kcal/day)';

  @override
  String get paceSteady => 'Steady (±450 kcal/day)';

  @override
  String get onboardingPlanTitle => 'Your personal plan';

  @override
  String get onboardingPlanSubtitle =>
      'You can always fine-tune your target later in Settings.';

  @override
  String get onboardingSafeFloorNote =>
      'For your safety, KaloriKompas does not automatically recommend below 1,200 kcal/day.';

  @override
  String get onboardingNext => 'Continue';

  @override
  String get onboardingBack => 'Back';

  @override
  String get onboardingStart => 'Start my plan';

  @override
  String get onboardingWelcomeBanner =>
      'Your plan is ready — scan your first meal or search the library.';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get todayLeft => 'Left today';

  @override
  String get todayOverCalm => 'Above daily goal';

  @override
  String get todayConsumed => 'Eaten';

  @override
  String get todayGoal => 'Daily goal';

  @override
  String get macroProtein => 'Protein';

  @override
  String get macroCarbs => 'Carbs';

  @override
  String get macroFat => 'Fat';

  @override
  String get waterTitle => 'Water today';

  @override
  String get waterAddGlass => '+250 ml';

  @override
  String get slotBreakfast => 'Breakfast';

  @override
  String get slotLunch => 'Lunch';

  @override
  String get slotDinner => 'Dinner';

  @override
  String get slotSnack => 'Snacks';

  @override
  String get addFoodAction => 'Add';

  @override
  String get scanFoodCta => 'Scan food with local AI';

  @override
  String get searchLibraryAction => 'Search library';

  @override
  String get todayEmptyTitle => 'No meals logged yet';

  @override
  String get todayEmptyBody =>
      'Start by scanning your plate locally or picking a food from the offline library.';

  @override
  String get mealLoggedUndo => 'Meal logged';

  @override
  String get mealDeletedUndo => 'Meal removed';

  @override
  String get undoAction => 'Undo';

  @override
  String get localAiEstimateBadge => 'Local AI estimate';

  @override
  String get scanScreenTitle => 'Scan food';

  @override
  String get scanModeAi => 'Local AI';

  @override
  String get scanModeOcr => 'Nutrition label';

  @override
  String get scanModeLibrary => 'Library';

  @override
  String get scanTakePhoto => 'Take photo';

  @override
  String get scanPickGallery => 'Choose photo';

  @override
  String get scanDemoTitle => 'Try local AI on sample plates';

  @override
  String get scanDemoSubtitle =>
      'Test recognition, clarifying questions, and photo coaching offline.';

  @override
  String get sampleGrapes => 'Grapes';

  @override
  String get sampleMandarin => 'Mandarin / orange';

  @override
  String get sampleSalad => 'Green salad w. feta';

  @override
  String get samplePasta => 'Pasta bolognese';

  @override
  String get sampleOats => 'Oatmeal porridge';

  @override
  String get sampleRyeEgg => 'Rye bread w. egg';

  @override
  String get sampleDarkBlurry => 'Dark / blurry photo';

  @override
  String get confidenceHigh => 'High confidence';

  @override
  String get confidenceMedium => 'Medium confidence — help AI refine';

  @override
  String get confidenceLow => 'Uncertain scan — let\'s clarify together';

  @override
  String get memoryMatchBadge => 'Recognized from your personal meal memory';

  @override
  String get neuralDetectedPrefix => 'On-device MobileCLIP AI saw';

  @override
  String get photoCoachNotFood =>
      'This does not look like food. Try taking a closer photo of the food itself, or search directly in the food library.';

  @override
  String get photoCoachTooDark =>
      'The photo is quite dark. Try brighter light or hold your phone 25–30 cm above the plate — or pick from the candidates below.';

  @override
  String get photoCoachOverexposed =>
      'The photo is overexposed. Avoid harsh backlight, or choose the dish manually below.';

  @override
  String get photoCoachBlurry =>
      'The photo lacks sharpness or contrast. Hold steady for a second — or refine using the questions below.';

  @override
  String get candidatesTitle => 'Is it one of these?';

  @override
  String get clarifyingTitle => 'Clarifying questions';

  @override
  String get clarifyingSubtitle => 'Each tap narrows your calorie estimate.';

  @override
  String get estimateRangeLabel => 'Calorie estimate';

  @override
  String get uncertaintyLabel => 'Uncertainty';

  @override
  String get portionGramsLabel => 'Portion';

  @override
  String get mealSlotLabel => 'Meal';

  @override
  String get rememberMealToggle => 'Remember this dish locally on phone';

  @override
  String get rememberMealSubtitle =>
      'Next time local AI recognizes your plate even faster.';

  @override
  String get logMealPrimary => 'Log meal';

  @override
  String get switchToSearch => 'Search food library instead';

  @override
  String get ocrTitle => 'Scan or paste nutrition label';

  @override
  String get ocrSubtitle =>
      'Automatically extracts kcal, kJ, protein, carbs, and fat locally offline.';

  @override
  String get ocrSampleBtn => 'Insert sample nutrition label';

  @override
  String get ocrParseBtn => 'Extract nutrition values';

  @override
  String get ocrInputHint =>
      'E.g.: Energy 1450 kJ / 345 kcal, Protein 12.4 g, Carbs 54 g, Fat 6.8 g';

  @override
  String get ocrParseError =>
      'Could not find energy (kcal or kJ) in the text. Try again or search the library.';

  @override
  String get ocrParsedReady => 'Nutrition label parsed locally (per 100 g)';

  @override
  String get librarySearchHint =>
      'Search food or barcode (e.g. skyr, rye bread, salmon)...';

  @override
  String get libraryNoMatches => 'No foods matched your search.';

  @override
  String get calendarTitle => 'Calendar';

  @override
  String get calendarTodayBtn => 'Today';

  @override
  String get calendarLegendOnTarget => 'On target';

  @override
  String get calendarLegendUnder => 'Under goal';

  @override
  String get calendarLegendSlightlyOver => 'Slightly over';

  @override
  String get calendarLegendNoData => 'No data';

  @override
  String get calendarDayLogTitle => 'Log for selected day';

  @override
  String get calendarEmptyDay => 'No meals logged on this date.';

  @override
  String get calendarAddForDate => 'Add to this day';

  @override
  String get statsTitle => 'Statistics';

  @override
  String get range7d => '7 days';

  @override
  String get range30d => '30 days';

  @override
  String get range90d => '90 days';

  @override
  String get statsAvgKcal => 'Avg daily energy';

  @override
  String get statsAdherence => 'Days on target';

  @override
  String get statsStreak => 'Current streak';

  @override
  String get statsBestStreak => 'Best streak';

  @override
  String get statsDaysUnit => 'days';

  @override
  String get statsCalorieTrendTitle => 'Calorie trend';

  @override
  String get statsGoalLine => 'Daily goal';

  @override
  String get statsMacroAvgTitle => 'Average macro split';

  @override
  String get statsMealSlotsTitle => 'Energy by meal';

  @override
  String get statsWeightTitle => 'Weight progress';

  @override
  String get statsLogWeight => 'Log weight';

  @override
  String get statsNoWeightYet =>
      'Log your weight over time to track progress here.';

  @override
  String get statsTopFoodsTitle => 'Most logged foods';

  @override
  String get statsLocalAiCardTitle => 'Local AI meal memory';

  @override
  String get statsLocalAiCardBody =>
      'Learned dishes stored 100% locally on your phone.';

  @override
  String get statsEmptyRange =>
      'Log a few meals to see your trend for this range.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsGoalsSection => 'Goals & plan';

  @override
  String get settingsEditGoals => 'Adjust daily calorie & macro target';

  @override
  String get settingsRerunOnboarding => 'Run goal setup again';

  @override
  String get settingsAppearanceSection => 'Appearance & units';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsEnergyUnit => 'Energy unit';

  @override
  String get settingsWeightUnit => 'Portion unit';

  @override
  String get settingsAiPrivacySection => 'Local AI & privacy';

  @override
  String get settingsLearnedMeals => 'Learned dishes in local AI';

  @override
  String get settingsClearMemory => 'Clear meal memory';

  @override
  String get settingsExportJson => 'Export all data (JSON)';

  @override
  String get settingsExportCsv => 'Export meal log (CSV)';

  @override
  String get settingsExportCopied => 'Export copied to clipboard';

  @override
  String get settingsResetData => 'Reset all local data';

  @override
  String get settingsResetConfirmTitle => 'Reset all local data?';

  @override
  String get settingsResetConfirmBody =>
      'This permanently removes your local diary, goals, weight log, and meal memory on this device.';

  @override
  String get cancelAction => 'Cancel';

  @override
  String get confirmAction => 'Confirm';

  @override
  String get saveAction => 'Save';

  @override
  String get deleteAction => 'Delete';

  @override
  String get scanModeBarcode => 'Barcode';

  @override
  String get barcodeTitle => 'Scan barcode (EAN-13 / UPC)';

  @override
  String get barcodeSubtitle =>
      'Looks up offline food catalog and Open Food Facts — exact nutrition straight from the package.';

  @override
  String get barcodeStartCamera => 'Start barcode camera';

  @override
  String get barcodeStopCamera => 'Stop camera';

  @override
  String get barcodeManualHint => 'Or type EAN-13 (e.g. 5701234567890)';

  @override
  String get barcodeLookupBtn => 'Look up';

  @override
  String get barcodeOfflineBadge => 'Offline catalog';

  @override
  String get barcodeOnlineBadge => 'Open Food Facts';

  @override
  String get plateItemsTitle => 'Multiple items on plate';

  @override
  String get plateItemsSubtitle => 'Adjust grams per item or add extra sides.';

  @override
  String get addSideItemAction => '+ Add side item';

  @override
  String get logAllPlateItems => 'Log entire meal';

  @override
  String get gramSliderLabel => 'Portion';

  @override
  String get libraryCatalogCount => 'foods (incl. DTU Frida 5.5)';

  @override
  String get photoTapToFocusHint => 'Tap any food item on the photo to focus';

  @override
  String get settingsAiEngineTitle =>
      'Local AI engine (100% offline · 0 downloads)';

  @override
  String get settingsAiEngineFast =>
      '3-Engine Ensemble (FoodSeg103 + ML Kit + MobileCLIP2-S2)';

  @override
  String get settingsAiEngineFastNote =>
      '100% offline in app (0 extra downloads) · 103-class food detector + Google ML Kit 400-class + 35M MobileCLIP2-S2 + 1,381 DTU Frida foods.';

  @override
  String get settingsAiEngineVlm => 'Bundled on-device AI only';

  @override
  String get settingsAiEngineVlmNote =>
      'No extra downloads required — all food recognition runs directly on your phone.';

  @override
  String get settingsDataAttribution =>
      'Nutrition data: DTU Food Institute Frida 5.5 (CC BY 4.0) & Open Food Facts (ODbL).';
}
