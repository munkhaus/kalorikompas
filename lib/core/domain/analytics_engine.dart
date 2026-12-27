import 'package:kit_core_domain/kit_core_domain.dart';

import 'nutrition_models.dart';

/// Pure-Dart calendar & statistics aggregator across arbitrary CivilDate ranges.
class DailyTrendPoint {
  const DailyTrendPoint({
    required this.date,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
    required this.hasEntries,
    required this.status,
  });

  final CivilDate date;
  final int kcal;
  final double proteinG;
  final double carbsG;
  final double fatG;
  final bool hasEntries;
  final DayGoalStatus status;
}

class TopFoodStat {
  const TopFoodStat({
    required this.foodId,
    required this.titleDa,
    required this.titleEn,
    required this.timesLogged,
    required this.totalKcal,
  });

  final String foodId;
  final String titleDa;
  final String titleEn;
  final int timesLogged;
  final int totalKcal;

  String localizedTitle(String languageCode) =>
      languageCode == 'da' ? titleDa : titleEn;
}

class StatsSnapshot {
  const StatsSnapshot({
    required this.rangeDays,
    required this.points,
    required this.loggedDaysCount,
    required this.onTargetDaysCount,
    required this.averageKcal,
    required this.averageProteinG,
    required this.averageCarbsG,
    required this.averageFatG,
    required this.currentStreakDays,
    required this.bestStreakDays,
    required this.slotKcalTotals,
    required this.topFoods,
    required this.weightSeries,
    required this.weightDeltaKg,
    required this.aiGuidedLogsCount,
  });

  final int rangeDays;
  final List<DailyTrendPoint> points;
  final int loggedDaysCount;
  final int onTargetDaysCount;
  final int averageKcal;
  final double averageProteinG;
  final double averageCarbsG;
  final double averageFatG;
  final int currentStreakDays;
  final int bestStreakDays;
  final Map<MealSlot, int> slotKcalTotals;
  final List<TopFoodStat> topFoods;
  final List<WeightEntry> weightSeries;
  final double? weightDeltaKg;
  final int aiGuidedLogsCount;

  double get adherencePercent => loggedDaysCount == 0
      ? 0.0
      : (onTargetDaysCount / loggedDaysCount * 100.0).clamp(0.0, 100.0);
}

abstract final class AnalyticsEngine {
  static DailySummary summarizeDay({
    required CivilDate date,
    required List<MealLogEntry> allEntries,
    required Map<String, int> waterByDate,
    required int targetKcal,
  }) {
    final key = date.isoKey;
    final dayEntries = allEntries.where((e) => e.date.isoKey == key).toList()
      ..sort((a, b) => a.loggedAtUtc.compareTo(b.loggedAtUtc));
    var totals = NutritionMacros.zero;
    for (final entry in dayEntries) {
      totals = totals + entry.macros;
    }
    return DailySummary(
      date: date,
      entries: dayEntries,
      totals: totals,
      waterMl: waterByDate[key] ?? 0,
      targetKcal: targetKcal,
    );
  }

  static Map<String, DailySummary> summarizeMonth({
    required int year,
    required int month,
    required List<MealLogEntry> allEntries,
    required Map<String, int> waterByDate,
    required int targetKcal,
  }) {
    final first = CivilDate(year, month, 1);
    final count = first.daysInMonth;
    final byDate = <String, List<MealLogEntry>>{};
    for (final entry in allEntries) {
      if (entry.date.year == year && entry.date.month == month) {
        byDate.putIfAbsent(entry.date.isoKey, () => []).add(entry);
      }
    }

    final result = <String, DailySummary>{};
    for (var day = 1; day <= count; day++) {
      final date = CivilDate(year, month, day);
      final key = date.isoKey;
      final list = byDate[key] ?? const <MealLogEntry>[];
      var totals = NutritionMacros.zero;
      for (final e in list) {
        totals = totals + e.macros;
      }
      result[key] = DailySummary(
        date: date,
        entries: list,
        totals: totals,
        waterMl: waterByDate[key] ?? 0,
        targetKcal: targetKcal,
      );
    }
    return result;
  }

