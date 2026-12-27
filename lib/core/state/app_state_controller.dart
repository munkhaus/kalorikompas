import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kit_core_domain/kit_core_domain.dart';

import '../data/local_diary_repository.dart';
import '../domain/analytics_engine.dart';
import '../domain/local_food_library.dart';
import '../domain/nutrition_models.dart';
import '../services/local_food_ai_service.dart';
import '../services/local_vlm_service.dart';
import '../services/open_food_facts_service.dart';

class AppState {
  const AppState({
    required this.profile,
    required this.entries,
    required this.waterByDate,
    required this.weights,
    required this.selectedDate,
    required this.localeCode,
    required this.themeMode,
    required this.useKilojoules,
    required this.useOunces,
    required this.learnedMealsCount,
    this.justCompletedOnboarding = false,
  });

  final UserGoalProfile profile;
  final List<MealLogEntry> entries;
  final Map<String, int> waterByDate;
  final List<WeightEntry> weights;
  final CivilDate selectedDate;
  final String localeCode;
  final ThemeMode themeMode;
  final bool useKilojoules;
  final bool useOunces;
  final int learnedMealsCount;
  final bool justCompletedOnboarding;

  DailySummary summaryFor(CivilDate date) => AnalyticsEngine.summarizeDay(
        date: date,
        allEntries: entries,
        waterByDate: waterByDate,
        targetKcal: profile.dailyKcalTarget,
      );

  DailySummary get selectedDaySummary => summaryFor(selectedDate);

  AppState copyWith({
    UserGoalProfile? profile,
    List<MealLogEntry>? entries,
    Map<String, int>? waterByDate,
    List<WeightEntry>? weights,
    CivilDate? selectedDate,
    String? localeCode,
    ThemeMode? themeMode,
    bool? useKilojoules,
    bool? useOunces,
    int? learnedMealsCount,
    bool? justCompletedOnboarding,
  }) {
    return AppState(
      profile: profile ?? this.profile,
      entries: entries ?? this.entries,
      waterByDate: waterByDate ?? this.waterByDate,
      weights: weights ?? this.weights,
      selectedDate: selectedDate ?? this.selectedDate,
      localeCode: localeCode ?? this.localeCode,
      themeMode: themeMode ?? this.themeMode,
      useKilojoules: useKilojoules ?? this.useKilojoules,
      useOunces: useOunces ?? this.useOunces,
      learnedMealsCount: learnedMealsCount ?? this.learnedMealsCount,
      justCompletedOnboarding:
          justCompletedOnboarding ?? this.justCompletedOnboarding,
    );
  }
}

class AppStateController extends StateNotifier<AppState> {
  AppStateController({
    required LocalDiaryRepository repository,
    required LocalFoodAiService aiService,
    CivilDate? initialDate,
  })  : _repo = repository,
        aiService = aiService,
        super(_buildInitialState(repository, aiService, initialDate));

  final LocalDiaryRepository _repo;
  final LocalFoodAiService aiService;

  static AppState _buildInitialState(
    LocalDiaryRepository repo,
    LocalFoodAiService ai,
    CivilDate? initialDate,
  ) {
    final stored = repo.loadAll();
    ai.loadPersonalSignatures(stored.learnedMeals);
    return AppState(
      profile: stored.profile,
      entries: stored.entries,
      waterByDate: stored.waterByDate,
      weights: stored.weights,
      selectedDate: initialDate ?? CivilDate.fromLocal(DateTime.now()),
      localeCode: stored.localeCode,
      themeMode: _parseThemeMode(stored.themeModeName),
      useKilojoules: stored.useKilojoules,
      useOunces: stored.useOunces,
      learnedMealsCount: ai.engine.learnedMealCount,
    );
  }

  static ThemeMode _parseThemeMode(String name) => switch (name) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  void selectDate(CivilDate date) {
    state = state.copyWith(selectedDate: date);
  }

  void dismissOnboardingWelcomeBanner() {
    if (state.justCompletedOnboarding) {
      state = state.copyWith(justCompletedOnboarding: false);
    }
  }

  Future<void> completeOnboarding(UserGoalProfile completedProfile) async {
    final finalProfile = completedProfile.copyWith(
      onboardingCompleted: true,
      disclaimerAccepted: true,
    );
    final today = CivilDate.fromLocal(DateTime.now());
    final updatedWeights = List<WeightEntry>.from(state.weights);
    if (updatedWeights.every((w) => !w.date.isSameDay(today))) {
      updatedWeights.add(
        WeightEntry(date: today, weightKg: finalProfile.currentWeightKg),
      );
    }
    state = state.copyWith(
      profile: finalProfile,
      weights: updatedWeights,
      justCompletedOnboarding: true,
    );
    await _repo.saveProfile(finalProfile);
    await _repo.saveWeights(updatedWeights);
  }

  Future<void> updateGoalProfile(UserGoalProfile updated) async {
    state = state.copyWith(profile: updated);
    await _repo.saveProfile(updated);
  }

