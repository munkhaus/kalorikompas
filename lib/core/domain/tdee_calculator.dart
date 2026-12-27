import 'nutrition_models.dart';

/// Mifflin-St Jeor TDEE & safe macro calculator enforcing pack-health-nutrition bounds.
class TdeeRecommendation {
  const TdeeRecommendation({
    required this.bmrKcal,
    required this.tdeeKcal,
    required this.dailyKcalTarget,
    required this.proteinTargetG,
    required this.carbsTargetG,
    required this.fatTargetG,
    required this.waterTargetMl,
    required this.wasClampedToSafeFloor,
  });

  final int bmrKcal;
  final int tdeeKcal;
  final int dailyKcalTarget;
  final int proteinTargetG;
  final int carbsTargetG;
  final int fatTargetG;
  final int waterTargetMl;
  final bool wasClampedToSafeFloor;
}

abstract final class TdeeCalculator {
  /// Pack-health-nutrition mandatory safety floor (never auto-recommend < 1200 kcal).
  static const int minSafeDailyKcal = 1200;
  static const int maxSafeDailyKcal = 4500;

  static TdeeRecommendation calculate({
    required BiologicalSex sex,
    required int ageYears,
    required double heightCm,
    required double currentWeightKg,
    required ActivityLevel activityLevel,
    required GoalDirection goalDirection,
    required PaceLevel paceLevel,
  }) {
    final safeAge = ageYears.clamp(14, 100);
    final safeHeight = heightCm.clamp(120.0, 230.0);
    final safeWeight = currentWeightKg.clamp(35.0, 250.0);

    // Mifflin-St Jeor equation:
    // Male:   10W + 6.25H - 5A + 5
    // Female: 10W + 6.25H - 5A - 161
    // Unspecified: neutral midpoint (-78)
    final double sexOffset = switch (sex) {
      BiologicalSex.male => 5.0,
      BiologicalSex.female => -161.0,
      BiologicalSex.unspecified => -78.0,
    };

    final bmr = (10.0 * safeWeight) +
        (6.25 * safeHeight) -
        (5.0 * safeAge) +
        sexOffset;
    final tdee = bmr * activityLevel.multiplier;

    final double rawTarget = switch (goalDirection) {
      GoalDirection.lose => tdee - paceLevel.dailyDeltaKcal,
      GoalDirection.maintain => tdee,
      GoalDirection.gain => tdee + paceLevel.dailyDeltaKcal,
    };

    final wasClamped = rawTarget < minSafeDailyKcal;
    final clampedKcal =
        rawTarget.round().clamp(minSafeDailyKcal, maxSafeDailyKcal);

    // Balanced macro split tailored to goal direction:
    // - Lose: 30% protein, 40% carbs, 30% fat (higher protein for satiety)
    // - Maintain: 25% protein, 45% carbs, 30% fat
    // - Gain: 27% protein, 48% carbs, 25% fat
    final (double pShare, double fShare) = switch (goalDirection) {
      GoalDirection.lose => (0.30, 0.30),
      GoalDirection.maintain => (0.25, 0.30),
      GoalDirection.gain => (0.27, 0.25),
    };

    final proteinG = ((clampedKcal * pShare) / 4.0).round();
    final fatG = ((clampedKcal * fShare) / 9.0).round();
    final remainingKcal = clampedKcal - (proteinG * 4) - (fatG * 9);
    final carbsG = (remainingKcal / 4.0).round().clamp(0, 999);

    final waterMl = ((safeWeight * 30.0) / 50.0).round() * 50;
    final clampedWaterMl = waterMl.clamp(1500, 3500);

    return TdeeRecommendation(
      bmrKcal: bmr.round(),
      tdeeKcal: tdee.round(),
      dailyKcalTarget: clampedKcal,
      proteinTargetG: proteinG,
      carbsTargetG: carbsG,
      fatTargetG: fatG,
      waterTargetMl: clampedWaterMl,
      wasClampedToSafeFloor: wasClamped,
    );
  }

  /// Recomputes macro grams when a user manually tunes their daily calorie target.
  static UserGoalProfile applyManualKcalTarget(
    UserGoalProfile profile,
    int newKcalTarget,
  ) {
    final safeKcal = newKcalTarget.clamp(minSafeDailyKcal, maxSafeDailyKcal);
    final (double pShare, double fShare) = switch (profile.goalDirection) {
      GoalDirection.lose => (0.30, 0.30),
      GoalDirection.maintain => (0.25, 0.30),
      GoalDirection.gain => (0.27, 0.25),
    };
    final proteinG = ((safeKcal * pShare) / 4.0).round();
    final fatG = ((safeKcal * fShare) / 9.0).round();
    final carbsG =
        ((safeKcal - (proteinG * 4) - (fatG * 9)) / 4.0).round().clamp(0, 999);
    return profile.copyWith(
      dailyKcalTarget: safeKcal,
      proteinTargetG: proteinG,
      carbsTargetG: carbsG,
      fatTargetG: fatG,
    );
  }
}
