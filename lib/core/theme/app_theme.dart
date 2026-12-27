import 'package:flutter/material.dart';
import 'package:kit_ui/kit_ui.dart' as kit;

import 'design_tokens.dart' as app_tokens;

/// Builds WCAG 2.2 AA Light (Alabaster Daylight) and Dark (Obsidian Graphite)
/// Material 3 themes powered by Consumer App Factory's kit_ui AppThemeBuilder.
abstract final class KaloriKompasTheme {
  static const Color lightPrimary = app_tokens.AppDesignTokens.primary; // #0F8A5F
  static const Color lightPrimaryDarkText = Color(0xFF0B6B49);
  static const Color darkPrimary = Color(0xFF2AC78C);
  static const Color warmAmberLight = Color(0xFFB45309);
  static const Color warmAmberDark = Color(0xFFF59E0B);

  static const Color proteinColorLight = Color(0xFF0F766E);
  static const Color proteinColorDark = Color(0xFF2DD4BF);
  static const Color carbsColorLight = Color(0xFFB45309);
  static const Color carbsColorDark = Color(0xFFFBBF24);
  static const Color fatColorLight = Color(0xFF6D28D9);
  static const Color fatColorDark = Color(0xFFA78BFA);

  static ThemeData light() {
    final base = kit.AppThemeBuilder.build(
      tokens: kit.AppDesignTokens.light(
        brandPrimary: lightPrimary,
        brandOnPrimary: Colors.white,
        brandTint: const Color(0xFFD6F2E6),
      ),
      brightness: Brightness.light,
    );
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: lightPrimary,
        onPrimary: Colors.white,
        secondary: app_tokens.AppDesignTokens.accent,
        onSecondary: const Color(0xFF1A1200),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: Color(0xFFECECE7),
        selectedColor: Color(0xFFD6F2E6),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1F2421),
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Color(0xFF0B5C3F),
        ),
        side: BorderSide(color: Color(0xFFD0D4D0)),
        shape: StadiumBorder(),
      ),
    );
  }

  static ThemeData dark() {
    final base = kit.AppThemeBuilder.build(
      tokens: kit.AppDesignTokens.dark(
        brandPrimary: darkPrimary,
        brandOnPrimary: const Color(0xFF072116),
        brandTint: const Color(0xFF123B2B),
      ),
      brightness: Brightness.dark,
    );
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: darkPrimary,
        onPrimary: const Color(0xFF072116),
        secondary: warmAmberDark,
        onSecondary: const Color(0xFF1F1300),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: Color(0xFF1E222B),
        selectedColor: Color(0xFF123B2B),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Color(0xFFE7EAEF),
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: Color(0xFF8EF0C5),
        ),
        side: BorderSide(color: Color(0xFF323846)),
        shape: StadiumBorder(),
      ),
    );
  }
}
