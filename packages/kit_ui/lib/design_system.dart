import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Brand-agnostic "Tactile Daylight & Obsidian Vault" (v2.0) design tokens.
///
/// Synthesizes Airbnb's 2025–2026 shadow-over-border tactile daylight craft
/// with high-density utility & collector ergonomics (`0.0 px` CLS, WCAG 2.2 AA,
/// reduced-motion compliance, and Obsidian Graphite dark surfaces).
@immutable
class AppDesignTokens extends ThemeExtension<AppDesignTokens> {
  const AppDesignTokens({
    required this.surfaceCanvas,
    required this.surfacePrimary,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.surfacePrecisionPod,
    required this.surfaceScrim,
    required this.borderWhisper,
    required this.borderHairline,
    required this.borderStrong,
    required this.inkPrimary,
    required this.inkSecondary,
    required this.inkMuted,
    required this.inkInverse,
    required this.brandPrimary,
    required this.brandOnPrimary,
    required this.brandTint,
    required this.statusSuccess,
    required this.statusSuccessTint,
    required this.statusWarning,
    required this.statusWarningTint,
    required this.statusDanger,
    required this.statusDangerTint,
    required this.whisperShadow,
    required this.cardShadow,
    required this.floatingShadow,
  });

  factory AppDesignTokens.light({
    Color brandPrimary = const Color(0xFFE00B41),
    Color brandOnPrimary = const Color(0xFFFFFFFF),
    Color brandTint = const Color(0xFFFFF0F3),
  }) {
    return AppDesignTokens(
      surfaceCanvas: const Color(0xFFF7F7F5),
      surfacePrimary: const Color(0xFFFFFFFF),
      surfaceElevated: const Color(0xFFFFFFFF),
      surfaceSubtle: const Color(0xFFF1F1EF),
      surfacePrecisionPod: const Color(0xFF181A1F),
      surfaceScrim: const Color(0x750E1014),
      borderWhisper: const Color(0xFFEFECE6),
      borderHairline: const Color(0xFFE5E3DD),
      borderStrong: const Color(0xFF222222),
      inkPrimary: const Color(0xFF222222),
      inkSecondary: const Color(0xFF66666E),
      inkMuted: const Color(0xFF8A8A93),
      inkInverse: const Color(0xFFFFFFFF),
      brandPrimary: brandPrimary,
      brandOnPrimary: brandOnPrimary,
      brandTint: brandTint,
      statusSuccess: const Color(0xFF008A05),
      statusSuccessTint: const Color(0xFFEBF9ED),
      statusWarning: const Color(0xFFB45309),
      statusWarningTint: const Color(0xFFFEF3C7),
      statusDanger: const Color(0xFFC13515),
      statusDangerTint: const Color(0xFFFEF2F2),
      whisperShadow: const [
        BoxShadow(
          color: Color(0x0A000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
      cardShadow: const [
        BoxShadow(
          color: Color(0x0F000000),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
        BoxShadow(
          color: Color(0x08000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
      floatingShadow: const [
        BoxShadow(
          color: Color(0x1A000000),
          blurRadius: 26,
          offset: Offset(0, 10),
        ),
        BoxShadow(
          color: Color(0x0A000000),
          blurRadius: 6,
          offset: Offset(0, 2),
        ),
      ],
    );
  }

  factory AppDesignTokens.dark({
    Color brandPrimary = const Color(0xFFFF385C),
    Color brandOnPrimary = const Color(0xFFFFFFFF),
    Color brandTint = const Color(0xFF3A151E),
  }) {
    return AppDesignTokens(
      surfaceCanvas: const Color(0xFF0E1014),
      surfacePrimary: const Color(0xFF181B22),
      surfaceElevated: const Color(0xFF222630),
      surfaceSubtle: const Color(0xFF2A2F3B),
      surfacePrecisionPod: const Color(0xFF262B36),
      surfaceScrim: const Color(0xB8050608),
      borderWhisper: const Color(0xFF282D39),
      borderHairline: const Color(0xFF363C4B),
      borderStrong: const Color(0xFFF4F4F6),
      inkPrimary: const Color(0xFFF4F4F6),
      inkSecondary: const Color(0xFFA0A6B4),
      inkMuted: const Color(0xFF7D8494),
      inkInverse: const Color(0xFF0E1014),
      brandPrimary: brandPrimary,
      brandOnPrimary: brandOnPrimary,
      brandTint: brandTint,
      statusSuccess: const Color(0xFF34D399),
      statusSuccessTint: const Color(0xFF0E2E1C),
      statusWarning: const Color(0xFFFBBF24),
      statusWarningTint: const Color(0xFF33250A),
      statusDanger: const Color(0xFFFF7A7A),
      statusDangerTint: const Color(0xFF3A1414),
      whisperShadow: const [
        BoxShadow(
          color: Color(0x26000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
      cardShadow: const [
        BoxShadow(
          color: Color(0x3D000000),
          blurRadius: 18,
          offset: Offset(0, 6),
        ),
      ],
      floatingShadow: const [
        BoxShadow(
          color: Color(0x59000000),
          blurRadius: 26,
          offset: Offset(0, 10),
        ),
      ],
    );
  }

  /// MintStax Alabaster Daylight preset (WCAG 2.2 AA Forest Mint `#0A684F`).
  factory AppDesignTokens.mintStaxLight() => AppDesignTokens.light(
        brandPrimary: const Color(0xFF0A684F),
        brandOnPrimary: const Color(0xFFFFFFFF),
        brandTint: const Color(0xFFE8F7F0),
      );

  /// MintStax Obsidian Vault preset (WCAG 2.2 AA Electric Sage `#4AE3A8`).
  factory AppDesignTokens.mintStaxDark() => AppDesignTokens.dark(
        brandPrimary: const Color(0xFF4AE3A8),
        brandOnPrimary: const Color(0xFF090B0E),
        brandTint: const Color(0xFF112B23),
      );

  // Spacing rhythm (4 dp base)
  static const double space2xs = 4;
  static const double spaceXs = 8;
  static const double spaceSm = 12;
  static const double spaceMd = 16;
  static const double spaceLg = 20;
  static const double spaceXl = 24;
  static const double space2xl = 32;

  // Radii
  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusXl = 24;
  static const double radiusSheet = 28;
  static const double radiusPill = 999;

  // Canonical aspect ratios
  static const double aspectTradingCard = 63 / 88;
  static const double aspectSquare = 1.0;
  static const double aspectLandscape = 4 / 3;

  // Touch targets
  static const double minTouchTarget = 44;
  static const double primaryCtaHeight = 52;
  static const double searchBarHeight = 56;

  final Color surfaceCanvas;
  final Color surfacePrimary;
  final Color surfaceElevated;
  final Color surfaceSubtle;
  final Color surfacePrecisionPod;
  final Color surfaceScrim;
  final Color borderWhisper;
  final Color borderHairline;
  final Color borderStrong;
  final Color inkPrimary;
  final Color inkSecondary;
  final Color inkMuted;
  final Color inkInverse;
  final Color brandPrimary;
  final Color brandOnPrimary;
  final Color brandTint;
  final Color statusSuccess;
  final Color statusSuccessTint;
  final Color statusWarning;
  final Color statusWarningTint;
  final Color statusDanger;
  final Color statusDangerTint;
  final List<BoxShadow> whisperShadow;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> floatingShadow;

  static AppDesignTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<AppDesignTokens>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? AppDesignTokens.dark()
        : AppDesignTokens.light();
  }

  @override
  AppDesignTokens copyWith({
    Color? surfaceCanvas,
    Color? surfacePrimary,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? surfacePrecisionPod,
    Color? surfaceScrim,
    Color? borderWhisper,
    Color? borderHairline,
    Color? borderStrong,
    Color? inkPrimary,
    Color? inkSecondary,
    Color? inkMuted,
    Color? inkInverse,
    Color? brandPrimary,
    Color? brandOnPrimary,
    Color? brandTint,
    Color? statusSuccess,
    Color? statusSuccessTint,
    Color? statusWarning,
    Color? statusWarningTint,
    Color? statusDanger,
    Color? statusDangerTint,
    List<BoxShadow>? whisperShadow,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? floatingShadow,
  }) {
    return AppDesignTokens(
      surfaceCanvas: surfaceCanvas ?? this.surfaceCanvas,
      surfacePrimary: surfacePrimary ?? this.surfacePrimary,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      surfacePrecisionPod: surfacePrecisionPod ?? this.surfacePrecisionPod,
      surfaceScrim: surfaceScrim ?? this.surfaceScrim,
      borderWhisper: borderWhisper ?? this.borderWhisper,
      borderHairline: borderHairline ?? this.borderHairline,
      borderStrong: borderStrong ?? this.borderStrong,
      inkPrimary: inkPrimary ?? this.inkPrimary,
      inkSecondary: inkSecondary ?? this.inkSecondary,
      inkMuted: inkMuted ?? this.inkMuted,
      inkInverse: inkInverse ?? this.inkInverse,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandOnPrimary: brandOnPrimary ?? this.brandOnPrimary,
      brandTint: brandTint ?? this.brandTint,
      statusSuccess: statusSuccess ?? this.statusSuccess,
      statusSuccessTint: statusSuccessTint ?? this.statusSuccessTint,
      statusWarning: statusWarning ?? this.statusWarning,
      statusWarningTint: statusWarningTint ?? this.statusWarningTint,
      statusDanger: statusDanger ?? this.statusDanger,
      statusDangerTint: statusDangerTint ?? this.statusDangerTint,
      whisperShadow: whisperShadow ?? this.whisperShadow,
      cardShadow: cardShadow ?? this.cardShadow,
      floatingShadow: floatingShadow ?? this.floatingShadow,
    );
  }

  @override
  AppDesignTokens lerp(ThemeExtension<AppDesignTokens>? other, double t) {
    if (other is! AppDesignTokens) return this;
    return AppDesignTokens(
      surfaceCanvas: Color.lerp(surfaceCanvas, other.surfaceCanvas, t)!,
      surfacePrimary: Color.lerp(surfacePrimary, other.surfacePrimary, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      surfaceSubtle: Color.lerp(surfaceSubtle, other.surfaceSubtle, t)!,
      surfacePrecisionPod:
          Color.lerp(surfacePrecisionPod, other.surfacePrecisionPod, t)!,
      surfaceScrim: Color.lerp(surfaceScrim, other.surfaceScrim, t)!,
      borderWhisper: Color.lerp(borderWhisper, other.borderWhisper, t)!,
      borderHairline: Color.lerp(borderHairline, other.borderHairline, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      inkPrimary: Color.lerp(inkPrimary, other.inkPrimary, t)!,
      inkSecondary: Color.lerp(inkSecondary, other.inkSecondary, t)!,
      inkMuted: Color.lerp(inkMuted, other.inkMuted, t)!,
      inkInverse: Color.lerp(inkInverse, other.inkInverse, t)!,
      brandPrimary: Color.lerp(brandPrimary, other.brandPrimary, t)!,
      brandOnPrimary: Color.lerp(brandOnPrimary, other.brandOnPrimary, t)!,
      brandTint: Color.lerp(brandTint, other.brandTint, t)!,
      statusSuccess: Color.lerp(statusSuccess, other.statusSuccess, t)!,
      statusSuccessTint:
          Color.lerp(statusSuccessTint, other.statusSuccessTint, t)!,
      statusWarning: Color.lerp(statusWarning, other.statusWarning, t)!,
      statusWarningTint:
          Color.lerp(statusWarningTint, other.statusWarningTint, t)!,
      statusDanger: Color.lerp(statusDanger, other.statusDanger, t)!,
      statusDangerTint:
          Color.lerp(statusDangerTint, other.statusDangerTint, t)!,
      whisperShadow: t < 0.5 ? whisperShadow : other.whisperShadow,
      cardShadow: t < 0.5 ? cardShadow : other.cardShadow,
      floatingShadow: t < 0.5 ? floatingShadow : other.floatingShadow,
    );
  }
}

/// Builds a Material 3 [ThemeData] wired to [AppDesignTokens] and the strict
/// 6-step sentence-case typography scale `{12, 13, 15, 18, 20, 32}`.
class AppThemeBuilder {
  const AppThemeBuilder._();

  static ThemeData build({
    required AppDesignTokens tokens,
    required Brightness brightness,
    String? fontFamily,
  }) {
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: tokens.brandPrimary,
      onPrimary: tokens.brandOnPrimary,
      secondary: tokens.inkPrimary,
      onSecondary: tokens.inkInverse,
      error: tokens.statusDanger,
      onError: Colors.white,
      surface: tokens.surfacePrimary,
      onSurface: tokens.inkPrimary,
      onSurfaceVariant: tokens.inkSecondary,
      surfaceContainerHighest: tokens.surfaceSubtle,
      outline: tokens.borderStrong,
      outlineVariant: tokens.borderHairline,
    );

    const tabular = <FontFeature>[FontFeature.tabularFigures()];

    final textTheme = TextTheme(
      displaySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 32,
        height: 38 / 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.7,
        color: tokens.inkPrimary,
        fontFeatures: tabular,
      ),
      titleLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        color: tokens.inkPrimary,
        fontFeatures: tabular,
      ),
      titleMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 18,
        height: 24 / 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: tokens.inkPrimary,
        fontFeatures: tabular,
      ),
      bodyLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        height: 22 / 15,
        fontWeight: FontWeight.w600,
        color: tokens.inkPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        height: 22 / 15,
        fontWeight: FontWeight.w400,
        color: tokens.inkPrimary,
      ),
      bodySmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w400,
        color: tokens.inkSecondary,
      ),
      labelLarge: TextStyle(
        fontFamily: fontFamily,
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w600,
        color: tokens.inkPrimary,
      ),
      labelMedium: TextStyle(
        fontFamily: fontFamily,
        fontSize: 13,
        height: 18 / 13,
        fontWeight: FontWeight.w500,
        color: tokens.inkPrimary,
      ),
      labelSmall: TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
        color: tokens.inkSecondary,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.surfaceCanvas,
      textTheme: textTheme,
      dividerTheme: DividerThemeData(
        color: tokens.borderHairline,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surfacePrimary,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: tokens.surfaceScrim,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppDesignTokens.radiusSheet),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surfacePrimary,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? tokens.brandPrimary : tokens.inkSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? tokens.brandPrimary : tokens.inkSecondary,
          );
        }),
      ),
      extensions: [tokens],
    );
  }
}

/// Floating pill search trigger (`56 dp` height, soft two-layer floating shadow).
class AppFloatingSearchBar extends StatelessWidget {
  const AppFloatingSearchBar({
    super.key,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.trailing,
  });

  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDesignTokens.radiusPill),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppDesignTokens.searchBarHeight,
            ),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppDesignTokens.spaceLg,
              vertical: AppDesignTokens.spaceSm,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(AppDesignTokens.radiusPill),
              border: Border.all(color: tokens.borderWhisper, width: 0.5),
              boxShadow: tokens.floatingShadow,
            ),
            child: Row(
              mainAxisAlignment: subtitle == null
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Icon(Icons.search_rounded, size: 20, color: tokens.inkPrimary),
                const SizedBox(width: AppDesignTokens.spaceXs),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: subtitle == null
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyLarge,
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AppDesignTokens.spaceXs),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Data item for [AppPedestalTabBar] and [AppCategoryPillBar].
@immutable
class AppCategoryPillItem {
  const AppCategoryPillItem({
    required this.id,
    required this.label,
    required this.leading,
    this.badgeLabel,
  });

