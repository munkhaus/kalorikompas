import 'dart:convert';

import 'package:kit_vision_index/kit_vision_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/local_food_ai_engine.dart';
import '../domain/nutrition_models.dart';

/// Persisted snapshot of all 100% local user data.
class StoredAppData {
  const StoredAppData({
    required this.profile,
    required this.entries,
    required this.waterByDate,
    required this.weights,
    required this.learnedMeals,
    required this.localeCode,
    required this.themeModeName,
    required this.useKilojoules,
    required this.useOunces,
  });

  final UserGoalProfile profile;
  final List<MealLogEntry> entries;
  final Map<String, int> waterByDate;
  final List<WeightEntry> weights;
  final List<PersonalVisualSignature<PersonalMealMemoryPayload>> learnedMeals;
  final String localeCode;
  final String themeModeName;
  final bool useKilojoules;
  final bool useOunces;
}

class LocalDiaryRepository {
  LocalDiaryRepository(this._prefs);

  static const _kProfileKey = 'kk_profile_v1';
  static const _kEntriesKey = 'kk_entries_v1';
  static const _kWaterKey = 'kk_water_v1';
  static const _kWeightsKey = 'kk_weights_v1';
  static const _kLearnedMealsKey = 'kk_learned_meals_v1';
  static const _kPrefsKey = 'kk_prefs_v1';

  final SharedPreferences _prefs;

