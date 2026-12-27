import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:kit_vision_index/kit_vision_index.dart';

import '../domain/local_food_ai_engine.dart';
import '../domain/local_food_library.dart';
import '../domain/neural_food_fusion_engine.dart';
import '../domain/nutrition_models.dart';
import 'tflite_food_classifier.dart';

/// Sample plate presets for instant offline scanner demos & automated tests.
enum SamplePlatePreset {
  mandarin,
  greenSalad,
  pastaBolognese,
  oatmealBowl,
  ryeBreadEgg,
  darkBlurryPlate,
}

/// On-device image decoding, EXIF orientation baking + privacy stripping,
/// Dual-Model TFLite Neural Food Classification (EfficientNet-Lite2 + AIY Food V1),
/// and PersonalVisualMemoryIndex learning. 100% local on-device, zero cloud calls.
class LocalFoodAiService {
  LocalFoodAiService({
    LocalFoodAiEngine? engine,
    TfliteFoodClassifier? classifier,
  })  : engine = engine ?? LocalFoodAiEngine(),
        classifier = classifier ?? TfliteFoodClassifier();

  final LocalFoodAiEngine engine;
  final TfliteFoodClassifier classifier;

  /// Decodes photo, bakes EXIF orientation BEFORE cropping/inference (critical for
  /// upright Android camera photos), runs real on-device Dual-Model TFLite AI,
  /// and fuses results with PersonalVisualMemoryIndex & clarifying Q&A.
  Future<FoodScanEstimate> analyzeImageBytes(Uint8List rawBytes) async {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      return engine.analyzeEmbedding(
        queryEmbedding: List<double>.filled(16, 0.0),
        qualityReport: const ImageQualityReport(
          averageBrightness: 0.0,
          contrastScore: 0.0,
          edgeDensity: 0.0,
          issue: PhotoQualityIssue.lowContrastOrBlurry,
        ),
      );
    }

    // Bake EXIF orientation first so portrait camera photos are upright for the CNN!
    final oriented = img.bakeOrientation(decoded);

    // Compute lightweight 64x64 RGB grid for image quality checks + personal meal memory.
    final small = img.copyResize(
      oriented,
      width: 64,
      height: 64,
      interpolation: img.Interpolation.linear,
    );
    final rgb = Uint8List(64 * 64 * 3);
    var offset = 0;
    for (var y = 0; y < 64; y++) {
      for (var x = 0; x < 64; x++) {
        final pixel = small.getPixel(x, y);
        rgb[offset++] = pixel.r.toInt().clamp(0, 255);
        rgb[offset++] = pixel.g.toInt().clamp(0, 255);
        rgb[offset++] = pixel.b.toInt().clamp(0, 255);
      }
    }
    final visual = const LocalPixelGridEmbedder().extractFromRgbGrid(
      rgbBytes: rgb,
      width: 64,
      height: 64,
    );

    // Run REAL on-device TFLite Dual-Model Neural Inference (EfficientNet-Lite2 + AIY Food V1).
    final neural = await classifier.classifyImage(oriented);
    if (neural != null) {
      return NeuralFoodFusionEngine.fuse(
        engine: engine,
        efficientNetPredictions: neural.efficientNet,
        aiyFoodPredictions: neural.aiyFood,
        visualEmbedding: visual.embedding,
        qualityReport: visual.quality,
      );
    }

