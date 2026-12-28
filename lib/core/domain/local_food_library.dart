import 'dart:convert';

import 'nutrition_models.dart';

part 'local_food_items_extra.dart';

/// Offline Nordic & international nutrition library with visual prototype vectors
/// for 100% on-device food recognition and clarifying-question profiling.

enum FoodCategory {
  breakfast,
  breadAndGrains,
  protein,
  fruitAndVeg,
  dairy,
  compositeMeal,
  snackAndSweet,
  drink,
}

enum QuestionProfile {
  cookedDish,
  saladOrBowl,
  sandwichOrBread,
  beverage,
  dairyOrOats,
  fruitOrSimple,
  snackOrSweet,
}

/// 16-dimensional visual prototype aligned with [VisualFeatureExtractor]:
/// [0]=red, [1]=orange/yellow, [2]=green, [3]=brown/tan, [4]=white/cream,
/// [5]=dark/char, [6]=warmth, [7]=saturation, [8]=brightness, [9]=contrast,
/// [10]=edgeDensity, [11]=centerDominance, [12]=redGreenRatio,
/// [13]=yellowBlueRatio, [14]=colorDiversity, [15]=glossiness
class FoodItem {
  const FoodItem({
    required this.id,
    required this.nameDa,
    required this.nameEn,
    required this.category,
    required this.per100g,
    required this.defaultPortionG,
    required this.portionLabelDa,
    required this.portionLabelEn,
    required this.questionProfile,
    required this.visualPrototype,
    this.aliases = const [],
    this.barcode,
    this.hasHighCalorieVariance = false,
  });

  final String id;
  final String nameDa;
  final String nameEn;
  final FoodCategory category;
  final NutritionMacros per100g;
  final double defaultPortionG;
  final String portionLabelDa;
  final String portionLabelEn;
  final QuestionProfile questionProfile;
  final List<double> visualPrototype;
  final List<String> aliases;
  final String? barcode;
  final bool hasHighCalorieVariance;

  String localizedName(String languageCode) =>
      languageCode == 'da' ? nameDa : nameEn;

  String localizedPortionLabel(String languageCode) =>
      languageCode == 'da' ? portionLabelDa : portionLabelEn;

  NutritionMacros macrosForGrams(double grams) => per100g.scaled(grams / 100.0);
}

