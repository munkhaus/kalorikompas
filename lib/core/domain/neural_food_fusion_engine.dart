import 'local_food_ai_engine.dart';
import 'local_food_library.dart';

/// Pure-Dart fusion engine combining real on-device TFLite neural outputs from:
/// 1) EfficientNet-Lite2 (ImageNet 1,000 classes — raw fruits, veggies, drinks, non-food guard)
/// 2) Google AIY Food V1 (2,024 prepared food dish classes)
/// 3) PersonalVisualMemoryIndex (user's own learned dishes on-device)

enum NeuralModelSource {
  efficientNetLite2,
  aiyFoodV1,
}

class NeuralLabelPrediction {
  const NeuralLabelPrediction({
    required this.label,
    required this.probability,
    required this.source,
  });

  final String label;
  final double probability;
  final NeuralModelSource source;
}

abstract final class NeuralFoodFusionEngine {
  /// Generic tableware/kitchenware classes in ImageNet that often appear around
  /// real food and should be ignored when scoring food candidates.
  static const Set<String> _kitchenwareIgnore = {
    'plate',
    'soup bowl',
    'mixing bowl',
    'wok',
    'frying pan',
    'strainer',
    'tray',
    'dining table',
    'restaurant',
    'bakery',
    'grocery store',
    'pot',
    'caldron',
    'dutch oven',
    'wooden spoon',
    'ladle',
    'spatula',
    'fork',
    'cleaver',
    'tablecloth',
    'napkin',
    'paper towel',
    'menu',
    'cup',
    'coffee mug',
    'goblet',
    'water jug',
    'pitcher',
    'beaker',
    'measuring cup',
    'packet',
    'carton',
    'plastic bag',
    'hamper',
    'basket',
    'shopping basket',
    'chopping board',
    'microwave',
    'stove',
    'toaster',
    'refrigerator',
  };

  /// Direct ImageNet (EfficientNet-Lite2) food label -> ordered LocalFoodLibrary IDs.
  /// Multiple IDs allow smart disambiguation (e.g. "orange" -> mandarin + appelsin).
  static const Map<String, List<String>> _imagenetFoodMap = {
    'orange': ['mandarin', 'appelsin'],
    'lemon': ['citron', 'mandarin'],
    'banana': ['banan'],
    'granny smith': ['aeble', 'paere'],
    'strawberry': ['jordbaer'],
    'pineapple': ['ananas'],
    'fig': ['aeble', 'paere'],
    'pomegranate': ['aeble', 'jordbaer'],
    'custard apple': ['aeble', 'paere'],
    'jackfruit': ['ananas', 'banan'],
    'broccoli': ['broccoli_dampet'],
    'head cabbage': ['groen_salat_feta', 'broccoli_dampet'],
    'cauliflower': ['blomkaal'],
    'cucumber': ['agurk'],
    'zucchini': ['agurk', 'broccoli_dampet'],
    'bell pepper': ['peberfrugt'],
    'mushroom': ['champignon'],
    'agaric': ['champignon'],
    'bolete': ['champignon'],
    'hen-of-the-woods': ['champignon'],
    'guacamole': ['avocado_hel', 'avocadomad'],
    'mashed potato': ['kogte_kartofler'],
    'baked potato': ['kogte_kartofler'],
    'pizza': ['pizza_margherita'],
    'cheeseburger': ['burger_okse'],
    'hotdog': ['hotdog'],
    'carbonara': ['pasta_carbonara', 'pasta_bolognese'],
    'burrito': ['wrap_kylling'],
    'french loaf': ['surdejsbolle_smor', 'rugbroed_ost'],
    'bagel': ['surdejsbolle_smor', 'rugbroed_ost'],
    'pretzel': ['surdejsbolle_smor', 'kanelsnegl'],
    'espresso': ['sort_kaffe', 'caffe_latte'],
    'eggnog': ['caffe_latte', 'proteinshake'],
    'ice cream': ['is_flodeis'],
    'ice lolly': ['is_flodeis'],
    'trifle': ['skyr_baer', 'is_flodeis'],
    'chocolate sauce': ['moerk_chokolade'],
    'meat loaf': ['frikadeller', 'hakkeboef'],
    'consomme': ['tomatsuppe'],
    'hot pot': ['ramen_nudler', 'tomatsuppe'],
    'potpie': ['lasagne', 'kanelsnegl'],
    'dough': ['surdejsbolle_smor', 'kanelsnegl'],
    'acorn squash': ['gulerod', 'kogte_kartofler'],
    'butternut squash': ['gulerod', 'kogte_kartofler'],
    'spaghetti squash': ['pasta_carbonara', 'kogte_kartofler'],
    'artichoke': ['broccoli_dampet', 'groen_salat_feta'],
    'corn': ['kogte_kartofler', 'groen_salat_feta'],
    'ear': ['kogte_kartofler'],
  };

