import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:kit_vision_index/kit_vision_index.dart';

import 'local_food_ai_engine.dart';
import 'local_food_library.dart';
import 'nutrition_models.dart';

/// Pure-Dart MobileCLIP2-S2 KKCL v4 + 3-Engine Semantic Fusion classifier:
/// - WiSE-FT Sample-Count-Aware Cosine Linear Head (`classifierWeights`, `classifierBiases`)
/// - `K = 3` Spherical K-Means Visual Sub-Centers per class (`visualSubCenters`)
/// - Calibrated 512-D Real-Photo Food-vs-NonFood Logistic Gate + 7 Text Non-Food Anchors
/// - Stage-1 FoodSeg103 103-class prior + Google ML Kit 400-class semantic fusion
///
/// Binary layout (`assets/models/food_clip_index.bin`, version 4):
/// - Bytes 0..3: ASCII magic `"KKCL"`
/// - Bytes 4..23: 5 x uint32 little-endian: `[version=4, foodCount, notFoodCount, dim, metaLen]`
/// - Bytes 24..24+metaLen: UTF-8 JSON `{"ids":[...], "subCenters":3, "visWeight":..., "visThreshold":..., "gateBias":..., "gateThreshold":...}`
/// - `classifierWeights` (`foodCount * dim` f32)
/// - `classifierBiases` (`foodCount` f32)
/// - `rawTextEmbeddings` (`foodCount * dim` f32)
/// - `visualSubCenters` (`foodCount * subCenters * dim` f32)
/// - `notFoodEmbeddings` (`notFoodCount * dim` f32)
/// - `foodGateWeights` (`dim` f32)
class ClipFoodIndex {
  const ClipFoodIndex({
    required this.version,
    required this.foodCount,
    required this.notFoodCount,
    required this.dim,
    required this.subCenters,
    required this.foodIds,
    required this.visWeight,
    required this.visThreshold,
    required this.gateBias,
    required this.gateThreshold,
    required this.classifierWeights,
    required this.classifierBiases,
    required this.rawTextEmbeddings,
    required this.visualSubCenters,
    required this.notFoodEmbeddings,
    required this.foodGateWeights,
  });

  static const double softmaxTemperature = 28.0;

  final int version;
  final int foodCount;
  final int notFoodCount;
  final int dim;
  final int subCenters;
  final List<String> foodIds;
  final double visWeight;
  final double visThreshold;
  final double gateBias;
  final double gateThreshold;
  final Float32List classifierWeights;
  final Float32List classifierBiases;
  final Float32List rawTextEmbeddings;
  final Float32List visualSubCenters;
  final Float32List notFoodEmbeddings;
  final Float32List foodGateWeights;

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
    if (version != 4) {
      throw FormatException('Unsupported ClipFoodIndex version: $version (expected 4).');
    }
    final foodCount = header.getUint32(4, Endian.little);
    final notFoodCount = header.getUint32(8, Endian.little);
    final dim = header.getUint32(12, Endian.little);
    final metaLen = header.getUint32(16, Endian.little);

    const metaStart = 24;
    final metaEnd = metaStart + metaLen;
    if (bytes.length < metaEnd) {
      throw const FormatException('ClipFoodIndex v4 metadata truncated.');
    }

