import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:kit_vision_index/kit_vision_index.dart';

import 'local_food_ai_engine.dart';
import 'local_food_library.dart';
import 'nutrition_models.dart';

/// Pure-Dart MobileCLIP2-S0 Dual-Layer Hybrid Visual+Text food index parser &
/// multi-crop / multi-region classifier (KKCL v3).
///
/// Binary layout (`assets/models/food_clip_index.bin`, version 3):
/// - Bytes 0..3: ASCII magic `"KKCL"`
/// - Bytes 4..23: 5 x uint32 little-endian: `[version=3, foodCount, notFoodCount, dim, metaLen]`
/// - Bytes 24..24+metaLen: UTF-8 JSON object `{"ids":[...], "visWeight":0.28, "visThreshold":0.30}`
/// - Next `foodCount * dim * 4` bytes: `debiasedTextEmbeddings` (mean-centered text, L2-norm)
/// - Next `foodCount * dim * 4` bytes: `rawTextEmbeddings` (un-centered text, L2-norm)
/// - Next `foodCount * dim * 4` bytes: `trainedVisualEmbeddings` (FoodSeg103 + Food-101 real photo centroids, mean-centered, L2-norm or zeros)
/// - Next `notFoodCount * dim * 4` bytes: `notFoodEmbeddings` (7 distinct non-food anchors)
class ClipFoodIndex {
  const ClipFoodIndex({
    required this.version,
    required this.foodCount,
    required this.notFoodCount,
    required this.dim,
    required this.foodIds,
    required this.visWeight,
    required this.visThreshold,
    required this.debiasedTextEmbeddings,
    required this.rawTextEmbeddings,
    required this.trainedVisualEmbeddings,
    required this.notFoodEmbeddings,
  });

  static const double softmaxTemperature = 28.0;

  final int version;
  final int foodCount;
  final int notFoodCount;
  final int dim;
  final List<String> foodIds;
  final double visWeight;
  final double visThreshold;
  final Float32List debiasedTextEmbeddings;
  final Float32List rawTextEmbeddings;
  final Float32List trainedVisualEmbeddings;
  final Float32List notFoodEmbeddings;

  factory ClipFoodIndex.parse(Uint8List bytes) {
    if (bytes.length < 24) {
      throw const FormatException('ClipFoodIndex buffer too short (<24 bytes).');
    }
    if (bytes[0] != 0x4B || // K
        bytes[1] != 0x4B || // K
        bytes[2] != 0x43 || // C
        bytes[3] != 0x4C) { // L
      throw const FormatException('Invalid ClipFoodIndex magic header (expected KKCL).');
    }

    final header = ByteData.sublistView(bytes, 4, 24);
    final version = header.getUint32(0, Endian.little);
    if (version != 3) {
      throw FormatException('Unsupported ClipFoodIndex version: $version (expected 3).');
    }
    final foodCount = header.getUint32(4, Endian.little);
    final notFoodCount = header.getUint32(8, Endian.little);
    final dim = header.getUint32(12, Endian.little);
    final metaLen = header.getUint32(16, Endian.little);

    const metaStart = 24;
    final metaEnd = metaStart + metaLen;
    final foodFloats = foodCount * dim;
    final notFoodFloats = notFoodCount * dim;
    final totalFloatBytes = (foodFloats * 3 + notFoodFloats) * 4;
    final expectedTotal = metaEnd + totalFloatBytes;
    if (bytes.length < expectedTotal) {
      throw FormatException(
        'ClipFoodIndex v3 truncated: got ${bytes.length} bytes, expected $expectedTotal.',
      );
    }

    final rawJson = utf8.decode(bytes.sublist(metaStart, metaEnd));
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ClipFoodIndex v3 metadata must be a JSON object.');
    }
    final idsRaw = decoded['ids'];
    if (idsRaw is! List || idsRaw.length != foodCount) {
      throw const FormatException('ClipFoodIndex foodIds metadata does not match foodCount.');
    }
    final foodIds = List<String>.unmodifiable(idsRaw.map((e) => e.toString()));
    final visWeight = (decoded['visWeight'] as num?)?.toDouble() ?? 0.28;
    final visThreshold = (decoded['visThreshold'] as num?)?.toDouble() ?? 0.30;

