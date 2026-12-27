import 'dart:math' as math;
import 'dart:typed_data';

import 'package:kit_vision_index/kit_vision_index.dart';

import 'clip_food_index.dart';
import 'local_food_library.dart';
import 'nutrition_models.dart';

export 'nutrition_label_ocr_parser.dart';

/// 100% on-device local AI food recognition, MVIX vector matching,
/// PersonalVisualMemoryIndex learning, uncertainty calibration,
/// adaptive clarifying Q&A, and offline nutrition-label OCR parser.

enum ConfidenceTier {
  high,
  medium,
  low,
}

enum PhotoQualityIssue {
  none,
  tooDark,
  overexposed,
  lowContrastOrBlurry,
}

class ImageQualityReport {
  const ImageQualityReport({
    required this.averageBrightness,
    required this.contrastScore,
    required this.edgeDensity,
    required this.issue,
  });

  final double averageBrightness;
  final double contrastScore;
  final double edgeDensity;
  final PhotoQualityIssue issue;

  bool get hasWarning => issue != PhotoQualityIssue.none;
}

class FoodRecognitionCandidate {
  const FoodRecognitionCandidate({
    required this.food,
    required this.similarity,
    required this.fromPersonalMemory,
  });

  final FoodItem food;
  final double similarity;
  final bool fromPersonalMemory;

  int get confidencePercent => (similarity.clamp(0.0, 1.0) * 100).round();
}

class ClarifyingOption {
  const ClarifyingOption({
    required this.id,
    required this.labelDa,
    required this.labelEn,
    required this.hintDa,
    required this.hintEn,
    this.portionMultiplier = 1.0,
    this.deltaKcal = 0.0,
    this.deltaProteinG = 0.0,
    this.deltaCarbsG = 0.0,
    this.deltaFatG = 0.0,
  });

  final String id;
  final String labelDa;
  final String labelEn;
  final String hintDa;
  final String hintEn;
  final double portionMultiplier;
  final double deltaKcal;
  final double deltaProteinG;
  final double deltaCarbsG;
  final double deltaFatG;

  String localizedLabel(String lang) => lang == 'da' ? labelDa : labelEn;
  String localizedHint(String lang) => lang == 'da' ? hintDa : hintEn;
}

class ClarifyingQuestion {
  const ClarifyingQuestion({
    required this.id,
    required this.promptDa,
    required this.promptEn,
    required this.whyDa,
    required this.whyEn,
    required this.options,
    required this.uncertaintyReductionPct,
  });

  final String id;
  final String promptDa;
  final String promptEn;
  final String whyDa;
  final String whyEn;
  final List<ClarifyingOption> options;
  final int uncertaintyReductionPct;

  String localizedPrompt(String lang) => lang == 'da' ? promptDa : promptEn;
  String localizedWhy(String lang) => lang == 'da' ? whyDa : whyEn;
}

class FoodScanEstimate {
  const FoodScanEstimate({
    required this.selectedFood,
    required this.candidates,
    required this.confidenceTier,
    required this.topSimilarity,
    required this.marginOverSecond,
    required this.qualityReport,
    required this.questions,
    required this.answers,
    required this.estimatedGrams,
    required this.estimatedMacros,
    required this.uncertaintyPercent,
    required this.queryEmbedding,
    required this.matchedFromPersonalMemory,
    this.rawNeuralSummary = '',
    this.usedNeuralTflite = false,
    this.isLikelyNotFood = false,
    this.detectedPlateItems = const [],
    this.activeEngineLabel = '',
  });

  final FoodItem selectedFood;
  final List<FoodRecognitionCandidate> candidates;
  final ConfidenceTier confidenceTier;
  final double topSimilarity;
  final double marginOverSecond;
  final ImageQualityReport qualityReport;
  final List<ClarifyingQuestion> questions;
  final Map<String, String> answers;
  final double estimatedGrams;
  final NutritionMacros estimatedMacros;
  final int uncertaintyPercent;
  final List<double> queryEmbedding;
  final bool matchedFromPersonalMemory;
  final String rawNeuralSummary;
  final bool usedNeuralTflite;
  final bool isLikelyNotFood;
  final List<DetectedPlateItem> detectedPlateItems;
  final String activeEngineLabel;

  bool get needsGuidance =>
      confidenceTier != ConfidenceTier.high ||
      qualityReport.hasWarning ||
      isLikelyNotFood ||
      questions.isNotEmpty;

