import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:kit_vision_index/kit_vision_index.dart';

import 'local_food_ai_engine.dart';
import 'local_food_library.dart';

/// Pure-Dart MobileCLIP-S0 zero-shot food index parser & classifier.
///
/// Binary layout (`assets/models/food_clip_index.bin`):
/// - Bytes 0..3: ASCII magic `"KKCL"`
/// - Bytes 4..19: 4 x uint32 little-endian: `[version, count, dim, metaLen]`
/// - Bytes 20..20+metaLen: UTF-8 JSON array of `count` ID strings
///   (every [FoodItem.id] in [LocalFoodLibrary] plus `"__not_food__"`)
/// - Remaining `count * dim * 4` bytes: little-endian Float32 row-major matrix,
///   pre-normalized to unit L2 length per row.
class ClipFoodIndex {
  const ClipFoodIndex({
    required this.version,
    required this.count,
    required this.dim,
    required this.ids,
    required this.embeddings,
  });

  static const String notFoodId = '__not_food__';
  static const double softmaxTemperature = 40.0;

  final int version;
  final int count;
  final int dim;
  final List<String> ids;
  final Float32List embeddings;

  factory ClipFoodIndex.parse(Uint8List bytes) {
    if (bytes.length < 20) {
      throw const FormatException('ClipFoodIndex buffer too short (<20 bytes).');
    }
    if (bytes[0] != 0x4B || // K
        bytes[1] != 0x4B || // K
        bytes[2] != 0x43 || // C
        bytes[3] != 0x4C) { // L
      throw const FormatException('Invalid ClipFoodIndex magic header (expected KKCL).');
    }

    final header = ByteData.sublistView(bytes, 4, 20);
    final version = header.getUint32(0, Endian.little);
    final count = header.getUint32(4, Endian.little);
    final dim = header.getUint32(8, Endian.little);
    final metaLen = header.getUint32(12, Endian.little);

    const metaStart = 20;
    final metaEnd = metaStart + metaLen;
    final expectedTotal = metaEnd + (count * dim * 4);
    if (bytes.length < expectedTotal) {
      throw FormatException(
        'ClipFoodIndex truncated: got ${bytes.length} bytes, expected $expectedTotal.',
      );
    }

    final rawJson = utf8.decode(bytes.sublist(metaStart, metaEnd));
    final decoded = jsonDecode(rawJson);
    if (decoded is! List || decoded.length != count) {
      throw const FormatException('ClipFoodIndex ID metadata does not match count.');
    }
    final ids = List<String>.unmodifiable(decoded.map((e) => e.toString()));

    // Read Float32 values via ByteData to safely handle non-4-byte-aligned metaEnd.
    final embData = ByteData.sublistView(bytes, metaEnd, expectedTotal);
    final totalFloats = count * dim;
    final embeddings = Float32List(totalFloats);
    for (var i = 0; i < totalFloats; i++) {
      embeddings[i] = embData.getFloat32(i * 4, Endian.little);
    }

    return ClipFoodIndex(
      version: version,
      count: count,
      dim: dim,
      ids: ids,
      embeddings: embeddings,
    );
  }

  /// Returns cosine similarity scores for every entry in the index, sorted descending.
  List<({String id, double similarity})> scoreAll(List<double> rawEmbedding) {
    if (rawEmbedding.length != dim) {
      return const [];
    }
    final norm = PersonalVisualMemoryIndex.normalize(rawEmbedding);
    final scored = <({String id, double similarity})>[];
    for (var row = 0; row < count; row++) {
      final offset = row * dim;
      var dot = 0.0;
      for (var d = 0; d < dim; d++) {
        dot += norm[d] * embeddings[offset + d];
      }
      scored.add((id: ids[row], similarity: dot));
    }
    scored.sort((a, b) => b.similarity.compareTo(a.similarity));
    return scored;
  }

  /// Classifies a 512-D MobileCLIP image embedding against all 67 classes + personal memory,
  /// calibrating honest confidence tiers, non-food rejection, and tailored clarifying Q&A.
  FoodScanEstimate classifyEmbedding({
    required LocalFoodAiEngine engine,
    required List<double> imageEmbedding,
    required ImageQualityReport qualityReport,
  }) {
    final normalizedQuery = PersonalVisualMemoryIndex.normalize(imageEmbedding);
    final scored = scoreAll(normalizedQuery);
    if (scored.isEmpty) {
      return engine.analyzeEmbedding(
        queryEmbedding: List<double>.filled(16, 0.0),
        qualityReport: qualityReport,
      );
    }

    // 1. Temperature-calibrated softmax over all classes (including __not_food__).
    final maxSim = scored.first.similarity;
    var sumExp = 0.0;
    final expWeights = List<double>.filled(scored.length, 0.0);
    for (var i = 0; i < scored.length; i++) {
      final w = math.exp((scored[i].similarity - maxSim) * softmaxTemperature);
      expWeights[i] = w;
      sumExp += w;
    }

    final probById = <String, double>{};
    final simById = <String, double>{};
    for (var i = 0; i < scored.length; i++) {
      probById[scored[i].id] = sumExp > 0 ? expWeights[i] / sumExp : 0.0;
      simById[scored[i].id] = scored[i].similarity;
    }

    final foodScored = scored.where((s) => s.id != notFoodId).toList();
    final topFoodSim = foodScored.isNotEmpty ? foodScored.first.similarity : 0.0;
    final notFoodProb = probById[notFoodId] ?? 0.0;

    // Non-food guard: top-1 is __not_food__ OR even the best food cosine sim is too weak.
    final isLikelyNotFood =
        scored.first.id == notFoodId || topFoodSim < 0.165;

    // 2. Check user's on-device PersonalVisualMemoryIndex (512-D semantic meal memory).
    final candidates = <FoodRecognitionCandidate>[];
    final seenIds = <String>{};
    var matchedFromPersonalMemory = false;
    var topPersonalSim = 0.0;

    if (!isLikelyNotFood) {
      final personalHits = engine.personalMemory.match(
        normalizedQuery,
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

    // 3. Add top MobileCLIP food candidates with calibrated softmax probability.
    for (final s in foodScored) {
      if (candidates.length >= 3) break;
      final item = LocalFoodLibrary.findById(s.id);
      if (item != null && seenIds.add(item.id)) {
        candidates.add(
          FoodRecognitionCandidate(
            food: item,
            similarity: (probById[s.id] ?? 0.0).clamp(0.01, 0.99),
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

    // 4. Honest confidence tier calibration tuned on 36 real Wikimedia food photos.
    final ConfidenceTier tier;
    if (isLikelyNotFood || qualityReport.hasWarning) {
      tier = ConfidenceTier.low;
    } else if ((matchedFromPersonalMemory && topPersonalSim >= 0.85) ||
        (topFoodSim >= 0.24 && topProb >= 0.55)) {
      tier = ConfidenceTier.high;
    } else if (topFoodSim >= 0.18 && topProb >= 0.25) {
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
        ? 'ikke mad (${(notFoodProb * 100).round()}%)'
        : candidates
            .take(2)
            .map((c) => '${c.food.nameDa} (${c.confidencePercent}%)')
            .join(' · ');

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
      queryEmbedding: normalizedQuery,
      matchedFromPersonalMemory: matchedFromPersonalMemory,
      rawNeuralSummary: rawSummary,
      usedNeuralTflite: true,
      isLikelyNotFood: isLikelyNotFood,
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