    final rawJson = utf8.decode(bytes.sublist(metaStart, metaEnd));
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ClipFoodIndex v4 metadata must be a JSON object.');
    }
    final idsRaw = decoded['ids'];
    if (idsRaw is! List || idsRaw.length != foodCount) {
      throw const FormatException('ClipFoodIndex foodIds metadata does not match foodCount.');
    }
    final foodIds = List<String>.unmodifiable(idsRaw.map((e) => e.toString()));
    final subCenters = (decoded['subCenters'] as num?)?.toInt() ?? 3;
    final visWeight = (decoded['visWeight'] as num?)?.toDouble() ?? 0.22;
    final visThreshold = (decoded['visThreshold'] as num?)?.toDouble() ?? 0.32;
    final gateBias = (decoded['gateBias'] as num?)?.toDouble() ?? 0.0;
    final gateThreshold = (decoded['gateThreshold'] as num?)?.toDouble() ?? 0.35;

    final foodFloats = foodCount * dim;
    final subFloats = foodCount * subCenters * dim;
    final notFoodFloats = notFoodCount * dim;
    final totalFloatBytes =
        (foodFloats + foodCount + foodFloats + subFloats + notFoodFloats + dim) * 4;
    final expectedTotal = metaEnd + totalFloatBytes;
    if (bytes.length < expectedTotal) {
      throw FormatException(
        'ClipFoodIndex v4 truncated: got ${bytes.length} bytes, expected $expectedTotal.',
      );
    }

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

    final clsWeights = readMatrix(foodFloats);
    final clsBiases = readMatrix(foodCount);
    final rawText = readMatrix(foodFloats);
    final subMat = readMatrix(subFloats);
    final notFood = readMatrix(notFoodFloats);
    final gateW = readMatrix(dim);

    return ClipFoodIndex(
      version: version,
      foodCount: foodCount,
      notFoodCount: notFoodCount,
      dim: dim,
      subCenters: subCenters,
      foodIds: foodIds,
      visWeight: visWeight,
      visThreshold: visThreshold,
      gateBias: gateBias,
      gateThreshold: gateThreshold,
      classifierWeights: clsWeights,
      classifierBiases: clsBiases,
      rawTextEmbeddings: rawText,
      visualSubCenters: subMat,
      notFoodEmbeddings: notFood,
      foodGateWeights: gateW,
    );
  }

  /// Evaluates the trained 512-D real-photo Food-vs-NonFood logistic gate (`0.0 .. 1.0`).
  double foodGateProbability(List<double> normEmb) {
    var z = gateBias;
    for (var d = 0; d < dim; d++) {
      z += normEmb[d] * foodGateWeights[d];
    }
    final clamped = z.clamp(-20.0, 20.0);
    return 1.0 / (1.0 + math.exp(-clamped));
  }

  double _scoreClassOnEmbedding(List<double> emb, int f) {
    final offset = f * dim;
    var dotCls = classifierBiases[f].toDouble();
    for (var d = 0; d < dim; d++) {
      dotCls += emb[d] * classifierWeights[offset + d];
    }
    if (visWeight <= 0.0 || subCenters <= 0) return dotCls;

    var maxSub = -10.0;
    final subBase = f * subCenters * dim;
    for (var k = 0; k < subCenters; k++) {
      final kOff = subBase + k * dim;
      var dotSub = 0.0;
      for (var d = 0; d < dim; d++) {
        dotSub += emb[d] * visualSubCenters[kOff + d];
      }
      if (dotSub > maxSub) maxSub = dotSub;
    }
    final bonus = maxSub > visThreshold ? visWeight * (maxSub - visThreshold) : 0.0;
    return dotCls + bonus;
  }

  /// Convenience single-embedding wrapper around [classifyMultiCropEmbeddings].
  FoodScanEstimate classifyEmbedding({
    required LocalFoodAiEngine engine,
    required List<double> imageEmbedding,
    required ImageQualityReport qualityReport,
    String activeEngineLabel = 'MobileCLIP2-S2',
  }) {
    return classifyMultiCropEmbeddings(
      engine: engine,
      cropEmbeddings: [imageEmbedding],
      qualityReport: qualityReport,
      activeEngineLabel: activeEngineLabel,
    );
  }

  /// Classifies a single detected Stage-1 bounding-box embedding into a [DetectedPlateItem],
  /// fusing Stage-1 FoodSeg103 class semantics when [box] carries a real food class ID.
  /// Returns `null` if the region looks like non-food (empty table, cloth, hand, etc.).
  DetectedPlateItem? classifyRegionBox(
    List<double> rawEmbedding, {
    DetectedFoodBox? box,
  }) {
    if (rawEmbedding.length != dim || foodCount == 0) return null;
    final emb = PersonalVisualMemoryIndex.normalize(rawEmbedding);
    final boxPriors = box != null
        ? FoodEnsembleFusion.computeSingleBoxPrior(foodIds: foodIds, box: box)
        : const <int, double>{};

    var bestIdx = 0;
    var bestScore = -10.0;
    var bestRawFood = -10.0;
    final scores = List<double>.filled(foodCount, -10.0);

    for (var f = 0; f < foodCount; f++) {
      final combined = _scoreClassOnEmbedding(emb, f) + (boxPriors[f] ?? 0.0);
      scores[f] = combined;
      if (combined > bestScore) {
        bestScore = combined;
        bestIdx = f;
      }
      final offset = f * dim;
      var dotRaw = 0.0;
      for (var d = 0; d < dim; d++) {
        dotRaw += emb[d] * rawTextEmbeddings[offset + d];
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
    final gp = foodGateProbability(emb);
    final hasConfidentStage1 = box != null && box.classId > 0 && box.score >= 0.42;
    final effectiveGate = hasConfidentStage1 ? gateThreshold * 0.72 : gateThreshold;
    if (nfMax > bestRawFood + 0.008 || bestRawFood < 0.135 || gp < effectiveGate) {
      return null;
    }

    final item = LocalFoodLibrary.findById(foodIds[bestIdx]);
    if (item == null) return null;

    var sumExp = 0.0;
    for (var f = 0; f < foodCount; f++) {
      sumExp += math.exp((scores[f] - bestScore) * softmaxTemperature);
    }
    final prob = sumExp > 0 ? (1.0 / sumExp).clamp(0.05, 0.99) : 0.5;
    final estimatedGrams = FoodContextAndOcr.estimateGramsFromBox(item, box);
    return DetectedPlateItem(
      food: item,
      grams: estimatedGrams,
      confidence: prob,
      selected: true,
    );
  }

  /// Classifies 1..N multi-scale + foreground-saliency + detector-box MobileCLIP2 embeddings,
  /// using LogSumExp crop pooling (`tau = 18.0`) fused with Stage-1 FoodSeg103 103-class priors,
  /// Google ML Kit 400-class labels + packaging OCR, and active meal-slot context.
  FoodScanEstimate classifyMultiCropEmbeddings({
    required LocalFoodAiEngine engine,
    required List<List<double>> cropEmbeddings,
    required ImageQualityReport qualityReport,
    List<DetectedPlateItem> detectedPlateItems = const [],
    List<FoodOverlayItem> overlayBoxes = const [],
    FoodEnsembleSignals ensembleSignals = FoodEnsembleSignals.empty,
    double imageAspectRatio = 4.0 / 3.0,
    int inferenceMs = 0,
    String activeEngineLabel = 'MobileCLIP2-S2',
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

    // 1. KKCL v4 WiSE-FT Cosine + K=3 Visual Sub-Center scoring across all crops
    //    pooled via smooth LogSumExp (tau = 18.0) so a single noisy background crop
    //    cannot hijack the consensus (empirically +5.6% on cluttered tables).
    const lseTau = 18.0;
    final cropCount = validCrops.length;
    final perCropScores = List<Float32List>.generate(
      cropCount,
      (_) => Float32List(foodCount),
    );
    final cropRawMax = List<double>.filled(cropCount, -10.0);
    var globalRawFoodMax = -10.0;

    for (var c = 0; c < cropCount; c++) {
      final emb = validCrops[c];
      final row = perCropScores[c];
      for (var f = 0; f < foodCount; f++) {
        row[f] = _scoreClassOnEmbedding(emb, f);

        final offset = f * dim;
        var dotRaw = 0.0;
        for (var d = 0; d < dim; d++) {
          dotRaw += emb[d] * rawTextEmbeddings[offset + d];
        }
        if (dotRaw > cropRawMax[c]) cropRawMax[c] = dotRaw;
        if (dotRaw > globalRawFoodMax) globalRawFoodMax = dotRaw;
      }
    }

    final fusedMax = List<double>.filled(foodCount, -10.0);
    if (cropCount == 1) {
      for (var f = 0; f < foodCount; f++) {
        fusedMax[f] = perCropScores[0][f];
      }
    } else {
      for (var f = 0; f < foodCount; f++) {
        var m = perCropScores[0][f];
        for (var c = 1; c < cropCount; c++) {
          if (perCropScores[c][f] > m) m = perCropScores[c][f];
        }
        var sumExpC = 0.0;
        for (var c = 0; c < cropCount; c++) {
          sumExpC += math.exp((perCropScores[c][f] - m) * lseTau);
        }
        fusedMax[f] = m + math.log(sumExpC / cropCount) / lseTau;
      }
    }

    // 1b. Fuse bounded FoodSeg103 103-class + Google ML Kit 400-class semantic priors.
    final ensemblePriors = FoodEnsembleFusion.computeClassPriors(
      foodIds: foodIds,
      signals: ensembleSignals,
    );
    for (final entry in ensemblePriors.entries) {
      fusedMax[entry.key] += entry.value;
    }

    // 1c. Fuse offline packaging OCR priors (Zero/Light drinks & Danish brands/tubs).
    final ocrPriors = FoodContextAndOcr.computePackagingOcrPriors(
      foodIds: foodIds,
      recognizedText: ensembleSignals.recognizedText,
    );
    for (final entry in ocrPriors.entries) {
      fusedMax[entry.key] += entry.value;
    }

    // 1d. Fuse gentle meal-slot context prior (+0.014 tie-breaker).
    final slotPriors = FoodContextAndOcr.computeMealSlotPriors(
      foodIds: foodIds,
      mealSlot: ensembleSignals.mealSlot,
    );
    for (final entry in slotPriors.entries) {
      fusedMax[entry.key] += entry.value;
    }

    // Focus crop = best among zoomed/saliency/detector crops (indices 1..N-1) if present.
    var focusIdx = 0;
    var maxFocusGateProb = foodGateProbability(validCrops[0]);
    if (validCrops.length > 1) {
      focusIdx = 1;
      maxFocusGateProb = foodGateProbability(validCrops[1]);
      for (var c = 2; c < validCrops.length; c++) {
        if (cropRawMax[c] > cropRawMax[focusIdx]) focusIdx = c;
        final gp = foodGateProbability(validCrops[c]);
        if (gp > maxFocusGateProb) maxFocusGateProb = gp;
      }
    }
    final focusEmb = validCrops[focusIdx];
    final rawFocusFood = cropRawMax[focusIdx];

    // 2. 3-Engine Hybrid Non-Food Gate:
    //    - 7 CLIP text non-food anchors + 512-D trained real-photo background gate
    //    - ML Kit strong household/device non-food veto when zero food is confirmed
    //    - External FoodSeg103 / ML Kit / Packaging OCR positive food rescue
    var notFoodFocusMax = -10.0;
    for (var n = 0; n < notFoodCount; n++) {
      final offset = n * dim;
      var dot = 0.0;
      for (var d = 0; d < dim; d++) {
        dot += focusEmb[d] * notFoodEmbeddings[offset + d];
      }
      if (dot > notFoodFocusMax) notFoodFocusMax = dot;
    }

    final packagingConfirmed = ocrPriors.isNotEmpty;
    final externalConfirmsFood = packagingConfirmed ||
        FoodEnsembleFusion.hasStrongExternalFoodConfirmation(ensembleSignals);
    final effectiveGateThreshold =
        externalConfirmsFood ? gateThreshold * 0.65 : gateThreshold;
    final mlKitVeto = !packagingConfirmed &&
        FoodEnsembleFusion.shouldVetoAsNonFood(
          signals: ensembleSignals,
          clipGateProb: maxFocusGateProb,
          clipRawFoodMax: globalRawFoodMax,
        );

    final isLikelyNotFood = !packagingConfirmed &&
        (mlKitVeto ||
            (notFoodFocusMax > rawFocusFood + 0.008) ||
            (globalRawFoodMax < 0.135) ||
            (maxFocusGateProb < effectiveGateThreshold));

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

    // Use FoodSeg103 bounding-box area for single-item visual portion estimation when clear.
    final singleBox = ensembleSignals.foodSegBoxes.length == 1
        ? ensembleSignals.foodSegBoxes.first
        : null;
    final estGrams = singleBox != null
        ? FoodContextAndOcr.estimateGramsFromBox(selected, singleBox)
        : selected.defaultPortionG;

    return FoodScanEstimate(
      selectedFood: selected,
      candidates: candidates,
      confidenceTier: tier,
      topSimilarity: topProb,
      marginOverSecond: margin,
      qualityReport: qualityReport,
      questions: questions,
      answers: const {},
      estimatedGrams: estGrams,
      estimatedMacros: selected.macrosForGrams(estGrams),
      uncertaintyPercent: baseUncertainty,
      queryEmbedding: focusEmb,
      matchedFromPersonalMemory: matchedFromPersonalMemory,
      rawNeuralSummary: rawSummary,
      usedNeuralTflite: true,
      isLikelyNotFood: isLikelyNotFood,
      detectedPlateItems: dedupPlate.length >= 2 ? dedupPlate : const [],
      overlayBoxes: isLikelyNotFood ? const [] : overlayBoxes,
      imageAspectRatio: imageAspectRatio,
      inferenceMs: inferenceMs,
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