  StoredAppData loadAll() {
    final profileRaw = _prefs.getString(_kProfileKey);
    final profile = profileRaw == null
        ? UserGoalProfile.defaultUnboarded
        : _decodeSafe(
            profileRaw,
            (m) => UserGoalProfile.fromJson(m),
            UserGoalProfile.defaultUnboarded,
          );

    final entriesRaw = _prefs.getString(_kEntriesKey);
    final entries = <MealLogEntry>[];
    if (entriesRaw != null) {
      try {
        final decoded = jsonDecode(entriesRaw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              entries.add(MealLogEntry.fromJson(item));
            }
          }
        }
      } on FormatException {
        // Ignore corrupted JSON gracefully rather than crashing startup.
      }
    }

    final waterByDate = <String, int>{};
    final waterRaw = _prefs.getString(_kWaterKey);
    if (waterRaw != null) {
      try {
        final decoded = jsonDecode(waterRaw);
        if (decoded is Map) {
          for (final e in decoded.entries) {
            final v = (e.value as num?)?.toInt();
            if (v != null && v >= 0) {
              waterByDate[e.key.toString()] = v;
            }
          }
        }
      } on FormatException {
        // Ignore malformed water map.
      }
    }

    final weights = <WeightEntry>[];
    final weightsRaw = _prefs.getString(_kWeightsKey);
    if (weightsRaw != null) {
      try {
        final decoded = jsonDecode(weightsRaw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              weights.add(WeightEntry.fromJson(item));
            }
          }
        }
      } on FormatException {
        // Ignore malformed weight list.
      }
    }

    final learnedMeals = <PersonalVisualSignature<PersonalMealMemoryPayload>>[];
    final learnedRaw = _prefs.getString(_kLearnedMealsKey);
    if (learnedRaw != null) {
      try {
        final decoded = jsonDecode(learnedRaw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              final emb = (item['embedding'] as List?)
                      ?.map((v) => (v as num).toDouble())
                      .toList() ??
                  const <double>[];
              learnedMeals.add(
                PersonalVisualSignature<PersonalMealMemoryPayload>(
                  id: (item['id'] as String?) ?? '',
                  label: (item['label'] as String?) ?? '',
                  payload: PersonalMealMemoryPayload.fromJson(
                    (item['payload'] as Map<String, dynamic>?) ?? const {},
                  ),
                  embedding: emb,
                  timesObserved: (item['timesObserved'] as num?)?.toInt() ?? 1,
                  lastObservedUtc: DateTime.tryParse(
                        (item['lastObservedUtc'] as String?) ?? '',
                      )?.toUtc() ??
                      DateTime.now().toUtc(),
                ),
              );
            }
          }
        }
      } on FormatException {
        // Ignore malformed personal signatures.
      }
    }

    var localeCode = 'da';
    var themeModeName = 'system';
    var useKilojoules = false;
    var useOunces = false;
    final prefsRaw = _prefs.getString(_kPrefsKey);
    if (prefsRaw != null) {
      try {
        final decoded = jsonDecode(prefsRaw);
        if (decoded is Map<String, dynamic>) {
          localeCode = (decoded['localeCode'] as String?) ?? 'da';
          themeModeName = (decoded['themeModeName'] as String?) ?? 'system';
          useKilojoules = decoded['useKilojoules'] == true;
          useOunces = decoded['useOunces'] == true;
        }
      } on FormatException {
        // Use defaults.
      }
    }

    return StoredAppData(
      profile: profile,
      entries: entries,
      waterByDate: waterByDate,
      weights: weights,
      learnedMeals: learnedMeals,
      localeCode: localeCode,
      themeModeName: themeModeName,
      useKilojoules: useKilojoules,
      useOunces: useOunces,
    );
  }

  T _decodeSafe<T>(
    String raw,
    T Function(Map<String, dynamic>) fromJson,
    T fallback,
  ) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return fromJson(decoded);
      }
    } on FormatException {
      return fallback;
    }
    return fallback;
  }

  Future<void> saveProfile(UserGoalProfile profile) async {
    await _prefs.setString(_kProfileKey, jsonEncode(profile.toJson()));
  }

  Future<void> saveEntries(List<MealLogEntry> entries) async {
    await _prefs.setString(
      _kEntriesKey,
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> saveWater(Map<String, int> waterByDate) async {
    await _prefs.setString(_kWaterKey, jsonEncode(waterByDate));
  }

  Future<void> saveWeights(List<WeightEntry> weights) async {
    await _prefs.setString(
      _kWeightsKey,
      jsonEncode(weights.map((w) => w.toJson()).toList()),
    );
  }

  Future<void> saveLearnedMeals(
    List<PersonalVisualSignature<PersonalMealMemoryPayload>> signatures,
  ) async {
    final serialized = signatures
        .map(
          (s) => {
            'id': s.id,
            'label': s.label,
            'payload': s.payload.toJson(),
            'embedding': s.embedding,
            'timesObserved': s.timesObserved,
            'lastObservedUtc': s.lastObservedUtc.toUtc().toIso8601String(),
          },
        )
        .toList();
    await _prefs.setString(_kLearnedMealsKey, jsonEncode(serialized));
  }

  Future<void> savePreferences({
    required String localeCode,
    required String themeModeName,
    required bool useKilojoules,
    required bool useOunces,
  }) async {
    await _prefs.setString(
      _kPrefsKey,
      jsonEncode({
        'localeCode': localeCode,
        'themeModeName': themeModeName,
        'useKilojoules': useKilojoules,
        'useOunces': useOunces,
      }),
    );
  }

  Future<void> clearAll() async {
    await _prefs.remove(_kProfileKey);
    await _prefs.remove(_kEntriesKey);
    await _prefs.remove(_kWaterKey);
    await _prefs.remove(_kWeightsKey);
    await _prefs.remove(_kLearnedMealsKey);
  }

  /// GDPR Art. 9 compliant full JSON export of local nutrition data.
  String exportJson(StoredAppData data) {
    return const JsonEncoder.withIndent('  ').convert({
      'app': 'KaloriKompas',
      'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'profile': data.profile.toJson(),
      'entries': data.entries.map((e) => e.toJson()).toList(),
      'waterByDate': data.waterByDate,
      'weights': data.weights.map((w) => w.toJson()).toList(),
    });
  }

  /// OWASP CSV-injection-safe meal log export.
  String exportCsv(List<MealLogEntry> entries) {
    String escapeCell(String raw) {
      var safe = raw.replaceAll('"', '""');
      if (safe.isNotEmpty &&
          (safe.startsWith('=') ||
              safe.startsWith('+') ||
              safe.startsWith('-') ||
              safe.startsWith('@'))) {
        safe = "'$safe";
      }
      return '"$safe"';
    }

    final buffer = StringBuffer()
      ..writeln('date,slot,title_da,title_en,grams,kcal,protein_g,carbs_g,fat_g,source');
    for (final e in entries) {
      buffer.writeln(
        [
          escapeCell(e.date.isoKey),
          escapeCell(e.slot.name),
          escapeCell(e.titleDa),
          escapeCell(e.titleEn),
          e.grams.toStringAsFixed(1),
          e.macros.kcal.toStringAsFixed(1),
          e.macros.proteinG.toStringAsFixed(1),
          e.macros.carbsG.toStringAsFixed(1),
          e.macros.fatG.toStringAsFixed(1),
          escapeCell(e.source.name),
        ].join(','),
      );
    }
    return buffer.toString();
  }
}
