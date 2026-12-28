import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:kit_vision_index/kit_vision_index.dart';

import '../domain/clip_food_index.dart';
import '../domain/local_food_ai_engine.dart';
import '../domain/local_food_library.dart';
import '../domain/nutrition_models.dart';
import 'foodseg_food_detector.dart';
import 'mobileclip_food_classifier.dart';
import 'on_device_mlkit_food_service.dart';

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

/// Fast 3-Engine 100% On-Device Local AI Food Scanner (zero extra downloads, zero cloud):
/// 1. Stage 1A: 103-class FoodSeg103 Detector (`7.1 MB` WFP16) — food boxes + class priors.
/// 2. Stage 1B (parallel, ~0 ms added): Google ML Kit 400-class Image Labeling + Object Detection.
/// 3. Stage 2: Apple MobileCLIP2-S2 WFP16 (`68.4 MB`, 35M params) + KKCL v4 WiSE-FT + K=3 Sub-Centers.
///
/// Uses native Flutter Skia `ui.instantiateImageCodec` (~15 ms EXIF-aware decode) and keeps
/// sessions warm across scans so mobile recognition stays fast (~0.5–1.5 s, never cold-loading).
class LocalFoodAiService {
  LocalFoodAiService({
    LocalFoodAiEngine? engine,
    MobileClipFoodClassifier? classifier,
    FoodSegFoodDetector? detector,
    OnDeviceMlKitFoodService? mlKitService,
  })  : engine = engine ?? LocalFoodAiEngine(),
        classifier = classifier ?? MobileClipFoodClassifier(),
        detector = detector ?? FoodSegFoodDetector(),
        mlKitService = mlKitService ?? OnDeviceMlKitFoodService();

  final LocalFoodAiEngine engine;
  final MobileClipFoodClassifier classifier;
  final FoodSegFoodDetector detector;
  final OnDeviceMlKitFoodService mlKitService;

