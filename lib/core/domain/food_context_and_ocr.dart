import 'dart:math' as math;

import 'food_ensemble_fusion.dart';
import 'local_food_library.dart';
import 'nutrition_label_ocr_parser.dart';
import 'nutrition_models.dart';

/// Pure-Dart packaging OCR matcher, bounding-box visual portion estimator,
/// and meal-slot context prior for KaloriKompas v3.2.0+.
///
/// Zero Flutter/DB imports — fast unit-testable via `package:test`.
abstract final class FoodContextAndOcr {
  /// Estimates visual portion grams from a Stage-1 FoodSeg103 bounding box area.
  ///
  /// Calibrated around typical single-item plate coverage (`0.20` of frame area):
  /// small sides smoothly scale down (`0.55x`), full-plate portions scale up (`1.55x`),
  /// always rounded cleanly to `5 g` steps.
  static double estimateGramsFromBox(FoodItem item, DetectedFoodBox? box) {
    if (box == null || box.area <= 0.005) return item.defaultPortionG;
    final ratio = math.sqrt(box.area / 0.20).clamp(0.55, 1.55);
    final raw = item.defaultPortionG * ratio;
    final rounded = (raw / 5.0).round() * 5.0;
    return rounded.clamp(10.0, 1200.0);
  }

  /// Detects a real back-of-pack nutrition table from full-photo ML Kit OCR text.
  ///
  /// Requires BOTH energy (`kcal`/`kj`) AND at least one table marker
  /// (`energi`, `næringsindhold`, `per 100`, `protein`, `kulhydrat`, `fedt`, etc.)
  /// so front-of-pack badges like "90 kcal" do not hijack visual recognition.
  static ParsedNutritionLabel? detectNutritionTableFromText(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.length < 18) return null;
    final lower = trimmed.toLowerCase();

    final hasEnergyUnit = lower.contains('kcal') || lower.contains('kj');
    if (!hasEnergyUnit) return null;

    var tableSignals = 0;
    for (final marker in const [
      'næringsindhold',
      'naeringsindhold',
      'nutrition',
      'energi',
      'energy',
      'pr. 100',
      'per 100',
      '100 g',
      '100g',
      '100 ml',
      '100ml',
      'protein',
      'kulhydrat',
      'carbohydrate',
      'fedt',
      'fat',
    ]) {
      if (lower.contains(marker)) tableSignals++;
    }
    if (tableSignals < 2) return null;

