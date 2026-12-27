import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kit_core_domain/kit_core_domain.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/analytics_engine.dart';
import '../../../core/domain/nutrition_models.dart';
import '../../../core/state/app_state_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/calorie_charts.dart';
import '../../../shared/widgets/nutrition_formatters.dart';

/// Statistics screen with 7d / 30d / 90d time ranges, range-accurate calorie trend,
/// macro breakdown, meal-slot distribution, weight tracking, top foods, and local AI memory card.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  int _rangeDays = 7;

  Future<void> _openLogWeightSheet() async {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.read(appStateProvider);
    final textController = TextEditingController(
      text: state.profile.currentWeightKg.toStringAsFixed(1),
    );
    final result = await showModalBottomSheet<double>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsetsDirectional.only(
            start: 20,
            end: 20,
            top: 20,
            bottom: MediaQuery.viewInsetsOf(ctx).bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.statsLogWeight,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: l10n.currentWeightLabel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              AppPrimaryButton(
                label: l10n.saveAction,
                onPressed: () {
                  final parsed = LocalizedAmountParser.parsePositive(
                    textController.text,
                    dotIsThousands: false,
                  );
                  Navigator.of(ctx).pop(parsed);
                },
              ),
            ],
          ),
        );
      },
    );
    textController.dispose();
    if (result != null) {
      await ref
          .read(appStateProvider.notifier)
          .logWeight(CivilDate.fromLocal(DateTime.now()), result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appStateProvider);
    final tokens = AppDesignTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final stats = AnalyticsEngine.computeStats(
      rangeDays: _rangeDays,
      today: CivilDate.fromLocal(DateTime.now()),
      allEntries: state.entries,
      waterByDate: state.waterByDate,
      weightEntries: state.weights,
      targetKcal: state.profile.dailyKcalTarget,
    );

    final totalSlotKcal =
        stats.slotKcalTotals.values.fold<int>(0, (sum, v) => sum + v);

    return Scaffold(
      backgroundColor: tokens.surfaceCanvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.statsTitle,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),

              // Time range pills (7d / 30d / 90d)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  (7, l10n.range7d, 'stats_range_7d'),
                  (30, l10n.range30d, 'stats_range_30d'),
                  (90, l10n.range90d, 'stats_range_90d'),
                ].map((item) {
                  return Semantics(
                    identifier: item.$3,
                    button: true,
                    child: ChoiceChip(
                      label: Text(item.$2),
                      selected: _rangeDays == item.$1,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _rangeDays = item.$1);
                      },
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 16),

              // KPI Bento Summary Card
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.all(16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    _KpiTile(
                      label: l10n.statsAvgKcal,
                      value: NutritionFormatters.formatEnergy(
                        stats.averageKcal.toDouble(),
                        useKilojoules: state.useKilojoules,
                      ),
                    ),
                    _KpiTile(
                      label: l10n.statsAdherence,
                      value:
                          '${stats.adherencePercent.round()}% (${stats.onTargetDaysCount}/${stats.loggedDaysCount})',
                    ),
                    _KpiTile(
                      label: l10n.statsStreak,
                      value: '${stats.currentStreakDays} ${l10n.statsDaysUnit}',
                    ),
                    _KpiTile(
                      label: l10n.statsBestStreak,
                      value: '${stats.bestStreakDays} ${l10n.statsDaysUnit}',
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Calorie Trend Chart Card
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.all(16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.statsCalorieTrendTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${l10n.statsGoalLine}: ${NutritionFormatters.formatEnergy(state.profile.dailyKcalTarget.toDouble(), useKilojoules: state.useKilojoules)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.inkSecondary,
                            fontFeatures: NutritionFormatters.tabular,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (stats.loggedDaysCount == 0)
                      Padding(
                        padding: const EdgeInsetsDirectional.symmetric(vertical: 20),
                        child: Text(
                          l10n.statsEmptyRange,
                          style: TextStyle(
                            fontSize: 13,
                            color: tokens.inkSecondary,
                          ),
                        ),
                      )
                    else
                      CalorieTrendChart(
                        points: stats.points,
                        targetKcal: state.profile.dailyKcalTarget,
                        useKilojoules: state.useKilojoules,
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Macro average & meal-slot distribution
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.all(16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.statsMacroAvgTitle,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 16,
                      runSpacing: 12,
                      children: [
                        _MacroChipStat(
                          label: l10n.macroProtein,
                          grams: stats.averageProteinG,
                          color: isDark
                              ? KaloriKompasTheme.proteinColorDark
                              : KaloriKompasTheme.proteinColorLight,
                        ),
                        _MacroChipStat(
                          label: l10n.macroCarbs,
                          grams: stats.averageCarbsG,
                          color: isDark
                              ? KaloriKompasTheme.carbsColorDark
                              : KaloriKompasTheme.carbsColorLight,
                        ),
                        _MacroChipStat(
                          label: l10n.macroFat,
                          grams: stats.averageFatG,
                          color: isDark
                              ? KaloriKompasTheme.fatColorDark
                              : KaloriKompasTheme.fatColorLight,
                        ),
                      ],
                    ),
                    if (totalSlotKcal > 0) ...[
                      const Divider(height: 24),
                      Text(
                        l10n.statsMealSlotsTitle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final slot in MealSlot.values) ...[
                        Padding(
                          padding: const EdgeInsetsDirectional.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  NutritionFormatters.slotLabel(l10n, slot),
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              Text(
                                '${(((stats.slotKcalTotals[slot] ?? 0) / totalSlotKcal) * 100).round()}%',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: NutritionFormatters.tabular,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Weight Progress Card
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.all(16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          l10n.statsWeightTitle,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Semantics(
                          identifier: 'stats_log_weight_btn',
                          button: true,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 44),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: _openLogWeightSheet,
                            child: Text(l10n.statsLogWeight),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (stats.weightSeries.isEmpty)
                      Text(
                        l10n.statsNoWeightYet,
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.inkSecondary,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 20,
                        runSpacing: 8,
                        children: [
                          _KpiTile(
                            label: l10n.currentWeightLabel,
                            value:
                                '${stats.weightSeries.last.weightKg.toStringAsFixed(1)} kg',
                          ),
                          _KpiTile(
                            label: l10n.targetWeightLabel,
                            value:
                                '${state.profile.targetWeightKg.toStringAsFixed(1)} kg',
                          ),
                          if (stats.weightDeltaKg != null)
                            _KpiTile(
                              label: 'Δ',
                              value:
                                  '${stats.weightDeltaKg! >= 0 ? '+' : ''}${stats.weightDeltaKg!.toStringAsFixed(1)} kg',
                            ),
                        ],
                      ),
                  ],
                ),
              ),

              if (stats.topFoods.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsetsDirectional.all(16),
                  decoration: BoxDecoration(
                    color: tokens.surfacePrimary,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.statsTopFoodsTitle,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < stats.topFoods.length; i++) ...[
                        if (i > 0) Divider(height: 12, color: tokens.borderHairline),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                stats.topFoods[i].localizedTitle(state.localeCode),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${stats.topFoods[i].timesLogged}×',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                                fontFeatures: NutritionFormatters.tabular,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // On-device AI meal memory summary
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.all(16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Row(
                  children: [
                    Icon(Icons.memory_rounded, color: scheme.primary, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.statsLocalAiCardTitle,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${state.learnedMealsCount} · ${l10n.statsLocalAiCardBody}',
                            style: TextStyle(
                              fontSize: 13,
                              color: tokens.inkSecondary,
                              fontFeatures: NutritionFormatters.tabular,
                            ),
                          ),
                        ],
                      ),
                    ),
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

class _KpiTile extends StatelessWidget {
  const _KpiTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 130),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              fontFeatures: NutritionFormatters.tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _MacroChipStat extends StatelessWidget {
  const _MacroChipStat({
    required this.label,
    required this.grams,
    required this.color,
  });

  final String label;
  final double grams;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${grams.round()} g',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                fontFeatures: NutritionFormatters.tabular,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
            ),
          ],
        ),
      ],
    );
  }
}
