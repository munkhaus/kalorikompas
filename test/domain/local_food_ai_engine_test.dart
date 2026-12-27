import 'dart:typed_data';

import 'package:kalorikompas/core/domain/analytics_engine.dart';
import 'package:kalorikompas/core/domain/local_food_ai_engine.dart';
import 'package:kalorikompas/core/domain/local_food_library.dart';
import 'package:kalorikompas/core/domain/neural_food_fusion_engine.dart';
import 'package:kalorikompas/core/domain/nutrition_models.dart';
import 'package:kit_core_domain/kit_core_domain.dart';
import 'package:test/test.dart';

void main() {
  group('LocalFoodAiEngine (MVIX + PersonalVisualMemory + Guided Q&A)', () {
    test('recognizes matching prototype from bundled MVIX v2 index', () {
      final engine = LocalFoodAiEngine();
      final banana = LocalFoodLibrary.findById('banan')!;
      final estimate = engine.analyzeEmbedding(
        queryEmbedding: banana.visualPrototype,
      );
      expect(estimate.selectedFood.id, equals('banan'));
      expect(estimate.candidates.length, greaterThanOrEqualTo(2));
      expect(estimate.topSimilarity, greaterThan(0.90));
    });

    test('detects dark/low-contrast images and triggers low-confidence coaching & Q&A', () {
      final engine = LocalFoodAiEngine();
      final darkRgb = Uint8List(32 * 32 * 3)..fillRange(0, 32 * 32 * 3, 18);
      final estimate = engine.analyzeRgbGrid(
        rgbBytes: darkRgb,
        width: 32,
        height: 32,
      );
      expect(estimate.qualityReport.issue, equals(PhotoQualityIssue.tooDark));
      expect(estimate.qualityReport.hasWarning, isTrue);
      expect(estimate.confidenceTier, equals(ConfidenceTier.low));
      expect(estimate.needsGuidance, isTrue);
      expect(estimate.questions, isNotEmpty);
    });

    test('answering clarifying questions updates kcal and strictly narrows uncertainty', () {
      final engine = LocalFoodAiEngine();
      final pasta = LocalFoodLibrary.findById('pasta_bolognese')!;
      final initial = engine.analyzeEmbedding(
        queryEmbedding: pasta.visualPrototype,
      );
      expect(initial.questions.length, greaterThanOrEqualTo(2));
      final baseKcal = initial.estimatedKcal;
      final baseUncertainty = initial.uncertaintyPercent;

      final afterPortion = engine.applyAnswer(
        initial,
        questionId: 'portion',
        optionId: 'large',
      );
      expect(afterPortion.estimatedKcal, greaterThan(baseKcal));
      expect(afterPortion.uncertaintyPercent, lessThan(baseUncertainty));

      final afterFat = engine.applyAnswer(
        afterPortion,
        questionId: 'prep_fat',
        optionId: 'creamy',
      );
      expect(afterFat.estimatedKcal, greaterThan(afterPortion.estimatedKcal));
      expect(afterFat.uncertaintyPercent, lessThan(afterPortion.uncertaintyPercent));
    });

    test('PersonalVisualMemoryIndex learns user dish locally and boosts future scans', () {
      final engine = LocalFoodAiEngine();
      final oats = LocalFoodLibrary.findById('havregryn_groed')!;
      final customEmb = [
        0.15, 0.25, 0.08, 0.40, 0.70, 0.05, 0.50, 0.20,
        0.75, 0.30, 0.35, 0.65, 0.15, 0.35, 0.25, 0.40,
      ];

      engine.rememberMealLocally(
        food: oats,
        queryEmbedding: customEmb,
        grams: 300,
        macros: oats.macrosForGrams(300),
      );
      expect(engine.learnedMealCount, equals(1));

      final nextScan = engine.analyzeEmbedding(queryEmbedding: customEmb);
      expect(nextScan.selectedFood.id, equals('havregryn_groed'));
      expect(nextScan.matchedFromPersonalMemory, isTrue);
    });

    test('NeuralFoodFusionEngine identifies real mandarin as citrus (never salmon) and asks citrus size Q', () {
      final engine = LocalFoodAiEngine();
      final est = NeuralFoodFusionEngine.fuse(
        engine: engine,
        efficientNetPredictions: const [
          NeuralLabelPrediction(
            label: 'orange',
            probability: 0.832,
            source: NeuralModelSource.efficientNetLite2,
          ),
          NeuralLabelPrediction(
            label: 'lemon',
            probability: 0.055,
            source: NeuralModelSource.efficientNetLite2,
          ),
        ],
        aiyFoodPredictions: const [
          NeuralLabelPrediction(
            label: 'Calas',
            probability: 0.137,
            source: NeuralModelSource.aiyFoodV1,
          ),
        ],
        visualEmbedding: LocalFoodLibrary.findById('mandarin')!.visualPrototype,
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.65,
          contrastScore: 0.5,
          edgeDensity: 0.4,
          issue: PhotoQualityIssue.none,
        ),
      );
      expect(est.selectedFood.id, equals('mandarin'));
      expect(est.selectedFood.id, isNot(equals('laks_ovn')));
      expect(est.candidates.map((c) => c.food.id), contains('appelsin'));
      expect(est.questions.any((q) => q.id == 'citrus_size'), isTrue);
      expect(est.isLikelyNotFood, isFalse);
      expect(est.usedNeuralTflite, isTrue);
    });

    test('NeuralFoodFusionEngine rejects non-food objects honestly', () {
      final engine = LocalFoodAiEngine();
      final est = NeuralFoodFusionEngine.fuse(
        engine: engine,
        efficientNetPredictions: const [
          NeuralLabelPrediction(
            label: 'computer keyboard',
            probability: 0.84,
            source: NeuralModelSource.efficientNetLite2,
          ),
        ],
        aiyFoodPredictions: const [
          NeuralLabelPrediction(
            label: 'Waffle',
            probability: 0.11,
            source: NeuralModelSource.aiyFoodV1,
          ),
        ],
        visualEmbedding: List<double>.filled(16, 0.1),
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.5,
          contrastScore: 0.5,
          edgeDensity: 0.5,
          issue: PhotoQualityIssue.none,
        ),
      );
      expect(est.isLikelyNotFood, isTrue);
      expect(est.confidenceTier, equals(ConfidenceTier.low));
    });
  });

  group('AnalyticsEngine multi-range statistics & streaks', () {
    test('produces distinct 7d, 30d, and 90d series with accurate streaks and adherence', () {
      const today = CivilDate(2026, 12, 27);
      final entries = <MealLogEntry>[];
      for (var d = 0; d < 10; d++) {
        final date = today.addDays(-d);
        entries.add(
          MealLogEntry(
            id: 'e_$d',
            date: date,
            slot: MealSlot.lunch,
            foodId: 'pasta_bolognese',
            titleDa: 'Pasta bolognese',
            titleEn: 'Spaghetti bolognese',
            grams: 400,
            macros: NutritionMacros(
              kcal: d < 5 ? 2000 : 1400,
              proteinG: 120,
              carbsG: 220,
              fatG: 65,
            ),
            loggedAtUtc: DateTime.utc(2026, 12, 27),
            source: MealLogSource.aiScanGuided,
          ),
        );
      }

      final weights = [
        WeightEntry(date: today.addDays(-20), weightKg: 80.0),
        const WeightEntry(date: today, weightKg: 78.5),
      ];

      final stats7 = AnalyticsEngine.computeStats(
        rangeDays: 7,
        today: today,
        allEntries: entries,
        waterByDate: const {},
        weightEntries: weights,
        targetKcal: 2000,
      );
      final stats30 = AnalyticsEngine.computeStats(
        rangeDays: 30,
        today: today,
        allEntries: entries,
        waterByDate: const {},
        weightEntries: weights,
        targetKcal: 2000,
      );
      final stats90 = AnalyticsEngine.computeStats(
        rangeDays: 90,
        today: today,
        allEntries: entries,
        waterByDate: const {},
        weightEntries: weights,
        targetKcal: 2000,
      );

      expect(stats7.points.length, equals(7));
      expect(stats30.points.length, equals(30));
      expect(stats90.points.length, equals(90));
      expect(stats7.averageKcal, isNot(equals(stats30.averageKcal)));
      expect(stats7.currentStreakDays, equals(10));
      expect(stats30.weightDeltaKg, closeTo(-1.5, 0.01));
      expect(stats7.aiGuidedLogsCount, equals(7));
    });
  });
}
