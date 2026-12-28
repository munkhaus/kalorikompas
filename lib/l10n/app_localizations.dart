import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_da.dart';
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
    Locale('da'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In da, this message translates to:
  /// **'KaloriKompas'**
  String get appTitle;

  /// No description provided for @appTagline.
  ///
  /// In da, this message translates to:
  /// **'Lokal AI-kalorietæller med guidet hjælp, kalender og statistik'**
  String get appTagline;

  /// No description provided for @navToday.
  ///
  /// In da, this message translates to:
  /// **'I dag'**
  String get navToday;

  /// No description provided for @navScan.
  ///
  /// In da, this message translates to:
  /// **'Scan mad'**
  String get navScan;

  /// No description provided for @navCalendar.
  ///
  /// In da, this message translates to:
  /// **'Kalender'**
  String get navCalendar;

  /// No description provided for @navStats.
  ///
  /// In da, this message translates to:
  /// **'Statistik'**
  String get navStats;

  /// No description provided for @navSettings.
  ///
  /// In da, this message translates to:
  /// **'Indstillinger'**
  String get navSettings;

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In da, this message translates to:
  /// **'Velkommen til KaloriKompas'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeBody.
  ///
  /// In da, this message translates to:
  /// **'Genkend mad lokalt på telefonen, få ærlige kaloriebud med afklarende spørgsmål når AI er i tvivl, og følg dine mål helt uden konto eller reklamer.'**
  String get onboardingWelcomeBody;

  /// No description provided for @onboardingPrivacyPill.
  ///
  /// In da, this message translates to:
  /// **'100% lokal AI — dine billeder forlader aldrig telefonen'**
  String get onboardingPrivacyPill;

  /// No description provided for @onboardingWellnessDisclaimer.
  ///
  /// In da, this message translates to:
  /// **'Kun til generel sundhed og information — ikke medicinsk rådgivning eller behandling.'**
  String get onboardingWellnessDisclaimer;

  /// No description provided for @onboardingGoalTitle.
  ///
  /// In da, this message translates to:
  /// **'Hvad er dit mål?'**
  String get onboardingGoalTitle;

  /// No description provided for @onboardingGoalSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Vi tilpasser dit daglige kalorie- og makrobudget ud fra din retning.'**
  String get onboardingGoalSubtitle;

  /// No description provided for @goalLose.
  ///
  /// In da, this message translates to:
  /// **'Tab dig roligt'**
  String get goalLose;

  /// No description provided for @goalLoseHint.
  ///
  /// In da, this message translates to:
  /// **'Bæredygtigt kalorieunderskud med ekstra protein til mæthed'**
  String get goalLoseHint;

  /// No description provided for @goalMaintain.
  ///
  /// In da, this message translates to:
  /// **'Hold vægten'**
  String get goalMaintain;

  /// No description provided for @goalMaintainHint.
  ///
  /// In da, this message translates to:
  /// **'Stabil energi i balance med dit daglige forbrug'**
  String get goalMaintainHint;

  /// No description provided for @goalGain.
  ///
  /// In da, this message translates to:
  /// **'Byg muskler'**
  String get goalGain;

  /// No description provided for @goalGainHint.
  ///
  /// In da, this message translates to:
  /// **'Kontrolleret overskud med fokus på protein og træningsenergi'**
  String get goalGainHint;

  /// No description provided for @onboardingProfileTitle.
  ///
  /// In da, this message translates to:
  /// **'Lidt om dig'**
  String get onboardingProfileTitle;

  /// No description provided for @onboardingProfileSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Bruges kun lokalt til at beregne dit energibehov (Mifflin-St Jeor).'**
  String get onboardingProfileSubtitle;

  /// No description provided for @sexLabel.
  ///
  /// In da, this message translates to:
  /// **'Biologisk køn til beregning'**
  String get sexLabel;

  /// No description provided for @sexFemale.
  ///
  /// In da, this message translates to:
  /// **'Kvinde'**
  String get sexFemale;

  /// No description provided for @sexMale.
  ///
  /// In da, this message translates to:
  /// **'Mand'**
  String get sexMale;

  /// No description provided for @sexUnspecified.
  ///
  /// In da, this message translates to:
  /// **'Neutral'**
  String get sexUnspecified;

  /// No description provided for @ageLabel.
  ///
  /// In da, this message translates to:
  /// **'Alder (år)'**
  String get ageLabel;

  /// No description provided for @heightLabel.
  ///
  /// In da, this message translates to:
  /// **'Højde (cm)'**
  String get heightLabel;

  /// No description provided for @currentWeightLabel.
  ///
  /// In da, this message translates to:
  /// **'Nuværende vægt (kg)'**
  String get currentWeightLabel;

  /// No description provided for @targetWeightLabel.
  ///
  /// In da, this message translates to:
  /// **'Målvægt (kg)'**
  String get targetWeightLabel;

  /// No description provided for @activityLabel.
  ///
  /// In da, this message translates to:
  /// **'Aktivitetsniveau'**
  String get activityLabel;

  /// No description provided for @activitySedentary.
  ///
  /// In da, this message translates to:
  /// **'Stillesiddende'**
  String get activitySedentary;

  /// No description provided for @activityLight.
  ///
  /// In da, this message translates to:
  /// **'Let aktiv'**
  String get activityLight;

  /// No description provided for @activityModerate.
  ///
  /// In da, this message translates to:
  /// **'Moderat aktiv'**
  String get activityModerate;

  /// No description provided for @activityActive.
  ///
  /// In da, this message translates to:
  /// **'Aktiv'**
  String get activityActive;

  /// No description provided for @activityVeryActive.
  ///
  /// In da, this message translates to:
  /// **'Meget aktiv'**
  String get activityVeryActive;

  /// No description provided for @paceLabel.
  ///
  /// In da, this message translates to:
  /// **'Tempo'**
  String get paceLabel;

  /// No description provided for @paceGentle.
  ///
  /// In da, this message translates to:
  /// **'Roligt (±250 kcal/dag)'**
  String get paceGentle;

  /// No description provided for @paceSteady.
  ///
  /// In da, this message translates to:
  /// **'Moderat (±450 kcal/dag)'**
  String get paceSteady;

  /// No description provided for @onboardingPlanTitle.
  ///
  /// In da, this message translates to:
  /// **'Din personlige plan'**
  String get onboardingPlanTitle;

  /// No description provided for @onboardingPlanSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Du kan altid justere målet senere i Indstillinger.'**
  String get onboardingPlanSubtitle;

  /// No description provided for @onboardingSafeFloorNote.
  ///
  /// In da, this message translates to:
  /// **'Af hensyn til din sundhed anbefaler KaloriKompas ikke automatisk under 1.200 kcal/dag.'**
  String get onboardingSafeFloorNote;

  /// No description provided for @onboardingNext.
  ///
  /// In da, this message translates to:
  /// **'Fortsæt'**
  String get onboardingNext;

  /// No description provided for @onboardingBack.
  ///
  /// In da, this message translates to:
  /// **'Tilbage'**
  String get onboardingBack;

  /// No description provided for @onboardingStart.
  ///
  /// In da, this message translates to:
  /// **'Start min plan'**
  String get onboardingStart;

  /// No description provided for @onboardingWelcomeBanner.
  ///
  /// In da, this message translates to:
  /// **'Din plan er klar — scan dit første måltid eller søg i biblioteket.'**
  String get onboardingWelcomeBanner;

  /// No description provided for @dismiss.
  ///
  /// In da, this message translates to:
  /// **'Luk'**
  String get dismiss;

  /// No description provided for @todayLeft.
  ///
  /// In da, this message translates to:
  /// **'Tilbage i dag'**
  String get todayLeft;

  /// No description provided for @todayOverCalm.
  ///
  /// In da, this message translates to:
  /// **'Over dagens mål'**
  String get todayOverCalm;

  /// No description provided for @todayConsumed.
  ///
  /// In da, this message translates to:
  /// **'Spist'**
  String get todayConsumed;

  /// No description provided for @todayGoal.
  ///
  /// In da, this message translates to:
  /// **'Dagligt mål'**
  String get todayGoal;

  /// No description provided for @macroProtein.
  ///
  /// In da, this message translates to:
  /// **'Protein'**
  String get macroProtein;

  /// No description provided for @macroCarbs.
  ///
  /// In da, this message translates to:
  /// **'Kulhydrat'**
  String get macroCarbs;

  /// No description provided for @macroFat.
  ///
  /// In da, this message translates to:
  /// **'Fedt'**
  String get macroFat;

  /// No description provided for @waterTitle.
  ///
  /// In da, this message translates to:
  /// **'Vand i dag'**
  String get waterTitle;

  /// No description provided for @waterAddGlass.
  ///
  /// In da, this message translates to:
  /// **'+250 ml'**
  String get waterAddGlass;

  /// No description provided for @slotBreakfast.
  ///
  /// In da, this message translates to:
  /// **'Morgenmad'**
  String get slotBreakfast;

  /// No description provided for @slotLunch.
  ///
  /// In da, this message translates to:
  /// **'Frokost'**
  String get slotLunch;

  /// No description provided for @slotDinner.
  ///
  /// In da, this message translates to:
  /// **'Aftensmad'**
  String get slotDinner;

  /// No description provided for @slotSnack.
  ///
  /// In da, this message translates to:
  /// **'Snacks'**
  String get slotSnack;

  /// No description provided for @addFoodAction.
  ///
  /// In da, this message translates to:
  /// **'Tilføj'**
  String get addFoodAction;

  /// No description provided for @scanFoodCta.
  ///
  /// In da, this message translates to:
  /// **'Scan mad med lokal AI'**
  String get scanFoodCta;

  /// No description provided for @searchLibraryAction.
  ///
  /// In da, this message translates to:
  /// **'Søg i bibliotek'**
  String get searchLibraryAction;

  /// No description provided for @todayEmptyTitle.
  ///
  /// In da, this message translates to:
  /// **'Ingen måltider logget endnu'**
  String get todayEmptyTitle;

  /// No description provided for @todayEmptyBody.
  ///
  /// In da, this message translates to:
  /// **'Start med at scanne din tallerken lokalt eller vælg en fødevare fra biblioteket.'**
  String get todayEmptyBody;

  /// No description provided for @mealLoggedUndo.
  ///
  /// In da, this message translates to:
  /// **'Måltid logget'**
  String get mealLoggedUndo;

  /// No description provided for @mealDeletedUndo.
  ///
  /// In da, this message translates to:
  /// **'Måltid fjernet'**
  String get mealDeletedUndo;

  /// No description provided for @undoAction.
  ///
  /// In da, this message translates to:
  /// **'Fortryd'**
  String get undoAction;

  /// No description provided for @localAiEstimateBadge.
  ///
  /// In da, this message translates to:
  /// **'Lokal AI-estimat'**
  String get localAiEstimateBadge;

  /// No description provided for @scanScreenTitle.
  ///
  /// In da, this message translates to:
  /// **'Scan mad'**
  String get scanScreenTitle;

  /// No description provided for @scanModeAi.
  ///
  /// In da, this message translates to:
  /// **'Lokal AI'**
  String get scanModeAi;

  /// No description provided for @scanModeOcr.
  ///
  /// In da, this message translates to:
  /// **'Næringstabel'**
  String get scanModeOcr;

  /// No description provided for @scanModeLibrary.
  ///
  /// In da, this message translates to:
  /// **'Bibliotek'**
  String get scanModeLibrary;

  /// No description provided for @scanTakePhoto.
  ///
  /// In da, this message translates to:
  /// **'Tag billede'**
  String get scanTakePhoto;

  /// No description provided for @scanPickGallery.
  ///
  /// In da, this message translates to:
  /// **'Vælg fra galleri'**
  String get scanPickGallery;

  /// No description provided for @scanDemoTitle.
  ///
  /// In da, this message translates to:
  /// **'Prøv lokal AI på eksempelretter'**
  String get scanDemoTitle;

  /// No description provided for @scanDemoSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Test genkendelse, usikkerhedsspørgsmål og billed-coaching offline.'**
  String get scanDemoSubtitle;

  /// No description provided for @sampleGrapes.
  ///
  /// In da, this message translates to:
  /// **'Vindruer'**
  String get sampleGrapes;

  /// No description provided for @sampleMandarin.
  ///
  /// In da, this message translates to:
  /// **'Mandarin / appelsin'**
  String get sampleMandarin;

  /// No description provided for @sampleSalad.
  ///
  /// In da, this message translates to:
  /// **'Grøn salat m. feta'**
  String get sampleSalad;

  /// No description provided for @samplePasta.
  ///
  /// In da, this message translates to:
  /// **'Pasta bolognese'**
  String get samplePasta;

  /// No description provided for @sampleOats.
  ///
  /// In da, this message translates to:
  /// **'Havregrød'**
  String get sampleOats;

  /// No description provided for @sampleRyeEgg.
  ///
  /// In da, this message translates to:
  /// **'Rugbrød m. æg'**
  String get sampleRyeEgg;

  /// No description provided for @sampleDarkBlurry.
  ///
  /// In da, this message translates to:
  /// **'Mørkt / sløret billede'**
  String get sampleDarkBlurry;

  /// No description provided for @confidenceHigh.
  ///
  /// In da, this message translates to:
  /// **'Høj sikkerhed'**
  String get confidenceHigh;

  /// No description provided for @confidenceMedium.
  ///
  /// In da, this message translates to:
  /// **'Mellem sikkerhed — hjælp AI på vej'**
  String get confidenceMedium;

  /// No description provided for @confidenceLow.
  ///
  /// In da, this message translates to:
  /// **'Usikker scanning — lad os afklare sammen'**
  String get confidenceLow;

  /// No description provided for @memoryMatchBadge.
  ///
  /// In da, this message translates to:
  /// **'Genkendt fra din måltidshukommelse'**
  String get memoryMatchBadge;

  /// No description provided for @neuralDetectedPrefix.
  ///
  /// In da, this message translates to:
  /// **'Lokal MobileCLIP AI så'**
  String get neuralDetectedPrefix;

  /// No description provided for @photoCoachNotFood.
  ///
  /// In da, this message translates to:
  /// **'Det ligner ikke mad på billedet. Prøv et nærbillede af selve maden, eller søg direkte i fødevarebiblioteket.'**
  String get photoCoachNotFood;

  /// No description provided for @photoCoachTooDark.
  ///
  /// In da, this message translates to:
  /// **'Billedet er meget mørkt. Prøv mere lys eller hold telefonen 25–30 cm over tallerkenen — eller vælg fra forslagene herunder.'**
  String get photoCoachTooDark;

  /// No description provided for @photoCoachOverexposed.
  ///
  /// In da, this message translates to:
  /// **'Billedet er overbelyst. Undgå direkte modlys, eller vælg retten manuelt herunder.'**
  String get photoCoachOverexposed;

  /// No description provided for @photoCoachBlurry.
  ///
  /// In da, this message translates to:
  /// **'Billedet mangler skarphed eller kontrast. Hold kameraet roligt et sekund — eller hjælp med svarene herunder.'**
  String get photoCoachBlurry;

  /// No description provided for @candidatesTitle.
  ///
  /// In da, this message translates to:
  /// **'Er det en af disse?'**
  String get candidatesTitle;

  /// No description provided for @clarifyingTitle.
  ///
  /// In da, this message translates to:
  /// **'Afklarende spørgsmål'**
  String get clarifyingTitle;

  /// No description provided for @clarifyingSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Hvert svar gør dit kaloriebud mere præcist.'**
  String get clarifyingSubtitle;

  /// No description provided for @estimateRangeLabel.
  ///
  /// In da, this message translates to:
  /// **'Kaloriebud'**
  String get estimateRangeLabel;

  /// No description provided for @uncertaintyLabel.
  ///
  /// In da, this message translates to:
  /// **'Usikkerhed'**
  String get uncertaintyLabel;

  /// No description provided for @portionGramsLabel.
  ///
  /// In da, this message translates to:
  /// **'Portion'**
  String get portionGramsLabel;

  /// No description provided for @mealSlotLabel.
  ///
  /// In da, this message translates to:
  /// **'Måltid'**
  String get mealSlotLabel;

  /// No description provided for @rememberMealToggle.
  ///
  /// In da, this message translates to:
  /// **'Husk denne ret lokalt på telefonen'**
  String get rememberMealToggle;

  /// No description provided for @rememberMealSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Næste gang genkender lokal AI din tallerken endnu hurtigere.'**
  String get rememberMealSubtitle;

  /// No description provided for @logMealPrimary.
  ///
  /// In da, this message translates to:
  /// **'Log måltid'**
  String get logMealPrimary;

  /// No description provided for @switchToSearch.
  ///
  /// In da, this message translates to:
  /// **'Søg i stedet i bibliotek'**
  String get switchToSearch;

  /// No description provided for @ocrTitle.
  ///
  /// In da, this message translates to:
  /// **'Scan eller indsæt næringstabel'**
  String get ocrTitle;

  /// No description provided for @ocrSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Læser automatisk kcal, kJ, protein, kulhydrat og fedt lokalt uden internet.'**
  String get ocrSubtitle;

  /// No description provided for @ocrSampleBtn.
  ///
  /// In da, this message translates to:
  /// **'Indsæt eksempel (dansk næringstabel)'**
  String get ocrSampleBtn;

  /// No description provided for @ocrParseBtn.
  ///
  /// In da, this message translates to:
  /// **'Udtræk næringsværdier'**
  String get ocrParseBtn;

  /// No description provided for @ocrInputHint.
  ///
  /// In da, this message translates to:
  /// **'F.eks.: Energi 1450 kJ / 345 kcal, Protein 12,4 g, Kulhydrat 54 g, Fedt 6,8 g'**
  String get ocrInputHint;

  /// No description provided for @ocrParseError.
  ///
  /// In da, this message translates to:
  /// **'Kunne ikke finde energi (kcal eller kJ) i teksten. Prøv igen eller søg i biblioteket.'**
  String get ocrParseError;

  /// No description provided for @ocrParsedReady.
  ///
  /// In da, this message translates to:
  /// **'Næringstabel udtrukket lokalt (pr. 100 g)'**
  String get ocrParsedReady;

  /// No description provided for @librarySearchHint.
  ///
  /// In da, this message translates to:
  /// **'Søg fødevare eller stregkode (f.eks. skyr, rugbrød, laks)...'**
  String get librarySearchHint;

  /// No description provided for @libraryNoMatches.
  ///
  /// In da, this message translates to:
  /// **'Ingen fødevarer matchede søgningen.'**
  String get libraryNoMatches;

  /// No description provided for @calendarTitle.
  ///
  /// In da, this message translates to:
  /// **'Kalender'**
  String get calendarTitle;

  /// No description provided for @calendarTodayBtn.
  ///
  /// In da, this message translates to:
  /// **'I dag'**
  String get calendarTodayBtn;

  /// No description provided for @calendarLegendOnTarget.
  ///
  /// In da, this message translates to:
  /// **'I mål'**
  String get calendarLegendOnTarget;

  /// No description provided for @calendarLegendUnder.
  ///
  /// In da, this message translates to:
  /// **'Under mål'**
  String get calendarLegendUnder;

  /// No description provided for @calendarLegendSlightlyOver.
  ///
  /// In da, this message translates to:
  /// **'Lidt over'**
  String get calendarLegendSlightlyOver;

  /// No description provided for @calendarLegendNoData.
  ///
  /// In da, this message translates to:
  /// **'Ingen data'**
  String get calendarLegendNoData;

  /// No description provided for @calendarDayLogTitle.
  ///
  /// In da, this message translates to:
  /// **'Log for valgt dag'**
  String get calendarDayLogTitle;

  /// No description provided for @calendarEmptyDay.
  ///
  /// In da, this message translates to:
  /// **'Ingen måltider logget på denne dato.'**
  String get calendarEmptyDay;

  /// No description provided for @calendarAddForDate.
  ///
  /// In da, this message translates to:
  /// **'Tilføj til denne dag'**
  String get calendarAddForDate;

  /// No description provided for @statsTitle.
  ///
  /// In da, this message translates to:
  /// **'Statistik'**
  String get statsTitle;

  /// No description provided for @range7d.
  ///
  /// In da, this message translates to:
  /// **'7 dage'**
  String get range7d;

  /// No description provided for @range30d.
  ///
  /// In da, this message translates to:
  /// **'30 dage'**
  String get range30d;

  /// No description provided for @range90d.
  ///
  /// In da, this message translates to:
  /// **'90 dage'**
  String get range90d;

  /// No description provided for @statsAvgKcal.
  ///
  /// In da, this message translates to:
  /// **'Gns. daglig energi'**
  String get statsAvgKcal;

  /// No description provided for @statsAdherence.
  ///
  /// In da, this message translates to:
  /// **'Dage i mål'**
  String get statsAdherence;

  /// No description provided for @statsStreak.
  ///
  /// In da, this message translates to:
  /// **'Nuværende stime'**
  String get statsStreak;

  /// No description provided for @statsBestStreak.
  ///
  /// In da, this message translates to:
  /// **'Bedste stime'**
  String get statsBestStreak;

  /// No description provided for @statsDaysUnit.
  ///
  /// In da, this message translates to:
  /// **'dage'**
  String get statsDaysUnit;

  /// No description provided for @statsCalorieTrendTitle.
  ///
  /// In da, this message translates to:
  /// **'Kalorieudvikling'**
  String get statsCalorieTrendTitle;

  /// No description provided for @statsGoalLine.
  ///
  /// In da, this message translates to:
  /// **'Dagligt mål'**
  String get statsGoalLine;

  /// No description provided for @statsMacroAvgTitle.
  ///
  /// In da, this message translates to:
  /// **'Gennemsnitlig makrofordeling'**
  String get statsMacroAvgTitle;

  /// No description provided for @statsMealSlotsTitle.
  ///
  /// In da, this message translates to:
  /// **'Energi pr. måltid'**
  String get statsMealSlotsTitle;

  /// No description provided for @statsWeightTitle.
  ///
  /// In da, this message translates to:
  /// **'Vægtudvikling'**
  String get statsWeightTitle;

  /// No description provided for @statsLogWeight.
  ///
  /// In da, this message translates to:
  /// **'Log vægt'**
  String get statsLogWeight;

  /// No description provided for @statsNoWeightYet.
  ///
  /// In da, this message translates to:
  /// **'Log din vægt løbende for at se udviklingen her.'**
  String get statsNoWeightYet;

  /// No description provided for @statsTopFoodsTitle.
  ///
  /// In da, this message translates to:
  /// **'Mest loggede fødevarer'**
  String get statsTopFoodsTitle;

  /// No description provided for @statsLocalAiCardTitle.
  ///
  /// In da, this message translates to:
  /// **'Lokal AI-måltidshukommelse'**
  String get statsLocalAiCardTitle;

  /// No description provided for @statsLocalAiCardBody.
  ///
  /// In da, this message translates to:
  /// **'Lærte retter gemt 100% lokalt på din telefon.'**
  String get statsLocalAiCardBody;

  /// No description provided for @statsEmptyRange.
  ///
  /// In da, this message translates to:
  /// **'Log et par måltider for at se din udvikling i denne periode.'**
  String get statsEmptyRange;

  /// No description provided for @settingsTitle.
  ///
  /// In da, this message translates to:
  /// **'Indstillinger'**
  String get settingsTitle;

  /// No description provided for @settingsGoalsSection.
  ///
  /// In da, this message translates to:
  /// **'Mål & plan'**
  String get settingsGoalsSection;

  /// No description provided for @settingsEditGoals.
  ///
  /// In da, this message translates to:
  /// **'Tilpas dagligt kalorie- og makromål'**
  String get settingsEditGoals;

  /// No description provided for @settingsRerunOnboarding.
  ///
  /// In da, this message translates to:
  /// **'Kør mål-guide igen'**
  String get settingsRerunOnboarding;

  /// No description provided for @settingsAppearanceSection.
  ///
  /// In da, this message translates to:
  /// **'Udseende & enheder'**
  String get settingsAppearanceSection;

  /// No description provided for @settingsLanguage.
  ///
  /// In da, this message translates to:
  /// **'Sprog'**
  String get settingsLanguage;

  /// No description provided for @settingsTheme.
  ///
  /// In da, this message translates to:
  /// **'Tema'**
  String get settingsTheme;

  /// No description provided for @themeSystem.
  ///
  /// In da, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In da, this message translates to:
  /// **'Lys'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In da, this message translates to:
  /// **'Mørk'**
  String get themeDark;

  /// No description provided for @settingsEnergyUnit.
  ///
  /// In da, this message translates to:
  /// **'Energienhed'**
  String get settingsEnergyUnit;

  /// No description provided for @settingsWeightUnit.
  ///
  /// In da, this message translates to:
  /// **'Portionsenhed'**
  String get settingsWeightUnit;

  /// No description provided for @settingsAiPrivacySection.
  ///
  /// In da, this message translates to:
  /// **'Lokal AI & privatliv'**
  String get settingsAiPrivacySection;

  /// No description provided for @settingsLearnedMeals.
  ///
  /// In da, this message translates to:
  /// **'Lærte retter i lokal AI'**
  String get settingsLearnedMeals;

  /// No description provided for @settingsClearMemory.
  ///
  /// In da, this message translates to:
  /// **'Ryd måltidshukommelse'**
  String get settingsClearMemory;

  /// No description provided for @settingsExportJson.
  ///
  /// In da, this message translates to:
  /// **'Eksportér alle data (JSON)'**
  String get settingsExportJson;

  /// No description provided for @settingsExportCsv.
  ///
  /// In da, this message translates to:
  /// **'Eksportér måltidslog (CSV)'**
  String get settingsExportCsv;

  /// No description provided for @settingsExportCopied.
  ///
  /// In da, this message translates to:
  /// **'Eksport kopieret til udklipsholder'**
  String get settingsExportCopied;

  /// No description provided for @settingsResetData.
  ///
  /// In da, this message translates to:
  /// **'Nulstil alle lokale data'**
  String get settingsResetData;

  /// No description provided for @settingsResetConfirmTitle.
  ///
  /// In da, this message translates to:
  /// **'Nulstil alle lokale data?'**
  String get settingsResetConfirmTitle;

  /// No description provided for @settingsResetConfirmBody.
  ///
  /// In da, this message translates to:
  /// **'Dette sletter din lokale dagbog, mål, vægtlog og måltidshukommelse permanent på denne enhed.'**
  String get settingsResetConfirmBody;

  /// No description provided for @cancelAction.
  ///
  /// In da, this message translates to:
  /// **'Annuller'**
  String get cancelAction;

  /// No description provided for @confirmAction.
  ///
  /// In da, this message translates to:
  /// **'Bekræft'**
  String get confirmAction;

  /// No description provided for @saveAction.
  ///
  /// In da, this message translates to:
  /// **'Gem'**
  String get saveAction;

  /// No description provided for @deleteAction.
  ///
  /// In da, this message translates to:
  /// **'Slet'**
  String get deleteAction;

  /// No description provided for @scanModeBarcode.
  ///
  /// In da, this message translates to:
  /// **'Stregkode'**
  String get scanModeBarcode;

  /// No description provided for @barcodeTitle.
  ///
  /// In da, this message translates to:
  /// **'Scan stregkode (EAN-13 / UPC)'**
  String get barcodeTitle;

  /// No description provided for @barcodeSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Slår op i offline fødevarebibliotek og Open Food Facts — eksakte næringsværdier fra pakken.'**
  String get barcodeSubtitle;

  /// No description provided for @barcodeStartCamera.
  ///
  /// In da, this message translates to:
  /// **'Start stregkodekamera'**
  String get barcodeStartCamera;

  /// No description provided for @barcodeStopCamera.
  ///
  /// In da, this message translates to:
  /// **'Stop kamera'**
  String get barcodeStopCamera;

  /// No description provided for @barcodeManualHint.
  ///
  /// In da, this message translates to:
  /// **'Eller indtast EAN-13 (fx 5701234567890)'**
  String get barcodeManualHint;

  /// No description provided for @barcodeLookupBtn.
  ///
  /// In da, this message translates to:
  /// **'Slå op'**
  String get barcodeLookupBtn;

  /// No description provided for @barcodeOfflineBadge.
  ///
  /// In da, this message translates to:
  /// **'Offline bibliotek'**
  String get barcodeOfflineBadge;

  /// No description provided for @barcodeOnlineBadge.
  ///
  /// In da, this message translates to:
  /// **'Open Food Facts'**
  String get barcodeOnlineBadge;

  /// No description provided for @plateItemsTitle.
  ///
  /// In da, this message translates to:
  /// **'Flere varer på tallerkenen'**
  String get plateItemsTitle;

  /// No description provided for @plateItemsSubtitle.
  ///
  /// In da, this message translates to:
  /// **'Justér gram pr. vare eller tilføj ekstra tilbehør.'**
  String get plateItemsSubtitle;

  /// No description provided for @addSideItemAction.
  ///
  /// In da, this message translates to:
  /// **'+ Tilføj tilbehør'**
  String get addSideItemAction;

  /// No description provided for @logAllPlateItems.
  ///
  /// In da, this message translates to:
  /// **'Log hele måltidet'**
  String get logAllPlateItems;

  /// No description provided for @gramSliderLabel.
  ///
  /// In da, this message translates to:
  /// **'Mængde'**
  String get gramSliderLabel;

  /// No description provided for @libraryCatalogCount.
  ///
  /// In da, this message translates to:
  /// **'fødevarer (inkl. DTU Frida 5.5)'**
  String get libraryCatalogCount;

  /// No description provided for @photoTapToFocusHint.
  ///
  /// In da, this message translates to:
  /// **'Tryk på en madvare på billedet for at fokusere'**
  String get photoTapToFocusHint;

  /// No description provided for @settingsAiEngineTitle.
  ///
  /// In da, this message translates to:
  /// **'Lokal AI-motor (100% offline · 0 downloads)'**
  String get settingsAiEngineTitle;

  /// No description provided for @settingsAiEngineFast.
  ///
  /// In da, this message translates to:
  /// **'3-Engine Ensemble (FoodSeg103 + ML Kit + MobileCLIP2-S2)'**
  String get settingsAiEngineFast;

  /// No description provided for @settingsAiEngineFastNote.
  ///
  /// In da, this message translates to:
  /// **'100% offline i appen (0 ekstra downloads) · 103-kl. mad-detektor + Google ML Kit 400-kl. + 35M MobileCLIP2-S2 + 1.381 DTU Frida-fødevarer.'**
  String get settingsAiEngineFastNote;

  /// No description provided for @settingsAiEngineVlm.
  ///
  /// In da, this message translates to:
  /// **'Kun bundlet lokal AI aktiv'**
  String get settingsAiEngineVlm;

  /// No description provided for @settingsAiEngineVlmNote.
  ///
  /// In da, this message translates to:
  /// **'Ingen store downloads påkrævet — al madgenkendelse kører direkte på telefonen.'**
  String get settingsAiEngineVlmNote;

  /// No description provided for @settingsDataAttribution.
  ///
  /// In da, this message translates to:
  /// **'Ernæringsdata: DTU Fødevareinstituttet Frida 5.5 (CC BY 4.0) og Open Food Facts (ODbL).'**
  String get settingsDataAttribution;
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
      <String>['da', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'da':
      return AppLocalizationsDa();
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
