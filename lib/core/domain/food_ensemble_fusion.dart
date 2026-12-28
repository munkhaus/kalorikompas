import 'dart:math' as math;

import 'local_food_library.dart';
import 'nutrition_models.dart';

export 'food_context_and_ocr.dart';

/// Normalized bounding box `[0.0 .. 1.0]` detected by Stage-1 [FoodSegFoodDetector]
/// or Google ML Kit Object Detection.
class DetectedFoodBox {
  const DetectedFoodBox({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.score,
    required this.label,
    this.classId = -1,
    this.source = 'foodseg103',
  });

  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final double score;
  final String label;
  final int classId;
  final String source;

  double get width => (x2 - x1).clamp(0.0, 1.0);
  double get height => (y2 - y1).clamp(0.0, 1.0);
  double get area => width * height;
  double get centerX => ((x1 + x2) * 0.5).clamp(0.0, 1.0);
  double get centerY => ((y1 + y2) * 0.5).clamp(0.0, 1.0);
}

/// Visual bounding box paired with its fused classified [FoodItem] for rendering
/// interactive labels directly on top of the captured food photo.
class FoodOverlayItem {
  const FoodOverlayItem({
    required this.box,
    required this.food,
    required this.confidence,
  });

  final DetectedFoodBox box;
  final FoodItem food;
  final double confidence;

  int get confidencePercent => (confidence.clamp(0.0, 1.0) * 100).round();
}

/// One offline 400-class label from Google ML Kit Image Labeling.
class MlKitSceneLabel {
  const MlKitSceneLabel({
    required this.label,
    required this.confidence,
  });

  final String label;
  final double confidence;
}

/// Aggregated Stage-1 (`FoodSeg103`) + Google ML Kit (`400-class` + `OCR`) +
/// active meal-slot context fused with Stage-2 (`MobileCLIP2-S2` KKCL v4).
class FoodEnsembleSignals {
  const FoodEnsembleSignals({
    this.foodSegBoxes = const [],
    this.mlKitLabels = const [],
    this.mlKitBoxes = const [],
    this.recognizedText = '',
    this.mealSlot,
  });

  static const empty = FoodEnsembleSignals();

  final List<DetectedFoodBox> foodSegBoxes;
  final List<MlKitSceneLabel> mlKitLabels;
  final List<DetectedFoodBox> mlKitBoxes;
  final String recognizedText;
  final MealSlot? mealSlot;

  bool get hasFoodSeg => foodSegBoxes.isNotEmpty;
  bool get hasMlKit =>
      mlKitLabels.isNotEmpty ||
      mlKitBoxes.isNotEmpty ||
      recognizedText.trim().isNotEmpty;
}