    final dataView = ByteData.sublistView(bytes, metaEnd, expectedTotal);
    var byteOffset = 0;

    Float32List readMatrix(int countFloats) {
      final out = Float32List(countFloats);
      for (var i = 0; i < countFloats; i++) {
        out[i] = dataView.getFloat32(byteOffset, Endian.little);
        byteOffset += 4;
      }
      return out;
    }

    final debText = readMatrix(foodFloats);
    final rawText = readMatrix(foodFloats);
    final visDeb = readMatrix(foodFloats);
    final notFood = readMatrix(notFoodFloats);

    return ClipFoodIndex(
      version: version,
      foodCount: foodCount,
      notFoodCount: notFoodCount,
      dim: dim,
      foodIds: foodIds,
      visWeight: visWeight,
      visThreshold: visThreshold,
      debiasedTextEmbeddings: debText,
      rawTextEmbeddings: rawText,
      trainedVisualEmbeddings: visDeb,
      notFoodEmbeddings: notFood,
    );
  }

  /// Convenience single-embedding wrapper around [classifyMultiCropEmbeddings].
  FoodScanEstimate classifyEmbedding({
    required LocalFoodAiEngine engine,
    required List<double> imageEmbedding,
    required ImageQualityReport qualityReport,
    String activeEngineLabel = 'MobileCLIP2-S0',
  }) {
    return classifyMultiCropEmbeddings(
      engine: engine,
      cropEmbeddings: [imageEmbedding],
      qualityReport: qualityReport,
      activeEngineLabel: activeEngineLabel,
    );
  }

  /// Classifies a single detected Stage-1 bounding-box embedding into a [DetectedPlateItem].
  /// Returns `null` if the region looks like non-food (empty table, cloth, hand, etc.).
  DetectedPlateItem? classifyRegionBox(List<double> rawEmbedding) {
    if (rawEmbedding.length != dim || foodCount == 0) return null;
    final emb = PersonalVisualMemoryIndex.normalize(rawEmbedding);

    var bestIdx = 0;
    var bestScore = -10.0;
    var bestRawFood = -10.0;
    final scores = List<double>.filled(foodCount, -10.0);

    for (var f = 0; f < foodCount; f++) {
      final offset = f * dim;
      var dotDeb = 0.0;
      var dotRaw = 0.0;
      var dotVis = 0.0;
      for (var d = 0; d < dim; d++) {
        final v = emb[d];
        dotDeb += v * debiasedTextEmbeddings[offset + d];
        dotRaw += v * rawTextEmbeddings[offset + d];
        dotVis += v * trainedVisualEmbeddings[offset + d];
      }
      final visBonus = dotVis > visThreshold ? visWeight * (dotVis - visThreshold) : 0.0;
      final combined = dotDeb + visBonus;
      scores[f] = combined;
      if (combined > bestScore) {
        bestScore = combined;
        bestIdx = f;
      }
      if (dotRaw > bestRawFood) bestRawFood = dotRaw;
    }

    var nfMax = -10.0;
    for (var n = 0; n < notFoodCount; n++) {
      final offset = n * dim;
      var dot = 0.0;
      for (var d = 0; d < dim; d++) {
        dot += emb[d] * notFoodEmbeddings[offset + d];
      }
      if (dot > nfMax) nfMax = dot;
    }
    if (nfMax > bestRawFood + 0.005 || bestRawFood < 0.145) return null;

    final item = LocalFoodLibrary.findById(foodIds[bestIdx]);
    if (item == null) return null;

    var sumExp = 0.0;
    for (var f = 0; f < foodCount; f++) {
      sumExp += math.exp((scores[f] - bestScore) * softmaxTemperature);
    }
    final prob = sumExp > 0 ? (1.0 / sumExp).clamp(0.05, 0.99) : 0.5;
    return DetectedPlateItem(
      food: item,
      grams: item.defaultPortionG,
      confidence: prob,
      selected: true,
    );
  }

  /// Classifies 1..N multi-scale + foreground-saliency + detector-box MobileCLIP2 embeddings.
  FoodScanEstimate classifyMultiCropEmbeddings({
    required LocalFoodAiEngine engine,
    required List<List<double>> cropEmbeddings,
    required ImageQualityReport qualityReport,
    List<DetectedPlateItem> detectedPlateItems = const [],
    String activeEngineLabel = 'MobileCLIP2-S0',
  }) {
    final validCrops = cropEmbeddings
        .where((e) => e.length == dim)
        .map(PersonalVisualMemoryIndex.normalize)
        .toList();
    if (validCrops.isEmpty || foodCount == 0) {
      return engine.analyzeEmbedding(
        queryEmbedding: List<double>.filled(16, 0.0),
        qualityReport: qualityReport,
      );
    }

    // 1. Dual-layer modality-aligned scoring across all crops (max over crops).
    final fusedMax = List<double>.filled(foodCount, -10.0);
    final cropRawMax = List<double>.filled(validCrops.length, -10.0);
    var globalRawFoodMax = -10.0;

    for (var c = 0; c < validCrops.length; c++) {
      final emb = validCrops[c];
      for (var f = 0; f < foodCount; f++) {
        final offset = f * dim;
        var dotDeb = 0.0;
        var dotRaw = 0.0;
        var dotVis = 0.0;
        for (var d = 0; d < dim; d++) {
          final v = emb[d];
          dotDeb += v * debiasedTextEmbeddings[offset + d];
          dotRaw += v * rawTextEmbeddings[offset + d];
          dotVis += v * trainedVisualEmbeddings[offset + d];
        }
        final visBonus =
            dotVis > visThreshold ? visWeight * (dotVis - visThreshold) : 0.0;
        final combined = dotDeb + visBonus;
        if (combined > fusedMax[f]) fusedMax[f] = combined;
        if (dotRaw > cropRawMax[c]) cropRawMax[c] = dotRaw;
        if (dotRaw > globalRawFoodMax) globalRawFoodMax = dotRaw;
      }
    }

    // Focus crop = best among zoomed/saliency/detector crops (indices 1..N-1) if present.
    var focusIdx = 0;
    if (validCrops.length > 1) {
      focusIdx = 1;
      for (var c = 2; c < validCrops.length; c++) {
        if (cropRawMax[c] > cropRawMax[focusIdx]) focusIdx = c;
      }
    }
    final focusEmb = validCrops[focusIdx];
    final rawFocusFood = cropRawMax[focusIdx];

    // 2. Non-food rejection on focus crop against 7 separate non-food anchors.
    var notFoodFocusMax = -10.0;
    for (var n = 0; n < notFoodCount; n++) {
      final offset = n * dim;
      var dot = 0.0;
      for (var d = 0; d < dim; d++) {
        dot += focusEmb[d] * notFoodEmbeddings[offset + d];
      }
      if (dot > notFoodFocusMax) notFoodFocusMax = dot;
    }

    final isLikelyNotFood =
        (notFoodFocusMax > rawFocusFood + 0.005) || (globalRawFoodMax < 0.140);

    // 3. Rank all 128 foods + calibrated softmax.
    final rankedIndices = List<int>.generate(foodCount, (i) => i)
      ..sort((a, b) => fusedMax[b].compareTo(fusedMax[a]));

    final topScore = fusedMax[rankedIndices.first];
    var sumExp = 0.0;
    final expWeights = List<double>.filled(foodCount, 0.0);
    for (var i = 0; i < foodCount; i++) {
      final w = math.exp((fusedMax[i] - topScore) * softmaxTemperature);
      expWeights[i] = w;
      sumExp += w;
    }

    // 4. Check user's 512-D PersonalVisualMemoryIndex using the tight focus crop.
    final candidates = <FoodRecognitionCandidate>[];
    final seenIds = <String>{};
    var matchedFromPersonalMemory = false;
    var topPersonalSim = 0.0;

    if (!isLikelyNotFood) {
      final personalHits = engine.personalMemory.match(
        focusEmb,
        limit: 2,
        minSimilarity: 0.85,
      );
      for (final hit in personalHits) {
        if (hit.signature.embedding.length != dim) continue;
        final item = LocalFoodLibrary.findById(hit.signature.payload.foodId);
        if (item != null && seenIds.add(item.id)) {
          if (candidates.isEmpty) {
            matchedFromPersonalMemory = true;
            topPersonalSim = hit.similarity;
          }
          candidates.add(
            FoodRecognitionCandidate(
              food: item,
              similarity: hit.similarity.clamp(0.0, 0.99),
              fromPersonalMemory: true,
            ),
          );
        }
      }
    }

    // 5. Fill top-3 MobileCLIP2 candidates.
    for (final idx in rankedIndices) {
      if (candidates.length >= 3) break;
      final fid = foodIds[idx];
      final item = LocalFoodLibrary.findById(fid);
      if (item != null && seenIds.add(item.id)) {
        final prob = sumExp > 0 ? expWeights[idx] / sumExp : 0.0;
        candidates.add(
          FoodRecognitionCandidate(
            food: item,
            similarity: prob.clamp(0.01, 0.99),
            fromPersonalMemory: false,
          ),
        );
      }
    }

    final selected = candidates.isNotEmpty
        ? candidates.first.food
        : LocalFoodLibrary.items.first;
    final topProb = candidates.isNotEmpty ? candidates.first.similarity : 0.0;
    final secondProb = candidates.length >= 2 ? candidates[1].similarity : 0.0;
    final margin = (topProb - secondProb).clamp(0.0, 1.0);

    final ConfidenceTier tier;
    if (isLikelyNotFood || qualityReport.hasWarning) {
      tier = ConfidenceTier.low;
    } else if ((matchedFromPersonalMemory && topPersonalSim >= 0.85) ||
        (topScore >= 0.24 && topProb >= 0.45)) {
      tier = ConfidenceTier.high;
    } else if (topScore >= 0.16 && topProb >= 0.20) {
      tier = ConfidenceTier.medium;
    } else {
      tier = ConfidenceTier.low;
    }

    final questions = buildTailoredQuestions(
      engine: engine,
      food: selected,
      confidenceTier: tier,
    );

    final baseUncertainty = switch (tier) {
      ConfidenceTier.high => selected.hasHighCalorieVariance ? 16 : 9,
      ConfidenceTier.medium => 22,
      ConfidenceTier.low => 34,
    };

    final rawSummary = isLikelyNotFood
        ? 'ikke mad (${(notFoodFocusMax * 100).round()}%)'
        : candidates
            .take(2)
            .map((c) => '${c.food.nameDa} (${c.confidencePercent}%)')
            .join(' · ');

    // Keep detectedPlateItems only if we actually found >=2 distinct items on the plate
    final dedupPlate = <DetectedPlateItem>[];
    final plateSeen = <String>{};
    for (final p in detectedPlateItems) {
      if (plateSeen.add(p.food.id)) dedupPlate.add(p);
    }

    return FoodScanEstimate(
      selectedFood: selected,
      candidates: candidates,
      confidenceTier: tier,
      topSimilarity: topProb,
      marginOverSecond: margin,
      qualityReport: qualityReport,
      questions: questions,
      answers: const {},
      estimatedGrams: selected.defaultPortionG,
      estimatedMacros: selected.macrosForGrams(selected.defaultPortionG),
      uncertaintyPercent: baseUncertainty,
      queryEmbedding: focusEmb,
      matchedFromPersonalMemory: matchedFromPersonalMemory,
      rawNeuralSummary: rawSummary,
      usedNeuralTflite: true,
      isLikelyNotFood: isLikelyNotFood,
      detectedPlateItems: dedupPlate.length >= 2 ? dedupPlate : const [],
      activeEngineLabel: activeEngineLabel,
    );
  }

  /// Builds clarifying questions tailored to specific produce/dishes when helpful.
  static List<ClarifyingQuestion> buildTailoredQuestions({
    required LocalFoodAiEngine engine,
    required FoodItem food,
    required ConfidenceTier confidenceTier,
  }) {
    if (food.id == 'mandarin' || food.id == 'appelsin') {
      return const [
        ClarifyingQuestion(
          id: 'citrus_size',
          promptDa: 'Hvor stor er frugten?',
          promptEn: 'How large is the citrus fruit?',
          whyDa: 'En lille mandarin er ca. 35 kcal, mens en stor appelsin er ca. 80 kcal.',
          whyEn: 'A small mandarin is ~35 kcal whereas a large orange is ~80 kcal.',
          uncertaintyReductionPct: 8,
          options: [
            ClarifyingOption(
              id: 'small_mandarin',
              labelDa: 'Lille mandarin',
              labelEn: 'Small mandarin',
              hintDa: 'Ca. 70 g (~37 kcal)',
              hintEn: 'About 70 g (~37 kcal)',
              portionMultiplier: 0.74,
            ),
            ClarifyingOption(
              id: 'normal_mandarin',
              labelDa: 'Normal mandarin / klementin',
              labelEn: 'Normal mandarin / clementine',
              hintDa: 'Ca. 95 g (~50 kcal)',
              hintEn: 'About 95 g (~50 kcal)',
              portionMultiplier: 1.0,
            ),
            ClarifyingOption(
              id: 'large_orange',
              labelDa: 'Stor appelsin',
              labelEn: 'Large orange',
              hintDa: 'Ca. 160 g (~78 kcal)',
              hintEn: 'About 160 g (~78 kcal)',
              portionMultiplier: 1.65,
            ),
          ],
        ),
      ];
    }

    if (food.id == 'vindruer') {
      return const [
        ClarifyingQuestion(
          id: 'grape_portion',
          promptDa: 'Hvor stor er portionen vindruer?',
          promptEn: 'How large is the serving of grapes?',
          whyDa: 'En lille håndfuld er ca. 50 kcal, mens en stor klase let er 175 kcal.',
          whyEn: 'A small handful is ~50 kcal while a large bunch is ~175 kcal.',
          uncertaintyReductionPct: 8,
          options: [
            ClarifyingOption(
              id: 'handful',
              labelDa: 'Lille håndfuld',
              labelEn: 'Small handful',
              hintDa: 'Ca. 75 g (~52 kcal)',
              hintEn: 'About 75 g (~52 kcal)',
              portionMultiplier: 0.5,
            ),
            ClarifyingOption(
              id: 'bowl',
              labelDa: '1 skål / normal klase',
              labelEn: '1 bowl / medium bunch',
              hintDa: 'Ca. 150 g (~104 kcal)',
              hintEn: 'About 150 g (~104 kcal)',
              portionMultiplier: 1.0,
            ),
            ClarifyingOption(
              id: 'large_bunch',
              labelDa: 'Stor klase',
              labelEn: 'Large bunch',
              hintDa: 'Ca. 250 g (~173 kcal)',
              hintEn: 'About 250 g (~173 kcal)',
              portionMultiplier: 1.67,
            ),
          ],
        ),
      ];
    }

    return engine.buildQuestionsFor(
      food: food,
      confidenceTier: confidenceTier,
    );
  }
}

/// One detected food item on a multi-item plate (from Stage-1 NanoDet + Stage-2 MobileCLIP2
/// or added manually via "+ Tilføj tilbehør").
class DetectedPlateItem {
  const DetectedPlateItem({
    required this.food,
    required this.grams,
    required this.confidence,
    this.selected = true,
  });

  final FoodItem food;
  final double grams;
  final double confidence;
  final bool selected;

  NutritionMacros get macros => food.macrosForGrams(grams);

  DetectedPlateItem copyWith({
    FoodItem? food,
    double? grams,
    double? confidence,
    bool? selected,
  }) {
    return DetectedPlateItem(
      food: food ?? this.food,
      grams: grams ?? this.grams,
      confidence: confidence ?? this.confidence,
      selected: selected ?? this.selected,
    );
  }
}
