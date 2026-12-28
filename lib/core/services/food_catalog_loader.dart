import 'package:flutter/services.dart';

import '../domain/local_food_library.dart';

/// Loads bundled offline food catalogs (`assets/data/visual_food_catalog.json` +
/// `assets/data/dtu_frida_5_5.json`, 1,381 official DTU Frida Danish foods, CC BY 4.0)
/// into [LocalFoodLibrary] once at app startup.
abstract final class FoodCatalogLoader {
  static bool _loaded = false;

  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final visualJson = await rootBundle.loadString(
        'assets/data/visual_food_catalog.json',
      );
      LocalFoodLibrary.registerVisualItemsJson(visualJson);
    } on Object {
      // Safe fallback in headless tests without asset bundle.
    }
    try {
      final fridaJson = await rootBundle.loadString(
        'assets/data/dtu_frida_5_5.json',
      );
      LocalFoodLibrary.registerFridaJson(fridaJson);
    } on Object {
      // Safe fallback in headless tests without asset bundle.
    }
  }
}
