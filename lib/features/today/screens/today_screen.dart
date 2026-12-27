import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kit_core_domain/kit_core_domain.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/nutrition_models.dart';
import '../../../core/state/app_state_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/calorie_charts.dart';
import '../../../shared/widgets/nutrition_formatters.dart';

/// Calm daily dashboard ("I dag" / "Today") showing Calorie Compass ring,
/// macro progress bars, water quick-add, meal slots, and 1-tap Scan CTA.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({
    super.key,
    required this.onOpenScanner,
    required this.onOpenLibrarySearch,
  });

  final void Function(MealSlot? preferredSlot) onOpenScanner;
  final void Function(MealSlot? preferredSlot) onOpenLibrarySearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final tokens = AppDesignTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final today = CivilDate.fromLocal(DateTime.now());
    final summary = state.selectedDaySummary;
    final isSelectedToday = state.selectedDate.isSameDay(today);

    return Scaffold(
      backgroundColor: tokens.surfaceCanvas,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Date navigation header (no catch-all drawers)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isSelectedToday
                                    ? l10n.navToday
                                    : NutritionFormatters.formatCivilDate(
                                        state.selectedDate,
                                        state.localeCode,
                                      ),
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (isSelectedToday)
                                Text(
                                  NutritionFormatters.formatCivilDate(
                                    state.selectedDate,
                                    state.localeCode,
                                  ),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: tokens.inkSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.onboardingBack,
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            controller.selectDate(state.selectedDate.addDays(-1));
                          },
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        IconButton(
                          tooltip: l10n.onboardingNext,
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            controller.selectDate(state.selectedDate.addDays(1));
                          },
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),

                    if (state.justCompletedOnboarding) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsetsDirectional.all(12),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_outline,
                                color: scheme.primary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                l10n.onboardingWelcomeBanner,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                              ),
                              onPressed: controller.dismissOnboardingWelcomeBanner,
                              child: Text(l10n.dismiss),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Hero Calorie Compass K2 card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsetsDirectional.all(20),
                      decoration: BoxDecoration(
                        color: tokens.surfacePrimary,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: tokens.borderHairline),
                      ),
                      child: Column(
                        children: [
                          Wrap(
                            spacing: 20,
                            runSpacing: 16,
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              CalorieCompassRing(
                                consumedKcal: summary.consumedKcal,
                                targetKcal: state.profile.dailyKcalTarget,
                                useKilojoules: state.useKilojoules,
                                centerSubtitle: summary.remainingKcal >= 0
                                    ? l10n.todayLeft
                                    : l10n.todayOverCalm,
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(minWidth: 130),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _EnergyMetricRow(
                                      label: l10n.todayGoal,
                                      value: NutritionFormatters.formatEnergy(
                                        state.profile.dailyKcalTarget.toDouble(),
                                        useKilojoules: state.useKilojoules,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    _EnergyMetricRow(
                                      label: l10n.todayConsumed,
                                      value: NutritionFormatters.formatEnergy(
                                        summary.consumedKcal.toDouble(),
                                        useKilojoules: state.useKilojoules,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 28),
                          // Macro progress bars (embedded K3 hairline separation)
                          _MacroProgressBar(
                            label: l10n.macroProtein,
                            currentG: summary.totals.proteinG,
                            targetG: state.profile.proteinTargetG,
                            color: isDark
                                ? KaloriKompasTheme.proteinColorDark
                                : KaloriKompasTheme.proteinColorLight,
                          ),
                          const SizedBox(height: 10),
                          _MacroProgressBar(
                            label: l10n.macroCarbs,
                            currentG: summary.totals.carbsG,
                            targetG: state.profile.carbsTargetG,
                            color: isDark
                                ? KaloriKompasTheme.carbsColorDark
                                : KaloriKompasTheme.carbsColorLight,
                          ),
                          const SizedBox(height: 10),
                          _MacroProgressBar(
                            label: l10n.macroFat,
                            currentG: summary.totals.fatG,
                            targetG: state.profile.fatTargetG,
                            color: isDark
                                ? KaloriKompasTheme.fatColorDark
                                : KaloriKompasTheme.fatColorLight,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Single Primary CTA + 1 secondary shortcut (Decision Pruning)
                    Semantics(
                      identifier: 'today_scan_food_cta',
                      button: true,
                      child: AppPrimaryButton(
                        label: l10n.scanFoodCta,
                        onPressed: () => onOpenScanner(null),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: Semantics(
                        identifier: 'today_search_library_btn',
                        button: true,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            onOpenLibrarySearch(null);
                          },
                          icon: const Icon(Icons.search_rounded, size: 18),
                          label: Text(l10n.searchLibraryAction),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Water tracker compact K2 card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfacePrimary,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: tokens.borderHairline),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.water_drop_outlined, color: scheme.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.waterTitle,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${summary.waterMl} / ${state.profile.waterTargetMl} ml',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: tokens.inkSecondary,
                                    fontFeatures: NutritionFormatters.tabular,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Semantics(
                            identifier: 'today_add_water_btn',
                            button: true,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(48, 44),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                controller.adjustWater(state.selectedDate, 250);
                              },
                              child: Text(l10n.waterAddGlass),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Meal slots or calm empty state
                    if (summary.entries.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsetsDirectional.all(20),
                        decoration: BoxDecoration(
                          color: tokens.surfacePrimary,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: tokens.borderHairline),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.restaurant_menu_rounded,
                              size: 32,
                              color: tokens.inkMuted,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              l10n.todayEmptyTitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              l10n.todayEmptyBody,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: tokens.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final slot in MealSlot.values)
                        _MealSlotSection(
                          slot: slot,
                          entries: summary.entries
                              .where((e) => e.slot == slot)
                              .toList(),
                          localeCode: state.localeCode,
                          useKilojoules: state.useKilojoules,
                          useOunces: state.useOunces,
                          onAdd: () => onOpenScanner(slot),
                          onDelete: (entry) async {
                            final removed = await controller.deleteMeal(entry.id);
                            if (removed != null && context.mounted) {
                              NutritionFormatters.showUndoSnackBar(
                                context,
                                message: l10n.mealDeletedUndo,
                                undoLabel: l10n.undoAction,
                                onUndo: () => controller.restoreMeal(removed),
                              );
                            }
                          },
                        ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EnergyMetricRow extends StatelessWidget {
  const _EnergyMetricRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            fontFeatures: NutritionFormatters.tabular,
          ),
        ),
      ],
    );
  }
}

class _MacroProgressBar extends StatelessWidget {
  const _MacroProgressBar({
    required this.label,
    required this.currentG,
    required this.targetG,
    required this.color,
  });

  final String label;
  final double currentG;
  final int targetG;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = targetG <= 0 ? 0.0 : (currentG / targetG).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${currentG.round()} / $targetG g',
              style: TextStyle(
                fontSize: 13,
                color: scheme.onSurfaceVariant,
                fontFeatures: NutritionFormatters.tabular,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 7,
            color: color,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

class _MealSlotSection extends StatelessWidget {
  const _MealSlotSection({
    required this.slot,
    required this.entries,
    required this.localeCode,
    required this.useKilojoules,
    required this.useOunces,
    required this.onAdd,
    required this.onDelete,
  });

  final MealSlot slot;
  final List<MealLogEntry> entries;
  final String localeCode;
  final bool useKilojoules;
  final bool useOunces;
  final VoidCallback onAdd;
  final void Function(MealLogEntry entry) onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    final slotKcal = entries.fold<double>(0, (s, e) => s + e.macros.kcal);

    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 14),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: tokens.surfacePrimary,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: tokens.borderHairline),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 10),
              child: Row(
                children: [
                  Icon(NutritionFormatters.slotIcon(slot), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      NutritionFormatters.slotLabel(l10n, slot),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    NutritionFormatters.formatEnergy(
                      slotKcal,
                      useKilojoules: useKilojoules,
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tokens.inkSecondary,
                      fontFeatures: NutritionFormatters.tabular,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.addFoodAction,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    onPressed: onAdd,
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
                  ),
                ],
              ),
            ),
            if (entries.isNotEmpty) ...[
              Divider(height: 1, color: tokens.borderHairline),
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) Divider(height: 1, color: tokens.borderHairline),
                _MealEntryTile(
                  entry: entries[i],
                  localeCode: localeCode,
                  useKilojoules: useKilojoules,
                  useOunces: useOunces,
                  onDelete: () => onDelete(entries[i]),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _MealEntryTile extends StatelessWidget {
  const _MealEntryTile({
    required this.entry,
    required this.localeCode,
    required this.useKilojoules,
    required this.useOunces,
    required this.onDelete,
  });

  final MealLogEntry entry;
  final String localeCode;
  final bool useKilojoules;
  final bool useOunces;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    final massStr =
        NutritionFormatters.formatMass(entry.grams, useOunces: useOunces);
    final energyStr = NutritionFormatters.formatEnergy(
      entry.macros.kcal,
      useKilojoules: useKilojoules,
    );

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.localizedTitle(localeCode),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '$massStr · $energyStr',
                      style: TextStyle(
                        fontSize: 13,
                        color: tokens.inkSecondary,
                        fontFeatures: NutritionFormatters.tabular,
                      ),
                    ),
                    if (entry.isAiEstimate)
                      Text(
                        l10n.localAiEstimateBadge,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.deleteAction,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: tokens.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}
