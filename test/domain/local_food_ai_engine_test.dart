import 'dart:io';
import 'dart:typed_data';

import 'package:kalorikompas/core/domain/analytics_engine.dart';
import 'package:kalorikompas/core/domain/clip_food_index.dart';
import 'package:kalorikompas/core/domain/local_food_ai_engine.dart';
import 'package:kalorikompas/core/domain/local_food_library.dart';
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
  });

  group('ClipFoodIndex (MobileCLIP-S0 67-class binary index)', () {
    late ClipFoodIndex clipIndex;

    List<double> rowVector(String id) {
      final idx = clipIndex.ids.indexOf(id);
      expect(idx, greaterThanOrEqualTo(0), reason: 'Missing $id in food_clip_index.bin');
      final start = idx * clipIndex.dim;
      return List<double>.generate(
        clipIndex.dim,
        (d) => clipIndex.embeddings[start + d].toDouble(),
      );
    }

    setUpAll(() {
      final bytes = File('assets/models/food_clip_index.bin').readAsBytesSync();
      clipIndex = ClipFoodIndex.parse(bytes);
    });

    test('compiled binary index has 67 x 512 embeddings and 100% parity with LocalFoodLibrary', () {
      expect(clipIndex.version, equals(1));
      expect(clipIndex.dim, equals(512));
      expect(clipIndex.ids, contains(ClipFoodIndex.notFoodId));

      final indexFoodIds = clipIndex.ids.where((id) => id != ClipFoodIndex.notFoodId).toSet();
      final libraryFoodIds = LocalFoodLibrary.items.map((item) => item.id).toSet();

      expect(indexFoodIds, equals(libraryFoodIds));
      expect(indexFoodIds, containsAll(['vindruer', 'mandarin', 'kiwi', 'paere', 'tomat', 'ost_skiver']));
    });

    test('classifies grapes (vindruer) accurately with grape_portion clarifying Q', () {
      final engine = LocalFoodAiEngine();
      final est = clipIndex.classifyEmbedding(
        engine: engine,
        imageEmbedding: rowVector('vindruer'),
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.62,
          contrastScore: 0.52,
          edgeDensity: 0.48,
          issue: PhotoQualityIssue.none,
        ),
      );
      expect(est.selectedFood.id, equals('vindruer'));
      expect(est.confidenceTier, equals(ConfidenceTier.high));
      expect(est.isLikelyNotFood, isFalse);
      expect(est.usedNeuralTflite, isTrue);
      expect(est.questions.any((q) => q.id == 'grape_portion'), isTrue);
    });

    test('classifies mandarin as citrus (never salmon) and asks citrus_size Q', () {
      final engine = LocalFoodAiEngine();
      final est = clipIndex.classifyEmbedding(
        engine: engine,
        imageEmbedding: rowVector('mandarin'),
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.65,
          contrastScore: 0.50,
          edgeDensity: 0.45,
          issue: PhotoQualityIssue.none,
        ),
      );
      expect(est.selectedFood.id, equals('mandarin'));
      expect(est.selectedFood.id, isNot(equals('laks_ovn')));
      expect(est.confidenceTier, equals(ConfidenceTier.high));
      expect(est.isLikelyNotFood, isFalse);
      expect(est.questions.any((q) => q.id == 'citrus_size'), isTrue);
    });

    test('rejects non-food objects honestly with isLikelyNotFood = true and low confidence', () {
      final engine = LocalFoodAiEngine();
      final est = clipIndex.classifyEmbedding(
        engine: engine,
        imageEmbedding: rowVector(ClipFoodIndex.notFoodId),
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.55,
          contrastScore: 0.50,
          edgeDensity: 0.50,
          issue: PhotoQualityIssue.none,
        ),
      );
      expect(est.isLikelyNotFood, isTrue);
      expect(est.confidenceTier, equals(ConfidenceTier.low));
      expect(est.rawNeuralSummary, contains('ikke mad'));
    });

    test('512-D PersonalVisualMemoryIndex remembers custom dish and matches next scan', () {
      final engine = LocalFoodAiEngine();
      final skyr = LocalFoodLibrary.findById('skyr_baer')!;
      final emb = rowVector('skyr_baer');
      engine.rememberMealLocally(
        food: skyr,
        queryEmbedding: emb,
        grams: 250,
        macros: skyr.macrosForGrams(250),
      );

      final nextScan = clipIndex.classifyEmbedding(
        engine: engine,
        imageEmbedding: emb,
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.60,
          contrastScore: 0.50,
          edgeDensity: 0.50,
          issue: PhotoQualityIssue.none,
        ),
      );
      expect(nextScan.selectedFood.id, equals('skyr_baer'));
      expect(nextScan.matchedFromPersonalMemory, isTrue);
      expect(nextScan.confidenceTier, equals(ConfidenceTier.high));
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
