import 'package:kit_core_domain/kit_core_domain.dart';

import 'nutrition_models.dart';

/// Offline Danish & English nutrition-label OCR parser (pure Dart).
class ParsedNutritionLabel {
  const ParsedNutritionLabel({
    required this.per100g,
    required this.servingGrams,
    required this.parsedFromKjOnly,
  });

  final NutritionMacros per100g;
  final double servingGrams;
  final bool parsedFromKjOnly;
}

abstract final class NutritionLabelOcrParser {
  static ParsedNutritionLabel? parse(String rawText) {
    if (rawText.trim().isEmpty) return null;
    final text = rawText.replaceAll('\r', '\n');

    double? extractNumber(RegExp re) {
      final m = re.firstMatch(text);
      if (m == null || m.groupCount < 1) return null;
      return LocalizedAmountParser.parseNonNegative(m.group(1) ?? '');
    }

    final kcalDirect = extractNumber(
      RegExp(r'(\d+(?:[.,]\d+)?)\s*kcal', caseSensitive: false),
    );
    final kjVal = extractNumber(
      RegExp(r'(\d+(?:[.,]\d+)?)\s*kj', caseSensitive: false),
    );
    final protein = extractNumber(
          RegExp(
            r'(?:protein(?:er)?)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g',
            caseSensitive: false,
          ),
        ) ??
        0.0;
    final carbs = extractNumber(
          RegExp(
            r'(?:kulhydrat(?:er)?|carb(?:ohydrate)?s?)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g',
            caseSensitive: false,
          ),
        ) ??
        0.0;
    final fat = extractNumber(
          RegExp(
            r'(?:fedt|total\s+fat|fat)\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g',
            caseSensitive: false,
          ),
        ) ??
        0.0;
    final serving = extractNumber(
          RegExp(
            r'(?:portion|serving)\s*(?:size)?\s*[:\-]?\s*(\d+(?:[.,]\d+)?)\s*g',
            caseSensitive: false,
          ),
        ) ??
        100.0;

    final double? resolvedKcal;
    var fromKjOnly = false;
    if (kcalDirect != null && kcalDirect > 0) {
      resolvedKcal = kcalDirect;
    } else if (kjVal != null && kjVal > 0) {
      resolvedKcal = UnitConverter.kjToKcal(kjVal);
      fromKjOnly = true;
    } else if (protein > 0 || carbs > 0 || fat > 0) {
      resolvedKcal = UnitConverter.atwaterKcal(
        proteinG: protein,
        carbsG: carbs,
        fatG: fat,
      );
    } else {
      resolvedKcal = null;
    }

    if (resolvedKcal == null || resolvedKcal <= 0) return null;

    return ParsedNutritionLabel(
      per100g: NutritionMacros.sanitized(
        kcal: resolvedKcal,
        proteinG: protein,
        carbsG: carbs,
        fatG: fat,
      ),
      servingGrams: serving.clamp(5.0, 1000.0),
      parsedFromKjOnly: fromKjOnly,
    );
  }
}
