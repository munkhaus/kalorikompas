import 'package:kit_core_domain/kit_core_domain.dart';

/// Pure-Dart nutrition & diary domain models (zero Flutter or SQLite imports).

enum MealSlot {
  breakfast,
  lunch,
  dinner,
  snack,
}

enum GoalDirection {
  lose,
  maintain,
  gain,
}

enum BiologicalSex {
  female,
  male,
  unspecified,
}

enum ActivityLevel {
  sedentary(1.2),
  light(1.375),
  moderate(1.55),
  active(1.725),
  veryActive(1.9);

  const ActivityLevel(this.multiplier);
  final double multiplier;
}

enum PaceLevel {
  gentle(250),
  steady(450);

  const PaceLevel(this.dailyDeltaKcal);
  final int dailyDeltaKcal;
}

enum MealLogSource {
  aiScan,
  aiScanGuided,
  ocrLabel,
  barcode,
  librarySearch,
  manual,
}

enum DayGoalStatus {
  noData,
  under,
  onTarget,
  slightlyOver,
  over,
}

class NutritionMacros {
  const NutritionMacros({
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    this.fiberG = 0.0,
  });

  static const zero = NutritionMacros(
    kcal: 0,
    proteinG: 0,
    carbsG: 0,
    fatG: 0,
    fiberG: 0,
  );

  final double kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final double fiberG;

  factory NutritionMacros.sanitized({
    required double kcal,
    required double proteinG,
    required double carbsG,
    required double fatG,
    double fiberG = 0.0,
  }) {
    double clampNonNeg(double v) => (!v.isFinite || v < 0) ? 0.0 : v;
    final p = clampNonNeg(proteinG);
    final c = clampNonNeg(carbsG);
    final f = clampNonNeg(fatG);
    final fib = clampNonNeg(fiberG);
    final k = clampNonNeg(kcal);
    return NutritionMacros(
      kcal: k,
      proteinG: p,
      carbsG: c,
      fatG: f,
      fiberG: fib,
    );
  }

  /// Energy calculated strictly from Atwater factors (4P + 4C + 9F).
  double get atwaterKcal => UnitConverter.atwaterKcal(
        proteinG: proteinG,
        carbsG: carbsG,
        fatG: fatG,
      );

  /// Pack invariant: displayed kcal must reconcile within ±15 kcal or ±5% of 4P+4C+9F.
  bool reconcilesWithAtwater() {
    if (!kcal.isFinite ||
        !proteinG.isFinite ||
        !carbsG.isFinite ||
        !fatG.isFinite) {
      return false;
    }
    if (kcal < 0 || proteinG < 0 || carbsG < 0 || fatG < 0) {
      return false;
    }
    final diff = (kcal - atwaterKcal).abs();
    final tolerance = (kcal * 0.05) > 15.0 ? (kcal * 0.05) : 15.0;
    return diff <= tolerance;
  }

  NutritionMacros scaled(double factor) {
    final safeFactor = (!factor.isFinite || factor < 0) ? 0.0 : factor;
    return NutritionMacros(
      kcal: kcal * safeFactor,
      proteinG: proteinG * safeFactor,
      carbsG: carbsG * safeFactor,
      fatG: fatG * safeFactor,
      fiberG: fiberG * safeFactor,
    );
  }

  NutritionMacros operator +(NutritionMacros other) {
    return NutritionMacros(
      kcal: kcal + other.kcal,
      proteinG: proteinG + other.proteinG,
      carbsG: carbsG + other.carbsG,
      fatG: fatG + other.fatG,
      fiberG: fiberG + other.fiberG,
    );
  }

  double get proteinPercent {
    final total = atwaterKcal;
    if (total <= 0) return 0;
    return ((proteinG * 4.0) / total * 100.0).clamp(0.0, 100.0);
  }

  double get carbsPercent {
    final total = atwaterKcal;
    if (total <= 0) return 0;
    return ((carbsG * 4.0) / total * 100.0).clamp(0.0, 100.0);
  }

  double get fatPercent {
    final total = atwaterKcal;
    if (total <= 0) return 0;
    return ((fatG * 9.0) / total * 100.0).clamp(0.0, 100.0);
  }

