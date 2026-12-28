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

  group('ClipFoodIndex (MobileCLIP2-S0 KKCL v4 WiSE-FT + K=3 sub-centers + Non-Food Gate)', () {
    late ClipFoodIndex clipIndex;

    List<double> rawFoodRow(String id) {
      final idx = clipIndex.foodIds.indexOf(id);
      expect(idx, greaterThanOrEqualTo(0), reason: 'Missing $id in food_clip_index.bin');
      final start = idx * clipIndex.dim;
      return List<double>.generate(
        clipIndex.dim,
        (d) => clipIndex.rawTextEmbeddings[start + d].toDouble(),
      );
    }

    List<double> notFoodRow(int anchorIdx) {
      final start = anchorIdx * clipIndex.dim;
      return List<double>.generate(
        clipIndex.dim,
        (d) => clipIndex.notFoodEmbeddings[start + d].toDouble(),
      );
    }

    setUpAll(() {
      LocalFoodLibrary.registerVisualItemsJson(
        File('assets/data/visual_food_catalog.json').readAsStringSync(),
      );
      LocalFoodLibrary.registerFridaJson(
        File('assets/data/dtu_frida_5_5.json').readAsStringSync(),
      );
      final bytes = File('assets/models/food_clip_index.bin').readAsBytesSync();
      clipIndex = ClipFoodIndex.parse(bytes);
    });

    test('compiled KKCL v4 binary index has 178 visual foods x 4 sub-centers + gate + 1381 DTU Frida foods', () {
      expect(clipIndex.version, equals(4));
      expect(clipIndex.foodCount, equals(178));
      expect(clipIndex.subCenters, equals(4));
      expect(clipIndex.notFoodCount, equals(7));
      expect(clipIndex.dim, equals(512));
      expect(clipIndex.foodGateWeights.length, equals(512));
      expect(LocalFoodLibrary.fridaCount, greaterThanOrEqualTo(1380));
      expect(LocalFoodLibrary.totalCatalogCount, greaterThanOrEqualTo(1550));

      final indexFoodIds = clipIndex.foodIds.toSet();
      final libraryVisualIds = LocalFoodLibrary.allVisualItems.map((item) => item.id).toSet();

      expect(indexFoodIds, equals(libraryVisualIds));
      expect(indexFoodIds, containsAll([
        'vindruer', 'mandarin', 'kiwi', 'paere', 'tomat', 'ost_skiver',
        'rugbroed_leverpostej', 'club_sandwich', 'boller_i_karry',
        'stegt_flaesk', 'tarteletter', 'cola_zero', 'graesk_yoghurt',
      ]));
    });

    test('multi-crop fusion classifies grapes on cluttered tablecloth via zoomed focus crop', () {
      final engine = LocalFoodAiEngine();
      // Crop 0 simulates wide tablecloth/table background; crops 1..3 focus on grapes.
      final est = clipIndex.classifyMultiCropEmbeddings(
        engine: engine,
        cropEmbeddings: [
          notFoodRow(2), // wide checkered tablecloth
          rawFoodRow('vindruer'),
          rawFoodRow('vindruer'),
          rawFoodRow('vindruer'),
        ],
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.62,
          contrastScore: 0.52,
          edgeDensity: 0.48,
          issue: PhotoQualityIssue.none,
        ),
        activeEngineLabel: 'Two-Stage NanoDet + MobileCLIP2-S0',
      );
      expect(est.selectedFood.id, equals('vindruer'));
      expect(est.confidenceTier, equals(ConfidenceTier.high));
      expect(est.isLikelyNotFood, isFalse);
      expect(est.usedNeuralTflite, isTrue);
      expect(est.activeEngineLabel, equals('Two-Stage NanoDet + MobileCLIP2-S0'));
      expect(est.questions.any((q) => q.id == 'grape_portion'), isTrue);

      // Live gram slider updates calories proportionally while preserving engine label
      final resized = engine.updateGrams(est, 250.0);
      expect(resized.estimatedGrams, equals(250.0));
      expect(resized.estimatedKcal, greaterThan(est.estimatedKcal));
      expect(resized.activeEngineLabel, equals(est.activeEngineLabel));
    });

    test('classifyRegionBox identifies individual multi-item plate foods and rejects non-food boxes', () {
      final plateItem1 = clipIndex.classifyRegionBox(rawFoodRow('laks_ovn'));
      final plateItem2 = clipIndex.classifyRegionBox(rawFoodRow('broccoli_dampet'));
      final nonFoodBox = clipIndex.classifyRegionBox(notFoodRow(0));

      expect(plateItem1, isNotNull);
      expect(plateItem1!.food.id, equals('laks_ovn'));
      expect(plateItem2, isNotNull);
      expect(plateItem2!.food.id, equals('broccoli_dampet'));
      expect(nonFoodBox, isNull);
    });

    test('classifies mandarin as citrus (never salmon) and asks citrus_size Q', () {
      final engine = LocalFoodAiEngine();
      final est = clipIndex.classifyEmbedding(
        engine: engine,
        imageEmbedding: rawFoodRow('mandarin'),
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

    test('rejects all 7 non-food anchors (keyboard, empty table, tablecloth, empty plate, person, pet, room)', () {
      final engine = LocalFoodAiEngine();
      for (var i = 0; i < clipIndex.notFoodCount; i++) {
        final anchor = notFoodRow(i);
        final est = clipIndex.classifyMultiCropEmbeddings(
          engine: engine,
          cropEmbeddings: [anchor, anchor, anchor, anchor],
          qualityReport: const ImageQualityReport(
            averageBrightness: 0.55,
            contrastScore: 0.50,
            edgeDensity: 0.50,
            issue: PhotoQualityIssue.none,
          ),
        );
        expect(est.isLikelyNotFood, isTrue, reason: 'Non-food anchor #$i should be rejected');
        expect(est.confidenceTier, equals(ConfidenceTier.low));
        expect(est.rawNeuralSummary, contains('ikke mad'));
      }
    });

    test('512-D PersonalVisualMemoryIndex remembers custom dish and matches next scan', () {
      final engine = LocalFoodAiEngine();
      final skyr = LocalFoodLibrary.findById('skyr_baer')!;
      final emb = rawFoodRow('skyr_baer');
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