  final String id;
  final String label;
  final Widget leading;
  final String? badgeLabel;
}

/// Airbnb 2025-style 3D dimensional pedestal tab bar (sculpted icon above label
/// with crisp `2.5 px` active ink underline and optional badge pill).
class AppPedestalTabBar extends StatelessWidget {
  const AppPedestalTabBar({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
  });

  final List<AppCategoryPillItem> items;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.borderHairline)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final item in items)
            Expanded(
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelected(item.id);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: AppDesignTokens.spaceXs),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: Center(child: item.leading),
                        ),
                        if (item.badgeLabel != null)
                          PositionedDirectional(
                            top: -4,
                            end: -28,
                            child: Container(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF3B4C68),
                                borderRadius: BorderRadius.circular(
                                  AppDesignTokens.radiusPill,
                                ),
                              ),
                              child: Text(
                                item.badgeLabel!,
                                style: textTheme.labelSmall?.copyWith(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppDesignTokens.space2xs),
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium?.copyWith(
                        fontWeight: item.id == selectedId
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: item.id == selectedId
                            ? tokens.inkPrimary
                            : tokens.inkSecondary,
                      ),
                    ),
                    const SizedBox(height: AppDesignTokens.spaceXs),
                    AnimatedContainer(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      height: 2.5,
                      width: item.id == selectedId ? 48 : 0,
                      decoration: BoxDecoration(
                        color: tokens.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontal scrollable tactile category pill bar with `0.0 px` CLS constant
/// border geometry and reduced-motion awareness.
class AppCategoryPillBar extends StatelessWidget {
  const AppCategoryPillBar({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    this.padding = const EdgeInsetsDirectional.symmetric(
      horizontal: AppDesignTokens.spaceLg,
    ),
  });

  final List<AppCategoryPillItem> items;
  final String selectedId;
  final ValueChanged<String> onSelected;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: AppDesignTokens.spaceXs),
            _CategoryPill(
              item: items[i],
              selected: items[i].id == selectedId,
              tokens: tokens,
              textTheme: textTheme,
              onTap: () {
                HapticFeedback.selectionClick();
                onSelected(items[i].id);
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.item,
    required this.selected,
    required this.tokens,
    required this.textTheme,
    required this.onTap,
  });

  final AppCategoryPillItem item;
  final bool selected;
  final AppDesignTokens tokens;
  final TextTheme textTheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppDesignTokens.radiusPill),
      onTap: onTap,
      child: AnimatedContainer(
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        constraints: const BoxConstraints(
          minHeight: AppDesignTokens.minTouchTarget,
        ),
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: AppDesignTokens.spaceMd,
          vertical: AppDesignTokens.spaceXs,
        ),
        decoration: BoxDecoration(
          color: selected ? tokens.surfaceSubtle : tokens.surfacePrimary,
          borderRadius: BorderRadius.circular(AppDesignTokens.radiusPill),
          // Constant 1.5 px width guarantees 0.0 px Cumulative Layout Shift.
          border: Border.all(
            color: selected ? tokens.borderStrong : tokens.borderWhisper,
            width: 1.5,
          ),
          boxShadow: selected ? null : tokens.whisperShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 22, height: 22, child: Center(child: item.leading)),
            const SizedBox(width: AppDesignTokens.spaceXs),
            Text(
              item.label,
              style: textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Stat metric row entry for [AppBentoIdentityCard].
@immutable
class AppBentoStat {
  const AppBentoStat({required this.value, required this.label});

  final String value;
  final String label;
}

/// Airbnb Profile / Collector Hub split identity card: avatar + name on start,
/// 3 stacked hairline-separated tabular stats on end.
class AppBentoIdentityCard extends StatelessWidget {
  const AppBentoIdentityCard({
    super.key,
    required this.avatar,
    required this.title,
    this.subtitle,
    required this.stats,
    this.onTap,
  });

  final Widget avatar;
  final String title;
  final String? subtitle;
  final List<AppBentoStat> stats;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppDesignTokens.radiusXl),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsetsDirectional.all(AppDesignTokens.spaceLg),
          decoration: BoxDecoration(
            color: tokens.surfacePrimary,
            borderRadius: BorderRadius.circular(AppDesignTokens.radiusXl),
            border: Border.all(color: tokens.borderWhisper, width: 0.5),
            boxShadow: tokens.cardShadow,
          ),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    avatar,
                    const SizedBox(height: AppDesignTokens.spaceSm),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: textTheme.titleLarge,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppDesignTokens.spaceLg),
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppDesignTokens.spaceSm,
                          ),
                          child: Divider(
                            height: 1,
                            color: tokens.borderHairline,
                          ),
                        ),
                      Text(
                        stats[i].value,
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(stats[i].label, style: textTheme.labelSmall),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded media card supporting true object aspect ratios (`63/88` trading
/// cards, `1:1`, `4:3`), frosted top-start badge, top-end favorite button,
/// and optional brand/emerald owned indicator (`✓ Own ×2`).
class AppMediaCard extends StatelessWidget {
  const AppMediaCard({
    super.key,
    required this.media,
    required this.title,
    this.subtitle,
    this.meta,
    this.badgeLabel,
    this.ownedLabel,
    this.isOwned = false,
    this.isFavorite = false,
    this.onFavoriteToggle,
    this.onTap,
    this.aspectRatio = AppDesignTokens.aspectSquare,
  });

  final Widget media;
  final String title;
  final String? subtitle;
  final String? meta;
  final String? badgeLabel;
  final String? ownedLabel;
  final bool isOwned;
  final bool isFavorite;
  final VoidCallback? onFavoriteToggle;
  final VoidCallback? onTap;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    return InkWell(
      borderRadius: BorderRadius.circular(AppDesignTokens.radiusMd),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: aspectRatio,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppDesignTokens.radiusMd),
                border: Border.all(
                  color: isOwned ? tokens.brandPrimary : tokens.borderWhisper,
                  width: isOwned ? 2.0 : 0.5,
                ),
              ),
              child: Padding(
                padding: EdgeInsets.all(isOwned ? 2.0 : 0.0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    AppDesignTokens.radiusMd - (isOwned ? 2.0 : 0.0),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      media,
                      if (badgeLabel != null)
                        PositionedDirectional(
                          top: AppDesignTokens.spaceSm,
                          start: AppDesignTokens.spaceSm,
                          child: Container(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xEBFFFFFF),
                              borderRadius: BorderRadius.circular(
                                AppDesignTokens.radiusPill,
                              ),
                            ),
                            child: Text(
                              badgeLabel!,
                              style: textTheme.labelSmall?.copyWith(
                                color: const Color(0xFF222222),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      if (ownedLabel != null)
                        PositionedDirectional(
                          bottom: AppDesignTokens.spaceXs,
                          start: AppDesignTokens.spaceXs,
                          child: Container(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.statusSuccessTint,
                              borderRadius: BorderRadius.circular(
                                AppDesignTokens.radiusPill,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: tokens.statusSuccess,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  ownedLabel!,
                                  style: textTheme.labelSmall?.copyWith(
                                    color: tokens.statusSuccess,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (onFavoriteToggle != null)
                        PositionedDirectional(
                          top: 2,
                          end: 2,
                          child: IconButton(
                            constraints: const BoxConstraints(
                              minWidth: AppDesignTokens.minTouchTarget,
                              minHeight: AppDesignTokens.minTouchTarget,
                            ),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              onFavoriteToggle?.call();
                            },
                            icon: Icon(
                              isFavorite
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: isFavorite
                                  ? tokens.brandPrimary
                                  : Colors.white,
                              shadows: const [
                                Shadow(color: Color(0x66000000), blurRadius: 8),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppDesignTokens.spaceXs),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyLarge,
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
          ],
          if (meta != null) ...[
            const SizedBox(height: 2),
            Text(
              meta!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Elevated horizontal contextual banner card with left CTA pill and right visual.
class AppActionBannerCard extends StatelessWidget {
  const AppActionBannerCard({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsetsDirectional.all(AppDesignTokens.spaceMd),
      decoration: BoxDecoration(
        color: tokens.surfacePrimary,
        borderRadius: BorderRadius.circular(AppDesignTokens.radiusLg),
        border: Border.all(color: tokens.borderWhisper, width: 0.5),
        boxShadow: tokens.cardShadow,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: textTheme.bodyLarge),
                if (subtitle != null) ...[
                  const SizedBox(height: AppDesignTokens.space2xs),
                  Text(subtitle!, style: textTheme.bodySmall),
                ],
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: AppDesignTokens.spaceSm),
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: tokens.surfaceSubtle,
                      foregroundColor: tokens.inkPrimary,
                      minimumSize: const Size(
                        AppDesignTokens.minTouchTarget,
                        AppDesignTokens.minTouchTarget,
                      ),
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: AppDesignTokens.spaceMd,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onAction?.call();
                    },
                    child: Text(actionLabel!, style: textTheme.labelMedium),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppDesignTokens.spaceMd),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Bottom conversion bar supporting both hairline-docked mode and Airbnb's
/// floating rounded pill dock (`floating: true`).
class AppStickyConversionBar extends StatelessWidget {
  const AppStickyConversionBar({
    super.key,
    required this.primaryValue,
    required this.ctaLabel,
    required this.onCtaPressed,
    this.secondaryLabel,
    this.isLoading = false,
    this.floating = false,
  });

  final String primaryValue;
  final String? secondaryLabel;
  final String ctaLabel;
  final VoidCallback? onCtaPressed;
  final bool isLoading;
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;

    final row = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                primaryValue,
                style: textTheme.bodyLarge?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (secondaryLabel != null)
                Text(secondaryLabel!, style: textTheme.bodySmall),
            ],
          ),
        ),
        const SizedBox(width: AppDesignTokens.spaceMd),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: tokens.brandPrimary,
            foregroundColor: tokens.brandOnPrimary,
            minimumSize: const Size(120, AppDesignTokens.primaryCtaHeight),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppDesignTokens.spaceXl,
            ),
            shape: const StadiumBorder(),
          ),
          onPressed: isLoading
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  onCtaPressed?.call();
                },
          child: isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: tokens.brandOnPrimary,
                  ),
                )
              : Text(
                  ctaLabel,
                  style: textTheme.labelLarge?.copyWith(
                    color: tokens.brandOnPrimary,
                  ),
                ),
        ),
      ],
    );

    if (floating) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppDesignTokens.spaceMd,
            0,
            AppDesignTokens.spaceMd,
            AppDesignTokens.spaceSm,
          ),
          child: Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppDesignTokens.spaceLg,
              vertical: AppDesignTokens.spaceSm,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(AppDesignTokens.radiusXl),
              border: Border.all(color: tokens.borderWhisper, width: 0.5),
              boxShadow: tokens.floatingShadow,
            ),
            child: row,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: tokens.surfacePrimary,
        border: Border(top: BorderSide(color: tokens.borderHairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: AppDesignTokens.spaceLg,
            vertical: AppDesignTokens.spaceSm,
          ),
          child: row,
        ),
      ),
    );
  }
}

