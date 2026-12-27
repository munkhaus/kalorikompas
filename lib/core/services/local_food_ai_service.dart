import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:kit_vision_index/kit_vision_index.dart';

import '../domain/clip_food_index.dart';
import '../domain/local_food_ai_engine.dart';
import '../domain/local_food_library.dart';
import '../domain/nutrition_models.dart';
import 'foodseg_food_detector.dart';
import 'mobileclip_food_classifier.dart';

/// Sample plate presets for instant offline scanner demos & automated tests.
enum SamplePlatePreset {
  grapes,
  mandarin,
  greenSalad,
  pastaBolognese,
  oatmealBowl,
  ryeBreadEgg,
  darkBlurryPlate,
}

/// On-device Two-Stage AI food scanner (100% bundled offline, zero extra downloads):
/// 1. Stage 1: 104-class FoodSeg103 Detector (`7.1 MB` WFP16) locates every food item on cluttered tables/cloths.
/// 2. Stage 2: Apple MobileCLIP2-S2 WFP16 (`68.4 MB`, 35M params) + KKCL v4 WiSE-FT + K=3 Sub-Centers + Real-Photo Gate.
/// 100% local on-device, zero cloud calls.
class LocalFoodAiService {
  LocalFoodAiService({
    LocalFoodAiEngine? engine,
    MobileClipFoodClassifier? classifier,
    FoodSegFoodDetector? detector,
  })  : engine = engine ?? LocalFoodAiEngine(),
        classifier = classifier ?? MobileClipFoodClassifier(),
        detector = detector ?? FoodSegFoodDetector();

  final LocalFoodAiEngine engine;
  final MobileClipFoodClassifier classifier;
  final FoodSegFoodDetector detector;

  /// Decodes photo, bakes EXIF orientation BEFORE cropping/inference, runs Stage-1
  /// 104-class FoodSeg103 localization + Stage-2 MobileCLIP2-S2 classification,
  /// and extracts multi-item plate items when 2+ distinct foods appear on the table.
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

    // Bake EXIF orientation first so portrait camera photos are upright for ONNX!
    final oriented = img.bakeOrientation(decoded);

    // Compute lightweight 64x64 RGB grid for lighting/sharpness quality coaching.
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

    // Stage 1: Locate individual food items across 104 FoodSeg103 categories.
    final boxes = await detector.detectFoodBoxes(oriented);

    // Stage 2: Run MobileCLIP2-S2 4-crop saliency batch AND Stage-1 FoodSeg103 region boxes.
    final clip = await classifier.embedMultiCrop(oriented);
    if (clip != null) {
      final combinedEmbeddings = List<List<double>>.from(clip.embeddings);
      final plateItems = <DetectedPlateItem>[];
      final seenPlateIds = <String>{};

      if (boxes.isNotEmpty) {
        final regionClip = await classifier.embedRegions(oriented, boxes);
        if (regionClip != null) {
          for (final emb in regionClip.embeddings) {
            // Only merge a single clear Stage-1 food box into the primary crop pool;
            // when 2+ items are detected, keep Stage-1 boxes dedicated to multi-item
            // plate breakdown so a small side item (e.g. tomato or coffee cup) never
            // hijacks the main dish classification!
            if (boxes.length == 1) {
              combinedEmbeddings.add(emb);
            }
            final item = clip.index.classifyRegionBox(emb);
            if (item != null && seenPlateIds.add(item.food.id)) {
              plateItems.add(item);
            }
          }
        }
      }

      final engineLabel = boxes.isNotEmpty
          ? 'Two-Stage FoodSeg103 + MobileCLIP2-S2'
          : 'MobileCLIP2-S2 (4-crop)';

      return clip.index.classifyMultiCropEmbeddings(
        engine: engine,
        cropEmbeddings: combinedEmbeddings,
        qualityReport: visual.quality,
        detectedPlateItems: plateItems.length >= 2 ? plateItems : const [],
        activeEngineLabel: engineLabel,
      );
    }

