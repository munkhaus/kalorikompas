import 'package:kalorikompas/core/domain/local_food_ai_engine.dart';
import 'package:kalorikompas/core/domain/local_food_library.dart';
import 'package:kalorikompas/core/domain/nutrition_models.dart';
import 'package:kalorikompas/core/domain/tdee_calculator.dart';
import 'package:kit_core_domain/kit_core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('pack-health-nutrition mandatory domain invariants', () {
    test('Invariant 1: every food in LocalFoodLibrary reconciles Atwater math', () {
      expect(LocalFoodLibrary.items.length, greaterThanOrEqualTo(30));
      for (final item in LocalFoodLibrary.items) {
        expect(
          item.per100g.reconcilesWithAtwater(),
          isTrue,
          reason:
              '${item.id}: kcal=${item.per100g.kcal} vs atwater=${item.per100g.atwaterKcal}',
        );
        expect(item.defaultPortionG, greaterThan(0));
        expect(item.visualPrototype.length, equals(16));
      }
    });

    test('Invariant 1b: sanitized macros reject negative, NaN, and Infinity', () {
      final sanitized = NutritionMacros.sanitized(
        kcal: double.nan,
        proteinG: -5,
        carbsG: double.infinity,
        fatG: 10,
      );
      expect(sanitized.kcal, equals(0.0));
      expect(sanitized.proteinG, equals(0.0));
      expect(sanitized.carbsG, equals(0.0));
      expect(sanitized.fatG, equals(10.0));
    });

    test('Invariant 2: unit & serving roundtrips (g<->oz, kcal<->kJ) have zero drift', () {
      for (final kcal in [50.0, 345.0, 2150.0]) {
        final kj = UnitConverter.kcalToKj(kcal);
        final back = UnitConverter.kjToKcal(kj);
        expect(back, closeTo(kcal, 1e-9));
      }
      for (final g in [30.0, 125.0, 380.0]) {
        final oz = UnitConverter.gramsToOunces(g);
        final back = UnitConverter.ouncesToGrams(oz);
        expect(back, closeTo(g, 1e-9));
      }
    });

    test('Invariant 3: CivilDate arithmetic stays DST-safe across transitions', () {
      const springForward = CivilDate(2026, 3, 29);
      const nextDay = CivilDate(2026, 3, 30);
      expect(springForward.daysUntil(nextDay), equals(1));
      expect(springForward.addDays(1).isSameDay(nextDay), isTrue);

      const yearEnd = CivilDate(2026, 12, 31);
      expect(yearEnd.addDays(1).isoKey, equals('2027-01-01'));
    });

    test('Invariant 4: NutritionLabelOcrParser handles DA/EN & kJ-only labels cleanly', () {
      final daLabel = NutritionLabelOcrParser.parse(
        'Næringsindhold pr. 100 g\nEnergi: 1480 kJ / 354 kcal\nFedt: 6,2 g\nKulhydrat: 58,0 g\nProtein: 13,5 g\nPortion: 60 g',
      );
      expect(daLabel, isNotNull);
      expect(daLabel!.per100g.kcal, closeTo(354.0, 0.1));
      expect(daLabel.per100g.proteinG, closeTo(13.5, 0.1));
      expect(daLabel.servingGrams, closeTo(60.0, 0.1));
      expect(daLabel.parsedFromKjOnly, isFalse);

      final kjOnly = NutritionLabelOcrParser.parse(
        'Energi: 836,8 kJ\nProtein: 10 g\nKulhydrat: 20 g\nFedt: 8 g',
      );
      expect(kjOnly, isNotNull);
      expect(kjOnly!.parsedFromKjOnly, isTrue);
      expect(kjOnly.per100g.kcal, closeTo(200.0, 0.5));

      expect(NutritionLabelOcrParser.parse('ingen tal her'), isNull);
    });

    test('Invariant 5: TdeeCalculator enforces >= 1200 kcal safe floor & Atwater macro targets', () {
      final smallProfile = TdeeCalculator.calculate(
        sex: BiologicalSex.female,
        ageYears: 68,
        heightCm: 150,
        currentWeightKg: 45,
        activityLevel: ActivityLevel.sedentary,
        goalDirection: GoalDirection.lose,
        paceLevel: PaceLevel.steady,
      );
      expect(smallProfile.dailyKcalTarget, greaterThanOrEqualTo(1200));
      expect(smallProfile.wasClampedToSafeFloor, isTrue);

      final standard = TdeeCalculator.calculate(
        sex: BiologicalSex.male,
        ageYears: 32,
        heightCm: 180,
        currentWeightKg: 82,
        activityLevel: ActivityLevel.moderate,
        goalDirection: GoalDirection.maintain,
        paceLevel: PaceLevel.gentle,
      );
      expect(standard.wasClampedToSafeFloor, isFalse);
      final targetMacros = NutritionMacros(
        kcal: standard.dailyKcalTarget.toDouble(),
        proteinG: standard.proteinTargetG.toDouble(),
        carbsG: standard.carbsTargetG.toDouble(),
        fatG: standard.fatTargetG.toDouble(),
      );
      expect(targetMacros.reconcilesWithAtwater(), isTrue);
    });
  });
}