/// Scrim-backed modal bottom sheet shell with `28 dp` top radius, centered
/// `40×4 dp` handle, top-end circular `×`, keyboard-inset safety, and neutral-ink pill CTA.
class AppBottomSheetShell extends StatelessWidget {
  const AppBottomSheetShell({
    super.key,
    required this.title,
    required this.primaryCtaLabel,
    required this.onPrimaryCta,
    this.subtitle,
    this.heroVisual,
    this.body,
    this.footnote,
    this.onClose,
  });

  final String title;
  final String? subtitle;
  final Widget? heroVisual;
  final Widget? body;
  final String primaryCtaLabel;
  final VoidCallback onPrimaryCta;
  final String? footnote;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedPadding(
      duration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            AppDesignTokens.spaceXl,
            AppDesignTokens.spaceSm,
            AppDesignTokens.spaceXl,
            AppDesignTokens.spaceXl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.borderHairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: tokens.surfaceSubtle,
                    minimumSize: const Size(
                      AppDesignTokens.minTouchTarget,
                      AppDesignTokens.minTouchTarget,
                    ),
                  ),
                  onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.close_rounded, color: tokens.inkPrimary),
                ),
              ),
              if (heroVisual != null) ...[
                const SizedBox(height: AppDesignTokens.space2xs),
                heroVisual!,
                const SizedBox(height: AppDesignTokens.spaceLg),
              ],
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppDesignTokens.spaceXs),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: tokens.inkSecondary,
                  ),
                ),
              ],
              if (body != null) ...[
                const SizedBox(height: AppDesignTokens.spaceLg),
                body!,
              ],
              const SizedBox(height: AppDesignTokens.spaceXl),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.inkPrimary,
                    foregroundColor: tokens.inkInverse,
                    minimumSize: const Size(
                      double.infinity,
                      AppDesignTokens.primaryCtaHeight,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    onPrimaryCta();
                  },
                  child: Text(
                    primaryCtaLabel,
                    style: textTheme.labelLarge?.copyWith(
                      color: tokens.inkInverse,
                    ),
                  ),
                ),
              ),
              if (footnote != null) ...[
                const SizedBox(height: AppDesignTokens.spaceSm),
                Text(
                  footnote!,
                  textAlign: TextAlign.center,
                  style: textTheme.labelSmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