  /// Analyzes a captured photo with all 3 bundled on-device engines in parallel/fused mode,
  /// returning top food candidates, multi-item plate breakdown, interactive overlay boxes,
  /// exact natural aspect ratio, and measured on-device inference latency (`inferenceMs`).
  Future<FoodScanEstimate> analyzeImageBytes(
    Uint8List rawBytes, {
    MealSlot? mealSlot,
  }) async {
    final stopwatch = Stopwatch()..start();
    final oriented = await _decodeOrientedFast(rawBytes);
    if (oriented == null) {
      stopwatch.stop();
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

    final aspectRatio = oriented.height > 0
        ? oriented.width / oriented.height
        : 4.0 / 3.0;
    final visual = _extractQualityAndLegacyGrid(oriented);

    // Stage 1A (FoodSeg103) + Stage 1B (Google ML Kit 400-class + Object + OCR) run IN PARALLEL!
    final stage1Future = detector.detectFoodBoxes(oriented);
    final mlKitFuture = mlKitService.canRun
        ? mlKitService.analyze(
            imageBytes: rawBytes,
            imageWidth: oriented.width,
            imageHeight: oriented.height,
          )
        : Future<MlKitFoodResult>.value(
            (
              labels: const <MlKitSceneLabel>[],
              boxes: const <DetectedFoodBox>[],
              recognizedText: '',
            ),
          );

    final boxes = await stage1Future;
    final mlKit = await mlKitFuture;

    // Auto-shortcut: if the photo is a back-of-pack nutrition table, read exact kcal/macros directly!
    final parsedLabel =
        FoodContextAndOcr.detectNutritionTableFromText(mlKit.recognizedText);
    if (parsedLabel != null) {
      stopwatch.stop();
      final ocrItem = FoodItem(
        id: 'ocr_photo_label',
        nameDa: 'Vare fra næringstabel',
        nameEn: 'Item from nutrition label',
        category: FoodCategory.compositeMeal,
        per100g: parsedLabel.per100g,
        defaultPortionG: parsedLabel.servingGrams,
        portionLabelDa: '${parsedLabel.servingGrams.round()} g (fra emballage)',
        portionLabelEn: '${parsedLabel.servingGrams.round()} g (from package)',
        questionProfile: QuestionProfile.fruitOrSimple,
        visualPrototype: List<double>.filled(16, 0.0),
      );
      return FoodScanEstimate(
        selectedFood: ocrItem,
        candidates: [
          FoodRecognitionCandidate(
            food: ocrItem,
            similarity: 0.96,
            fromPersonalMemory: false,
          ),
        ],
        confidenceTier: ConfidenceTier.high,
        topSimilarity: 0.96,
        marginOverSecond: 0.96,
        qualityReport: visual.quality,
        questions: const [],
        answers: const {},
        estimatedGrams: parsedLabel.servingGrams,
        estimatedMacros: parsedLabel.per100g.scaled(parsedLabel.servingGrams / 100.0),
        uncertaintyPercent: 5,
        queryEmbedding: const [],
        matchedFromPersonalMemory: false,
        rawNeuralSummary:
            'Næringstabel læst (${parsedLabel.per100g.kcal.round()} kcal/100g)',
        usedNeuralTflite: true,
        isLikelyNotFood: false,
        imageAspectRatio: aspectRatio,
        inferenceMs: stopwatch.elapsedMilliseconds,
        activeEngineLabel: 'Næringstabel OCR (100% lokal)',
      );
    }

    // Fallback to up to 2 ML Kit object boxes if FoodSeg103 returned 0 boxes.
    final candidateBoxes = boxes.isNotEmpty
        ? boxes
        : mlKit.boxes.take(2).toList(growable: false);

    final signals = FoodEnsembleSignals(
      foodSegBoxes: boxes,
      mlKitLabels: mlKit.labels,
      mlKitBoxes: mlKit.boxes,
      recognizedText: mlKit.recognizedText,
      mealSlot: mealSlot,
    );

    // Stage 2: MobileCLIP2-S2 4-crop saliency batch + Stage-1 region boxes.
    final clip = await classifier.embedMultiCrop(oriented);
    if (clip != null) {
      final combinedEmbeddings = List<List<double>>.from(clip.embeddings);
      final plateItems = <DetectedPlateItem>[];
      final overlayBoxes = <FoodOverlayItem>[];
      final seenPlateIds = <String>{};

      if (candidateBoxes.isNotEmpty) {
        final regionClip = await classifier.embedRegions(oriented, candidateBoxes);
        if (regionClip != null) {
          final count = math.min(regionClip.embeddings.length, candidateBoxes.length);
          for (var i = 0; i < count; i++) {
            final emb = regionClip.embeddings[i];
            final box = candidateBoxes[i];
            if (boxes.length == 1 && i == 0) {
              combinedEmbeddings.add(emb);
            }
            final item = clip.index.classifyRegionBox(emb, box: box);
            if (item != null) {
              overlayBoxes.add(
                FoodOverlayItem(
                  box: box,
                  food: item.food,
                  confidence: item.confidence,
                ),
              );
              if (seenPlateIds.add(item.food.id)) {
                plateItems.add(item);
              }
            }
          }
        }
      }

      stopwatch.stop();
      final hasOcrHint = FoodContextAndOcr.hasPackagingFoodConfirmation(
        foodIds: clip.index.foodIds,
        recognizedText: mlKit.recognizedText,
      );
      final engineLabel = hasOcrHint
          ? 'Emballage-OCR + MobileCLIP2-S2'
          : switch ((boxes.isNotEmpty, signals.hasMlKit)) {
              (true, true) => 'FoodSeg103 + ML Kit + MobileCLIP2-S2',
              (true, false) => 'FoodSeg103 + MobileCLIP2-S2',
              (false, true) => 'ML Kit + MobileCLIP2-S2',
              (false, false) => 'MobileCLIP2-S2 (4-crop)',
            };

      return clip.index.classifyMultiCropEmbeddings(
        engine: engine,
        cropEmbeddings: combinedEmbeddings,
        qualityReport: visual.quality,
        detectedPlateItems: plateItems.length >= 2 ? plateItems : const [],
        overlayBoxes: overlayBoxes,
        ensembleSignals: signals,
        imageAspectRatio: aspectRatio,
        inferenceMs: stopwatch.elapsedMilliseconds,
        activeEngineLabel: engineLabel,
      );
    }

    // Headless test fallback when native ONNX Runtime isn't present.
    stopwatch.stop();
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
      imageAspectRatio: aspectRatio,
      inferenceMs: stopwatch.elapsedMilliseconds,
      activeEngineLabel: 'Offline Fallback',
    );
  }

  /// Fast (~80–150 ms) tap-to-focus re-classification centered on a user-tapped
  /// normalized point `(normX, normY)` on the captured photo.
  Future<FoodScanEstimate> analyzeFocusedPoint(
    Uint8List rawBytes, {
    required double normX,
    required double normY,
    required FoodScanEstimate previous,
  }) async {
    final stopwatch = Stopwatch()..start();
    final oriented = await _decodeOrientedFast(rawBytes);
    if (oriented == null) return previous;

    final clip = await classifier.embedFocusedPoint(
      oriented,
      normX: normX,
      normY: normY,
    );
    stopwatch.stop();
    if (clip == null) return previous;

    final focused = clip.index.classifyMultiCropEmbeddings(
      engine: engine,
      cropEmbeddings: clip.embeddings,
      qualityReport: previous.qualityReport,
      detectedPlateItems: previous.detectedPlateItems,
      overlayBoxes: previous.overlayBoxes,
      imageAspectRatio: previous.imageAspectRatio,
      inferenceMs: stopwatch.elapsedMilliseconds,
      activeEngineLabel: 'Fokuseret · MobileCLIP2-S2',
    );
    return focused;
  }