    return NutritionLabelOcrParser.parse(trimmed);
  }

  static const _zeroSugarKeywords = <String>[
    'zero',
    'sugar free',
    'sugarfree',
    'sukkerfri',
    'uden sukker',
    'no sugar',
    'pepsi max',
    'kondi free',
    'faxe kondi free',
    'monster ultra',
    'light',
    'diet',
  ];

  /// Packaging keyword rules: `(keywords, targetCatalogIds, boost, requiresNoZero)`.
  static const List<(List<String>, List<String>, double, bool)> _packagingRules = [
    // Zero / sugar-free beverages (checked FIRST to avoid regular cola misclassification)
    (
      [
        'coca-cola zero',
        'coca cola zero',
        'cola zero',
        'pepsi max',
        'faxe kondi free',
        'kondi free',
        'fanta zero',
        'sprite zero',
        'zero sugar',
        'sukkerfri sodavand',
      ],
      ['cola_zero'],
      0.095,
      false,
    ),
    (
      [
        'monster ultra',
        'red bull sugarfree',
        'sugarfree',
        'nocco',
        'state zero',
        'cult zero',
        'booster zero',
      ],
      ['energidrik_zero'],
      0.095,
      false,
    ),
    // Regular beverages (skipped if zero/sugar-free keyword is present)
    (
      ['red bull', 'monster energy', 'booster', 'energidrik', 'energy drink'],
      ['energidrik'],
      0.080,
      true,
    ),
    (
      ['coca-cola', 'coca cola', 'pepsi', 'fanta', 'faxe kondi', 'sprite', 'sodavand'],
      ['sodavand_cola'],
      0.075,
      true,
    ),
    (['danskvand', 'ramlosa', 'ramlösa', 'san pellegrino', 'sparkling water'], ['danskvand'], 0.085, false),
    (['appelsinjuice', 'orange juice', 'frugtjuice', 'innocent'], ['appelsinjuice'], 0.075, false),
    (['iskaffe', 'iced coffee', 'starbucks', 'caffe latte'], ['iskaffe', 'caffe_latte'], 0.070, false),
    (['tuborg', 'carlsberg', 'royal pilsner', 'heineken', 'pilsner', 'ipa', 'lager'], ['oel_pilsner'], 0.080, false),
    (['kakaomælk', 'kakaomaelk', 'cocio', 'matilde'], ['kakaomaelk'], 0.085, false),
    (['havredrik', 'oatly', 'oat drink'], ['havredrik'], 0.085, false),
    (['letmælk', 'minimælk', 'skummetmælk', 'sødmælk', 'mælk', 'arla'], ['maelk_let'], 0.060, false),
    // Dairy & breakfast tubs
    (['proteinpudding', 'protein pudding', 'ehrmann'], ['proteinpudding'], 0.085, false),
    (['græsk yoghurt', 'graesk yoghurt', 'greek yogurt', 'greek yoghurt'], ['graesk_yoghurt'], 0.085, false),
    (['skyr', 'cheasy skyr', 'ísey', 'isey'], ['skyr_baer'], 0.085, false),
    (['koldskål', 'koldskaal', 'kammerjunkere'], ['koldskaal'], 0.085, false),
    (['hytteost', 'cottage cheese'], ['hytteost'], 0.085, false),
    (['ymer', 'ymerdrys'], ['ymer_drys'], 0.085, false),
    (['havregryn', 'solgryn', 'rolled oats', 'oatmeal'], ['havregryn_groed'], 0.075, false),
    // Bread, spreads & snacks
    (['rugbrød', 'rugbroed', 'schulstad', 'kohberg'], ['rugbroed_ost', 'rugbroed_leverpostej'], 0.055, false),
    (['leverpostej', 'stryhns'], ['rugbroed_leverpostej'], 0.080, false),
    (['makrel', 'sæby', 'saeby'], ['rugbroed_makrel'], 0.080, false),
    (['knækbrød', 'knaekbroed', 'wasa', 'ryvita'], ['knaekbroed'], 0.080, false),
    (['riskiks', 'rice cakes', 'majskiks'], ['riskiks'], 0.085, false),
    (['proteinbar', 'protein bar', 'barebells', 'quest bar', 'maxim'], ['proteinbar'], 0.085, false),
    (['gifler', 'kanelgifler', 'pågen', 'pagen'], ['kanelgifler'], 0.085, false),
    (['kartoffelchips', 'kims', 'pringles', 'lays', 'taffel', 'chips'], ['kartoffelchips'], 0.070, false),
    (['popcorn'], ['popcorn'], 0.075, false),
    (['marabou', 'lindt', 'toms', 'chokolade', 'chocolate'], ['moerk_chokolade'], 0.065, false),
    (['lakrids', 'haribo', 'vingummi', 'katjes', 'malaco'], ['lakrids', 'slik_blandet'], 0.070, false),
    (['cookies', 'oreo', 'digestive', 'kiks'], ['smaakager_cookies'], 0.065, false),
    (['proteinshake', 'protein shake', 'whey'], ['proteinshake'], 0.080, false),
  ];

  /// Extracts front-of-pack product priors from offline ML Kit OCR text.
  static Map<int, double> computePackagingOcrPriors({
    required List<String> foodIds,
    required String recognizedText,
  }) {
    final trimmed = recognizedText.trim();
    if (trimmed.length < 3 || foodIds.isEmpty) return const {};

    final lower = trimmed.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    final hasZeroMarker = _zeroSugarKeywords.any((k) => lower.contains(k));

    final idToIndex = <String, int>{};
    for (var i = 0; i < foodIds.length; i++) {
      idToIndex[foodIds[i]] = i;
    }

    final priors = <int, double>{};
    for (final (keywords, targets, boost, requiresNoZero) in _packagingRules) {
      if (requiresNoZero && hasZeroMarker) continue;
      final matched = keywords.any((kw) => lower.contains(kw));
      if (!matched) continue;
      for (final fid in targets) {
        final idx = idToIndex[fid];
        if (idx == null) continue;
        final prev = priors[idx] ?? 0.0;
        if (boost > prev) priors[idx] = boost;
      }
    }
    return priors;
  }

  /// True when offline OCR read an unmistakable packaged food/drink keyword.
  static bool hasPackagingFoodConfirmation({
    required List<String> foodIds,
    required String recognizedText,
  }) =>
      computePackagingOcrPriors(
        foodIds: foodIds,
        recognizedText: recognizedText,
      ).isNotEmpty;

  static const Map<MealSlot, Set<String>> _slotFoodIds = {
    MealSlot.breakfast: {
      'havregryn_groed',
      'skyr_baer',
      'graesk_yoghurt',
      'chiagroed',
      'yoghurt_muesli',
      'ymer_drys',
      'hytteost',
      'surdejsbolle_smor',
      'rundstykke_ost',
      'tebirkes',
      'croissant',
      'spejlaeg_toast',
      'kogte_aeg',
      'omelet',
      'pandekager',
      'french_toast',
      'caffe_latte',
      'sort_kaffe',
      'te_kop',
      'appelsinjuice',
      'smoothie_baer',
      'banan',
    },
    MealSlot.lunch: {
      'rugbroed_aeg',
      'rugbroed_makrel',
      'rugbroed_ost',
      'rugbroed_leverpostej',
      'rugbroed_spegepoelse',
      'rugbroed_sild',
      'rugbroed_rejer',
      'rugbroed_roastbeef',
      'avocadomad',
      'knaekbroed',
      'club_sandwich',
      'grilled_cheese',
      'toast_skinke_ost',
      'groen_salat_feta',
      'caesar_salat',
      'tun_salat',
      'laks_salat',
      'wrap_kylling',
      'poelsehorn',
      'pizzasnegl',
      'pitabroed',
    },
    MealSlot.dinner: {
      'pasta_bolognese',
      'pasta_carbonara',
      'lasagne',
      'frikadeller',
      'hakkeboef',
      'laks_ovn',
      'svinekoed_kotelet',
      'flaeskesteg',
      'stegt_flaesk',
      'boller_i_karry',
      'braendende_kaerlighed',
      'biksemad',
      'tarteletter',
      'fiskefrikadeller',
      'chili_con_carne',
      'butter_chicken',
      'kyllingebryst',
      'kylling_karry_ris',
      'pizza_margherita',
      'burger_okse',
      'sushi_mix',
      'poke_bowl_laks',
      'tacos',
      'kebab_durum',
      'shawarma_tallerken',
      'ramen_nudler',
      'pad_thai',
      'risotto',
      'paella',
      'fish_and_chips',
      'hvid_fisk',
      'tomatsuppe',
      'miso_suppe',
      'bibimbap',
      'stegt_ris',
    },
    MealSlot.snack: {
      'vindruer',
      'mandarin',
      'appelsin',
      'aeble',
      'banan',
      'paere',
      'jordbaer',
      'blaabaer',
      'mandler',
      'valnoedder',
      'peanuts',
      'cashewnoedder',
      'pistacienoedder',
      'proteinbar',
      'proteinpudding',
      'riskiks',
      'moerk_chokolade',
      'kartoffelchips',
      'popcorn',
      'smaakager_cookies',
      'donut',
      'muffin_cupcake',
      'kanelsnegl',
      'kanelgifler',
      'hindbaersnitte',
      'romkugle',
      'is_flodeis',
      'slik_blandet',
      'lakrids',
      'cola_zero',
      'sodavand_cola',
      'energidrik_zero',
      'iskaffe',
    },
  };

  /// Gentle, bounded (`+0.014`) meal-slot context prior to break visual ties
  /// (e.g. breakfast porridge vs dinner risotto) without overriding clear visuals.
  static Map<int, double> computeMealSlotPriors({
    required List<String> foodIds,
    required MealSlot? mealSlot,
  }) {
    if (mealSlot == null || foodIds.isEmpty) return const {};
    final allowed = _slotFoodIds[mealSlot];
    if (allowed == null || allowed.isEmpty) return const {};

    final priors = <int, double>{};
    for (var i = 0; i < foodIds.length; i++) {
      if (allowed.contains(foodIds[i])) {
        priors[i] = 0.014;
      }
    }
    return priors;
  }
}