/// Pure-Dart 3-Engine Semantic Fusion for KaloriKompas:
/// 1. Stage-1 FoodSeg103 (`103` real food classes `1..103`, skipping `0: background`)
/// 2. Google ML Kit offline 400-class Image Labeling + Object Detection
/// 3. Stage-2 Apple MobileCLIP2-S2 (KKCL v4 WiSE-FT + K=3 Sub-Centers)
///
/// Zero Flutter/DB imports — fully unit-testable in pure Dart (`package:test`).
abstract final class FoodEnsembleFusion {
  /// Exact class names embedded in `assets/models/foodseg103_detector_fp16.onnx`.
  /// Index `0` is `background` and MUST be ignored as a food detection.
  static const Map<int, String> foodSeg103ClassNames = {
    0: 'background',
    1: 'candy',
    2: 'egg tart',
    3: 'french fries',
    4: 'chocolate',
    5: 'biscuit',
    6: 'popcorn',
    7: 'pudding',
    8: 'ice cream',
    9: 'cheese butter',
    10: 'cake',
    11: 'wine',
    12: 'milkshake',
    13: 'coffee',
    14: 'juice',
    15: 'milk',
    16: 'tea',
    17: 'almond',
    18: 'red beans',
    19: 'cashew',
    20: 'dried cranberries',
    21: 'soy',
    22: 'walnut',
    23: 'peanut',
    24: 'egg',
    25: 'apple',
    26: 'date',
    27: 'apricot',
    28: 'avocado',
    29: 'banana',
    30: 'strawberry',
    31: 'cherry',
    32: 'blueberry',
    33: 'raspberry',
    34: 'mango',
    35: 'olives',
    36: 'peach',
    37: 'lemon',
    38: 'pear',
    39: 'fig',
    40: 'pineapple',
    41: 'grape',
    42: 'kiwi',
    43: 'melon',
    44: 'orange',
    45: 'watermelon',
    46: 'steak',
    47: 'pork',
    48: 'chicken duck',
    49: 'sausage',
    50: 'fried meat',
    51: 'lamb',
    52: 'sauce',
    53: 'crab',
    54: 'fish',
    55: 'shellfish',
    56: 'shrimp',
    57: 'soup',
    58: 'bread',
    59: 'corn',
    60: 'hamburg',
    61: 'pizza',
    62: 'hanamaki baozi',
    63: 'wonton dumplings',
    64: 'pasta',
    65: 'noodles',
    66: 'rice',
    67: 'pie',
    68: 'tofu',
    69: 'eggplant',
    70: 'potato',
    71: 'garlic',
    72: 'cauliflower',
    73: 'tomato',
    74: 'kelp',
    75: 'seaweed',
    76: 'spring onion',
    77: 'rape',
    78: 'ginger',
    79: 'okra',
    80: 'lettuce',
    81: 'pumpkin',
    82: 'cucumber',
    83: 'white radish',
    84: 'carrot',
    85: 'asparagus',
    86: 'bamboo shoots',
    87: 'broccoli',
    88: 'celery stick',
    89: 'cilantro mint',
    90: 'snow peas',
    91: 'cabbage',
    92: 'bean sprouts',
    93: 'onion',
    94: 'pepper',
    95: 'green beans',
    96: 'french beans',
    97: 'king oyster mushroom',
    98: 'shiitake',
    99: 'enoki mushroom',
    100: 'oyster mushroom',
    101: 'white button mushroom',
    102: 'salad',
    103: 'other ingredients',
  };

  /// Maps FoodSeg103 class ID (`1..102`) -> candidate KaloriKompas visual food IDs.
  static const Map<int, List<String>> foodSegToCatalogIds = {
    1: ['slik_blandet'],
    2: ['aebletarte', 'muffin_cupcake'],
    3: ['pommes_frites'],
    4: ['moerk_chokolade', 'chokoladekage', 'proteinbar'],
    5: ['smaakager_cookies', 'knaekbroed'],
    6: ['popcorn'],
    7: ['tiramisu', 'koldskaal', 'skyr_baer'],
    8: ['is_flodeis'],
    9: ['ost_skiver', 'hytteost', 'rugbroed_ost', 'grilled_cheese'],
    10: [
      'chokoladekage',
      'cheesecake',
      'tiramisu',
      'muffin_cupcake',
      'donut',
      'kanelsnegl',
    ],
    11: ['vin_roed_hvid'],
    12: ['milkshake', 'smoothie_baer', 'proteinshake'],
    13: ['caffe_latte', 'sort_kaffe'],
    14: ['appelsinjuice', 'smoothie_baer'],
    15: ['maelk_let', 'koldskaal'],
    16: ['te_kop'],
    17: ['mandler'],
    19: ['cashewnoedder'],
    22: ['valnoedder'],
    23: ['peanuts'],
    24: ['kogte_aeg', 'spejlaeg_toast', 'omelet', 'rugbroed_aeg'],
    25: ['aeble'],
    27: ['fersken'],
    28: ['avocado_hel', 'avocadomad', 'guacamole'],
    29: ['banan'],
    30: ['jordbaer'],
    31: ['kirsebaer'],
    32: ['blaabaer'],
    33: ['hindbaer'],
    34: ['mango'],
    35: ['oliven'],
    36: ['fersken'],
    37: ['citron'],
    38: ['paere'],
    40: ['ananas'],
    41: ['vindruer'],
    42: ['kiwi'],
    43: ['honningmelon'],
    44: ['mandarin', 'appelsin'],
    45: ['vandmelon'],
    46: ['hakkeboef'],
    47: ['svinekoed_kotelet', 'bacon', 'frikadeller'],
    48: [
      'kyllingebryst',
      'kyllingevinger',
      'kylling_karry_ris',
      'wrap_kylling',
      'caesar_salat',
    ],
    49: ['poelser', 'hotdog'],
    50: ['frikadeller', 'kyllingevinger', 'bacon', 'falafel_hummus'],
    51: ['hakkeboef', 'kebab_durum'],
    54: [
      'laks_ovn',
      'hvid_fisk',
      'fish_and_chips',
      'sushi_mix',
      'poke_bowl_laks',
      'rugbroed_makrel',
    ],
    56: ['rejer'],
    57: ['tomatsuppe', 'miso_suppe', 'ramen_nudler'],
    58: [
      'surdejsbolle_smor',
      'rugbroed_aeg',
      'rugbroed_ost',
      'rugbroed_leverpostej',
      'rugbroed_spegepoelse',
      'hvidloegsbroed',
      'knaekbroed',
      'club_sandwich',
      'grilled_cheese',
      'croissant',
      'french_toast',
      'avocadomad',
    ],
    59: ['majs'],
    60: ['burger_okse'],
    61: ['pizza_margherita'],
    63: ['dumplings', 'foraarssruller'],
    64: ['pasta_bolognese', 'pasta_carbonara', 'lasagne', 'mac_and_cheese'],
    65: ['ramen_nudler', 'pad_thai'],
    66: [
      'kogt_ris',
      'stegt_ris',
      'risotto',
      'paella',
      'kylling_karry_ris',
      'bibimbap',
      'poke_bowl_laks',
      'sushi_mix',
    ],
    67: ['aebletarte'],
    68: ['tofu_stegt'],
    69: ['aubergine'],
    70: ['kogte_kartofler', 'kartoffelmos', 'soed_kartoffel', 'kartoffelchips'],
    72: ['blomkaal'],
    73: ['tomat'],
    80: ['groen_salat_feta', 'caesar_salat'],
    82: ['agurk'],
    84: ['gulerod'],
    87: ['broccoli_dampet'],
    94: ['peberfrugt'],
    95: ['groenne_boenner', 'edamame'],
    96: ['groenne_boenner'],
    97: ['champignon'],
    98: ['champignon'],
    99: ['champignon'],
    100: ['champignon'],
    101: ['champignon'],
    102: ['groen_salat_feta', 'caesar_salat'],
  };