  static StatsSnapshot computeStats({
    required int rangeDays,
    required CivilDate today,
    required List<MealLogEntry> allEntries,
    required Map<String, int> waterByDate,
    required List<WeightEntry> weightEntries,
    required int targetKcal,
  }) {
    final safeRange = rangeDays.clamp(1, 365);
    final start = today.addDays(-(safeRange - 1));

    final entriesByDate = <String, List<MealLogEntry>>{};
    for (final entry in allEntries) {
      entriesByDate.putIfAbsent(entry.date.isoKey, () => []).add(entry);
    }

    final points = <DailyTrendPoint>[];
    var loggedDays = 0;
    var onTargetDays = 0;
    var totalKcal = 0.0;
    var totalP = 0.0;
    var totalC = 0.0;
    var totalF = 0.0;
    var aiGuidedCount = 0;

    final slotTotals = {
      for (final s in MealSlot.values) s: 0,
    };
    final foodAccumulator = <String, _FoodAcc>{};

    for (var i = 0; i < safeRange; i++) {
      final date = start.addDays(i);
      final key = date.isoKey;
      final list = entriesByDate[key] ?? const <MealLogEntry>[];
      var dayMacros = NutritionMacros.zero;
      for (final entry in list) {
        dayMacros = dayMacros + entry.macros;
        slotTotals[entry.slot] =
            (slotTotals[entry.slot] ?? 0) + entry.macros.kcal.round();
        if (entry.isAiEstimate) {
          aiGuidedCount++;
        }
        final acc = foodAccumulator.putIfAbsent(
          entry.foodId,
          () => _FoodAcc(entry.titleDa, entry.titleEn),
        );
        acc.count += 1;
        acc.kcal += entry.macros.kcal.round();
      }
      final summary = DailySummary(
        date: date,
        entries: list,
        totals: dayMacros,
        waterMl: waterByDate[key] ?? 0,
        targetKcal: targetKcal,
      );
      if (list.isNotEmpty) {
        loggedDays++;
        totalKcal += dayMacros.kcal;
        totalP += dayMacros.proteinG;
        totalC += dayMacros.carbsG;
        totalF += dayMacros.fatG;
        if (summary.status == DayGoalStatus.onTarget) {
          onTargetDays++;
        }
      }
      points.add(
        DailyTrendPoint(
          date: date,
          kcal: dayMacros.kcal.round(),
          proteinG: dayMacros.proteinG,
          carbsG: dayMacros.carbsG,
          fatG: dayMacros.fatG,
          hasEntries: list.isNotEmpty,
          status: summary.status,
        ),
      );
    }

    // Current & best logging streak across all recorded dates up to today.
    var currentStreak = 0;
    var probe = today;
    if (!entriesByDate.containsKey(probe.isoKey)) {
      probe = today.addDays(-1);
    }
    while (entriesByDate.containsKey(probe.isoKey)) {
      currentStreak++;
      probe = probe.addDays(-1);
    }

    final sortedLoggedKeys = entriesByDate.keys.toList()..sort();
    var bestStreak = 0;
    var running = 0;
    CivilDate? prevDate;
    for (final key in sortedLoggedKeys) {
      final parts = key.split('-');
      if (parts.length != 3) continue;
      final cur = CivilDate(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      if (prevDate != null && prevDate.daysUntil(cur) == 1) {
        running++;
      } else {
        running = 1;
      }
      if (running > bestStreak) bestStreak = running;
      prevDate = cur;
    }

    final topFoods = foodAccumulator.entries
        .map(
          (e) => TopFoodStat(
            foodId: e.key,
            titleDa: e.value.titleDa,
            titleEn: e.value.titleEn,
            timesLogged: e.value.count,
            totalKcal: e.value.kcal,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.timesLogged.compareTo(a.timesLogged);
        return cmp != 0 ? cmp : b.totalKcal.compareTo(a.totalKcal);
      });

    final sortedWeights = weightEntries
        .where((w) => start.daysUntil(w.date) >= 0 && w.date.daysUntil(today) >= 0)
        .toList()
      ..sort((a, b) => a.date.isoKey.compareTo(b.date.isoKey));

    final double? weightDelta = sortedWeights.length >= 2
        ? sortedWeights.last.weightKg - sortedWeights.first.weightKg
        : null;

    return StatsSnapshot(
      rangeDays: safeRange,
      points: points,
      loggedDaysCount: loggedDays,
      onTargetDaysCount: onTargetDays,
      averageKcal: loggedDays == 0 ? 0 : (totalKcal / loggedDays).round(),
      averageProteinG: loggedDays == 0 ? 0 : totalP / loggedDays,
      averageCarbsG: loggedDays == 0 ? 0 : totalC / loggedDays,
      averageFatG: loggedDays == 0 ? 0 : totalF / loggedDays,
      currentStreakDays: currentStreak,
      bestStreakDays: bestStreak,
      slotKcalTotals: slotTotals,
      topFoods: topFoods.take(5).toList(),
      weightSeries: sortedWeights,
      weightDeltaKg: weightDelta,
      aiGuidedLogsCount: aiGuidedCount,
    );
  }
}

class _FoodAcc {
  _FoodAcc(this.titleDa, this.titleEn);
  final String titleDa;
  final String titleEn;
  int count = 0;
  int kcal = 0;
}