abstract final class LocalFoodLibrary {
  static const List<FoodItem> items = <FoodItem>[
    // --- Breakfast & Grains ---
    FoodItem(
      id: 'havregryn_groed',
      nameDa: 'Havregrød',
      nameEn: 'Oatmeal porridge',
      category: FoodCategory.breakfast,
      per100g: NutritionMacros(kcal: 71, proteinG: 2.5, carbsG: 12.0, fatG: 1.5, fiberG: 1.7),
      defaultPortionG: 280,
      portionLabelDa: '1 skål (280 g)',
      portionLabelEn: '1 bowl (280 g)',
      questionProfile: QuestionProfile.dairyOrOats,
      aliases: ['havregryn', 'oats', 'porridge', 'grød'],
      barcode: '5701234000011',
      hasHighCalorieVariance: true,
      visualPrototype: [0.10, 0.28, 0.05, 0.35, 0.72, 0.05, 0.55, 0.18, 0.78, 0.25, 0.30, 0.65, 0.12, 0.30, 0.22, 0.35],
    ),
    FoodItem(
      id: 'skyr_baer',
      nameDa: 'Skyr med bær & müsli',
      nameEn: 'Skyr yogurt with berries & granola',
      category: FoodCategory.breakfast,
      per100g: NutritionMacros(kcal: 92, proteinG: 8.6, carbsG: 11.4, fatG: 1.2, fiberG: 1.8),
      defaultPortionG: 250,
      portionLabelDa: '1 skål (250 g)',
      portionLabelEn: '1 bowl (250 g)',
      questionProfile: QuestionProfile.dairyOrOats,
      aliases: ['skyr', 'yoghurt', 'yogurt', 'granola', 'berries'],
      barcode: '5701234000028',
      hasHighCalorieVariance: true,
      visualPrototype: [0.35, 0.12, 0.06, 0.18, 0.78, 0.14, 0.38, 0.35, 0.80, 0.48, 0.42, 0.68, 0.45, 0.18, 0.52, 0.42],
    ),
    FoodItem(
      id: 'rugbroed_aeg',
      nameDa: 'Rugbrød med æg',
      nameEn: 'Rye bread with boiled egg',
      category: FoodCategory.breadAndGrains,
      per100g: NutritionMacros(kcal: 194, proteinG: 9.2, carbsG: 21.8, fatG: 7.4, fiberG: 4.6),
      defaultPortionG: 115,
      portionLabelDa: '1 skive m. æg (115 g)',
      portionLabelEn: '1 slice w. egg (115 g)',
      questionProfile: QuestionProfile.sandwichOrBread,
      aliases: ['rugbrød', 'smørrebrød', 'rye', 'egg', 'æg'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.12, 0.45, 0.12, 0.52, 0.56, 0.20, 0.58, 0.42, 0.58, 0.60, 0.55, 0.72, 0.15, 0.55, 0.48, 0.32],
    ),
    FoodItem(
      id: 'rugbroed_makrel',
      nameDa: 'Rugbrød med makrel i tomat',
      nameEn: 'Rye bread with mackerel in tomato',
      category: FoodCategory.breadAndGrains,
      per100g: NutritionMacros(kcal: 214, proteinG: 11.4, carbsG: 20.5, fatG: 9.4, fiberG: 4.1),
      defaultPortionG: 115,
      portionLabelDa: '1 skive m. makrel (115 g)',
      portionLabelEn: '1 slice w. mackerel (115 g)',
      questionProfile: QuestionProfile.sandwichOrBread,
      aliases: ['makrel', 'tomat', 'rugbrød', 'mackerel', 'smørrebrød'],
      barcode: '5701234000035',
      hasHighCalorieVariance: true,
      visualPrototype: [0.68, 0.32, 0.05, 0.48, 0.15, 0.18, 0.74, 0.62, 0.48, 0.52, 0.48, 0.70, 0.75, 0.40, 0.44, 0.50],
    ),
    FoodItem(
      id: 'rugbroed_ost',
      nameDa: 'Rugbrød med ost',
      nameEn: 'Rye bread with cheese',
      category: FoodCategory.breadAndGrains,
      per100g: NutritionMacros(kcal: 266, proteinG: 12.6, carbsG: 23.0, fatG: 13.5, fiberG: 4.5),
      defaultPortionG: 85,
      portionLabelDa: '1 skive m. ost (85 g)',
      portionLabelEn: '1 slice w. cheese (85 g)',
      questionProfile: QuestionProfile.sandwichOrBread,
      aliases: ['ostemad', 'ost', 'cheese', 'rugbrød'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.14, 0.58, 0.06, 0.46, 0.38, 0.16, 0.68, 0.46, 0.64, 0.42, 0.38, 0.66, 0.22, 0.66, 0.36, 0.38],
    ),
    FoodItem(
      id: 'surdejsbolle_smor',
      nameDa: 'Surdejsbolle med smør & ost',
      nameEn: 'Sourdough bun with butter & cheese',
      category: FoodCategory.breakfast,
      per100g: NutritionMacros(kcal: 318, proteinG: 11.2, carbsG: 37.5, fatG: 13.6, fiberG: 2.4),
      defaultPortionG: 110,
      portionLabelDa: '1 bolle (110 g)',
      portionLabelEn: '1 bun (110 g)',
      questionProfile: QuestionProfile.sandwichOrBread,
      aliases: ['bolle', 'surdej', 'morgenmad', 'bun', 'sourdough', 'bmo'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.18, 0.52, 0.04, 0.56, 0.42, 0.12, 0.72, 0.44, 0.68, 0.46, 0.42, 0.68, 0.28, 0.62, 0.34, 0.28],
    ),
    FoodItem(
      id: 'avocadomad',
      nameDa: 'Avocadomad på rugbrød',
      nameEn: 'Avocado toast on rye bread',
      category: FoodCategory.breakfast,
      per100g: NutritionMacros(kcal: 196, proteinG: 4.8, carbsG: 19.5, fatG: 10.8, fiberG: 6.2),
      defaultPortionG: 130,
      portionLabelDa: '1 skive m. ½ avocado (130 g)',
      portionLabelEn: '1 slice w. ½ avocado (130 g)',
      questionProfile: QuestionProfile.sandwichOrBread,
      aliases: ['avocado', 'toast', 'rugbrød', 'avocadomad'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.08, 0.26, 0.72, 0.42, 0.16, 0.14, 0.42, 0.58, 0.55, 0.54, 0.48, 0.70, 0.10, 0.42, 0.46, 0.36],
    ),
    FoodItem(
      id: 'spejlaeg_toast',
      nameDa: 'Spejlæg på ristet brød',
      nameEn: 'Fried eggs on toast',
      category: FoodCategory.breakfast,
      per100g: NutritionMacros(kcal: 215, proteinG: 11.4, carbsG: 17.5, fatG: 11.0, fiberG: 1.5),
      defaultPortionG: 160,
      portionLabelDa: '2 æg + 1 skive (160 g)',
      portionLabelEn: '2 eggs + 1 slice (160 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['spejlæg', 'æg', 'fried egg', 'toast', 'breakfast'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.16, 0.58, 0.05, 0.34, 0.72, 0.08, 0.66, 0.52, 0.78, 0.55, 0.40, 0.74, 0.24, 0.68, 0.42, 0.52],
    ),

    // --- Fruits & Vegetables ---
    FoodItem(
      id: 'vindruer',
      nameDa: 'Vindruer (grønne / røde)',
      nameEn: 'Grapes (green / red)',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 69, proteinG: 0.7, carbsG: 16.5, fatG: 0.2, fiberG: 0.9),
      defaultPortionG: 120,
      portionLabelDa: '1 lille klase / håndfuld (120 g)',
      portionLabelEn: '1 small bunch / cup (120 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['vindruer', 'vindrue', 'druer', 'grapes', 'grape', 'grønne vindruer', 'røde vindruer'],
      visualPrototype: [0.22, 0.28, 0.64, 0.14, 0.14, 0.14, 0.44, 0.56, 0.58, 0.48, 0.54, 0.72, 0.30, 0.40, 0.34, 0.66],
    ),
    FoodItem(
      id: 'kiwi',
      nameDa: 'Kiwi',
      nameEn: 'Kiwi fruit',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 61, proteinG: 1.1, carbsG: 11.7, fatG: 0.5, fiberG: 3.0),
      defaultPortionG: 75,
      portionLabelDa: '1 stk (75 g)',
      portionLabelEn: '1 kiwi (75 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['kiwi', 'kiwifruit', 'frugt'],
      visualPrototype: [0.08, 0.22, 0.74, 0.44, 0.16, 0.14, 0.38, 0.58, 0.54, 0.50, 0.46, 0.70, 0.10, 0.36, 0.38, 0.42],
    ),
    FoodItem(
      id: 'blaabaer',
      nameDa: 'Blåbær',
      nameEn: 'Blueberries',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 57, proteinG: 0.7, carbsG: 12.1, fatG: 0.3, fiberG: 2.4),
      defaultPortionG: 100,
      portionLabelDa: '1 lille skål (100 g)',
      portionLabelEn: '1 small bowl (100 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['blåbær', 'blueberries', 'blueberry', 'bær'],
      visualPrototype: [0.10, 0.06, 0.08, 0.16, 0.16, 0.72, 0.18, 0.44, 0.28, 0.44, 0.56, 0.70, 0.32, 0.14, 0.24, 0.54],
    ),
    FoodItem(
      id: 'hindbaer',
      nameDa: 'Hindbær',
      nameEn: 'Raspberries',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 46, proteinG: 1.2, carbsG: 5.4, fatG: 0.7, fiberG: 6.5),
      defaultPortionG: 100,
      portionLabelDa: '1 bakke / skål (100 g)',
      portionLabelEn: '1 cup (100 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['hindbær', 'raspberries', 'raspberry', 'bær'],
      visualPrototype: [0.88, 0.10, 0.06, 0.10, 0.10, 0.14, 0.70, 0.80, 0.48, 0.54, 0.68, 0.70, 0.90, 0.18, 0.26, 0.34],
    ),
    FoodItem(
      id: 'vandmelon',
      nameDa: 'Vandmelon',
      nameEn: 'Watermelon',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 30, proteinG: 0.6, carbsG: 7.2, fatG: 0.2, fiberG: 0.4),
      defaultPortionG: 200,
      portionLabelDa: '1 skive (200 g)',
      portionLabelEn: '1 slice (200 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['vandmelon', 'melon', 'watermelon', 'frugt'],
      visualPrototype: [0.86, 0.14, 0.30, 0.06, 0.14, 0.08, 0.74, 0.82, 0.60, 0.52, 0.40, 0.70, 0.76, 0.22, 0.40, 0.56],
    ),
    FoodItem(
      id: 'mango',
      nameDa: 'Mango',
      nameEn: 'Mango',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 60, proteinG: 0.8, carbsG: 13.4, fatG: 0.4, fiberG: 1.6),
      defaultPortionG: 150,
      portionLabelDa: '½ mango (150 g)',
      portionLabelEn: '½ mango (150 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['mango', 'frugt'],
      visualPrototype: [0.44, 0.88, 0.14, 0.12, 0.12, 0.04, 0.88, 0.84, 0.72, 0.34, 0.28, 0.68, 0.68, 0.88, 0.28, 0.52],
    ),
    FoodItem(
      id: 'ost_skiver',
      nameDa: 'Skæreost / cheddar',
      nameEn: 'Sliced cheese / cheddar',
      category: FoodCategory.dairy,
      per100g: NutritionMacros(kcal: 356, proteinG: 25.0, carbsG: 1.3, fatG: 27.8, fiberG: 0.0),
      defaultPortionG: 30,
      portionLabelDa: '2 skiver (30 g)',
      portionLabelEn: '2 slices (30 g)',
      questionProfile: QuestionProfile.snackOrSweet,
      aliases: ['ost', 'skæreost', 'cheddar', 'gouda', 'cheese', 'danbo'],
      visualPrototype: [0.16, 0.78, 0.04, 0.22, 0.42, 0.04, 0.78, 0.58, 0.78, 0.28, 0.24, 0.70, 0.26, 0.78, 0.18, 0.40],
    ),
    FoodItem(
      id: 'mandarin',
      nameDa: 'Mandarin / clementin',
      nameEn: 'Mandarin / clementine',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 53, proteinG: 0.8, carbsG: 11.5, fatG: 0.3, fiberG: 1.8),
      defaultPortionG: 75,
      portionLabelDa: '1 stk (75 g)',
      portionLabelEn: '1 fruit (75 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['mandarin', 'clementin', 'klementin', 'tangerine', 'citrus', 'satsuma'],
      hasHighCalorieVariance: false,
      visualPrototype: [0.68, 0.88, 0.06, 0.14, 0.10, 0.04, 0.92, 0.88, 0.68, 0.34, 0.28, 0.72, 0.78, 0.90, 0.20, 0.56],
    ),
    FoodItem(
      id: 'appelsin',
      nameDa: 'Appelsin',
      nameEn: 'Orange',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 47, proteinG: 0.9, carbsG: 9.4, fatG: 0.1, fiberG: 2.4),
      defaultPortionG: 150,
      portionLabelDa: '1 mellemstor (150 g)',
      portionLabelEn: '1 medium (150 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['appelsin', 'orange', 'citrus', 'frugt'],
      visualPrototype: [0.64, 0.90, 0.06, 0.12, 0.10, 0.04, 0.90, 0.86, 0.70, 0.32, 0.28, 0.74, 0.76, 0.90, 0.18, 0.50],
    ),
    FoodItem(
      id: 'citron',
      nameDa: 'Citron',
      nameEn: 'Lemon',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 29, proteinG: 1.1, carbsG: 6.5, fatG: 0.3, fiberG: 2.8),
      defaultPortionG: 60,
      portionLabelDa: '1 stk (60 g)',
      portionLabelEn: '1 lemon (60 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['citron', 'lemon', 'lime', 'citrus'],
      visualPrototype: [0.14, 0.94, 0.12, 0.06, 0.18, 0.02, 0.82, 0.82, 0.86, 0.28, 0.24, 0.68, 0.22, 0.94, 0.16, 0.48],
    ),
    FoodItem(
      id: 'jordbaer',
      nameDa: 'Jordbær',
      nameEn: 'Strawberries',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 33, proteinG: 0.7, carbsG: 5.7, fatG: 0.3, fiberG: 2.0),
      defaultPortionG: 120,
      portionLabelDa: '1 skål (120 g)',
      portionLabelEn: '1 bowl (120 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['jordbær', 'strawberry', 'strawberries', 'bær', 'berries'],
      visualPrototype: [0.90, 0.12, 0.18, 0.08, 0.12, 0.06, 0.78, 0.82, 0.54, 0.44, 0.46, 0.68, 0.88, 0.20, 0.32, 0.54],
    ),
    FoodItem(
      id: 'paere',
      nameDa: 'Pære',
      nameEn: 'Pear',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 57, proteinG: 0.4, carbsG: 12.1, fatG: 0.1, fiberG: 3.1),
      defaultPortionG: 160,
      portionLabelDa: '1 mellemstor (160 g)',
      portionLabelEn: '1 medium (160 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['pære', 'pear', 'frugt'],
      visualPrototype: [0.12, 0.54, 0.62, 0.14, 0.20, 0.04, 0.56, 0.56, 0.72, 0.30, 0.26, 0.66, 0.16, 0.62, 0.24, 0.42],
    ),
    FoodItem(
      id: 'ananas',
      nameDa: 'Ananas',
      nameEn: 'Pineapple',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 50, proteinG: 0.5, carbsG: 11.7, fatG: 0.1, fiberG: 1.4),
      defaultPortionG: 150,
      portionLabelDa: '2 skiver (150 g)',
      portionLabelEn: '2 slices (150 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['ananas', 'pineapple', 'frugt'],
      visualPrototype: [0.16, 0.88, 0.22, 0.18, 0.20, 0.04, 0.82, 0.78, 0.78, 0.42, 0.44, 0.66, 0.24, 0.86, 0.32, 0.48],
    ),
    FoodItem(
      id: 'agurk',
      nameDa: 'Agurk',
      nameEn: 'Cucumber',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 15, proteinG: 0.7, carbsG: 2.8, fatG: 0.1, fiberG: 0.5),
      defaultPortionG: 100,
      portionLabelDa: '½ agurk (100 g)',
      portionLabelEn: '½ cucumber (100 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['agurk', 'cucumber', 'grønt'],
      visualPrototype: [0.04, 0.12, 0.86, 0.06, 0.24, 0.08, 0.22, 0.64, 0.54, 0.36, 0.34, 0.64, 0.06, 0.24, 0.22, 0.44],
    ),
    FoodItem(
      id: 'peberfrugt',
      nameDa: 'Peberfrugt',
      nameEn: 'Bell pepper',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 31, proteinG: 1.0, carbsG: 5.5, fatG: 0.3, fiberG: 2.1),
      defaultPortionG: 120,
      portionLabelDa: '1 stk (120 g)',
      portionLabelEn: '1 pepper (120 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['peberfrugt', 'bell pepper', 'paprika', 'grønt'],
      visualPrototype: [0.84, 0.34, 0.12, 0.06, 0.12, 0.04, 0.82, 0.86, 0.62, 0.36, 0.30, 0.70, 0.86, 0.40, 0.24, 0.72],
    ),
    FoodItem(
      id: 'tomat',
      nameDa: 'Tomater',
      nameEn: 'Tomatoes',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 18, proteinG: 0.9, carbsG: 2.7, fatG: 0.2, fiberG: 1.2),
      defaultPortionG: 120,
      portionLabelDa: '1 stor tomat (120 g)',
      portionLabelEn: '1 large tomato (120 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['tomat', 'tomater', 'tomato', 'cherrytomat'],
      visualPrototype: [0.90, 0.20, 0.10, 0.06, 0.10, 0.04, 0.84, 0.84, 0.56, 0.34, 0.26, 0.70, 0.90, 0.26, 0.20, 0.74],
    ),
    FoodItem(
      id: 'blomkaal',
      nameDa: 'Blomkål',
      nameEn: 'Cauliflower',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 25, proteinG: 1.9, carbsG: 3.0, fatG: 0.3, fiberG: 2.0),
      defaultPortionG: 150,
      portionLabelDa: '1 portion (150 g)',
      portionLabelEn: '1 serving (150 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['blomkål', 'cauliflower', 'kål'],
      visualPrototype: [0.06, 0.16, 0.12, 0.10, 0.90, 0.04, 0.36, 0.12, 0.88, 0.38, 0.62, 0.68, 0.10, 0.22, 0.18, 0.24],
    ),
    FoodItem(
      id: 'champignon',
      nameDa: 'Champignon',
      nameEn: 'Mushrooms',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 22, proteinG: 3.1, carbsG: 2.3, fatG: 0.3, fiberG: 1.0),
      defaultPortionG: 100,
      portionLabelDa: '1 portion (100 g)',
      portionLabelEn: '1 serving (100 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['champignon', 'svampe', 'mushroom', 'mushrooms'],
      visualPrototype: [0.12, 0.20, 0.04, 0.54, 0.64, 0.14, 0.46, 0.18, 0.66, 0.42, 0.44, 0.66, 0.18, 0.26, 0.22, 0.26],
    ),
    FoodItem(
      id: 'banan',
      nameDa: 'Banan',
      nameEn: 'Banana',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 89, proteinG: 1.1, carbsG: 22.8, fatG: 0.3, fiberG: 2.6),
      defaultPortionG: 120,
      portionLabelDa: '1 mellemstor (120 g)',
      portionLabelEn: '1 medium (120 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['banana', 'frugt', 'fruit'],
      visualPrototype: [0.12, 0.88, 0.14, 0.12, 0.28, 0.04, 0.80, 0.72, 0.82, 0.30, 0.26, 0.60, 0.20, 0.88, 0.20, 0.34],
    ),
    FoodItem(
      id: 'aeble',
      nameDa: 'Æble',
      nameEn: 'Apple',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 52, proteinG: 0.3, carbsG: 13.8, fatG: 0.2, fiberG: 2.4),
      defaultPortionG: 150,
      portionLabelDa: '1 mellemstort (150 g)',
      portionLabelEn: '1 medium (150 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['apple', 'frugt', 'fruit', 'æble'],
      visualPrototype: [0.80, 0.25, 0.18, 0.06, 0.18, 0.04, 0.70, 0.74, 0.62, 0.34, 0.28, 0.66, 0.82, 0.26, 0.28, 0.66],
    ),
    FoodItem(
      id: 'avocado_hel',
      nameDa: 'Avocado',
      nameEn: 'Avocado',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 160, proteinG: 2.0, carbsG: 8.5, fatG: 14.7, fiberG: 6.7),
      defaultPortionG: 75,
      portionLabelDa: '½ avocado (75 g)',
      portionLabelEn: '½ avocado (75 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['avocado', 'guacamole'],
      visualPrototype: [0.06, 0.24, 0.82, 0.18, 0.10, 0.16, 0.36, 0.64, 0.54, 0.44, 0.32, 0.68, 0.08, 0.34, 0.32, 0.40],
    ),
    FoodItem(
      id: 'groen_salat_feta',
      nameDa: 'Grøn salat med feta & kylling',
      nameEn: 'Green salad with feta & chicken',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 118, proteinG: 10.6, carbsG: 5.2, fatG: 6.1, fiberG: 2.1),
      defaultPortionG: 320,
      portionLabelDa: '1 stor skål (320 g)',
      portionLabelEn: '1 large bowl (320 g)',
      questionProfile: QuestionProfile.saladOrBowl,
      aliases: ['salat', 'salad', 'feta', 'kyllingesalat', 'caesar'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.22, 0.22, 0.84, 0.18, 0.44, 0.06, 0.38, 0.68, 0.58, 0.68, 0.78, 0.74, 0.16, 0.32, 0.76, 0.30],
    ),
    FoodItem(
      id: 'broccoli_dampet',
      nameDa: 'Broccoli (dampet)',
      nameEn: 'Steamed broccoli',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 35, proteinG: 2.8, carbsG: 6.6, fatG: 0.4, fiberG: 3.3),
      defaultPortionG: 150,
      portionLabelDa: '1 portion (150 g)',
      portionLabelEn: '1 serving (150 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['broccoli', 'grøntsager', 'vegetables'],
      visualPrototype: [0.04, 0.10, 0.90, 0.06, 0.06, 0.14, 0.20, 0.72, 0.44, 0.56, 0.80, 0.68, 0.05, 0.20, 0.26, 0.20],
    ),
    FoodItem(
      id: 'gulerod',
      nameDa: 'Gulerødder',
      nameEn: 'Carrots',
      category: FoodCategory.fruitAndVeg,
      per100g: NutritionMacros(kcal: 41, proteinG: 0.9, carbsG: 9.6, fatG: 0.2, fiberG: 2.8),
      defaultPortionG: 100,
      portionLabelDa: '1 stor gulerod (100 g)',
      portionLabelEn: '1 large carrot (100 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['gulerod', 'carrot', 'carrots', 'snack'],
      visualPrototype: [0.58, 0.84, 0.08, 0.12, 0.08, 0.04, 0.90, 0.86, 0.66, 0.36, 0.32, 0.62, 0.68, 0.84, 0.22, 0.40],
    ),

    // --- Proteins ---
    FoodItem(
      id: 'kyllingebryst',
      nameDa: 'Stegt kyllingebryst',
      nameEn: 'Pan-seared chicken breast',
      category: FoodCategory.protein,
      per100g: NutritionMacros(kcal: 165, proteinG: 31.0, carbsG: 0.0, fatG: 3.6, fiberG: 0.0),
      defaultPortionG: 160,
      portionLabelDa: '1 filet (160 g)',
      portionLabelEn: '1 breast (160 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['kylling', 'chicken', 'breast', 'filet'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.22, 0.42, 0.06, 0.60, 0.56, 0.12, 0.64, 0.36, 0.68, 0.44, 0.38, 0.72, 0.32, 0.50, 0.30, 0.44],
    ),
    FoodItem(
      id: 'laks_ovn',
      nameDa: 'Ovnbagt laks',
      nameEn: 'Baked salmon fillet',
      category: FoodCategory.protein,
      per100g: NutritionMacros(kcal: 208, proteinG: 20.4, carbsG: 0.0, fatG: 13.4, fiberG: 0.0),
      defaultPortionG: 150,
      portionLabelDa: '1 laksefilet (150 g)',
      portionLabelEn: '1 fillet (150 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['laks', 'salmon', 'fisk', 'fish'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.74, 0.52, 0.08, 0.26, 0.22, 0.08, 0.82, 0.66, 0.66, 0.46, 0.42, 0.70, 0.78, 0.58, 0.38, 0.58],
    ),
    FoodItem(
      id: 'frikadeller',
      nameDa: 'Danske frikadeller',
      nameEn: 'Danish pan-fried meatballs',
      category: FoodCategory.protein,
      per100g: NutritionMacros(kcal: 224, proteinG: 15.2, carbsG: 7.4, fatG: 14.8, fiberG: 0.6),
      defaultPortionG: 150,
      portionLabelDa: '3 frikadeller (150 g)',
      portionLabelEn: '3 meatballs (150 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['frikadelle', 'frikadeller', 'meatballs', 'svinekød'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.24, 0.24, 0.05, 0.82, 0.12, 0.42, 0.68, 0.44, 0.38, 0.52, 0.50, 0.70, 0.38, 0.40, 0.34, 0.46],
    ),
    FoodItem(
      id: 'hakkeboef',
      nameDa: 'Hakkebøf (oksekød)',
      nameEn: 'Beef patty',
      category: FoodCategory.protein,
      per100g: NutritionMacros(kcal: 235, proteinG: 24.0, carbsG: 0.5, fatG: 15.2, fiberG: 0.0),
      defaultPortionG: 150,
      portionLabelDa: '1 bøf (150 g)',
      portionLabelEn: '1 patty (150 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['bøf', 'oksekød', 'beef', 'steak', 'hakkebøf'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.26, 0.14, 0.04, 0.86, 0.06, 0.62, 0.58, 0.38, 0.28, 0.50, 0.54, 0.72, 0.40, 0.26, 0.28, 0.48],
    ),
    FoodItem(
      id: 'kogte_aeg',
      nameDa: 'Kogte æg',
      nameEn: 'Boiled eggs',
      category: FoodCategory.protein,
      per100g: NutritionMacros(kcal: 147, proteinG: 12.6, carbsG: 0.8, fatG: 10.6, fiberG: 0.0),
      defaultPortionG: 120,
      portionLabelDa: '2 æg (120 g)',
      portionLabelEn: '2 eggs (120 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['æg', 'egg', 'eggs', 'blødkogt', 'hårdkogt'],
      visualPrototype: [0.08, 0.48, 0.04, 0.10, 0.86, 0.02, 0.54, 0.38, 0.88, 0.42, 0.28, 0.70, 0.14, 0.56, 0.26, 0.46],
    ),
    FoodItem(
      id: 'tofu_stegt',
      nameDa: 'Stegt tofu',
      nameEn: 'Pan-fried tofu',
      category: FoodCategory.protein,
      per100g: NutritionMacros(kcal: 144, proteinG: 15.8, carbsG: 3.5, fatG: 8.2, fiberG: 1.2),
      defaultPortionG: 150,
      portionLabelDa: '1 portion (150 g)',
      portionLabelEn: '1 serving (150 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['tofu', 'vegansk', 'vegan', 'plantebaseret'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.10, 0.46, 0.06, 0.42, 0.66, 0.08, 0.58, 0.32, 0.76, 0.46, 0.48, 0.66, 0.18, 0.52, 0.28, 0.34],
    ),

    // --- Composite Meals ---
    FoodItem(
      id: 'pasta_bolognese',
      nameDa: 'Pasta bolognese',
      nameEn: 'Spaghetti bolognese',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 142, proteinG: 7.8, carbsG: 16.5, fatG: 4.8, fiberG: 1.6),
      defaultPortionG: 380,
      portionLabelDa: '1 dyb tallerken (380 g)',
      portionLabelEn: '1 deep plate (380 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['pasta', 'spaghetti', 'bolognese', 'kødsovs', 'italiensk'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.76, 0.48, 0.10, 0.36, 0.22, 0.10, 0.84, 0.68, 0.54, 0.62, 0.72, 0.76, 0.78, 0.56, 0.62, 0.46],
    ),
    FoodItem(
      id: 'lasagne',
      nameDa: 'Lasagne',
      nameEn: 'Lasagna',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 158, proteinG: 9.2, carbsG: 14.0, fatG: 7.2, fiberG: 1.4),
      defaultPortionG: 350,
      portionLabelDa: '1 stykke (350 g)',
      portionLabelEn: '1 piece (350 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['lasagne', 'lasagna', 'pasta'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.62, 0.54, 0.06, 0.52, 0.28, 0.18, 0.82, 0.62, 0.56, 0.58, 0.58, 0.74, 0.64, 0.62, 0.52, 0.50],
    ),
    FoodItem(
      id: 'kylling_karry_ris',
      nameDa: 'Kylling i karry med ris',
      nameEn: 'Chicken curry with rice',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 148, proteinG: 9.4, carbsG: 16.2, fatG: 5.0, fiberG: 1.2),
      defaultPortionG: 400,
      portionLabelDa: '1 tallerken (400 g)',
      portionLabelEn: '1 plate (400 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['karry', 'curry', 'ris', 'rice', 'kylling'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.22, 0.82, 0.10, 0.28, 0.56, 0.06, 0.82, 0.68, 0.74, 0.52, 0.48, 0.74, 0.30, 0.84, 0.54, 0.54],
    ),
    FoodItem(
      id: 'pizza_margherita',
      nameDa: 'Pizza margherita',
      nameEn: 'Margherita pizza',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 256, proteinG: 10.6, carbsG: 32.0, fatG: 9.4, fiberG: 2.2),
      defaultPortionG: 340,
      portionLabelDa: '1 hel pizza (340 g)',
      portionLabelEn: '1 whole pizza (340 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['pizza', 'margherita', 'pepperoni', 'slice'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.72, 0.56, 0.18, 0.42, 0.46, 0.16, 0.82, 0.66, 0.64, 0.64, 0.62, 0.78, 0.72, 0.62, 0.68, 0.48],
    ),
    FoodItem(
      id: 'burger_okse',
      nameDa: 'Burger med oksekød',
      nameEn: 'Beef burger',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 248, proteinG: 13.8, carbsG: 21.5, fatG: 11.8, fiberG: 1.6),
      defaultPortionG: 260,
      portionLabelDa: '1 burger (260 g)',
      portionLabelEn: '1 burger (260 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['burger', 'cheeseburger', 'hamburger', 'fastfood'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.34, 0.48, 0.28, 0.72, 0.20, 0.30, 0.74, 0.58, 0.52, 0.68, 0.66, 0.78, 0.42, 0.56, 0.72, 0.44],
    ),
    FoodItem(
      id: 'poke_bowl_laks',
      nameDa: 'Poké bowl med laks & ris',
      nameEn: 'Salmon poké bowl with rice',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 146, proteinG: 9.8, carbsG: 15.6, fatG: 4.9, fiberG: 2.0),
      defaultPortionG: 380,
      portionLabelDa: '1 bowl (380 g)',
      portionLabelEn: '1 bowl (380 g)',
      questionProfile: QuestionProfile.saladOrBowl,
      aliases: ['poke', 'bowl', 'laks', 'sushi', 'edamame'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.56, 0.32, 0.62, 0.20, 0.52, 0.12, 0.54, 0.68, 0.66, 0.72, 0.74, 0.76, 0.48, 0.42, 0.88, 0.50],
    ),
    FoodItem(
      id: 'sushi_mix',
      nameDa: 'Sushi (maki & nigiri)',
      nameEn: 'Sushi assortment (maki & nigiri)',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 154, proteinG: 6.4, carbsG: 26.8, fatG: 2.2, fiberG: 1.1),
      defaultPortionG: 260,
      portionLabelDa: '10 stykker (260 g)',
      portionLabelEn: '10 pieces (260 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['sushi', 'maki', 'nigiri', 'laks', 'japansk'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.46, 0.24, 0.34, 0.14, 0.74, 0.48, 0.42, 0.52, 0.64, 0.78, 0.76, 0.70, 0.50, 0.28, 0.72, 0.52],
    ),
    FoodItem(
      id: 'tomatsuppe',
      nameDa: 'Tomatsuppe',
      nameEn: 'Tomato soup',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 54, proteinG: 1.6, carbsG: 7.4, fatG: 2.0, fiberG: 1.4),
      defaultPortionG: 320,
      portionLabelDa: '1 skål (320 g)',
      portionLabelEn: '1 bowl (320 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['suppe', 'soup', 'tomatsuppe', 'tomato'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.88, 0.44, 0.06, 0.14, 0.16, 0.04, 0.88, 0.80, 0.54, 0.26, 0.22, 0.76, 0.90, 0.46, 0.24, 0.68],
    ),
    FoodItem(
      id: 'wrap_kylling',
      nameDa: 'Kyllingewrap med grønt',
      nameEn: 'Chicken & veggie wrap',
      category: FoodCategory.compositeMeal,
      per100g: NutritionMacros(kcal: 186, proteinG: 11.4, carbsG: 21.8, fatG: 5.8, fiberG: 2.4),
      defaultPortionG: 240,
      portionLabelDa: '1 wrap (240 g)',
      portionLabelEn: '1 wrap (240 g)',
      questionProfile: QuestionProfile.sandwichOrBread,
      aliases: ['wrap', 'tortilla', 'burrito', 'kylling', 'durum'],
      hasHighCalorieVariance: true,
      visualPrototype: [0.22, 0.44, 0.46, 0.46, 0.58, 0.10, 0.60, 0.46, 0.70, 0.54, 0.50, 0.68, 0.26, 0.52, 0.56, 0.26],
    ),
    FoodItem(
      id: 'kogte_kartofler',
      nameDa: 'Kogte kartofler',
      nameEn: 'Boiled potatoes',
      category: FoodCategory.breadAndGrains,
      per100g: NutritionMacros(kcal: 86, proteinG: 2.0, carbsG: 19.2, fatG: 0.1, fiberG: 1.8),
      defaultPortionG: 200,
      portionLabelDa: '3-4 kartofler (200 g)',
      portionLabelEn: '3-4 potatoes (200 g)',
      questionProfile: QuestionProfile.cookedDish,
      aliases: ['kartoffel', 'kartofler', 'potato', 'potatoes'],
      visualPrototype: [0.10, 0.64, 0.06, 0.34, 0.58, 0.04, 0.68, 0.36, 0.78, 0.34, 0.30, 0.66, 0.18, 0.66, 0.24, 0.36],
    ),
    FoodItem(
      id: 'kogt_ris',
      nameDa: 'Kogte jasminris',
      nameEn: 'Steamed jasmine rice',
      category: FoodCategory.breadAndGrains,
      per100g: NutritionMacros(kcal: 130, proteinG: 2.7, carbsG: 28.2, fatG: 0.3, fiberG: 0.4),
      defaultPortionG: 180,
      portionLabelDa: '1 portion (180 g)',
      portionLabelEn: '1 serving (180 g)',
      questionProfile: QuestionProfile.fruitOrSimple,
      aliases: ['ris', 'rice', 'jasminris', 'basmati'],
      visualPrototype: [0.04, 0.10, 0.04, 0.08, 0.94, 0.02, 0.30, 0.08, 0.92, 0.22, 0.44, 0.72, 0.08, 0.16, 0.12, 0.38],
    ),

    // --- Dairy, Snacks & Drinks ---
    FoodItem(
      id: 'hytteost',
      nameDa: 'Hytteost (4%)',
      nameEn: 'Cottage cheese (4%)',
      category: FoodCategory.dairy,
      per100g: NutritionMacros(kcal: 98, proteinG: 11.5, carbsG: 2.8, fatG: 4.3, fiberG: 0.0),
      defaultPortionG: 150,
      portionLabelDa: '1 portion (150 g)',
      portionLabelEn: '1 serving (150 g)',
      questionProfile: QuestionProfile.dairyOrOats,
      aliases: ['hytteost', 'cottage cheese', 'protein'],
      barcode: '5701234000042',
      visualPrototype: [0.04, 0.12, 0.04, 0.08, 0.92, 0.02, 0.32, 0.10, 0.90, 0.34, 0.56, 0.68, 0.08, 0.18, 0.16, 0.48],
    ),
    ..._extraFoodItems,
  ];

  static final List<FoodItem> _extraVisualItems = <FoodItem>[];
  static final List<FoodItem> _fridaItems = <FoodItem>[];
  static final Map<String, FoodItem> _byIdCache = <String, FoodItem>{};

  static void _rebuildCache() {
    _byIdCache
      ..clear()
      ..addEntries(items.map((e) => MapEntry(e.id, e)))
      ..addEntries(_extraVisualItems.map((e) => MapEntry(e.id, e)))
      ..addEntries(_fridaItems.map((e) => MapEntry(e.id, e)));
  }

  static List<FoodItem> get allVisualItems =>
      <FoodItem>[...items, ..._extraVisualItems];

  static int get fridaCount => _fridaItems.length;

  static int get totalCatalogCount =>
      items.length + _extraVisualItems.length + _fridaItems.length;

  /// Pure-Dart loader for `assets/data/visual_food_catalog.json` (62 extra visual foods).
  static int registerVisualItemsJson(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final list = (decoded['items'] as List<dynamic>? ?? const []);
    final coreIds = items.map((e) => e.id).toSet();
    final parsed = <FoodItem>[];
    const zeroProto = <double>[
      0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.5, 0.4,
      0.5, 0.4, 0.4, 0.6, 0.5, 0.5, 0.4, 0.4,
    ];
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final id = (raw['id'] as String?) ?? '';
      if (id.isEmpty || coreIds.contains(id)) continue;
      parsed.add(
        FoodItem(
          id: id,
          nameDa: (raw['nameDa'] as String?) ?? id,
          nameEn: (raw['nameEn'] as String?) ?? id,
          category: _parseCategory(raw['category'] as String?),
          per100g: NutritionMacros.sanitized(
            kcal: (raw['kcal'] as num?)?.toDouble() ?? 0,
            proteinG: (raw['proteinG'] as num?)?.toDouble() ?? 0,
            carbsG: (raw['carbsG'] as num?)?.toDouble() ?? 0,
            fatG: (raw['fatG'] as num?)?.toDouble() ?? 0,
            fiberG: (raw['fiberG'] as num?)?.toDouble() ?? 0,
          ),
          defaultPortionG: (raw['defaultPortionG'] as num?)?.toDouble() ?? 100,
          portionLabelDa: (raw['portionLabelDa'] as String?) ?? '100 g',
          portionLabelEn: (raw['portionLabelEn'] as String?) ?? '100 g',
          questionProfile: _parseProfile(raw['questionProfile'] as String?),
          aliases: ((raw['aliases'] as List<dynamic>?) ?? const [])
              .map((e) => e.toString())
              .toList(),
          hasHighCalorieVariance: (raw['hasHighCalorieVariance'] as bool?) ?? false,
          visualPrototype: zeroProto,
        ),
      );
    }
    _extraVisualItems
      ..clear()
      ..addAll(parsed);
    _rebuildCache();
    return parsed.length;
  }

  /// Pure-Dart loader for `assets/data/dtu_frida_5_5.json` (1,381 official DTU Frida Danish foods, CC BY 4.0).
  static int registerFridaJson(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, dynamic>;
    final list = (decoded['items'] as List<dynamic>? ?? const []);
    final parsed = <FoodItem>[];
    const zeroProto = <double>[
      0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.5, 0.4,
      0.5, 0.4, 0.4, 0.6, 0.5, 0.5, 0.4, 0.4,
    ];
    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final id = (raw['id'] as String?) ?? '';
      final name = (raw['n'] as String?) ?? '';
      if (id.isEmpty || name.isEmpty) continue;
      parsed.add(
        FoodItem(
          id: id,
          nameDa: name,
          nameEn: name,
          category: _inferFridaCategory(name),
          per100g: NutritionMacros.sanitized(
            kcal: (raw['k'] as num?)?.toDouble() ?? 0,
            proteinG: (raw['p'] as num?)?.toDouble() ?? 0,
            carbsG: (raw['c'] as num?)?.toDouble() ?? 0,
            fatG: (raw['f'] as num?)?.toDouble() ?? 0,
            fiberG: (raw['fi'] as num?)?.toDouble() ?? 0,
          ),
          defaultPortionG: 100,
          portionLabelDa: '100 g (DTU Frida)',
          portionLabelEn: '100 g (DTU Frida)',
          questionProfile: QuestionProfile.fruitOrSimple,
          aliases: const ['frida', 'dtu'],
          visualPrototype: zeroProto,
        ),
      );
    }
    _fridaItems
      ..clear()
      ..addAll(parsed);
    _rebuildCache();
    return parsed.length;
  }

  static FoodCategory _parseCategory(String? raw) {
    for (final c in FoodCategory.values) {
      if (c.name == raw) return c;
    }
    return FoodCategory.compositeMeal;
  }

  static QuestionProfile _parseProfile(String? raw) {
    for (final p in QuestionProfile.values) {
      if (p.name == raw) return p;
    }
    return QuestionProfile.cookedDish;
  }

  static FoodCategory _inferFridaCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('mælk') || lower.contains('ost') || lower.contains('yoghurt') || lower.contains('skyr') || lower.contains('fløde')) {
      return FoodCategory.dairy;
    }
    if (lower.contains('brød') || lower.contains('bolle') || lower.contains('mel') || lower.contains('pasta') || lower.contains('ris') || lower.contains('havre')) {
      return FoodCategory.breadAndGrains;
    }
    if (lower.contains('kylling') || lower.contains('okse') || lower.contains('svin') || lower.contains('laks') || lower.contains('fisk') || lower.contains('torsk') || lower.contains('æg') || lower.contains('reje')) {
      return FoodCategory.protein;
    }
    if (lower.contains('juice') || lower.contains('kaffe') || lower.contains('te,') || lower.contains('øl') || lower.contains('vin') || lower.contains('sodavand') || lower.contains('vand')) {
      return FoodCategory.drink;
    }
    if (lower.contains('kage') || lower.contains('chokolade') || lower.contains('slik') || lower.contains('is,') || lower.contains('kiks') || lower.contains('chips') || lower.contains('nød') || lower.contains('mandel')) {
      return FoodCategory.snackAndSweet;
    }
    return FoodCategory.fruitAndVeg;
  }

  static FoodItem? findById(String id) {
    if (_byIdCache.isEmpty) _rebuildCache();
    return _byIdCache[id];
  }

  static FoodItem? findByBarcode(String rawCode) {
    final cleaned = rawCode.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return null;
    for (final item in items) {
      if (item.barcode == cleaned) return item;
    }
    for (final item in _extraVisualItems) {
      if (item.barcode == cleaned) return item;
    }
    return null;
  }

  static List<FoodItem> search(
    String query, {
    FoodCategory? category,
    int maxResults = 80,
  }) {
    final q = query.trim().toLowerCase();
    bool matches(FoodItem item) {
      if (category != null && item.category != category) return false;
      if (q.isEmpty) return true;
      if (item.nameDa.toLowerCase().contains(q)) return true;
      if (item.nameEn.toLowerCase().contains(q)) return true;
      if (item.barcode != null && item.barcode!.contains(q)) return true;
      return item.aliases.any((a) => a.toLowerCase().contains(q));
    }

    final results = <FoodItem>[];
    for (final item in items) {
      if (matches(item)) results.add(item);
    }
    for (final item in _extraVisualItems) {
      if (matches(item)) results.add(item);
    }
    if (q.isNotEmpty || category != null) {
      for (final item in _fridaItems) {
        if (results.length >= maxResults) break;
        if (matches(item)) results.add(item);
      }
    }
    return results.length > maxResults ? results.sublist(0, maxResults) : results;
  }
}