  Future<void> addMeal(MealLogEntry entry) async {
    final next = [...state.entries, entry];
    state = state.copyWith(entries: next);
    await _repo.saveEntries(next);
  }

  Future<MealLogEntry?> deleteMeal(String entryId) async {
    final idx = state.entries.indexWhere((e) => e.id == entryId);
    if (idx < 0) return null;
    final removed = state.entries[idx];
    final next = List<MealLogEntry>.from(state.entries)..removeAt(idx);
    state = state.copyWith(entries: next);
    await _repo.saveEntries(next);
    return removed;
  }

  Future<void> restoreMeal(MealLogEntry entry) async {
    if (state.entries.any((e) => e.id == entry.id)) return;
    final next = [...state.entries, entry];
    state = state.copyWith(entries: next);
    await _repo.saveEntries(next);
  }

  Future<void> adjustWater(CivilDate date, int deltaMl) async {
    final key = date.isoKey;
    final current = state.waterByDate[key] ?? 0;
    final nextVal = (current + deltaMl).clamp(0, 8000);
    final nextMap = Map<String, int>.from(state.waterByDate)..[key] = nextVal;
    state = state.copyWith(waterByDate: nextMap);
    await _repo.saveWater(nextMap);
  }

  Future<void> logWeight(CivilDate date, double weightKg) async {
    final clamped = weightKg.clamp(30.0, 260.0);
    final next = state.weights
        .where((w) => !w.date.isSameDay(date))
        .toList()
      ..add(WeightEntry(date: date, weightKg: clamped))
      ..sort((a, b) => a.date.isoKey.compareTo(b.date.isoKey));
    final updatedProfile = state.profile.copyWith(currentWeightKg: clamped);
    state = state.copyWith(weights: next, profile: updatedProfile);
    await _repo.saveWeights(next);
    await _repo.saveProfile(updatedProfile);
  }

  Future<void> rememberMealLocally({
    required FoodItem food,
    required List<double> queryEmbedding,
    required double grams,
    required NutritionMacros macros,
  }) async {
    aiService.rememberMeal(
      food: food,
      queryEmbedding: queryEmbedding,
      grams: grams,
      macros: macros,
    );
    state = state.copyWith(learnedMealsCount: aiService.engine.learnedMealCount);
    await _repo.saveLearnedMeals(aiService.exportSignatures());
  }

  Future<void> clearLearnedMeals() async {
    aiService.clearPersonalMemory();
    state = state.copyWith(learnedMealsCount: 0);
    await _repo.saveLearnedMeals(const []);
  }

  Future<void> setLocale(String localeCode) async {
    state = state.copyWith(localeCode: localeCode);
    await _savePrefs();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _savePrefs();
  }

  Future<void> setUnits({bool? useKilojoules, bool? useOunces}) async {
    state = state.copyWith(
      useKilojoules: useKilojoules ?? state.useKilojoules,
      useOunces: useOunces ?? state.useOunces,
    );
    await _savePrefs();
  }

  Future<void> _savePrefs() async {
    await _repo.savePreferences(
      localeCode: state.localeCode,
      themeModeName: state.themeMode.name,
      useKilojoules: state.useKilojoules,
      useOunces: state.useOunces,
    );
  }

  String exportJson() {
    return _repo.exportJson(
      StoredAppData(
        profile: state.profile,
        entries: state.entries,
        waterByDate: state.waterByDate,
        weights: state.weights,
        learnedMeals: aiService.exportSignatures(),
        localeCode: state.localeCode,
        themeModeName: state.themeMode.name,
        useKilojoules: state.useKilojoules,
        useOunces: state.useOunces,
      ),
    );
  }

  String exportCsv() => _repo.exportCsv(state.entries);

  Future<void> resetAllData() async {
    aiService.clearPersonalMemory();
    await _repo.clearAll();
    state = AppState(
      profile: UserGoalProfile.defaultUnboarded,
      entries: const [],
      waterByDate: const {},
      weights: const [],
      selectedDate: CivilDate.fromLocal(DateTime.now()),
      localeCode: state.localeCode,
      themeMode: state.themeMode,
      useKilojoules: state.useKilojoules,
      useOunces: state.useOunces,
      learnedMealsCount: 0,
    );
  }
}

final localDiaryRepositoryProvider = Provider<LocalDiaryRepository>((ref) {
  throw UnimplementedError('Must be overridden in main() with SharedPreferences');
});

final localFoodAiServiceProvider = Provider<LocalFoodAiService>((ref) {
  return LocalFoodAiService();
});

final openFoodFactsServiceProvider = Provider<OpenFoodFactsService>((ref) {
  return OpenFoodFactsService();
});

final localVlmServiceProvider = Provider<LocalVlmService>((ref) {
  return LocalVlmService();
});

final appStateProvider =
    StateNotifierProvider<AppStateController, AppState>((ref) {
  return AppStateController(
    repository: ref.watch(localDiaryRepositoryProvider),
    aiService: ref.watch(localFoodAiServiceProvider),
  );
});