  /// Google ML Kit 400-class labels that point to specific food families.
  static const Map<String, List<String>> mlKitLabelToCatalogIds = {
    'fruit': [
      'vindruer',
      'mandarin',
      'appelsin',
      'citron',
      'banan',
      'aeble',
      'paere',
      'kiwi',
      'jordbaer',
      'blaabaer',
      'hindbaer',
      'vandmelon',
      'mango',
      'ananas',
      'fersken',
      'kirsebaer',
      'honningmelon',
    ],
    'citrus': ['mandarin', 'appelsin', 'citron'],
    'orange': ['mandarin', 'appelsin'],
    'tangerine': ['mandarin', 'appelsin'],
    'lemon': ['citron'],
    'grape': ['vindruer'],
    'banana': ['banan'],
    'apple': ['aeble'],
    'pear': ['paere'],
    'strawberry': ['jordbaer'],
    'berry': ['jordbaer', 'blaabaer', 'hindbaer'],
    'watermelon': ['vandmelon'],
    'melon': ['honningmelon', 'vandmelon'],
    'pineapple': ['ananas'],
    'mango': ['mango'],
    'peach': ['fersken'],
    'cherry': ['kirsebaer'],
    'vegetable': [
      'tomat',
      'agurk',
      'gulerod',
      'avocado_hel',
      'broccoli_dampet',
      'blomkaal',
      'peberfrugt',
      'champignon',
      'majs',
      'groenne_boenner',
      'aubergine',
      'soed_kartoffel',
      'groen_salat_feta',
    ],
    'tomato': ['tomat'],
    'cucumber': ['agurk'],
    'carrot': ['gulerod'],
    'avocado': ['avocado_hel', 'avocadomad', 'guacamole'],
    'broccoli': ['broccoli_dampet'],
    'mushroom': ['champignon'],
    'salad': ['groen_salat_feta', 'caesar_salat'],
    'bread': [
      'surdejsbolle_smor',
      'rugbroed_aeg',
      'rugbroed_ost',
      'rugbroed_leverpostej',
      'rugbroed_spegepoelse',
      'hvidloegsbroed',
      'knaekbroed',
      'club_sandwich',
      'grilled_cheese',
      'croissant',
      'french_toast',
    ],
    'sandwich': ['club_sandwich', 'grilled_cheese', 'burger_okse', 'avocadomad'],
    'burger': ['burger_okse'],
    'hamburger': ['burger_okse'],
    'pizza': ['pizza_margherita'],
    'pasta': ['pasta_bolognese', 'pasta_carbonara', 'lasagne', 'mac_and_cheese'],
    'spaghetti': ['pasta_bolognese', 'pasta_carbonara'],
    'noodle': ['ramen_nudler', 'pad_thai'],
    'ramen': ['ramen_nudler'],
    'rice': [
      'kogt_ris',
      'stegt_ris',
      'risotto',
      'paella',
      'kylling_karry_ris',
      'bibimbap',
      'poke_bowl_laks',
    ],
    'sushi': ['sushi_mix', 'poke_bowl_laks'],
    'soup': ['tomatsuppe', 'miso_suppe', 'ramen_nudler'],
    'egg': ['kogte_aeg', 'spejlaeg_toast', 'omelet', 'rugbroed_aeg'],
    'cheese': ['ost_skiver', 'hytteost', 'grilled_cheese', 'cheesecake'],
    'meat': [
      'hakkeboef',
      'frikadeller',
      'svinekoed_kotelet',
      'kyllingebryst',
      'kyllingevinger',
      'bacon',
      'poelser',
    ],
    'chicken': ['kyllingebryst', 'kyllingevinger', 'kylling_karry_ris', 'caesar_salat'],
    'seafood': ['laks_ovn', 'hvid_fisk', 'fish_and_chips', 'rejer', 'sushi_mix'],
    'fish': ['laks_ovn', 'hvid_fisk', 'fish_and_chips', 'sushi_mix', 'rugbroed_makrel'],
    'salmon': ['laks_ovn', 'poke_bowl_laks', 'sushi_mix'],
    'shrimp': ['rejer'],
    'fries': ['pommes_frites'],
    'hot dog': ['hotdog', 'poelser'],
    'sausage': ['poelser', 'hotdog'],
    'taco': ['tacos'],
    'burrito': ['wrap_kylling', 'kebab_durum'],
    'dumpling': ['dumplings'],
    'cake': ['chokoladekage', 'cheesecake', 'tiramisu', 'muffin_cupcake', 'aebletarte'],
    'pastry': ['croissant', 'kanelsnegl', 'donut', 'muffin_cupcake', 'aebletarte'],
    'baked goods': [
      'croissant',
      'kanelsnegl',
      'donut',
      'muffin_cupcake',
      'chokoladekage',
      'smaakager_cookies',
      'surdejsbolle_smor',
    ],
    'cookie': ['smaakager_cookies'],
    'doughnut': ['donut'],
    'pancake': ['pandekager', 'french_toast'],
    'ice cream': ['is_flodeis'],
    'chocolate': ['moerk_chokolade', 'chokoladekage'],
    'candy': ['slik_blandet'],
    'popcorn': ['popcorn'],
    'nut': ['mandler', 'valnoedder', 'peanuts', 'cashewnoedder'],
    'coffee': ['caffe_latte', 'sort_kaffe'],
    'espresso': ['sort_kaffe', 'caffe_latte'],
    'latte': ['caffe_latte'],
    'tea': ['te_kop'],
    'juice': ['appelsinjuice', 'smoothie_baer'],
    'milk': ['maelk_let', 'milkshake', 'caffe_latte'],
    'wine': ['vin_roed_hvid'],
    'beer': ['oel_pilsner'],
    'soda': ['sodavand_cola'],
    'soft drink': ['sodavand_cola'],
    'smoothie': ['smoothie_baer', 'milkshake', 'proteinshake'],
  };