    // Headless test fallback when native libtensorflowlite_c.so is absent:
    // keep confidence honestly low unless matched in personal memory.
    final fallback = engine.analyzeEmbedding(
      queryEmbedding: visual.embedding,
      qualityReport: visual.quality,
    );
    return FoodScanEstimate(
      selectedFood: fallback.selectedFood,
      candidates: fallback.candidates,
      confidenceTier: ConfidenceTier.low,
      topSimilarity: fallback.topSimilarity * 0.5,
      marginOverSecond: fallback.marginOverSecond,
      qualityReport: fallback.qualityReport,
      questions: engine.buildQuestionsFor(
        food: fallback.selectedFood,
        confidenceTier: ConfidenceTier.low,
      ),
      answers: const {},
      estimatedGrams: fallback.estimatedGrams,
      estimatedMacros: fallback.estimatedMacros,
      uncertaintyPercent: 34,
      queryEmbedding: fallback.queryEmbedding,
      matchedFromPersonalMemory: fallback.matchedFromPersonalMemory,
      usedNeuralTflite: false,
    );
  }

  /// Strips EXIF GPS/device metadata if an image is ever saved/exported.
  Uint8List stripExifForPrivacy(Uint8List jpegBytes) =>
      JpegExifSanitizer.stripMetadataBytes(jpegBytes);

  /// Runs realistic sample plates through the exact [NeuralFoodFusionEngine]
  /// (using empirical EfficientNet-Lite2 + AIY Food V1 predictions measured on real photos).
  FoodScanEstimate analyzeSamplePlate(SamplePlatePreset preset) {
    const goodQuality = ImageQualityReport(
      averageBrightness: 0.60,
      contrastScore: 0.54,
      edgeDensity: 0.52,
      issue: PhotoQualityIssue.none,
    );

    switch (preset) {
      case SamplePlatePreset.mandarin:
        final item = LocalFoodLibrary.findById('mandarin')!;
        return NeuralFoodFusionEngine.fuse(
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
          visualEmbedding: item.visualPrototype,
          qualityReport: goodQuality,
        );
      case SamplePlatePreset.greenSalad:
        final item = LocalFoodLibrary.findById('groen_salat_feta')!;
        return NeuralFoodFusionEngine.fuse(
          engine: engine,
          efficientNetPredictions: const [
            NeuralLabelPrediction(
              label: 'plate',
              probability: 0.188,
              source: NeuralModelSource.efficientNetLite2,
            ),
            NeuralLabelPrediction(
              label: 'cucumber',
              probability: 0.066,
              source: NeuralModelSource.efficientNetLite2,
            ),
          ],
          aiyFoodPredictions: const [
            NeuralLabelPrediction(
              label: 'Greek salad',
              probability: 0.797,
              source: NeuralModelSource.aiyFoodV1,
            ),
            NeuralLabelPrediction(
              label: 'Potato salad',
              probability: 0.090,
              source: NeuralModelSource.aiyFoodV1,
            ),
          ],
          visualEmbedding: item.visualPrototype,
          qualityReport: goodQuality,
        );
      case SamplePlatePreset.pastaBolognese:
        final item = LocalFoodLibrary.findById('pasta_bolognese')!;
        return NeuralFoodFusionEngine.fuse(
          engine: engine,
          efficientNetPredictions: const [
            NeuralLabelPrediction(
              label: 'carbonara',
              probability: 0.270,
              source: NeuralModelSource.efficientNetLite2,
            ),
          ],
          aiyFoodPredictions: const [
            NeuralLabelPrediction(
              label: 'Ragout',
              probability: 0.367,
              source: NeuralModelSource.aiyFoodV1,
            ),
            NeuralLabelPrediction(
              label: 'Carbonara',
              probability: 0.059,
              source: NeuralModelSource.aiyFoodV1,
            ),
          ],
          visualEmbedding: item.visualPrototype,
          qualityReport: goodQuality,
        );
      case SamplePlatePreset.oatmealBowl:
        final item = LocalFoodLibrary.findById('havregryn_groed')!;
        return NeuralFoodFusionEngine.fuse(
          engine: engine,
          efficientNetPredictions: const [
            NeuralLabelPrediction(
              label: 'wok',
              probability: 0.273,
              source: NeuralModelSource.efficientNetLite2,
            ),
          ],
          aiyFoodPredictions: const [
            NeuralLabelPrediction(
              label: 'Muesli',
              probability: 0.240,
              source: NeuralModelSource.aiyFoodV1,
            ),
            NeuralLabelPrediction(
              label: 'Parfait',
              probability: 0.120,
              source: NeuralModelSource.aiyFoodV1,
            ),
          ],
          visualEmbedding: item.visualPrototype,
          qualityReport: goodQuality,
        );
      case SamplePlatePreset.ryeBreadEgg:
        final item = LocalFoodLibrary.findById('rugbroed_aeg')!;
        return NeuralFoodFusionEngine.fuse(
          engine: engine,
          efficientNetPredictions: const [
            NeuralLabelPrediction(
              label: 'bagel',
              probability: 0.190,
              source: NeuralModelSource.efficientNetLite2,
            ),
          ],
          aiyFoodPredictions: const [
            NeuralLabelPrediction(
              label: 'Pastrami on rye',
              probability: 0.310,
              source: NeuralModelSource.aiyFoodV1,
            ),
            NeuralLabelPrediction(
              label: 'Deviled egg',
              probability: 0.180,
              source: NeuralModelSource.aiyFoodV1,
            ),
          ],
          visualEmbedding: item.visualPrototype,
          qualityReport: goodQuality,
        );
      case SamplePlatePreset.darkBlurryPlate:
        final darkRgb = Uint8List(32 * 32 * 3);
        for (var i = 0; i < darkRgb.length; i += 3) {
          darkRgb[i] = 24;
          darkRgb[i + 1] = 20;
          darkRgb[i + 2] = 18;
        }
        return engine.analyzeRgbGrid(rgbBytes: darkRgb, width: 32, height: 32);
    }
  }

  void loadPersonalSignatures(
    List<PersonalVisualSignature<PersonalMealMemoryPayload>> signatures,
  ) {
    engine.personalMemory.clear();
    for (final sig in signatures) {
      engine.personalMemory.remember(
        id: sig.id,
        label: sig.label,
        payload: sig.payload,
        rawEmbedding: sig.embedding,
        nowUtc: sig.lastObservedUtc,
      );
    }
  }

  List<PersonalVisualSignature<PersonalMealMemoryPayload>> exportSignatures() =>
      engine.personalMemory.signatures;

  void rememberMeal({
    required FoodItem food,
    required List<double> queryEmbedding,
    required double grams,
    required NutritionMacros macros,
  }) {
    engine.rememberMealLocally(
      food: food,
      queryEmbedding: queryEmbedding,
      grams: grams,
      macros: macros,
    );
  }

  void clearPersonalMemory() => engine.personalMemory.clear();
}
