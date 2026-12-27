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
import '../../../shared/widgets/nutrition_formatters.dart';

/// Timezone/DST-safe CivilDate calendar history screen with calm icon+color
/// goal indicators and selected-day meal breakdown.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({
    super.key,
    required this.onAddForSelectedDate,
  });

  final VoidCallback onAddForSelectedDate;

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late int _viewYear;
  late int _viewMonth;

  @override
  void initState() {
    super.initState();
    final selected = ref.read(appStateProvider).selectedDate;
    _viewYear = selected.year;
    _viewMonth = selected.month;
  }

  void _shiftMonth(int delta) {
    HapticFeedback.selectionClick();
    var m = _viewMonth + delta;
    var y = _viewYear;
    while (m < 1) {
      m += 12;
      y -= 1;
    }
    while (m > 12) {
      m -= 12;
      y += 1;
    }
    setState(() {
      _viewYear = y;
      _viewMonth = m;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final tokens = AppDesignTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final today = CivilDate.fromLocal(DateTime.now());

    final monthSummaries = AnalyticsEngine.summarizeMonth(
      year: _viewYear,
      month: _viewMonth,
      allEntries: state.entries,
      waterByDate: state.waterByDate,
      targetKcal: state.profile.dailyKcalTarget,
    );

    final firstOfMonth = CivilDate(_viewYear, _viewMonth, 1);
    final leadingBlanks = firstOfMonth.weekday - 1; // Monday-first Nordic week
    final daysInMonth = firstOfMonth.daysInMonth;
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;
    final dayHeaders = state.localeCode == 'da'
        ? const ['Ma', 'Ti', 'On', 'To', 'Fr', 'Lø', 'Sø']
        : const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'];

    final selectedSummary = state.selectedDaySummary;

    return Scaffold(
      backgroundColor: tokens.surfaceCanvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.calendarTitle,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Semantics(
                    identifier: 'calendar_today_btn',
                    button: true,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 44),
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        controller.selectDate(today);
                        setState(() {
                          _viewYear = today.year;
                          _viewMonth = today.month;
                        });
                      },
                      child: Text(l10n.calendarTodayBtn),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Month Grid K2 Card
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.all(16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: tokens.borderHairline),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: l10n.onboardingBack,
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          onPressed: () => _shiftMonth(-1),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        Expanded(
                          child: Text(
                            NutritionFormatters.formatMonthYear(
                              _viewYear,
                              _viewMonth,
                              state.localeCode,
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.onboardingNext,
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          onPressed: () => _shiftMonth(1),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: dayHeaders.map((h) {
                        return Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              h,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: tokens.inkSecondary,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                        mainAxisExtent: 48,
                      ),
                      itemCount: totalCells,
                      itemBuilder: (context, idx) {
                        final dayNum = idx - leadingBlanks + 1;
                        if (dayNum < 1 || dayNum > daysInMonth) {
                          return const SizedBox.shrink();
                        }
                        final date = CivilDate(_viewYear, _viewMonth, dayNum);
                        final summary = monthSummaries[date.isoKey];
                        final status = summary?.status ?? DayGoalStatus.noData;
                        final isSelected = date.isSameDay(state.selectedDate);
                        final isToday = date.isSameDay(today);

                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            controller.selectDate(date);
                          },
                          child: Container(
                            padding: const EdgeInsetsDirectional.all(2),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? scheme.primary.withValues(alpha: 0.16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSelected
                                    ? scheme.primary
                                    : (isToday
                                        ? tokens.inkMuted
                                        : Colors.transparent),
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$dayNum',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isSelected || isToday
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      fontFeatures: NutritionFormatters.tabular,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  _StatusGlyph(
                                    status: status,
                                    primary: scheme.primary,
                                    amber: isDark
                                        ? KaloriKompasTheme.warmAmberDark
                                        : KaloriKompasTheme.warmAmberLight,
                                    subtle: tokens.inkMuted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const Divider(height: 20),
                    Wrap(
                      spacing: 14,
                      runSpacing: 8,
                      children: [
                        _LegendItem(
                          icon: Icons.check_circle_rounded,
                          color: scheme.primary,
                          label: l10n.calendarLegendOnTarget,
                        ),
                        _LegendItem(
                          icon: Icons.circle_outlined,
                          color: scheme.primary,
                          label: l10n.calendarLegendUnder,
                        ),
                        _LegendItem(
                          icon: Icons.change_history_rounded,
                          color: isDark
                              ? KaloriKompasTheme.warmAmberDark
                              : KaloriKompasTheme.warmAmberLight,
                          label: l10n.calendarLegendSlightlyOver,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Selected day log card
              Container(
                width: double.infinity,
                padding: const EdgeInsetsDirectional.all(16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  borderRadius: BorderRadius.circular(16),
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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              NutritionFormatters.formatCivilDate(
                                state.selectedDate,
                                state.localeCode,
                              ),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${NutritionFormatters.formatEnergy(selectedSummary.consumedKcal.toDouble(), useKilojoules: state.useKilojoules)} / ${NutritionFormatters.formatEnergy(state.profile.dailyKcalTarget.toDouble(), useKilojoules: state.useKilojoules)}',
                              style: TextStyle(
                                fontSize: 13,
                                color: tokens.inkSecondary,
                                fontFeatures: NutritionFormatters.tabular,
                              ),
                            ),
                          ],
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(48, 44),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: widget.onAddForSelectedDate,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(l10n.addFoodAction),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    if (selectedSummary.entries.isEmpty)
                      Text(
                        l10n.calendarEmptyDay,
                        style: TextStyle(
                          fontSize: 15,
                          color: tokens.inkSecondary,
                        ),
                      )
                    else
                      for (var i = 0; i < selectedSummary.entries.length; i++) ...[
                        if (i > 0) Divider(height: 12, color: tokens.borderHairline),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    selectedSummary.entries[i]
                                        .localizedTitle(state.localeCode),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${NutritionFormatters.slotLabel(l10n, selectedSummary.entries[i].slot)} · ${NutritionFormatters.formatMass(selectedSummary.entries[i].grams, useOunces: state.useOunces)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: tokens.inkSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              NutritionFormatters.formatEnergy(
                                selectedSummary.entries[i].macros.kcal,
                                useKilojoules: state.useKilojoules,
                              ),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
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
          ),
        ),
      ),
    );
  }
}

class _StatusGlyph extends StatelessWidget {
  const _StatusGlyph({
    required this.status,
    required this.primary,
    required this.amber,
    required this.subtle,
  });

  final DayGoalStatus status;
  final Color primary;
  final Color amber;
  final Color subtle;

  @override
  Widget build(BuildContext context) {
    return switch (status) {
      DayGoalStatus.onTarget =>
        Icon(Icons.check_circle_rounded, size: 10, color: primary),
      DayGoalStatus.under =>
        Icon(Icons.circle_outlined, size: 10, color: primary),
      DayGoalStatus.slightlyOver || DayGoalStatus.over =>
        Icon(Icons.change_history_rounded, size: 10, color: amber),
      DayGoalStatus.noData =>
        Icon(Icons.remove_rounded, size: 8, color: subtle.withValues(alpha: 0.4)),
    };
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.icon,
    required this.color,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
          ),
        ),
      ],
    );
  }
}