  /// Semantic keyword rules for mapping Google AIY Food V1's 2,024 food dish classes
  /// into LocalFoodLibrary IDs.
  static const List<(List<String>, String)> _aiyKeywordRules = [
    (['mandarin', 'tangerine', 'clementine', 'satsuma'], 'mandarin'),
    (['orange'], 'appelsin'),
    (['lemon', 'lime'], 'citron'),
    (['banana'], 'banan'),
    (['apple'], 'aeble'),
    (['strawberry', 'berry', 'berries'], 'jordbaer'),
    (['pear'], 'paere'),
    (['pineapple'], 'ananas'),
    (['avocado', 'guacamole'], 'avocadomad'),
    (['pizza', 'calzone', 'focaccia'], 'pizza_margherita'),
    (['sushi', 'sashimi', 'maki', 'nigiri', 'onigiri', 'yusheng'], 'sushi_mix'),
    (['poke'], 'poke_bowl_laks'),
    (['salmon', 'lox', 'gravlax'], 'laks_ovn'),
    (['carbonara', 'alfredo', 'cacio e pepe', 'macaroni and cheese', 'mac and cheese'], 'pasta_carbonara'),
    (['bolognese', 'spaghetti', 'ragout', 'ragu', 'marinara', 'pasta', 'penne', 'tagliatelle', 'fettuccine', 'gnocchi', 'ravioli', 'tortellini'], 'pasta_bolognese'),
    (['lasagn'], 'lasagne'),
    (['salad', 'coleslaw', 'tabbouleh', 'caprese', 'caesar', 'nicoise', 'niçoise'], 'groen_salat_feta'),
    (['burger', 'cheeseburger', 'hamburger', 'slider'], 'burger_okse'),
    (['hot dog', 'hotdog', 'frankfurter', 'bratwurst', 'sausage', 'currywurst'], 'hotdog'),
    (['fries', 'french fries', 'chips', 'poutine', 'patatas'], 'pommes_frites'),
    (['meatball', 'frikadell', 'kofta', 'kottbullar', 'köttbullar', 'polpette'], 'frikadeller'),
    (['steak', 'beef', 'stroganoff', 'roast', 'brisket', 'bolognese', 'goulash', 'chili', 'patty'], 'hakkeboef'),
    (['chicken', 'poultry', 'turkey', 'schnitzel', 'katsu', 'wings', 'nugget'], 'kyllingebryst'),
    (['curry', 'tikka', 'masala', 'korma', 'vindaloo', 'butter chicken', 'biryani'], 'kylling_karry_ris'),
    (['ramen', 'pho', 'noodle', 'udon', 'soba', 'pad thai', 'chow mein', 'lo mein', 'laksa'], 'ramen_nudler'),
    (['soup', 'stew', 'bisque', 'chowder', 'gazpacho', 'borscht', 'minestrone', 'broth'], 'tomatsuppe'),
    (['falafel', 'hummus', 'shawarma', 'kebab', 'gyros', 'baba ghanoush'], 'falafel_hummus'),
    (['wrap', 'burrito', 'taco', 'quesadilla', 'enchilada', 'fajita', 'durum'], 'wrap_kylling'),
    (['oatmeal', 'porridge', 'muesli', 'granola', 'cereal', 'khichdi'], 'havregryn_groed'),
    (['yogurt', 'yoghurt', 'skyr', 'parfait', 'chia'], 'skyr_baer'),
    (['cottage cheese', 'ricotta'], 'hytteost'),
    (['rye', 'smorrebrod', 'smørrebrød', 'open-faced'], 'rugbroed_aeg'),
    (['mackerel', 'herring', 'sardine'], 'rugbroed_makrel'),
    (['fried egg', 'omelet', 'omelette', 'scrambled', 'frittata', 'benedict', 'shakshuka', 'poached egg'], 'spejlaeg_toast'),
    (['boiled egg', 'deviled egg', 'egg'], 'kogte_aeg'),
    (['tofu', 'tempeh', 'edamame'], 'tofu_stegt'),
    (['sandwich', 'panini', 'sub', 'toast', 'bagel', 'bun', 'brioche', 'bread', 'sourdough'], 'surdejsbolle_smor'),
    (['cheese', 'fondue', 'raclette'], 'rugbroed_ost'),
    (['rice', 'risotto', 'paella', 'pilaf', 'fried rice'], 'kogt_ris'),
    (['potato', 'gnocchi', 'hash brown', 'rosti', 'rösti'], 'kogte_kartofler'),
    (['broccoli'], 'broccoli_dampet'),
    (['cauliflower'], 'blomkaal'),
    (['carrot'], 'gulerod'),
    (['cucumber'], 'agurk'),
    (['tomato'], 'tomat'),
    (['pepper'], 'peberfrugt'),
    (['mushroom'], 'champignon'),
    (['croissant', 'pain au chocolat', 'brioche'], 'croissant'),
    (['pancake', 'waffle', 'crepe', 'crêpe', 'french toast', 'aebleskiver'], 'pandekager'),
    (['cinnamon', 'danish', 'pastry', 'strudel', 'muffin', 'donut', 'doughnut', 'cake', 'pie', 'tart', 'babka', 'baklava', 'brownie', 'cookie', 'tiramisu', 'cheesecake'], 'kanelsnegl'),
    (['ice cream', 'gelato', 'sorbet', 'sundae', 'frozen yogurt'], 'is_flodeis'),
    (['chocolate', 'truffle', 'fudge'], 'moerk_chokolade'),
    (['almond', 'nut', 'walnut', 'cashew', 'pistachio', 'peanut'], 'mandler'),
    (['latte', 'cappuccino', 'macchiato', 'mocha', 'flat white'], 'caffe_latte'),
    (['coffee', 'espresso', 'americano'], 'sort_kaffe'),
    (['smoothie', 'milkshake', 'lassi', 'shake'], 'smoothie_baer'),
  ];