  int get estimatedKcal => estimatedMacros.kcal.round();
  int get uncertaintyHalfWidthKcal =>
      (estimatedMacros.kcal * (uncertaintyPercent / 100.0)).round().clamp(10, 600);
  int get minKcalRange => math.max(0, estimatedKcal - uncertaintyHalfWidthKcal);
  int get maxKcalRange => estimatedKcal + uncertaintyHalfWidthKcal;
}

/// Payload persisted in [PersonalVisualMemoryIndex] when a user teaches the app a dish.
class PersonalMealMemoryPayload {
  const PersonalMealMemoryPayload({
    required this.foodId,
    required this.customTitleDa,
    required this.customTitleEn,
    required this.grams,
    required this.macros,
  });

  final String foodId;
  final String customTitleDa;
  final String customTitleEn;
  final double grams;
  final NutritionMacros macros;

  Map<String, dynamic> toJson() => {
        'foodId': foodId,
        'customTitleDa': customTitleDa,
        'customTitleEn': customTitleEn,
        'grams': grams,
        'macros': macros.toJson(),
      };

  factory PersonalMealMemoryPayload.fromJson(Map<String, dynamic> json) {
    return PersonalMealMemoryPayload(
      foodId: (json['foodId'] as String?) ?? '',
      customTitleDa: (json['customTitleDa'] as String?) ?? '',
      customTitleEn: (json['customTitleEn'] as String?) ?? '',
      grams: (json['grams'] as num?)?.toDouble() ?? 100.0,
      macros: NutritionMacros.fromJson(
        (json['macros'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}

/// Pluggable on-device vision embedder interface.
/// Ships with [LocalPixelGridEmbedder] (100% pure Dart, zero native crashes)
/// and supports drop-in TFLite / DINOv3 neural adapters on mobile builds.
abstract interface class OnDeviceFoodEmbedder {
  int get embeddingDimension;
  ({List<double> embedding, ImageQualityReport quality}) extractFromRgbGrid({
    required Uint8List rgbBytes,
    required int width,
    required int height,
  });
}

/// Deterministic 16-D on-device visual color/texture/spatial descriptor extractor.
class LocalPixelGridEmbedder implements OnDeviceFoodEmbedder {
  const LocalPixelGridEmbedder();

  @override
  int get embeddingDimension => 16;

  @override
  ({List<double> embedding, ImageQualityReport quality}) extractFromRgbGrid({
    required Uint8List rgbBytes,
    required int width,
    required int height,
  }) {
    if (width <= 0 || height <= 0 || rgbBytes.length < width * height * 3) {
      return (
        embedding: List<double>.filled(16, 0.0),
        quality: const ImageQualityReport(
          averageBrightness: 0.0,
          contrastScore: 0.0,
          edgeDensity: 0.0,
          issue: PhotoQualityIssue.tooDark,
        ),
      );
    }

    var redSum = 0.0;
    var yellowSum = 0.0;
    var greenSum = 0.0;
    var brownSum = 0.0;
    var whiteSum = 0.0;
    var darkSum = 0.0;
    var warmthSum = 0.0;
    var satSum = 0.0;
    var brightSum = 0.0;
    var brightSqSum = 0.0;
    var edgeSum = 0.0;
    var centerEnergy = 0.0;
    var borderEnergy = 0.0;
    var glossSum = 0.0;
    var weightTotal = 0.0;
    final hueBuckets = List<int>.filled(8, 0);

    final cx = width / 2.0;
    final cy = height / 2.0;
    final maxDist = math.sqrt(cx * cx + cy * cy);

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final idx = (y * width + x) * 3;
        final r = rgbBytes[idx] / 255.0;
        final g = rgbBytes[idx + 1] / 255.0;
        final b = rgbBytes[idx + 2] / 255.0;

        final dx = x - cx;
        final dy = y - cy;
        final normDist = maxDist > 0 ? math.sqrt(dx * dx + dy * dy) / maxDist : 0.0;
        final centerWeight = normDist < 0.55 ? 1.5 : 0.75;
        weightTotal += centerWeight;

        final maxC = math.max(r, math.max(g, b));
        final minC = math.min(r, math.min(g, b));
        final delta = maxC - minC;
        final sat = maxC > 1e-6 ? delta / maxC : 0.0;
        final luma = 0.299 * r + 0.587 * g + 0.114 * b;

        brightSum += luma * centerWeight;
        brightSqSum += luma * luma * centerWeight;
        satSum += sat * centerWeight;
        warmthSum += ((r + 0.5 * g - b).clamp(0.0, 1.5) / 1.5) * centerWeight;

        if (r > 0.45 && r > g * 1.25 && r > b * 1.35) redSum += centerWeight;
        if (r > 0.50 && g > 0.42 && b < 0.40) yellowSum += centerWeight;
        if (g > 0.30 && g > r * 1.10 && g > b * 1.15) greenSum += centerWeight;
        if (r > 0.22 && r < 0.72 && g > 0.14 && g < 0.56 && b < 0.38 && r >= g && g >= b) {
          brownSum += centerWeight;
        }
        if (luma > 0.72 && sat < 0.24) whiteSum += centerWeight;
        if (luma < 0.24) darkSum += centerWeight;
        if (luma > 0.84 && sat < 0.20) glossSum += centerWeight;

        if (sat > 0.18) {
          var hue = 0.0;
          if (delta > 1e-5) {
            if (maxC == r) {
              hue = ((g - b) / delta) % 6.0;
            } else if (maxC == g) {
              hue = ((b - r) / delta) + 2.0;
            } else {
              hue = ((r - g) / delta) + 4.0;
            }
            hue = (hue / 6.0) % 1.0;
            if (hue < 0) hue += 1.0;
          }
          hueBuckets[(hue * 8).floor().clamp(0, 7)]++;
        }

        if (x + 1 < width && y + 1 < height) {
          final rIdx = (y * width + (x + 1)) * 3;
          final dIdx = ((y + 1) * width + x) * 3;
          final rLuma = (0.299 * rgbBytes[rIdx] +
                  0.587 * rgbBytes[rIdx + 1] +
                  0.114 * rgbBytes[rIdx + 2]) /
              255.0;
          final dLuma = (0.299 * rgbBytes[dIdx] +
                  0.587 * rgbBytes[dIdx + 1] +
                  0.114 * rgbBytes[dIdx + 2]) /
              255.0;
          final grad = (luma - rLuma).abs() + (luma - dLuma).abs();
          edgeSum += grad * centerWeight;
          if (normDist < 0.50) {
            centerEnergy += (sat + grad) * 0.5;
          } else {
            borderEnergy += (sat + grad) * 0.5;
          }
        }
      }
    }

    final safeW = weightTotal <= 0 ? 1.0 : weightTotal;
    final avgBright = (brightSum / safeW).clamp(0.0, 1.0);
    final variance = ((brightSqSum / safeW) - (avgBright * avgBright)).clamp(0.0, 1.0);
    final contrast = (math.sqrt(variance) * 2.5).clamp(0.0, 1.0);
    final edgeDensity = ((edgeSum / safeW) * 3.0).clamp(0.0, 1.0);
    final centerDom = (centerEnergy + borderEnergy) <= 1e-6
        ? 0.5
        : (centerEnergy / (centerEnergy + borderEnergy)).clamp(0.0, 1.0);

    final activeHueBuckets = hueBuckets.where((c) => c > (width * height * 0.02)).length;
    final colorDiversity = (activeHueBuckets / 6.0).clamp(0.0, 1.0);

    final redF = (redSum / safeW * 1.8).clamp(0.0, 1.0);
    final yellowF = (yellowSum / safeW * 1.8).clamp(0.0, 1.0);
    final greenF = (greenSum / safeW * 1.8).clamp(0.0, 1.0);
    final brownF = (brownSum / safeW * 1.8).clamp(0.0, 1.0);
    final whiteF = (whiteSum / safeW * 1.6).clamp(0.0, 1.0);
    final darkF = (darkSum / safeW * 1.8).clamp(0.0, 1.0);
    final redGreenRatio = (redF + greenF) <= 1e-5 ? 0.5 : (redF / (redF + greenF));
    final yellowBlueRatio = (yellowF + (1.0 - warmthSum / safeW)).clamp(0.0, 1.0);

    final rawVec = <double>[
      redF,
      yellowF,
      greenF,
      brownF,
      whiteF,
      darkF,
      (warmthSum / safeW).clamp(0.0, 1.0),
      (satSum / safeW).clamp(0.0, 1.0),
      avgBright,
      contrast,
      edgeDensity,
      centerDom,
      redGreenRatio,
      yellowBlueRatio,
      colorDiversity,
      (glossSum / safeW * 2.2).clamp(0.0, 1.0),
    ];

    final issue = avgBright < 0.14
        ? PhotoQualityIssue.tooDark
        : avgBright > 0.94 && contrast < 0.12
            ? PhotoQualityIssue.overexposed
            : (contrast < 0.09 && edgeDensity < 0.08)
                ? PhotoQualityIssue.lowContrastOrBlurry
                : PhotoQualityIssue.none;

    return (
      embedding: PersonalVisualMemoryIndex.normalize(rawVec),
      quality: ImageQualityReport(
        averageBrightness: avgBright,
        contrastScore: contrast,
        edgeDensity: edgeDensity,
        issue: issue,
      ),
    );
  }
}

class LocalFoodAiEngine {
  LocalFoodAiEngine({
    List<FoodItem>? catalog,
    PersonalVisualMemoryIndex<PersonalMealMemoryPayload>? personalMemory,
    OnDeviceFoodEmbedder? embedder,
  })  : _catalog = catalog ?? LocalFoodLibrary.items,
        personalMemory = personalMemory ?? PersonalVisualMemoryIndex<PersonalMealMemoryPayload>(),
        _embedder = embedder ?? const LocalPixelGridEmbedder() {
    _mvixIndex = _buildMvixIndex(_catalog);
  }

  final List<FoodItem> _catalog;
  final PersonalVisualMemoryIndex<PersonalMealMemoryPayload> personalMemory;
  final OnDeviceFoodEmbedder _embedder;
  late final ParsedMvixIndex _mvixIndex;

  int get catalogSize => _catalog.length;
  int get learnedMealCount => personalMemory.signatures.length;

  static Int8List _quantizeToInt8(List<double> raw) {
    final norm = PersonalVisualMemoryIndex.normalize(raw);
    final out = Int8List(norm.length);
    for (var i = 0; i < norm.length; i++) {
      out[i] = (norm[i] * 127.0).round().clamp(-127, 127);
    }
    return out;
  }

  static ParsedMvixIndex _buildMvixIndex(List<FoodItem> items) {
    const dim = 16;
    final visualItems = <VisualIndexItem>[];
    final flatEmb = Int8List(items.length * dim);
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      visualItems.add(
        VisualIndexItem(
          id: item.id,
          name: item.nameDa,
          code: item.per100g.kcal.round().toString(),
          groupCode: item.category.name,
          groupName: item.nameEn,
        ),
      );
      final q = _quantizeToInt8(item.visualPrototype);
      for (var d = 0; d < dim; d++) {
        flatEmb[i * dim + d] = d < q.length ? q[d] : 0;
      }
    }
    return ParsedMvixIndex(
      version: 2,
      dim: dim,
      backboneEpoch: 1,
      rawDim: dim,
      fullFrame: true,
      pcaMean: null,
      pcaProj: null,
      items: List<VisualIndexItem>.unmodifiable(visualItems),
      embeddings: flatEmb,
    );
  }

  FoodScanEstimate analyzeRgbGrid({
    required Uint8List rgbBytes,
    required int width,
    required int height,
  }) {
    final extracted = _embedder.extractFromRgbGrid(
      rgbBytes: rgbBytes,
      width: width,
      height: height,
    );
    return analyzeEmbedding(
      queryEmbedding: extracted.embedding,
      qualityReport: extracted.quality,
    );
  }

  FoodScanEstimate analyzeEmbedding({
    required List<double> queryEmbedding,
    ImageQualityReport? qualityReport,
  }) {
    final quality = qualityReport ??
        const ImageQualityReport(
          averageBrightness: 0.58,
          contrastScore: 0.45,
          edgeDensity: 0.42,
          issue: PhotoQualityIssue.none,
        );
    final normalizedQuery = PersonalVisualMemoryIndex.normalize(queryEmbedding);
    final candidates = <FoodRecognitionCandidate>[];
    final seenIds = <String>{};

    // 1. Check user's on-device PersonalVisualMemoryIndex first (EMA-sharpened dishes).
    final personalHits = personalMemory.match(
      normalizedQuery,
      limit: 2,
      minSimilarity: 0.78,
    );
    for (final hit in personalHits) {
      final base = LocalFoodLibrary.findById(hit.signature.payload.foodId);
      if (base != null && seenIds.add(base.id)) {
        candidates.add(
          FoodRecognitionCandidate(
            food: base,
            similarity: hit.similarity.clamp(0.0, 0.99),
            fromPersonalMemory: true,
          ),
        );
      }
    }

    // 2. Search bundled MVIX v2 binary prototype index via kit_vision_index.
    final qInt8 = _quantizeToInt8(normalizedQuery);
    final mvixMatches = MvixCodec.searchTopK(
      index: _mvixIndex,
      queryEmbedding: qInt8,
      topK: 6,
    );
    for (final m in mvixMatches) {
      final food = _catalog.where((f) => f.id == m.item.id).firstOrNull;
      if (food != null && seenIds.add(food.id)) {
        candidates.add(
          FoodRecognitionCandidate(
            food: food,
            similarity: m.score.clamp(0.0, 0.99),
            fromPersonalMemory: false,
          ),
        );
      }
    }

    candidates.sort((a, b) => b.similarity.compareTo(a.similarity));
    final topCandidates = candidates.take(3).toList();
    final selected = topCandidates.isNotEmpty ? topCandidates.first.food : _catalog.first;
    final topScore = topCandidates.isNotEmpty ? topCandidates.first.similarity : 0.0;
    final secondScore = topCandidates.length >= 2 ? topCandidates[1].similarity : 0.0;
    final margin = (topScore - secondScore).clamp(0.0, 1.0);
    final fromMemory = topCandidates.isNotEmpty && topCandidates.first.fromPersonalMemory;

    // 3. Calibrate confidence tier honestly.
    final ConfidenceTier tier;
    if (quality.hasWarning) {
      tier = ConfidenceTier.low;
    } else if ((topScore >= 0.82 && margin >= 0.06) || (fromMemory && topScore >= 0.86)) {
      tier = ConfidenceTier.high;
    } else if (topScore >= 0.62) {
      tier = ConfidenceTier.medium;
    } else {
      tier = ConfidenceTier.low;
    }

    final questions = buildQuestionsFor(
      food: selected,
      confidenceTier: tier,
    );

    final baseUncertainty = switch (tier) {
      ConfidenceTier.high => selected.hasHighCalorieVariance ? 18 : 10,
      ConfidenceTier.medium => 24,
      ConfidenceTier.low => 34,
    };

    return FoodScanEstimate(
      selectedFood: selected,
      candidates: topCandidates,
      confidenceTier: tier,
      topSimilarity: topScore,
      marginOverSecond: margin,
      qualityReport: quality,
      questions: questions,
      answers: const {},
      estimatedGrams: selected.defaultPortionG,
      estimatedMacros: selected.macrosForGrams(selected.defaultPortionG),
      uncertaintyPercent: baseUncertainty,
      queryEmbedding: normalizedQuery,
      matchedFromPersonalMemory: fromMemory,
    );
  }

  /// Switches the active food candidate (e.g. user picked candidate #2 or searched)
  /// and regenerates tailored clarifying questions.
  FoodScanEstimate selectCandidate(FoodScanEstimate current, FoodItem food) {
    final questions = buildQuestionsFor(
      food: food,
      confidenceTier: current.confidenceTier,
    );
    final baseUncertainty = food.hasHighCalorieVariance ? 20 : 10;
    return FoodScanEstimate(
      selectedFood: food,
      candidates: current.candidates,
      confidenceTier: ConfidenceTier.high,
      topSimilarity: current.topSimilarity,
      marginOverSecond: current.marginOverSecond,
      qualityReport: current.qualityReport,
      questions: questions,
      answers: const {},
      estimatedGrams: food.defaultPortionG,
      estimatedMacros: food.macrosForGrams(food.defaultPortionG),
      uncertaintyPercent: baseUncertainty,
      queryEmbedding: current.queryEmbedding,
      matchedFromPersonalMemory: current.matchedFromPersonalMemory,
      rawNeuralSummary: current.rawNeuralSummary,
      usedNeuralTflite: current.usedNeuralTflite,
      isLikelyNotFood: false,
      detectedPlateItems: current.detectedPlateItems,
      activeEngineLabel: current.activeEngineLabel,
    );
  }

  /// Live-updates portion grams (e.g., from the portion slider) while preserving
  /// any extra oil/sauce calories from answered clarifying questions.
  FoodScanEstimate updateGrams(FoodScanEstimate current, double grams) {
    final clampedGrams = grams.clamp(10.0, 2000.0);
    var extraKcal = 0.0;
    var extraP = 0.0;
    var extraC = 0.0;
    var extraF = 0.0;
    for (final q in current.questions) {
      final chosenId = current.answers[q.id];
      if (chosenId == null) continue;
      final opt = q.options.where((o) => o.id == chosenId).firstOrNull;
      if (opt == null) continue;
      extraKcal += opt.deltaKcal;
      extraP += opt.deltaProteinG;
      extraC += opt.deltaCarbsG;
      extraF += opt.deltaFatG;
    }
    final baseMacros = current.selectedFood.macrosForGrams(clampedGrams);
    final combined = NutritionMacros.sanitized(
      kcal: baseMacros.kcal + extraKcal,
      proteinG: baseMacros.proteinG + extraP,
      carbsG: baseMacros.carbsG + extraC,
      fatG: baseMacros.fatG + extraF,
      fiberG: baseMacros.fiberG,
    );
    return FoodScanEstimate(
      selectedFood: current.selectedFood,
      candidates: current.candidates,
      confidenceTier: current.confidenceTier,
      topSimilarity: current.topSimilarity,
      marginOverSecond: current.marginOverSecond,
      qualityReport: current.qualityReport,
      questions: current.questions,
      answers: current.answers,
      estimatedGrams: clampedGrams,
      estimatedMacros: combined,
      uncertaintyPercent: current.uncertaintyPercent,
      queryEmbedding: current.queryEmbedding,
      matchedFromPersonalMemory: current.matchedFromPersonalMemory,
      rawNeuralSummary: current.rawNeuralSummary,
      usedNeuralTflite: current.usedNeuralTflite,
      isLikelyNotFood: current.isLikelyNotFood,
      detectedPlateItems: current.detectedPlateItems,
      activeEngineLabel: current.activeEngineLabel,
    );
  }

  /// Applies a user's answer to a clarifying question, live-updating calories
  /// and narrowing the uncertainty band deterministically.
  FoodScanEstimate applyAnswer(
    FoodScanEstimate current, {
    required String questionId,
    required String optionId,
  }) {
    final updatedAnswers = Map<String, String>.from(current.answers)
      ..[questionId] = optionId;

    var portionFactor = 1.0;
    var extraKcal = 0.0;
    var extraP = 0.0;
    var extraC = 0.0;
    var extraF = 0.0;
    var reduction = 0;

    for (final q in current.questions) {
      final chosenId = updatedAnswers[q.id];
      if (chosenId == null) continue;
      final opt = q.options.where((o) => o.id == chosenId).firstOrNull;
      if (opt == null) continue;
      portionFactor *= opt.portionMultiplier;
      extraKcal += opt.deltaKcal;
      extraP += opt.deltaProteinG;
      extraC += opt.deltaCarbsG;
      extraF += opt.deltaFatG;
      reduction += q.uncertaintyReductionPct;
    }

    final newGrams =
        (current.selectedFood.defaultPortionG * portionFactor).clamp(10.0, 2000.0);
    final baseMacros = current.selectedFood.macrosForGrams(newGrams);
    final combined = NutritionMacros.sanitized(
      kcal: baseMacros.kcal + extraKcal,
      proteinG: baseMacros.proteinG + extraP,
      carbsG: baseMacros.carbsG + extraC,
      fatG: baseMacros.fatG + extraF,
      fiberG: baseMacros.fiberG,
    );

    final baseUncertainty = switch (current.confidenceTier) {
      ConfidenceTier.high => current.selectedFood.hasHighCalorieVariance ? 18 : 10,
      ConfidenceTier.medium => 24,
      ConfidenceTier.low => 34,
    };
    final narrowed = (baseUncertainty - reduction).clamp(6, 38);

    return FoodScanEstimate(
      selectedFood: current.selectedFood,
      candidates: current.candidates,
      confidenceTier: current.confidenceTier,
      topSimilarity: current.topSimilarity,
      marginOverSecond: current.marginOverSecond,
      qualityReport: current.qualityReport,
      questions: current.questions,
      answers: updatedAnswers,
      estimatedGrams: newGrams,
      estimatedMacros: combined,
      uncertaintyPercent: narrowed,
      queryEmbedding: current.queryEmbedding,
      matchedFromPersonalMemory: current.matchedFromPersonalMemory,
      rawNeuralSummary: current.rawNeuralSummary,
      usedNeuralTflite: current.usedNeuralTflite,
      isLikelyNotFood: current.isLikelyNotFood,
      detectedPlateItems: current.detectedPlateItems,
      activeEngineLabel: current.activeEngineLabel,
    );
  }

  /// Generates 1-3 crisp, tap-friendly clarifying questions for uncertain or
  /// high-variance meals so the Calorie Compass guides the user accurately.
  List<ClarifyingQuestion> buildQuestionsFor({
    required FoodItem food,
    required ConfidenceTier confidenceTier,
  }) {
    final questions = <ClarifyingQuestion>[];

    // Q1: Portion size (always valuable when uncertain or composite dish).
    if (confidenceTier != ConfidenceTier.high || food.hasHighCalorieVariance) {
      questions.add(
        ClarifyingQuestion(
          id: 'portion',
          promptDa: 'Hvor stor er portionen?',
          promptEn: 'How large is the portion?',
          whyDa: 'Portionsstørrelsen er den største årsag til kalorieusikkerhed.',
          whyEn: 'Portion size is the #1 driver of calorie variance.',
          uncertaintyReductionPct: 8,
          options: [
            ClarifyingOption(
              id: 'small',
              labelDa: 'Lille',
              labelEn: 'Small',
              hintDa: 'Ca. ${(food.defaultPortionG * 0.7).round()} g',
              hintEn: 'About ${(food.defaultPortionG * 0.7).round()} g',
              portionMultiplier: 0.7,
            ),
            ClarifyingOption(
              id: 'normal',
              labelDa: 'Normal',
              labelEn: 'Standard',
              hintDa: 'Ca. ${food.defaultPortionG.round()} g',
              hintEn: 'About ${food.defaultPortionG.round()} g',
              portionMultiplier: 1.0,
            ),
            ClarifyingOption(
              id: 'large',
              labelDa: 'Stor',
              labelEn: 'Large',
              hintDa: 'Ca. ${(food.defaultPortionG * 1.4).round()} g',
              hintEn: 'About ${(food.defaultPortionG * 1.4).round()} g',
              portionMultiplier: 1.4,
            ),
          ],
        ),
      );
    }

    // Q2: Profile-specific hidden-calorie question.
    switch (food.questionProfile) {
      case QuestionProfile.cookedDish:
        questions.add(
          const ClarifyingQuestion(
            id: 'prep_fat',
            promptDa: 'Hvordan er retten tilberedt?',
            promptEn: 'How was it cooked?',
            whyDa: 'Stegefedt og fløde kan nemt tilføje 80–180 kcal.',
            whyEn: 'Cooking oil, butter, or cream can add 80–180 kcal.',
            uncertaintyReductionPct: 6,
            options: [
              ClarifyingOption(
                id: 'lean',
                labelDa: 'Kogt / ovnbagt',
                labelEn: 'Boiled / baked',
                hintDa: '+0 kcal',
                hintEn: '+0 kcal',
              ),
              ClarifyingOption(
                id: 'oil',
                labelDa: 'Stegt i olie/smør',
                labelEn: 'Pan-fried in oil/butter',
                hintDa: '+85 kcal',
                hintEn: '+85 kcal',
                deltaKcal: 85,
                deltaFatG: 9.4,
              ),
              ClarifyingOption(
                id: 'creamy',
                labelDa: 'Flødesovs / paneret',
                labelEn: 'Creamy sauce / breaded',
                hintDa: '+165 kcal',
                hintEn: '+165 kcal',
                deltaKcal: 165,
                deltaCarbsG: 8.0,
                deltaFatG: 14.5,
              ),
            ],
          ),
        );
      case QuestionProfile.saladOrBowl:
        questions.add(
          const ClarifyingQuestion(
            id: 'dressing',
            promptDa: 'Hvilken dressing eller topping er der på?',
            promptEn: 'What dressing or topping is added?',
            whyDa: 'Dressing, nødder og ost ændrer kalorierne markant.',
            whyEn: 'Dressing, cheese, and nuts shift calories significantly.',
            uncertaintyReductionPct: 6,
            options: [
              ClarifyingOption(
                id: 'none',
                labelDa: 'Ingen / citron',
                labelEn: 'None / lemon',
                hintDa: '+0 kcal',
                hintEn: '+0 kcal',
              ),
              ClarifyingOption(
                id: 'vinaigrette',
                labelDa: 'Olie / vinaigrette',
                labelEn: 'Oil / vinaigrette',
                hintDa: '+90 kcal',
                hintEn: '+90 kcal',
                deltaKcal: 90,
                deltaFatG: 10.0,
              ),
              ClarifyingOption(
                id: 'creamy',
                labelDa: 'Cremet dressing / mayo',
                labelEn: 'Creamy dressing / mayo',
                hintDa: '+145 kcal',
                hintEn: '+145 kcal',
                deltaKcal: 145,
                deltaCarbsG: 3.0,
                deltaFatG: 14.8,
              ),
            ],
          ),
        );
      case QuestionProfile.sandwichOrBread:
        questions.add(
          const ClarifyingQuestion(
            id: 'spread',
            promptDa: 'Er der smør, mayo eller remoulade på?',
            promptEn: 'Is butter, mayo, or spread added?',
            whyDa: 'Pålægsspreads ligger typisk på 50–110 kcal pr. skive.',
            whyEn: 'Spreads typically add 50–110 kcal per slice.',
            uncertaintyReductionPct: 5,
            options: [
              ClarifyingOption(
                id: 'dry',
                labelDa: 'Nej / kun let skrabet',
                labelEn: 'None / very light',
                hintDa: '+0 kcal',
                hintEn: '+0 kcal',
              ),
              ClarifyingOption(
                id: 'butter',
                labelDa: 'Ja, smør',
                labelEn: 'Yes, butter',
                hintDa: '+55 kcal',
                hintEn: '+55 kcal',
                deltaKcal: 55,
                deltaFatG: 6.1,
              ),
              ClarifyingOption(
                id: 'mayo',
                labelDa: 'Ja, mayo / remoulade',
                labelEn: 'Yes, mayo / remoulade',
                hintDa: '+105 kcal',
                hintEn: '+105 kcal',
                deltaKcal: 105,
                deltaCarbsG: 3.0,
                deltaFatG: 10.3,
              ),
            ],
          ),
        );
      case QuestionProfile.beverage:
        questions.add(
          const ClarifyingQuestion(
            id: 'milk_sugar',
            promptDa: 'Mælketype eller sirup?',
            promptEn: 'Milk type or syrup?',
            whyDa: 'Havre-/sødmælk og sirup påvirker energiindholdet.',
            whyEn: 'Whole/oat milk and syrup change drink calories.',
            uncertaintyReductionPct: 5,
            options: [
              ClarifyingOption(
                id: 'skim',
                labelDa: 'Skummet / usødet',
                labelEn: 'Skim / unsweetened',
                hintDa: '+0 kcal',
                hintEn: '+0 kcal',
              ),
              ClarifyingOption(
                id: 'whole_oat',
                labelDa: 'Sødmælk / havredrik',
                labelEn: 'Whole / oat milk',
                hintDa: '+45 kcal',
                hintEn: '+45 kcal',
                deltaKcal: 45,
                deltaCarbsG: 4.5,
                deltaFatG: 3.0,
              ),
              ClarifyingOption(
                id: 'syrup',
                labelDa: 'Med sirup / sukker',
                labelEn: 'With syrup / sugar',
                hintDa: '+95 kcal',
                hintEn: '+95 kcal',
                deltaKcal: 95,
                deltaCarbsG: 23.5,
              ),
            ],
          ),
        );
      case QuestionProfile.dairyOrOats:
        questions.add(
          const ClarifyingQuestion(
            id: 'topping',
            promptDa: 'Er der topping på skålen?',
            promptEn: 'Any toppings added?',
            whyDa: 'Nødder, peanutbutter og honning er energitætte.',
            whyEn: 'Nuts, peanut butter, and honey are calorie-dense.',
            uncertaintyReductionPct: 6,
            options: [
              ClarifyingOption(
                id: 'plain',
                labelDa: 'Kun frugt / ingen',
                labelEn: 'Fruit only / plain',
                hintDa: '+0 kcal',
                hintEn: '+0 kcal',
              ),
              ClarifyingOption(
                id: 'honey',
                labelDa: 'Honning / sukker',
                labelEn: 'Honey / sugar',
                hintDa: '+65 kcal',
                hintEn: '+65 kcal',
                deltaKcal: 65,
                deltaCarbsG: 16.2,
              ),
              ClarifyingOption(
                id: 'nuts_pb',
                labelDa: 'Nødder / peanutbutter',
                labelEn: 'Nuts / peanut butter',
                hintDa: '+125 kcal',
                hintEn: '+125 kcal',
                deltaKcal: 125,
                deltaProteinG: 4.2,
                deltaCarbsG: 3.5,
                deltaFatG: 10.5,
              ),
            ],
          ),
        );
      case QuestionProfile.fruitOrSimple:
      case QuestionProfile.snackOrSweet:
        break;
    }

    return questions;
  }

  /// Stores or refines a personal dish prototype strictly on-device via
  /// [PersonalVisualMemoryIndex] (EMA sharpening, zero cloud calls).
  void rememberMealLocally({
    required FoodItem food,
    required List<double> queryEmbedding,
    required double grams,
    required NutritionMacros macros,
  }) {
    if (queryEmbedding.isEmpty) return;
    personalMemory.remember(
      id: food.id,
      label: food.nameDa,
      payload: PersonalMealMemoryPayload(
        foodId: food.id,
        customTitleDa: food.nameDa,
        customTitleEn: food.nameEn,
        grams: grams,
        macros: macros,
      ),
      rawEmbedding: queryEmbedding,
    );
  }
}
