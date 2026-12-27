import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalorikompas/core/data/local_diary_repository.dart';
import 'package:kalorikompas/core/domain/local_food_library.dart';
import 'package:kalorikompas/core/domain/nutrition_models.dart';
import 'package:kalorikompas/core/state/app_state_controller.dart';
import 'package:kalorikompas/core/theme/app_theme.dart';
import 'package:kalorikompas/features/calendar/screens/calendar_screen.dart';
import 'package:kalorikompas/features/onboarding/screens/onboarding_screen.dart';
import 'package:kalorikompas/features/scanner/screens/scanner_screen.dart';
import 'package:kalorikompas/features/settings/screens/settings_screen.dart';
import 'package:kalorikompas/features/stats/screens/stats_screen.dart';
import 'package:kalorikompas/features/today/screens/today_screen.dart';
import 'package:kalorikompas/l10n/app_localizations.dart';
import 'package:kit_core_domain/kit_core_domain.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/ui_audit_harness.dart';

/// Multi-profile headless UI audit matrix matching app_factory.yaml.
/// Emits build/ui_audit/audit_report.json scored by tool/score_ux_audit.py.
void main() {
  final recorder = UiAuditRecorder();

  const profiles = <UiAuditProfile>[
    UiAuditProfile(
      id: 'phone_da_light_1x',
      locale: Locale('da'),
      brightness: Brightness.light,
      size: Size(390, 844),
      textScale: 1.0,
    ),
    UiAuditProfile(
      id: 'phone_da_dark_1x',
      locale: Locale('da'),
      brightness: Brightness.dark,
      size: Size(390, 844),
      textScale: 1.0,
    ),
    UiAuditProfile(
      id: 'compact_en_dark_20x',
      locale: Locale('en'),
      brightness: Brightness.dark,
      size: Size(360, 800),
      textScale: 2.0,
    ),
    UiAuditProfile(
      id: 'compact_da_light_20x',
      locale: Locale('da'),
      brightness: Brightness.light,
      size: Size(360, 800),
      textScale: 2.0,
    ),
  ];

  Future<LocalDiaryRepository> seededRepo(String localeCode) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = LocalDiaryRepository(prefs);
    await repo.saveProfile(
      UserGoalProfile.defaultUnboarded.copyWith(
        onboardingCompleted: true,
        disclaimerAccepted: true,
      ),
    );
    final today = CivilDate.fromLocal(DateTime.now());
    final pasta = LocalFoodLibrary.findById('pasta_bolognese')!;
    final skyr = LocalFoodLibrary.findById('skyr_baer')!;
    await repo.saveEntries([
      MealLogEntry(
        id: 'seed_1',
        date: today,
        slot: MealSlot.breakfast,
        foodId: skyr.id,
        titleDa: skyr.nameDa,
        titleEn: skyr.nameEn,
        grams: 250,
        macros: skyr.macrosForGrams(250),
        loggedAtUtc: DateTime.now().toUtc(),
        source: MealLogSource.librarySearch,
      ),
      MealLogEntry(
        id: 'seed_2',
        date: today.addDays(-1),
        slot: MealSlot.dinner,
        foodId: pasta.id,
        titleDa: pasta.nameDa,
        titleEn: pasta.nameEn,
        grams: 380,
        macros: pasta.macrosForGrams(380),
        loggedAtUtc: DateTime.now().toUtc(),
        source: MealLogSource.aiScanGuided,
      ),
    ]);
    await repo.saveWeights([
      WeightEntry(date: today.addDays(-7), weightKg: 76.2),
      WeightEntry(date: today, weightKg: 75.4),
    ]);
    await repo.savePreferences(
      localeCode: localeCode,
      themeModeName: 'system',
      useKilojoules: false,
      useOunces: false,
    );
    return repo;
  }

  Future<void> auditFlow(
    WidgetTester tester, {
    required UiAuditProfile profile,
    required String screenName,
    required Widget screen,
    required LocalDiaryRepository repo,
  }) async {
    if (!recorder.profiles.contains(profile.id)) {
      recorder.profiles.add(profile.id);
    }

    tester.view.physicalSize = profile.size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;

    try {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localDiaryRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            locale: profile.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: profile.brightness == Brightness.dark
                ? KaloriKompasTheme.dark()
                : KaloriKompasTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(
                size: profile.size,
                textScaler: TextScaler.linear(profile.textScale),
                disableAnimations: true,
              ),
              child: screen,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    } finally {
      FlutterError.onError = previousHandler;
    }

    for (final err in errors) {
      final text = err.exceptionAsString();
      final category = text.contains('overflowed') ? 'overflow' : 'crash';
      recorder.findings.add(
        UiAuditFinding(
          category: category,
          screen: screenName,
          profile: profile.id,
          message: text.split('\n').first,
        ),
      );
    }

    for (final finder in [
      find.byType(ElevatedButton),
      find.byType(FilledButton),
      find.byType(OutlinedButton),
      find.byType(IconButton),
    ]) {
      for (final element in finder.evaluate()) {
        final box = element.renderObject;
        if (box is RenderBox && box.hasSize) {
          if (box.size.width < 44.0 || box.size.height < 44.0) {
            recorder.findings.add(
              UiAuditFinding(
                category: 'touch_target',
                screen: screenName,
                profile: profile.id,
                message:
                    'Control ${element.widget.runtimeType} is ${box.size.width.toStringAsFixed(0)}x${box.size.height.toStringAsFixed(0)}dp (< 44dp)',
              ),
            );
          }
        }
      }
    }
  }

  testWidgets('Headless 4-profile UI audit across all 6 KaloriKompas flows', (tester) async {
    for (final profile in profiles) {
      final repo = await seededRepo(profile.locale.languageCode);

      await auditFlow(
        tester,
        profile: profile,
        screenName: 'onboarding_goal_setup',
        screen: const OnboardingScreen(),
        repo: repo,
      );
      await auditFlow(
        tester,
        profile: profile,
        screenName: 'today_diary',
        screen: TodayScreen(
          onOpenScanner: (_) {},
          onOpenLibrarySearch: (_) {},
        ),
        repo: repo,
      );
      await auditFlow(
        tester,
        profile: profile,
        screenName: 'local_ai_food_scan_and_qa',
        screen: ScannerScreen(onMealLogged: () {}),
        repo: repo,
      );
      await auditFlow(
        tester,
        profile: profile,
        screenName: 'calendar_history',
        screen: CalendarScreen(onAddForSelectedDate: () {}),
        repo: repo,
      );
      await auditFlow(
        tester,
        profile: profile,
        screenName: 'statistics_and_weight',
        screen: const StatsScreen(),
        repo: repo,
      );
      await auditFlow(
        tester,
        profile: profile,
        screenName: 'settings_and_ai_memory',
        screen: const SettingsScreen(),
        repo: repo,
      );
    }

    recorder.writeReport('build/ui_audit/audit_report.json');
    expect(
      recorder.findings,
      isEmpty,
      reason: recorder.findings.map((f) => '${f.profile}/${f.screen}: ${f.message}').join('\n'),
    );
  });
}