  /// Broad food/dining ML Kit labels confirming the scene contains food.
  static const Set<String> mlKitPositiveFoodLabels = {
    'food',
    'dish',
    'meal',
    'cuisine',
    'ingredient',
    'produce',
    'natural foods',
    'fruit',
    'vegetable',
    'fast food',
    'junk food',
    'comfort food',
    'snack',
    'breakfast',
    'lunch',
    'dinner',
    'dessert',
    'baked goods',
    'beverage',
    'drink',
    'coffee',
    'tea',
    'juice',
    'wine',
    'beer',
    'salad',
    'soup',
    'bread',
    'cake',
    'pizza',
    'pasta',
    'sushi',
    'meat',
    'seafood',
    'cheese',
    'egg',
    'dairy',
  };

  /// Strong non-food ML Kit household/electronics/body/pet labels used only
  /// when NO food labels & NO FoodSeg103 boxes are detected.
  static const Set<String> mlKitStrongNonFoodLabels = {
    'computer',
    'computer keyboard',
    'keyboard',
    'laptop',
    'electronics',
    'electronic device',
    'mobile phone',
    'telephone',
    'television',
    'monitor',
    'gadget',
    'furniture',
    'chair',
    'couch',
    'sofa',
    'bed',
    'shoe',
    'footwear',
    'sneakers',
    'clothing',
    'textile',
    'shirt',
    'jeans',
    'jacket',
    'hand',
    'finger',
    'skin',
    'selfie',
    'person',
    'dog',
    'cat',
    'pet',
    'animal',
    'car',
    'vehicle',
    'wheel',
    'bicycle',
    'book',
    'paper',
    'newspaper',
    'toy',
    'tool',
    'watch',
    'bag',
    'backpack',
    'carpet',
    'floor',
    'flooring',
    'wall',
    'ceiling',
    'door',
    'window',
    'houseplant',
    'flower',
    'tree',
    'grass',
    'sink',
    'toilet',
  };