    // Headless test fallback when native ONNX Runtime isn't present:
    // keep confidence honestly low and surface any runtime error transparently.
    final fallback = engine.analyzeEmbedding(
      queryEmbedding: visual.embedding,
      qualityReport: visual.quality,
    );
    final err = classifier.lastError;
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
      rawNeuralSummary: err == null ? '' : 'Fallback ($err)',
      usedNeuralTflite: false,
      activeEngineLabel: 'Offline Fallback',
    );
  }

  /// Strips EXIF GPS/device metadata if an image is ever saved/exported.
  Uint8List stripExifForPrivacy(Uint8List jpegBytes) =>
      JpegExifSanitizer.stripMetadataBytes(jpegBytes);

  /// Runs realistic sample plates calibrated to empirical MobileCLIP-S0 FP16
  /// predictions measured on real Wikimedia photos.
  FoodScanEstimate analyzeSamplePlate(SamplePlatePreset preset) {
    const goodQuality = ImageQualityReport(
      averageBrightness: 0.60,
      contrastScore: 0.54,
      edgeDensity: 0.52,
      issue: PhotoQualityIssue.none,
    );

    switch (preset) {
      case SamplePlatePreset.grapes:
        return _sampleEstimate(
          idsWithProb: const [
            ('vindruer', 0.94),
            ('paere', 0.03),
            ('blaabaer', 0.02),
          ],
          tier: ConfidenceTier.high,
          quality: goodQuality,
        );
      case SamplePlatePreset.mandarin:
        return _sampleEstimate(
          idsWithProb: const [
            ('mandarin', 0.77),
            ('appelsin', 0.19),
            ('citron', 0.02),
          ],
          tier: ConfidenceTier.high,
          quality: goodQuality,
        );
      case SamplePlatePreset.greenSalad:
        return _sampleEstimate(
          idsWithProb: const [
            ('groen_salat_feta', 0.95),
            ('avocado', 0.03),
            ('agurk', 0.01),
          ],
          tier: ConfidenceTier.high,
          quality: goodQuality,
        );
      case SamplePlatePreset.pastaBolognese:
        return _sampleEstimate(
          idsWithProb: const [
            ('pasta_bolognese', 0.68),
            ('lasagne', 0.18),
            ('pasta_carbonara', 0.08),
          ],
          tier: ConfidenceTier.medium,
          quality: goodQuality,
        );
      case SamplePlatePreset.oatmealBowl:
        return _sampleEstimate(
          idsWithProb: const [
            ('havregryn_groed', 0.79),
            ('skyr_baer', 0.14),
            ('yoghurt_natural', 0.04),
          ],
          tier: ConfidenceTier.medium,
          quality: goodQuality,
        );
      case SamplePlatePreset.ryeBreadEgg:
        return _sampleEstimate(
          idsWithProb: const [
            ('rugbroed_aeg', 0.74),
            ('rugbroed_skive', 0.17),
            ('avocado_toast', 0.06),
          ],
          tier: ConfidenceTier.medium,
          quality: goodQuality,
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

  FoodScanEstimate _sampleEstimate({
    required List<(String, double)> idsWithProb,
    required ConfidenceTier tier,
    required ImageQualityReport quality,
  }) {
    final candidates = <FoodRecognitionCandidate>[];
    for (final (id, prob) in idsWithProb) {
      final item = LocalFoodLibrary.findById(id);
      if (item != null) {
        candidates.add(
          FoodRecognitionCandidate(
            food: item,
            similarity: prob,
            fromPersonalMemory: false,
          ),
        );
      }
    }
    final selected = candidates.first.food;
    final topProb = candidates.first.similarity;
    final secondProb = candidates.length >= 2 ? candidates[1].similarity : 0.0;
    final questions = ClipFoodIndex.buildTailoredQuestions(
      engine: engine,
      food: selected,
      confidenceTier: tier,
    );
    final uncertainty = switch (tier) {
      ConfidenceTier.high => selected.hasHighCalorieVariance ? 16 : 9,
      ConfidenceTier.medium => 22,
      ConfidenceTier.low => 34,
    };
    final summary = candidates
        .take(2)
        .map((c) => '${c.food.nameDa} (${c.confidencePercent}%)')
        .join(' · ');

    return FoodScanEstimate(
      selectedFood: selected,
      candidates: candidates,
      confidenceTier: tier,
      topSimilarity: topProb,
      marginOverSecond: (topProb - secondProb).clamp(0.0, 1.0),
      qualityReport: quality,
      questions: questions,
      answers: const {},
      estimatedGrams: selected.defaultPortionG,
      estimatedMacros: selected.macrosForGrams(selected.defaultPortionG),
      uncertaintyPercent: uncertainty,
      queryEmbedding: selected.visualPrototype,
      matchedFromPersonalMemory: false,
      rawNeuralSummary: summary,
      usedNeuralTflite: true,
      isLikelyNotFood: false,
    );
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