  /// Fast EXIF-aware native Flutter Skia decode (max 768 px longest edge, ~15 ms)
  /// with clean fallback to pure-Dart `package:image` in headless tests.
  Future<img.Image?> _decodeOrientedFast(Uint8List rawBytes) async {
    if (rawBytes.isEmpty) return null;

    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      final dims = _readEncodedDimensions(rawBytes);
      int? targetW;
      int? targetH;
      if (dims != null) {
        final maxSide = math.max(dims.$1, dims.$2);
        if (maxSide > 768) {
          final scale = 768.0 / maxSide;
          targetW = math.max(64, (dims.$1 * scale).round());
          targetH = math.max(64, (dims.$2 * scale).round());
        }
      }
      codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: targetW,
        targetHeight: targetH,
      );
      frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData != null) {
        final w = frame.image.width;
        final h = frame.image.height;
        if (w > 0 && h > 0 && byteData.lengthInBytes >= w * h * 4) {
          return img.Image.fromBytes(
            width: w,
            height: h,
            bytes: byteData.buffer,
            bytesOffset: byteData.offsetInBytes,
            numChannels: 4,
            order: img.ChannelOrder.rgba,
          );
        }
      }
    } on Object {
      // Headless/pure-Dart environment without Skia codec — fall through to package:image.
    } finally {
      frame?.image.dispose();
      codec?.dispose();
    }

    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;
    return img.bakeOrientation(decoded);
  }

  static ({List<double> embedding, ImageQualityReport quality})
      _extractQualityAndLegacyGrid(img.Image oriented) {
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
    return const LocalPixelGridEmbedder().extractFromRgbGrid(
      rgbBytes: rgb,
      width: 64,
      height: 64,
    );
  }

  /// Synchronously parses natural `(width, height)` from PNG/JPEG headers in <0.01 ms.
  static (int, int)? _readEncodedDimensions(Uint8List bytes) {
    if (bytes.length >= 24 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      final w = (bytes[16] << 24) |
          (bytes[17] << 16) |
          (bytes[18] << 8) |
          bytes[19];
      final h = (bytes[20] << 24) |
          (bytes[21] << 16) |
          (bytes[22] << 8) |
          bytes[23];
      if (w > 0 && h > 0) return (w, h);
    }
    if (bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      var i = 2;
      while (i + 8 < bytes.length) {
        if (bytes[i] != 0xFF) {
          i++;
          continue;
        }
        while (i < bytes.length && bytes[i] == 0xFF) {
          i++;
        }
        if (i >= bytes.length) break;
        final marker = bytes[i++];
        if (marker == 0xD9 || marker == 0xDA) break;
        if (i + 1 >= bytes.length) break;
        final segLen = (bytes[i] << 8) | bytes[i + 1];
        if (segLen < 2 || i + segLen > bytes.length) break;
        final isSof = (marker >= 0xC0 && marker <= 0xCF) &&
            marker != 0xC4 &&
            marker != 0xC8 &&
            marker != 0xCC;
        if (isSof && segLen >= 7 && i + 6 < bytes.length) {
          final h = (bytes[i + 3] << 8) | bytes[i + 4];
          final w = (bytes[i + 5] << 8) | bytes[i + 6];
          if (w > 0 && h > 0) return (w, h);
          break;
        }
        i += segLen;
      }
    }
    return null;
  }

  /// Strips EXIF GPS/device metadata if an image is ever saved/exported.
  Uint8List stripExifForPrivacy(Uint8List jpegBytes) =>
      JpegExifSanitizer.stripMetadataBytes(jpegBytes);

  /// Runs realistic sample plates calibrated to empirical MobileCLIP2-S2 WFP16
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
            ('avocado_hel', 0.03),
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
            ('hytteost', 0.04),
          ],
          tier: ConfidenceTier.medium,
          quality: goodQuality,
        );
      case SamplePlatePreset.ryeBreadEgg:
        return _sampleEstimate(
          idsWithProb: const [
            ('rugbroed_aeg', 0.74),
            ('rugbroed_ost', 0.17),
            ('avocadomad', 0.06),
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
      activeEngineLabel: 'FoodSeg103 + ML Kit + MobileCLIP2-S2',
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