  /// Returns a human-readable FoodSeg103 class name (`''` for background/unknown).
  static String foodSegClassName(int classId) {
    if (classId <= 0) return '';
    return foodSeg103ClassNames[classId] ?? '';
  }

  /// Computes calibrated cosine-score priors (`0.0 .. 0.048`) per catalog index
  /// from Stage-1 FoodSeg103 detections and Google ML Kit 400-class labels.
  ///
  /// The cap (`0.048`) is intentionally conservative: it resolves visual ties and
  /// close confusions without ever overriding a strong MobileCLIP2-S2 match.
  static Map<int, double> computeClassPriors({
    required List<String> foodIds,
    required FoodEnsembleSignals signals,
  }) {
    if (foodIds.isEmpty || (!signals.hasFoodSeg && !signals.hasMlKit)) {
      return const {};
    }

    final idToIndex = <String, int>{};
    for (var i = 0; i < foodIds.length; i++) {
      idToIndex[foodIds[i]] = i;
    }

    final foodSegBoost = <int, double>{};
    for (final box in signals.foodSegBoxes) {
      if (box.classId <= 0 || box.score < 0.28) continue;
      final targets = foodSegToCatalogIds[box.classId];
      if (targets == null || targets.isEmpty) continue;
      // Specific 1-to-1 / 1-to-2 FoodSeg classes (grape, apple, banana, orange,
      // pizza, burger, fries) earn a crisp prior; broad buckets (bread/rice)
      // earn a gentler tie-breaker prior.
      final specificity = targets.length <= 2
          ? 0.030
          : (targets.length <= 5 ? 0.020 : 0.012);
      // Weight by detection confidence and box prominence on the plate.
      final prominence = (0.65 + math.min(0.35, box.area * 1.4));
      final boost = (specificity * box.score.clamp(0.28, 1.0) * prominence);
      for (final fid in targets) {
        final idx = idToIndex[fid];
        if (idx == null) continue;
        final prev = foodSegBoost[idx] ?? 0.0;
        if (boost > prev) foodSegBoost[idx] = boost;
      }
    }

    final mlKitBoost = <int, double>{};
    for (final lbl in signals.mlKitLabels) {
      if (lbl.confidence < 0.52) continue;
      final lower = lbl.label.trim().toLowerCase();
      final targets = mlKitLabelToCatalogIds[lower];
      if (targets == null || targets.isEmpty) continue;
      final specificity = targets.length <= 3
          ? 0.022
          : (targets.length <= 8 ? 0.014 : 0.008);
      final boost = specificity * lbl.confidence.clamp(0.52, 1.0);
      for (final fid in targets) {
        final idx = idToIndex[fid];
        if (idx == null) continue;
        final prev = mlKitBoost[idx] ?? 0.0;
        if (boost > prev) mlKitBoost[idx] = boost;
      }
    }

    final combined = <int, double>{};
    for (final entry in foodSegBoost.entries) {
      combined[entry.key] = entry.value;
    }
    for (final entry in mlKitBoost.entries) {
      combined[entry.key] =
          ((combined[entry.key] ?? 0.0) + entry.value).clamp(0.0, 0.048);
    }
    return combined;
  }

