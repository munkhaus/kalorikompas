import 'dart:io';

import 'package:kalorikompas/core/domain/clip_food_index.dart';
import 'package:kalorikompas/core/domain/food_ensemble_fusion.dart';
import 'package:kalorikompas/core/domain/local_food_library.dart';
import 'package:kalorikompas/core/domain/nutrition_models.dart';
import 'package:kalorikompas/core/services/foodseg_food_detector.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    final catalogJson =
        File('assets/data/visual_food_catalog.json').readAsStringSync();
    LocalFoodLibrary.registerVisualItemsJson(catalogJson);
  });

  group('FoodEnsembleFusion catalog integrity', () {
    test('every FoodSeg103 mapped food ID exists in LocalFoodLibrary', () {
      for (final entry in FoodEnsembleFusion.foodSegToCatalogIds.entries) {
        expect(entry.key, greaterThan(0), reason: 'Class 0 is background');
        for (final fid in entry.value) {
          expect(
            LocalFoodLibrary.findById(fid),
            isNotNull,
            reason: 'Missing FoodSeg103 target id "$fid" for class ${entry.key}',
          );
        }
      }
    });

    test('every ML Kit mapped food ID exists in LocalFoodLibrary', () {
      for (final entry in FoodEnsembleFusion.mlKitLabelToCatalogIds.entries) {
        for (final fid in entry.value) {
          expect(
            LocalFoodLibrary.findById(fid),
            isNotNull,
            reason: 'Missing ML Kit target id "$fid" for label "${entry.key}"',
          );
        }
      }
    });
  });

  group('FoodSegFoodDetector.decodeOutput0', () {
    test('skips class 0 (background) and preserves real FoodSeg103 classId/label', () {
      const numCols = 12096;
      const numCh = 4 + 104;
      final flat = List<double>.filled(numCh * numCols, 0.0);

      // Column 10: strong class 0 (background = 0.99) -> MUST BE IGNORED!
      flat[10] = 384.0;
      flat[numCols + 10] = 384.0;
      flat[2 * numCols + 10] = 300.0;
      flat[3 * numCols + 10] = 300.0;
      flat[(4 + 0) * numCols + 10] = 0.99;

      // Column 20: real class 41 (grape = 0.82) -> MUST BE KEPT with classId=41!
      flat[20] = 384.0;
      flat[numCols + 20] = 384.0;
      flat[2 * numCols + 20] = 240.0;
      flat[3 * numCols + 20] = 200.0;
      flat[(4 + 41) * numCols + 20] = 0.82;

      final boxes = FoodSegFoodDetector.decodeOutput0(
        flat: flat,
        nw: 768,
        nh: 768,
        padX: 0,
        padY: 0,
        scoreThreshold: 0.25,
        maxBoxes: 4,
      );

      expect(boxes, hasLength(1));
      expect(boxes.first.classId, 41);
      expect(boxes.first.label, 'grape');
      expect(boxes.first.score, closeTo(0.82, 0.01));
    });
  });

  group('FoodEnsembleFusion priors & non-food veto', () {
    test('bounded priors boost matching citrus/grape candidates without exceeding 0.048', () {
      final indexBytes = File('assets/models/food_clip_index.bin').readAsBytesSync();
      final index = ClipFoodIndex.parse(indexBytes);

      final priors = FoodEnsembleFusion.computeClassPriors(
        foodIds: index.foodIds,
        signals: const FoodEnsembleSignals(
          foodSegBoxes: [
            DetectedFoodBox(
              x1: 0.2,
              y1: 0.2,
              x2: 0.7,
              y2: 0.7,
              score: 0.88,
              label: 'orange',
              classId: 44,
            ),
          ],
          mlKitLabels: [
            MlKitSceneLabel(label: 'Citrus', confidence: 0.91),
            MlKitSceneLabel(label: 'Fruit', confidence: 0.95),
          ],
        ),
      );

      final mandarinIdx = index.foodIds.indexOf('mandarin');
      final salmonIdx = index.foodIds.indexOf('laks_ovn');
      expect(priors[mandarinIdx], isNotNull);
      expect(priors[mandarinIdx]!, greaterThan(0.03));
      expect(priors[mandarinIdx]!, lessThanOrEqualTo(0.048));
      expect(priors[salmonIdx], isNull);
    });

    test('ML Kit vetoes keyboard/electronics when zero food is confirmed, never vetoes real food', () {
      const keyboardSignals = FoodEnsembleSignals(
        mlKitLabels: [
          MlKitSceneLabel(label: 'Computer keyboard', confidence: 0.93),
          MlKitSceneLabel(label: 'Electronics', confidence: 0.84),
        ],
      );
      expect(
        FoodEnsembleFusion.shouldVetoAsNonFood(
          signals: keyboardSignals,
          clipGateProb: 0.42,
          clipRawFoodMax: 0.20,
        ),
        isTrue,
      );

      // Real food on a wooden table (FoodSeg103 detected grapes) must NEVER be vetoed.
      const grapesOnWoodSignals = FoodEnsembleSignals(
        foodSegBoxes: [
          DetectedFoodBox(
            x1: 0.3,
            y1: 0.3,
            x2: 0.7,
            y2: 0.7,
            score: 0.65,
            label: 'grape',
            classId: 41,
          ),
        ],
        mlKitLabels: [
          MlKitSceneLabel(label: 'Furniture', confidence: 0.80),
        ],
      );
      expect(
        FoodEnsembleFusion.shouldVetoAsNonFood(
          signals: grapesOnWoodSignals,
          clipGateProb: 0.42,
          clipRawFoodMax: 0.20,
        ),
        isFalse,
      );
      expect(
        FoodEnsembleFusion.hasStrongExternalFoodConfirmation(grapesOnWoodSignals),
        isTrue,
      );
    });
  });

  group('FoodContextAndOcr (area grams, packaging OCR, meal-slot prior)', () {
    test('estimateGramsFromBox scales down small sides and scales up full plates in 5g steps', () {
      final pasta = LocalFoodLibrary.findById('pasta_bolognese')!;
      const smallBox = DetectedFoodBox(
        x1: 0.1,
        y1: 0.1,
        x2: 0.3,
        y2: 0.35,
        score: 0.85,
        label: 'pasta',
        classId: 64,
      ); // area = 0.05 -> ratio ~0.55
      const largeBox = DetectedFoodBox(
        x1: 0.1,
        y1: 0.1,
        x2: 0.85,
        y2: 0.85,
        score: 0.90,
        label: 'pasta',
        classId: 64,
      ); // area = 0.5625 -> ratio ~1.55

      final smallG = FoodContextAndOcr.estimateGramsFromBox(pasta, smallBox);
      final largeG = FoodContextAndOcr.estimateGramsFromBox(pasta, largeBox);
      expect(smallG, lessThan(pasta.defaultPortionG));
      expect(largeG, greaterThan(pasta.defaultPortionG));
      expect(smallG % 5.0, equals(0.0));
      expect(largeG % 5.0, equals(0.0));
    });

    test('detectNutritionTableFromText parses real tables and ignores front-of-pack badges', () {
      expect(
        FoodContextAndOcr.detectNutritionTableFromText('Kun 90 kcal!'),
        isNull,
      );
      final parsed = FoodContextAndOcr.detectNutritionTableFromText(
        'Næringsindhold pr. 100 g\nEnergi 1420 kJ / 340 kcal\nFedt 12 g\nKulhydrat 44 g\nProtein 14 g',
      );
      expect(parsed, isNotNull);
      expect(parsed!.per100g.kcal, closeTo(340, 1));
      expect(parsed.per100g.proteinG, closeTo(14, 0.5));
    });

    test('computePackagingOcrPriors distinguishes Cola Zero from regular Cola and matches Danish tubs', () {
      final index = ClipFoodIndex.parse(
        File('assets/models/food_clip_index.bin').readAsBytesSync(),
      );
      final zeroPriors = FoodContextAndOcr.computePackagingOcrPriors(
        foodIds: index.foodIds,
        recognizedText: 'COCA-COLA ZERO SUGAR 330 ml',
      );
      expect(zeroPriors[index.foodIds.indexOf('cola_zero')], greaterThan(0.08));
      expect(zeroPriors[index.foodIds.indexOf('sodavand_cola')], isNull);

      final regPriors = FoodContextAndOcr.computePackagingOcrPriors(
        foodIds: index.foodIds,
        recognizedText: 'Coca-Cola Original Taste 330 ml',
      );
      expect(regPriors[index.foodIds.indexOf('sodavand_cola')], greaterThan(0.06));
      expect(regPriors[index.foodIds.indexOf('cola_zero')], isNull);

      final skyrPriors = FoodContextAndOcr.computePackagingOcrPriors(
        foodIds: index.foodIds,
        recognizedText: 'Arla Cheasy Skyr 0,2% Vanilje',
      );
      expect(skyrPriors[index.foodIds.indexOf('skyr_baer')], greaterThan(0.07));
    });

    test('computeMealSlotPriors boosts breakfast vs dinner foods gently without overpowering visuals', () {
      final index = ClipFoodIndex.parse(
        File('assets/models/food_clip_index.bin').readAsBytesSync(),
      );
      final breakfast = FoodContextAndOcr.computeMealSlotPriors(
        foodIds: index.foodIds,
        mealSlot: MealSlot.breakfast,
      );
      final dinner = FoodContextAndOcr.computeMealSlotPriors(
        foodIds: index.foodIds,
        mealSlot: MealSlot.dinner,
      );
      expect(breakfast[index.foodIds.indexOf('havregryn_groed')], equals(0.014));
      expect(breakfast[index.foodIds.indexOf('boller_i_karry')], isNull);
      expect(dinner[index.foodIds.indexOf('boller_i_karry')], equals(0.014));
    });
  });
}