  static String? _mapAiyLabelToFoodId(String rawLabel) {
    final lower = rawLabel.toLowerCase().trim();
    if (lower.isEmpty || lower == '__background__') return null;
    for (final (keywords, foodId) in _aiyKeywordRules) {
      for (final kw in keywords) {
        if (lower.contains(kw)) return foodId;
      }
    }
    return null;
  }

  /// Fuses real TFLite neural predictions + PersonalVisualMemory + image quality
  /// into a calibrated, honest [FoodScanEstimate].
  static FoodScanEstimate fuse({
    required LocalFoodAiEngine engine,
    required List<NeuralLabelPrediction> efficientNetPredictions,
    required List<NeuralLabelPrediction> aiyFoodPredictions,
    required List<double> visualEmbedding,
    required ImageQualityReport qualityReport,
  }) {
    final scoreByFoodId = <String, double>{};
    final fromMemoryIds = <String>{};
    final rawTags = <String>[];

    void addScore(String foodId, double score) {
      if (LocalFoodLibrary.findById(foodId) == null) return;
      final existing = scoreByFoodId[foodId] ?? 0.0;
      if (score > existing) {
        scoreByFoodId[foodId] = score;
      }
    }

    // 1. Personal Visual Memory (only boost when user explicitly saved this dish before)
    if (visualEmbedding.isNotEmpty) {
      final personalHits = engine.personalMemory.match(
        visualEmbedding,
        limit: 2,
        minSimilarity: 0.86,
      );
      for (final hit in personalHits) {
        addScore(hit.signature.payload.foodId, hit.similarity * 0.95);
        fromMemoryIds.add(hit.signature.payload.foodId);
      }
    }

    // 2. Process EfficientNet-Lite2 (raw fruits/veggies/drinks + non-food check)
    double topEffFoodProb = 0.0;
    double topEffNonFoodProb = 0.0;
    String? topEffNonFoodLabel;
    for (final pred in efficientNetPredictions) {
      final lower = pred.label.toLowerCase().trim();
      if (_kitchenwareIgnore.contains(lower)) continue;
      final mapped = _imagenetFoodMap[lower];
      if (mapped != null) {
        if (pred.probability > topEffFoodProb) {
          topEffFoodProb = pred.probability;
        }
        if (rawTags.length < 3 && pred.probability >= 0.08) {
          rawTags.add('${pred.label} (${(pred.probability * 100).round()}%)');
        }
        for (var i = 0; i < mapped.length; i++) {
          // Primary match gets full probability; close sibling (e.g. appelsin next to mandarin)
          // gets 0.88x so both appear in top-3 disambiguation!
          final weight = i == 0 ? 1.0 : 0.88;
          addScore(mapped[i], pred.probability * weight);
        }
      } else if (pred.probability > topEffNonFoodProb) {
        topEffNonFoodProb = pred.probability;
        topEffNonFoodLabel = pred.label;
      }
    }

    // 3. Process Google AIY Food V1 (2,024 prepared food dishes)
    double topAiyProb = 0.0;
    for (final pred in aiyFoodPredictions) {
      final lower = pred.label.toLowerCase().trim();
      if (lower == '__background__' || lower.isEmpty) continue;
      if (pred.probability > topAiyProb) {
        topAiyProb = pred.probability;
      }
      if (rawTags.length < 3 && pred.probability >= 0.12) {
        rawTags.add('${pred.label} (${(pred.probability * 100).round()}%)');
      }
      final mappedId = _mapAiyLabelToFoodId(pred.label);
      if (mappedId != null) {
        // Weight AIY Food V1 cleanly; if EfficientNet strongly recognized a raw fruit
        // (e.g. orange/mandarin 0.83 vs AIY Calas 0.13), EfficientNet naturally wins!
        addScore(mappedId, pred.probability);
      }
    }

    // 4. Non-food safety guard: avoid hallucinating food on keyboards, people, chairs, etc.
    final isLikelyNotFood = topEffNonFoodProb >= 0.45 &&
        topEffFoodProb < 0.15 &&
        topAiyProb < 0.35;

    if (isLikelyNotFood && topEffNonFoodLabel != null && rawTags.isEmpty) {
      rawTags.add('$topEffNonFoodLabel (${(topEffNonFoodProb * 100).round()}%)');
    }

    // 5. Build ranked candidates
    final rankedEntries = scoreByFoodId.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final candidates = <FoodRecognitionCandidate>[];
    for (final entry in rankedEntries.take(3)) {
      final item = LocalFoodLibrary.findById(entry.key);
      if (item != null) {
        candidates.add(
          FoodRecognitionCandidate(
            food: item,
            similarity: entry.value.clamp(0.0, 0.99),
            fromPersonalMemory: fromMemoryIds.contains(entry.key),
          ),
        );
      }
    }

    // If neither neural model had ANY mapped food candidate >= 0.05, surface honest
    // low-confidence defaults rather than pretending certainty.
    if (candidates.isEmpty) {
      for (final fallbackId in const ['mandarin', 'aeble', 'rugbroed_aeg']) {
        final item = LocalFoodLibrary.findById(fallbackId);
        if (item != null) {
          candidates.add(
            FoodRecognitionCandidate(
              food: item,
              similarity: 0.10,
              fromPersonalMemory: false,
            ),
          );
        }
      }
    }

    final selected = candidates.first.food;
    final topScore = candidates.first.similarity;
    final secondScore = candidates.length >= 2 ? candidates[1].similarity : 0.0;
    final margin = (topScore - secondScore).clamp(0.0, 1.0);
    final fromMemory = candidates.first.fromPersonalMemory;

    // 6. Calibrate confidence honestly — NEVER fake high confidence!
    final ConfidenceTier tier;
    if (qualityReport.hasWarning || isLikelyNotFood) {
      tier = ConfidenceTier.low;
    } else if ((topScore >= 0.55 && margin >= 0.08) ||
        (fromMemory && topScore >= 0.85)) {
      tier = ConfidenceTier.high;
    } else if (topScore >= 0.22) {
      tier = ConfidenceTier.medium;
    } else {
      tier = ConfidenceTier.low;
    }

    // 7. Generate tailored clarifying questions (including citrus size/type disambiguation!)
    final questions = List<ClarifyingQuestion>.from(
      engine.buildQuestionsFor(food: selected, confidenceTier: tier),
    );
    if (selected.id == 'mandarin' || selected.id == 'appelsin') {
      questions.insert(
        0,
        const ClarifyingQuestion(
          id: 'citrus_size',
          promptDa: 'Hvilken størrelse citrusfrugt er det?',
          promptEn: 'Which size citrus fruit is it?',
          whyDa: 'En mandarin vejer ca. 75 g (~40 kcal), mens en stor appelsin vejer 150–180 g (~75 kcal).',
          whyEn: 'A mandarin is ~75 g (~40 kcal), whereas a large orange is 150–180 g (~75 kcal).',
          uncertaintyReductionPct: 8,
          options: [
            ClarifyingOption(
              id: 'small_mandarin',
              labelDa: '1 mandarin / clementin',
              labelEn: '1 mandarin / clementine',
              hintDa: 'Ca. 75 g (~40 kcal)',
              hintEn: 'About 75 g (~40 kcal)',
              portionMultiplier: 1.0,
            ),
            ClarifyingOption(
              id: 'two_mandarins',
              labelDa: '2 mandariner',
              labelEn: '2 mandarins',
              hintDa: 'Ca. 150 g (~80 kcal)',
              hintEn: 'About 150 g (~80 kcal)',
              portionMultiplier: 2.0,
            ),
            ClarifyingOption(
              id: 'large_orange',
              labelDa: 'Stor appelsin',
              labelEn: 'Large orange',
              hintDa: 'Ca. 180 g (~85 kcal)',
              hintEn: 'About 180 g (~85 kcal)',
              portionMultiplier: 2.4,
            ),
          ],
        ),
      );
    }

    final baseUncertainty = switch (tier) {
      ConfidenceTier.high => selected.hasHighCalorieVariance ? 18 : 10,
      ConfidenceTier.medium => 24,
      ConfidenceTier.low => 35,
    };

    return FoodScanEstimate(
      selectedFood: selected,
      candidates: candidates,
      confidenceTier: tier,
      topSimilarity: topScore,
      marginOverSecond: margin,
      qualityReport: qualityReport,
      questions: questions,
      answers: const {},
      estimatedGrams: selected.defaultPortionG,
      estimatedMacros: selected.macrosForGrams(selected.defaultPortionG),
      uncertaintyPercent: baseUncertainty,
      queryEmbedding: visualEmbedding,
      matchedFromPersonalMemory: fromMemory,
      rawNeuralSummary: rawTags.join(' · '),
      usedNeuralTflite: true,
      isLikelyNotFood: isLikelyNotFood,
    );
  }
}