  /// Computes a focused cosine prior for a single Stage-1 [box] during per-region
  /// classification (`classifyRegionBox`).
  static Map<int, double> computeSingleBoxPrior({
    required List<String> foodIds,
    required DetectedFoodBox box,
  }) {
    if (box.classId <= 0 || box.score < 0.28) return const {};
    final targets = foodSegToCatalogIds[box.classId];
    if (targets == null || targets.isEmpty) return const {};

    final idToIndex = <String, int>{};
    for (var i = 0; i < foodIds.length; i++) {
      idToIndex[foodIds[i]] = i;
    }

    final specificity = targets.length <= 2
        ? 0.032
        : (targets.length <= 5 ? 0.022 : 0.012);
    final boost = (specificity * box.score.clamp(0.28, 1.0)).clamp(0.0, 0.034);
    final priors = <int, double>{};
    for (final fid in targets) {
      final idx = idToIndex[fid];
      if (idx != null) priors[idx] = boost;
    }
    return priors;
  }

  /// Maximum confidence of any positive food/drink label from Google ML Kit.
  static double maxMlKitFoodConfidence(FoodEnsembleSignals signals) {
    var best = 0.0;
    for (final l in signals.mlKitLabels) {
      final lower = l.label.trim().toLowerCase();
      if (mlKitPositiveFoodLabels.contains(lower) ||
          mlKitLabelToCatalogIds.containsKey(lower)) {
        if (l.confidence > best) best = l.confidence;
      }
    }
    return best;
  }

  /// Maximum confidence of any strong non-food household/body/device ML Kit label.
  static double maxMlKitNonFoodConfidence(FoodEnsembleSignals signals) {
    var best = 0.0;
    for (final l in signals.mlKitLabels) {
      final lower = l.label.trim().toLowerCase();
      if (mlKitStrongNonFoodLabels.contains(lower) && l.confidence > best) {
        best = l.confidence;
      }
    }
    return best;
  }

  /// True when ML Kit strongly sees an everyday non-food object (keyboard, shoe,
  /// hand, couch, pet, electronics) while seeing zero food AND FoodSeg103 found
  /// zero food boxes AND CLIP's real-photo food gate is not decisively high.
  static bool shouldVetoAsNonFood({
    required FoodEnsembleSignals signals,
    required double clipGateProb,
    required double clipRawFoodMax,
  }) {
    if (signals.hasFoodSeg) return false;
    final foodConf = maxMlKitFoodConfidence(signals);
    if (foodConf >= 0.48) return false;
    final nonFoodConf = maxMlKitNonFoodConfidence(signals);
    if (nonFoodConf < 0.72) return false;
    // Allow high-certainty CLIP food (e.g. a single berry ML Kit missed) to win.
    return clipGateProb < 0.78 && clipRawFoodMax < 0.29;
  }

  /// True when BOTH FoodSeg103 OR ML Kit strongly confirm real food is present,
  /// preventing over-aggressive non-food rejection on busy tablecloths.
  static bool hasStrongExternalFoodConfirmation(FoodEnsembleSignals signals) {
    final hasConfidentBox = signals.foodSegBoxes.any((b) => b.score >= 0.36);
    if (hasConfidentBox) return true;
    return maxMlKitFoodConfidence(signals) >= 0.68;
  }

  /// Returns a compact human-readable tag of active ML Kit food/scene cues.
  static String summarizeExternalCues(FoodEnsembleSignals signals) {
    final cues = <String>[];
    for (final l in signals.mlKitLabels.take(3)) {
      if (l.confidence >= 0.60) {
        cues.add('${l.label} ${(l.confidence * 100).round()}%');
      }
    }
    return cues.join(', ');
  }
}
