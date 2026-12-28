import 'dart:io';

import 'package:kalorikompas/core/domain/clip_food_index.dart';
import 'package:kalorikompas/core/domain/food_ensemble_fusion.dart';
import 'package:kalorikompas/core/domain/local_food_library.dart';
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
}
