import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:kit_vision_index/kit_vision_index.dart';

import '../domain/local_food_ai_engine.dart';
import '../domain/local_food_library.dart';
import '../domain/nutrition_models.dart';

/// Sample plate presets for instant on-device scanner demos & offline testing.
enum SamplePlatePreset {
  greenSalad,
  pastaBolognese,
  oatmealBowl,
  ryeBreadEgg,
  darkBlurryPlate,
}

/// On-device image decoding, EXIF metadata stripping, and local AI inference service.
/// Zero network calls, zero embedded API keys, 100% local on the phone.
class LocalFoodAiService {
  LocalFoodAiService({LocalFoodAiEngine? engine})
      : engine = engine ?? LocalFoodAiEngine();

  final LocalFoodAiEngine engine;

  /// Strips EXIF GPS/device metadata, resizes to a 64x64 RGB grid,
  /// and runs 100% on-device visual recognition + clarifying Q&A generation.
  FoodScanEstimate analyzeImageBytes(Uint8List rawBytes) {
    final sanitized = JpegExifSanitizer.stripMetadataBytes(rawBytes);
    final decoded = img.decodeImage(sanitized);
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

    final resized = img.copyResize(
      decoded,
      width: 64,
      height: 64,
      interpolation: img.Interpolation.linear,
    );

    final rgb = Uint8List(64 * 64 * 3);
    var offset = 0;
    for (var y = 0; y < 64; y++) {
      for (var x = 0; x < 64; x++) {
        final pixel = resized.getPixel(x, y);
        rgb[offset++] = pixel.r.toInt().clamp(0, 255);
        rgb[offset++] = pixel.g.toInt().clamp(0, 255);
        rgb[offset++] = pixel.b.toInt().clamp(0, 255);
      }
    }

    return engine.analyzeRgbGrid(rgbBytes: rgb, width: 64, height: 64);
  }

  /// Analyzes a realistic synthetic sample plate (or dark/blurry test image)
  /// directly through the real on-device AI pipeline.
  FoodScanEstimate analyzeSamplePlate(SamplePlatePreset preset) {
    switch (preset) {
      case SamplePlatePreset.greenSalad:
        final item = LocalFoodLibrary.findById('groen_salat_feta')!;
        return engine.analyzeEmbedding(
          queryEmbedding: _perturb(item.visualPrototype, 0.05),
          qualityReport: const ImageQualityReport(
            averageBrightness: 0.62,
            contrastScore: 0.56,
            edgeDensity: 0.64,
            issue: PhotoQualityIssue.none,
          ),
        );
      case SamplePlatePreset.pastaBolognese:
        final item = LocalFoodLibrary.findById('pasta_bolognese')!;
        return engine.analyzeEmbedding(
          queryEmbedding: _perturb(item.visualPrototype, 0.14),
          qualityReport: const ImageQualityReport(
            averageBrightness: 0.54,
            contrastScore: 0.48,
            edgeDensity: 0.52,
            issue: PhotoQualityIssue.none,
          ),
        );
      case SamplePlatePreset.oatmealBowl:
        final item = LocalFoodLibrary.findById('havregryn_groed')!;
        return engine.analyzeEmbedding(
          queryEmbedding: _perturb(item.visualPrototype, 0.08),
          qualityReport: const ImageQualityReport(
            averageBrightness: 0.72,
            contrastScore: 0.34,
            edgeDensity: 0.30,
            issue: PhotoQualityIssue.none,
          ),
        );
      case SamplePlatePreset.ryeBreadEgg:
        final item = LocalFoodLibrary.findById('rugbroed_aeg')!;
        return engine.analyzeEmbedding(
          queryEmbedding: _perturb(item.visualPrototype, 0.16),
          qualityReport: const ImageQualityReport(
            averageBrightness: 0.52,
            contrastScore: 0.44,
            edgeDensity: 0.46,
            issue: PhotoQualityIssue.none,
          ),
        );
      case SamplePlatePreset.darkBlurryPlate:
        // Build an actual dark, low-contrast 32x32 RGB image to test the real pixel extractor!
        final darkRgb = Uint8List(32 * 32 * 3);
        for (var i = 0; i < darkRgb.length; i += 3) {
          darkRgb[i] = 24;
          darkRgb[i + 1] = 20;
          darkRgb[i + 2] = 18;
        }
        return engine.analyzeRgbGrid(rgbBytes: darkRgb, width: 32, height: 32);
    }
  }

  List<double> _perturb(List<double> base, double noiseAmp) {
    final rng = math.Random(42);
    return [
      for (final v in base)
        (v + (rng.nextDouble() * 2 - 1) * noiseAmp).clamp(0.0, 1.0),
    ];
  }

  /// Rehydrates persisted personal meal signatures into the on-device index.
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
