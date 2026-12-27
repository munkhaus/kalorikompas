import 'package:flutter/material.dart';
import 'package:kit_core_domain/kit_core_domain.dart';

import '../../core/domain/nutrition_models.dart';
import '../../l10n/app_localizations.dart';

/// Formatting, unit-conversion, and 5s Undo snackbar helpers shared across features.
abstract final class NutritionFormatters {
  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  static String formatEnergy(double kcal, {required bool useKilojoules}) {
    if (useKilojoules) {
      final kj = UnitConverter.kcalToKj(kcal).round();
      return '$kj kJ';
    }
    return '${kcal.round()} kcal';
  }

  static String formatEnergyNumber(double kcal, {required bool useKilojoules}) {
    if (useKilojoules) {
      return '${UnitConverter.kcalToKj(kcal).round()}';
    }
    return '${kcal.round()}';
  }

  static String energyUnitLabel({required bool useKilojoules}) =>
      useKilojoules ? 'kJ' : 'kcal';

  static String formatMass(double grams, {required bool useOunces}) {
    if (useOunces) {
      final oz = UnitConverter.gramsToOunces(grams);
      return '${oz.toStringAsFixed(1)} oz';
    }
    return '${grams.round()} g';
  }

  static String slotLabel(AppLocalizations l10n, MealSlot slot) => switch (slot) {
        MealSlot.breakfast => l10n.slotBreakfast,
        MealSlot.lunch => l10n.slotLunch,
        MealSlot.dinner => l10n.slotDinner,
        MealSlot.snack => l10n.slotSnack,
      };

  static IconData slotIcon(MealSlot slot) => switch (slot) {
        MealSlot.breakfast => Icons.wb_sunny_outlined,
        MealSlot.lunch => Icons.lunch_dining_outlined,
        MealSlot.dinner => Icons.dinner_dining_outlined,
        MealSlot.snack => Icons.apple_outlined,
      };

  static String formatCivilDate(CivilDate date, String localeCode) {
    const monthsDa = [
      'jan', 'feb', 'mar', 'apr', 'maj', 'jun',
      'jul', 'aug', 'sep', 'okt', 'nov', 'dec',
    ];
    const monthsEn = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final mName = (localeCode == 'da' ? monthsDa : monthsEn)[
        (date.month - 1).clamp(0, 11)];
    return localeCode == 'da'
        ? '${date.day}. $mName ${date.year}'
        : '$mName ${date.day}, ${date.year}';
  }

  static String formatMonthYear(int year, int month, String localeCode) {
    const monthsDa = [
      'Januar', 'Februar', 'Marts', 'April', 'Maj', 'Juni',
      'Juli', 'August', 'September', 'Oktober', 'November', 'December',
    ];
    const monthsEn = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    final name = (localeCode == 'da' ? monthsDa : monthsEn)[
        (month - 1).clamp(0, 11)];
    return '$name $year';
  }

  /// Locked 5-second (5000 ms) reversible-action Undo snackbar per UX Guardrail #14.
  static void showUndoSnackBar(
    BuildContext context, {
    required String message,
    required String undoLabel,
    required VoidCallback onUndo,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(milliseconds: 5000),
        behavior: SnackBarBehavior.floating,
        content: Text(message),
        action: SnackBarAction(
          label: undoLabel,
          onPressed: onUndo,
        ),
      ),
    );
  }
}
