import 'dart:convert';

import 'package:http/http.dart' as http;

import '../domain/local_food_library.dart';
import '../domain/nutrition_models.dart';

/// Result of a barcode lookup (offline local library first, then Open Food Facts API v2).
class BarcodeLookupResult {
  const BarcodeLookupResult({
    required this.barcode,
    this.item,
    this.brand,
    this.fromOfflineCache = false,
    this.errorMessage,
  });

  final String barcode;
  final FoodItem? item;
  final String? brand;
  final bool fromOfflineCache;
  final String? errorMessage;

  bool get found => item != null;
}

/// Offline-first EAN-13 / UPC barcode lookup service backed by Open Food Facts
/// (`world.openfoodfacts.org`, ODbL license — covers ~9,400+ Danish supermarket products
/// and millions globally). Zero user tracking, zero account required.
class OpenFoodFactsService {
  OpenFoodFactsService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, BarcodeLookupResult> _sessionCache = {};

  Future<BarcodeLookupResult> lookupBarcode(String rawCode) async {
    final ean = rawCode.replaceAll(RegExp(r'[^0-9]'), '');
    if (ean.length < 8) {
      return BarcodeLookupResult(
        barcode: ean,
        errorMessage: 'Ugyldig stregkode (mindst 8 cifre)',
      );
    }

    // 1. Check in-memory session cache & offline LocalFoodLibrary first!
    final cached = _sessionCache[ean];
    if (cached != null) return cached;

    final local = LocalFoodLibrary.findByBarcode(ean);
    if (local != null) {
      final res = BarcodeLookupResult(
        barcode: ean,
        item: local,
        fromOfflineCache: true,
      );
      _sessionCache[ean] = res;
      return res;
    }

    // 2. Query Open Food Facts API v2 (HTTPS only, explicit User-Agent per OFF guidelines).
    try {
      final uri = Uri.https(
        'world.openfoodfacts.org',
        '/api/v2/product/$ean.json',
        const {
          'fields': 'product_name,product_name_da,brands,nutriments,serving_quantity',
        },
      );
      final resp = await _client.get(
        uri,
        headers: const {'User-Agent': 'KaloriKompas/2.0 (https://github.com/munkhaus/kalorikompas)'},
      ).timeout(const Duration(seconds: 8));

      if (resp.statusCode != 200) {
        return BarcodeLookupResult(
          barcode: ean,
          errorMessage: 'Produkt ikke fundet i Open Food Facts ($ean)',
        );
      }

      final body = jsonDecode(resp.body);
      if (body is! Map<String, dynamic> || body['status'] != 1) {
        return BarcodeLookupResult(
          barcode: ean,
          errorMessage: 'Stregkoden $ean blev ikke fundet i databasen',
        );
      }

      final prod = body['product'] as Map<String, dynamic>? ?? const {};
      final nutr = prod['nutriments'] as Map<String, dynamic>? ?? const {};
      final rawName = ((prod['product_name_da'] as String?)?.trim().isNotEmpty == true
              ? prod['product_name_da'] as String
              : (prod['product_name'] as String?) ?? '')
          .trim();
      final brand = (prod['brands'] as String?)?.trim();

      double? numField(List<String> keys) {
        for (final k in keys) {
          final v = nutr[k];
          if (v is num) return v.toDouble();
          if (v is String) {
            final parsed = double.tryParse(v.replaceAll(',', '.'));
            if (parsed != null) return parsed;
          }
        }
        return null;
      }

      var kcal = numField(const ['energy-kcal_100g', 'energy-kcal']);
      if (kcal == null) {
        final kj = numField(const ['energy-kj_100g', 'energy_100g']);
        if (kj != null) kcal = kj / 4.184;
      }
      if (kcal == null) {
        return BarcodeLookupResult(
          barcode: ean,
          errorMessage: 'Næringsværdier mangler for $ean — brug Næringstabel-scanneren',
        );
      }

      final protein = numField(const ['proteins_100g', 'proteins']) ?? 0.0;
      final carbs = numField(const ['carbohydrates_100g', 'carbohydrates']) ?? 0.0;
      final fat = numField(const ['fat_100g', 'fat']) ?? 0.0;
      final fiber = numField(const ['fiber_100g', 'fiber']) ?? 0.0;
      final servingG = ((prod['serving_quantity'] is num)
              ? (prod['serving_quantity'] as num).toDouble()
              : double.tryParse('${prod['serving_quantity'] ?? ''}') ?? 100.0)
          .clamp(15.0, 600.0);

      final displayName = rawName.isEmpty
          ? (brand != null && brand.isNotEmpty ? '$brand ($ean)' : 'Vare $ean')
          : (brand != null && brand.isNotEmpty && !rawName.toLowerCase().contains(brand.toLowerCase())
              ? '$rawName ($brand)'
              : rawName);

      final item = FoodItem(
        id: 'off_$ean',
        nameDa: displayName,
        nameEn: displayName,
        category: FoodCategory.compositeMeal,
        per100g: NutritionMacros.sanitized(
          kcal: kcal,
          proteinG: protein,
          carbsG: carbs,
          fatG: fat,
          fiberG: fiber,
        ),
        defaultPortionG: servingG,
        portionLabelDa: '1 portion (${servingG.round()} g)',
        portionLabelEn: '1 serving (${servingG.round()} g)',
        questionProfile: QuestionProfile.fruitOrSimple,
        aliases: [ean, if (brand != null) brand],
        barcode: ean,
        visualPrototype: const [
          0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.5, 0.4,
          0.5, 0.4, 0.4, 0.6, 0.5, 0.5, 0.4, 0.4,
        ],
      );

      final result = BarcodeLookupResult(
        barcode: ean,
        item: item,
        brand: brand,
        fromOfflineCache: false,
      );
      _sessionCache[ean] = result;
      return result;
    } on Object {
      return BarcodeLookupResult(
        barcode: ean,
        errorMessage: 'Ingen forbindelse til Open Food Facts — søg offline i biblioteket eller scan næringstabel',
      );
    }
  }
}
