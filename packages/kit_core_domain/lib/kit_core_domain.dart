/// Pure-Dart reusable domain primitives (zero Flutter or SQLite imports).
/// Shared across Finance, Investing, Health/Nutrition, Habit, and TCG apps.
library;

class MinorUnitMoney {
  const MinorUnitMoney(this.minorUnits, this.currencyCode);

  /// Integer minor units (e.g. øre, cents). Never uses floating-point sums.
  final int minorUnits;
  final String currencyCode;

  MinorUnitMoney operator +(MinorUnitMoney other) {
    _assertSameCurrency(other);
    return MinorUnitMoney(minorUnits + other.minorUnits, currencyCode);
  }

  MinorUnitMoney operator -(MinorUnitMoney other) {
    _assertSameCurrency(other);
    return MinorUnitMoney(minorUnits - other.minorUnits, currencyCode);
  }

  double get majorUnits => minorUnits / 100.0;

  void _assertSameCurrency(MinorUnitMoney other) {
    if (currencyCode != other.currencyCode) {
      throw ArgumentError('Currency mismatch: $currencyCode vs ${other.currencyCode}');
    }
  }
}

class CivilDate {
  const CivilDate(this.year, this.month, this.day);

  final int year;
  final int month;
  final int day;

  factory CivilDate.fromLocal(DateTime local) => CivilDate(local.year, local.month, local.day);

  /// DST-safe day delta using UTC midnight civil calendar arithmetic.
  int daysUntil(CivilDate other) {
    final a = DateTime.utc(year, month, day);
    final b = DateTime.utc(other.year, other.month, other.day);
    return b.difference(a).inDays;
  }

  String toIsoDate() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
}

abstract final class UnitConverter {
  static const double _kjPerKcal = 4.184;
  static const double _gramsPerOunce = 28.349523125;

  static double kcalToKj(double kcal) => kcal * _kjPerKcal;
  static double kjToKcal(double kj) => kj / _kjPerKcal;
  static double gramsToOunces(double g) => g / _gramsPerOunce;
  static double ouncesToGrams(double oz) => oz * _gramsPerOunce;

  /// Atwater energy reconciliation check: 4P + 4C + 9F.
  static double atwaterKcal({required double proteinG, required double carbsG, required double fatG}) {
    if (proteinG < 0 || carbsG < 0 || fatG < 0) {
      throw ArgumentError('Macros cannot be negative');
    }
    return (4.0 * proteinG) + (4.0 * carbsG) + (9.0 * fatG);
  }
}

/// Locale-safe parser for user-entered prices/amounts across European
/// (`1.200`, `1.250,50`, `125,50`) and Anglo/CJK (`1,200`, `1,250.50`, `125.50`)
/// conventions so Danish/EU thousands (`1.200`) never parse as `1.20`.
abstract final class LocalizedAmountParser {
  /// Parses a non-negative amount (`>= 0`). Set [dotIsThousands] to `true` for
  /// continental European locales (`da`, `de`, `es`, `it`, `nl`, `pl`, `pt`, `sv`, `fr`)
  /// and `false` for `en` / `ja` / `ko`.
  static double? parseNonNegative(
    String raw, {
    bool dotIsThousands = true,
  }) {
    final stripped = raw
        .trim()
        .replaceAll(RegExp(r'[\s\u00A0\u202F]+'), '')
        .replaceAll(RegExp(r'[A-Za-z€$£¥]+\.?$'), '')
        .replaceAll(RegExp(r'^[A-Za-z€$£¥]+\.?'), '')
        .replaceAll(RegExp(r'^[^\d.,+-]+|[^\d.,]+$'), '');
    if (stripped.isEmpty) return null;
    if (stripped.startsWith('-') ||
        stripped.contains('\u2212') ||
        stripped.contains('\u2013')) {
      return null;
    }
    final cleaned = stripped.startsWith('+') ? stripped.substring(1) : stripped;
    if (cleaned.isEmpty || !RegExp(r'^[0-9.,]+$').hasMatch(cleaned)) {
      return null;
    }

    final hasDot = cleaned.contains('.');
    final hasComma = cleaned.contains(',');
    String normalized;

    if (hasDot && hasComma) {
      final lastDot = cleaned.lastIndexOf('.');
      final lastComma = cleaned.lastIndexOf(',');
      if (lastComma > lastDot) {
        final intPart = cleaned.substring(0, lastComma);
        final fracPart = cleaned.substring(lastComma + 1);
        if (intPart.contains(',') || fracPart.isEmpty) return null;
        normalized = '${intPart.replaceAll('.', '')}.$fracPart';
      } else {
        final intPart = cleaned.substring(0, lastDot);
        final fracPart = cleaned.substring(lastDot + 1);
        if (intPart.contains('.') || fracPart.isEmpty) return null;
        normalized = '${intPart.replaceAll(',', '')}.$fracPart';
      }
    } else if (hasDot) {
      if (RegExp(r'^[1-9]\d{0,2}(\.\d{3}){2,}$').hasMatch(cleaned)) {
        normalized = cleaned.replaceAll('.', '');
      } else if (dotIsThousands &&
          RegExp(r'^[1-9]\d{0,2}\.\d{3}$').hasMatch(cleaned)) {
        normalized = cleaned.replaceAll('.', '');
      } else if (cleaned.indexOf('.') == cleaned.lastIndexOf('.')) {
        normalized = cleaned;
      } else {
        return null;
      }
    } else if (hasComma) {
      if (RegExp(r'^[1-9]\d{0,2}(,\d{3}){2,}$').hasMatch(cleaned)) {
        normalized = cleaned.replaceAll(',', '');
      } else if (!dotIsThousands &&
          RegExp(r'^[1-9]\d{0,2},\d{3}$').hasMatch(cleaned)) {
        normalized = cleaned.replaceAll(',', '');
      } else if (cleaned.indexOf(',') == cleaned.lastIndexOf(',')) {
        normalized = cleaned.replaceAll(',', '.');
      } else {
        return null;
      }
    } else {
      normalized = cleaned;
    }

    final parsed = double.tryParse(normalized);
    if (parsed == null || !parsed.isFinite || parsed < 0) return null;
    return parsed;
  }

  /// Like [parseNonNegative], but requires strictly `> 0`.
  static double? parsePositive(
    String raw, {
    bool dotIsThousands = true,
  }) {
    final parsed = parseNonNegative(raw, dotIsThousands: dotIsThousands);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }
}