  Map<String, dynamic> toJson() => {
        'kcal': kcal,
        'proteinG': proteinG,
        'carbsG': carbsG,
        'fatG': fatG,
        'fiberG': fiberG,
      };

  factory NutritionMacros.fromJson(Map<String, dynamic> json) {
    return NutritionMacros.sanitized(
      kcal: (json['kcal'] as num?)?.toDouble() ?? 0.0,
      proteinG: (json['proteinG'] as num?)?.toDouble() ?? 0.0,
      carbsG: (json['carbsG'] as num?)?.toDouble() ?? 0.0,
      fatG: (json['fatG'] as num?)?.toDouble() ?? 0.0,
      fiberG: (json['fiberG'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class UserGoalProfile {
  const UserGoalProfile({
    required this.goalDirection,
    required this.sex,
    required this.ageYears,
    required this.heightCm,
    required this.currentWeightKg,
    required this.targetWeightKg,
    required this.activityLevel,
    required this.paceLevel,
    required this.dailyKcalTarget,
    required this.proteinTargetG,
    required this.carbsTargetG,
    required this.fatTargetG,
    required this.waterTargetMl,
    required this.disclaimerAccepted,
    required this.onboardingCompleted,
  });

  final GoalDirection goalDirection;
  final BiologicalSex sex;
  final int ageYears;
  final double heightCm;
  final double currentWeightKg;
  final double targetWeightKg;
  final ActivityLevel activityLevel;
  final PaceLevel paceLevel;
  final int dailyKcalTarget;
  final int proteinTargetG;
  final int carbsTargetG;
  final int fatTargetG;
  final int waterTargetMl;
  final bool disclaimerAccepted;
  final bool onboardingCompleted;

  static const UserGoalProfile defaultUnboarded = UserGoalProfile(
    goalDirection: GoalDirection.maintain,
    sex: BiologicalSex.unspecified,
    ageYears: 32,
    heightCm: 175,
    currentWeightKg: 75,
    targetWeightKg: 72,
    activityLevel: ActivityLevel.moderate,
    paceLevel: PaceLevel.gentle,
    dailyKcalTarget: 2150,
    proteinTargetG: 135,
    carbsTargetG: 235,
    fatTargetG: 74,
    waterTargetMl: 2250,
    disclaimerAccepted: false,
    onboardingCompleted: false,
  );

  UserGoalProfile copyWith({
    GoalDirection? goalDirection,
    BiologicalSex? sex,
    int? ageYears,
    double? heightCm,
    double? currentWeightKg,
    double? targetWeightKg,
    ActivityLevel? activityLevel,
    PaceLevel? paceLevel,
    int? dailyKcalTarget,
    int? proteinTargetG,
    int? carbsTargetG,
    int? fatTargetG,
    int? waterTargetMl,
    bool? disclaimerAccepted,
    bool? onboardingCompleted,
  }) {
    return UserGoalProfile(
      goalDirection: goalDirection ?? this.goalDirection,
      sex: sex ?? this.sex,
      ageYears: ageYears ?? this.ageYears,
      heightCm: heightCm ?? this.heightCm,
      currentWeightKg: currentWeightKg ?? this.currentWeightKg,
      targetWeightKg: targetWeightKg ?? this.targetWeightKg,
      activityLevel: activityLevel ?? this.activityLevel,
      paceLevel: paceLevel ?? this.paceLevel,
      dailyKcalTarget: dailyKcalTarget ?? this.dailyKcalTarget,
      proteinTargetG: proteinTargetG ?? this.proteinTargetG,
      carbsTargetG: carbsTargetG ?? this.carbsTargetG,
      fatTargetG: fatTargetG ?? this.fatTargetG,
      waterTargetMl: waterTargetMl ?? this.waterTargetMl,
      disclaimerAccepted: disclaimerAccepted ?? this.disclaimerAccepted,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'goalDirection': goalDirection.name,
        'sex': sex.name,
        'ageYears': ageYears,
        'heightCm': heightCm,
        'currentWeightKg': currentWeightKg,
        'targetWeightKg': targetWeightKg,
        'activityLevel': activityLevel.name,
        'paceLevel': paceLevel.name,
        'dailyKcalTarget': dailyKcalTarget,
        'proteinTargetG': proteinTargetG,
        'carbsTargetG': carbsTargetG,
        'fatTargetG': fatTargetG,
        'waterTargetMl': waterTargetMl,
        'disclaimerAccepted': disclaimerAccepted,
        'onboardingCompleted': onboardingCompleted,
      };

  factory UserGoalProfile.fromJson(Map<String, dynamic> json) {
    T parseEnum<T extends Enum>(List<T> values, dynamic raw, T fallback) {
      if (raw is String) {
        for (final v in values) {
          if (v.name == raw) return v;
        }
      }
      return fallback;
    }

    return UserGoalProfile(
      goalDirection: parseEnum(
        GoalDirection.values,
        json['goalDirection'],
        GoalDirection.maintain,
      ),
      sex: parseEnum(
        BiologicalSex.values,
        json['sex'],
        BiologicalSex.unspecified,
      ),
      ageYears: (json['ageYears'] as num?)?.toInt() ?? 32,
      heightCm: (json['heightCm'] as num?)?.toDouble() ?? 175.0,
      currentWeightKg: (json['currentWeightKg'] as num?)?.toDouble() ?? 75.0,
      targetWeightKg: (json['targetWeightKg'] as num?)?.toDouble() ?? 72.0,
      activityLevel: parseEnum(
        ActivityLevel.values,
        json['activityLevel'],
        ActivityLevel.moderate,
      ),
      paceLevel: parseEnum(
        PaceLevel.values,
        json['paceLevel'],
        PaceLevel.gentle,
      ),
      dailyKcalTarget: (json['dailyKcalTarget'] as num?)?.toInt() ?? 2150,
      proteinTargetG: (json['proteinTargetG'] as num?)?.toInt() ?? 135,
      carbsTargetG: (json['carbsTargetG'] as num?)?.toInt() ?? 235,
      fatTargetG: (json['fatTargetG'] as num?)?.toInt() ?? 74,
      waterTargetMl: (json['waterTargetMl'] as num?)?.toInt() ?? 2250,
      disclaimerAccepted: json['disclaimerAccepted'] == true,
      onboardingCompleted: json['onboardingCompleted'] == true,
    );
  }
}

class MealLogEntry {
  const MealLogEntry({
    required this.id,
    required this.date,
    required this.slot,
    required this.foodId,
    required this.titleDa,
    required this.titleEn,
    required this.grams,
    required this.macros,
    required this.loggedAtUtc,
    required this.source,
    this.aiConfidence,
    this.uncertaintyKcalHalfWidth,
    this.note = '',
  });

  final String id;
  final CivilDate date;
  final MealSlot slot;
  final String foodId;
  final String titleDa;
  final String titleEn;
  final double grams;
  final NutritionMacros macros;
  final DateTime loggedAtUtc;
  final MealLogSource source;
  final double? aiConfidence;
  final int? uncertaintyKcalHalfWidth;
  final String note;

  String localizedTitle(String languageCode) =>
      languageCode == 'da' ? titleDa : titleEn;

  bool get isAiEstimate =>
      source == MealLogSource.aiScan || source == MealLogSource.aiScanGuided;

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date.toIsoDate(),
        'slot': slot.name,
        'foodId': foodId,
        'titleDa': titleDa,
        'titleEn': titleEn,
        'grams': grams,
        'macros': macros.toJson(),
        'loggedAtUtc': loggedAtUtc.toUtc().toIso8601String(),
        'source': source.name,
        'aiConfidence': aiConfidence,
        'uncertaintyKcalHalfWidth': uncertaintyKcalHalfWidth,
        'note': note,
      };

  factory MealLogEntry.fromJson(Map<String, dynamic> json) {
    final dateStr = (json['date'] as String?) ?? '2026-01-01';
    final parts = dateStr.split('-');
    final civil = parts.length == 3
        ? CivilDate(
            int.tryParse(parts[0]) ?? 2026,
            int.tryParse(parts[1]) ?? 1,
            int.tryParse(parts[2]) ?? 1,
          )
        : CivilDate.fromLocal(DateTime.now());

    MealSlot parseSlot(dynamic raw) {
      for (final s in MealSlot.values) {
        if (s.name == raw) return s;
      }
      return MealSlot.lunch;
    }

    MealLogSource parseSource(dynamic raw) {
      for (final s in MealLogSource.values) {
        if (s.name == raw) return s;
      }
      return MealLogSource.librarySearch;
    }

    return MealLogEntry(
      id: (json['id'] as String?) ?? '',
      date: civil,
      slot: parseSlot(json['slot']),
      foodId: (json['foodId'] as String?) ?? 'custom',
      titleDa: (json['titleDa'] as String?) ?? '',
      titleEn: (json['titleEn'] as String?) ?? '',
      grams: (json['grams'] as num?)?.toDouble() ?? 100.0,
      macros: NutritionMacros.fromJson(
        (json['macros'] as Map<String, dynamic>?) ?? const {},
      ),
      loggedAtUtc: DateTime.tryParse((json['loggedAtUtc'] as String?) ?? '')
              ?.toUtc() ??
          DateTime.now().toUtc(),
      source: parseSource(json['source']),
      aiConfidence: (json['aiConfidence'] as num?)?.toDouble(),
      uncertaintyKcalHalfWidth:
          (json['uncertaintyKcalHalfWidth'] as num?)?.toInt(),
      note: (json['note'] as String?) ?? '',
    );
  }
}

class WeightEntry {
  const WeightEntry({
    required this.date,
    required this.weightKg,
  });

  final CivilDate date;
  final double weightKg;

  Map<String, dynamic> toJson() => {
        'date': date.toIsoDate(),
        'weightKg': weightKg,
      };

  factory WeightEntry.fromJson(Map<String, dynamic> json) {
    final parts = ((json['date'] as String?) ?? '2026-01-01').split('-');
    final civil = parts.length == 3
        ? CivilDate(
            int.tryParse(parts[0]) ?? 2026,
            int.tryParse(parts[1]) ?? 1,
            int.tryParse(parts[2]) ?? 1,
          )
        : CivilDate.fromLocal(DateTime.now());
    return WeightEntry(
      date: civil,
      weightKg: (json['weightKg'] as num?)?.toDouble() ?? 70.0,
    );
  }
}

class DailySummary {
  const DailySummary({
    required this.date,
    required this.entries,
    required this.totals,
    required this.waterMl,
    required this.targetKcal,
  });

  final CivilDate date;
  final List<MealLogEntry> entries;
  final NutritionMacros totals;
  final int waterMl;
  final int targetKcal;

  int get consumedKcal => totals.kcal.round();
  int get remainingKcal => targetKcal - consumedKcal;
  double get progress =>
      targetKcal <= 0 ? 0.0 : (consumedKcal / targetKcal).clamp(0.0, 2.0);

  DayGoalStatus get status {
    if (entries.isEmpty) return DayGoalStatus.noData;
    if (targetKcal <= 0) return DayGoalStatus.onTarget;
    final ratio = consumedKcal / targetKcal;
    if (ratio < 0.80) return DayGoalStatus.under;
    if (ratio <= 1.10) return DayGoalStatus.onTarget;
    if (ratio <= 1.25) return DayGoalStatus.slightlyOver;
    return DayGoalStatus.over;
  }
}

/// Extension helpers for CivilDate arithmetic without UTC truncation bugs.
extension CivilDateHelpers on CivilDate {
  String get isoKey => toIsoDate();

  CivilDate addDays(int delta) {
    final dt = DateTime.utc(year, month, day).add(Duration(days: delta));
    return CivilDate(dt.year, dt.month, dt.day);
  }

  /// Monday = 1 ... Sunday = 7.
  int get weekday => DateTime.utc(year, month, day).weekday;

  int get daysInMonth {
    final nextMonth =
        month == 12 ? DateTime.utc(year + 1, 1, 1) : DateTime.utc(year, month + 1, 1);
    return nextMonth.subtract(const Duration(days: 1)).day;
  }

  bool isSameDay(CivilDate other) =>
      year == other.year && month == other.month && day == other.day;
}
