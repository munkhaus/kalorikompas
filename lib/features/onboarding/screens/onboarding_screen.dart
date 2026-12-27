import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/nutrition_models.dart';
import '../../../core/domain/tdee_calculator.dart';
import '../../../core/state/app_state_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/nutrition_formatters.dart';

/// 4-step calm goal onboarding wizard with safe Mifflin-St Jeor TDEE bounds,
/// explicit wellness disclaimer, and PopScope back-navigation protection.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  GoalDirection _goal = GoalDirection.lose;
  BiologicalSex _sex = BiologicalSex.unspecified;
  int _age = 32;
  double _heightCm = 175;
  double _currentWeightKg = 78;
  double _targetWeightKg = 72;
  ActivityLevel _activity = ActivityLevel.moderate;
  PaceLevel _pace = PaceLevel.gentle;
  int? _manualKcalOverride;

  TdeeRecommendation get _recommendation => TdeeCalculator.calculate(
        sex: _sex,
        ageYears: _age,
        heightCm: _heightCm,
        currentWeightKg: _currentWeightKg,
        activityLevel: _activity,
        goalDirection: _goal,
        paceLevel: _pace,
      );

  Future<void> _finish() async {
    final rec = _recommendation;
    var profile = UserGoalProfile(
      goalDirection: _goal,
      sex: _sex,
      ageYears: _age,
      heightCm: _heightCm,
      currentWeightKg: _currentWeightKg,
      targetWeightKg: _targetWeightKg,
      activityLevel: _activity,
      paceLevel: _pace,
      dailyKcalTarget: rec.dailyKcalTarget,
      proteinTargetG: rec.proteinTargetG,
      carbsTargetG: rec.carbsTargetG,
      fatTargetG: rec.fatTargetG,
      waterTargetMl: rec.waterTargetMl,
      disclaimerAccepted: true,
      onboardingCompleted: true,
    );
    if (_manualKcalOverride != null) {
      profile = TdeeCalculator.applyManualKcalTarget(profile, _manualKcalOverride!);
    }
    await ref.read(appStateProvider.notifier).completeOnboarding(profile);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appStateProvider);
    final scheme = Theme.of(context).colorScheme;
    final tokens = AppDesignTokens.of(context);

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) {
          setState(() => _step--);
        }
      },
      child: Scaffold(
        backgroundColor: tokens.surfaceCanvas,
        body: SafeArea(
          child: Column(
            children: [
              // Progress indicator + language switcher
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 8),
                child: Row(
                  children: [
                    if (_step > 0)
                      IconButton(
                        tooltip: l10n.onboardingBack,
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          setState(() => _step--);
                        },
                        icon: const Icon(Icons.arrow_back_rounded),
                      )
                    else
                      const SizedBox(width: 44, height: 44),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (_step + 1) / 4,
                          minHeight: 6,
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Semantics(
                      identifier: 'onboarding_locale_toggle',
                      button: true,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          final next = state.localeCode == 'da' ? 'en' : 'da';
                          ref.read(appStateProvider.notifier).setLocale(next);
                        },
                        child: Text(
                          state.localeCode == 'da' ? 'EN' : 'DA',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 24),
                  child: switch (_step) {
                    0 => _buildWelcomeStep(context, l10n, tokens, scheme),
                    1 => _buildGoalStep(context, l10n, tokens, scheme),
                    2 => _buildProfileStep(context, l10n, tokens, scheme),
                    _ => _buildPlanStep(context, l10n, tokens, scheme, state.useKilojoules),
                  },
                ),
              ),
              // Sticky bottom bar (B1)
              Container(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: tokens.surfacePrimary,
                  border: Border(top: BorderSide(color: tokens.borderHairline)),
                ),
                child: Semantics(
                  identifier: _step < 3 ? 'onboarding_next_btn' : 'onboarding_start_btn',
                  button: true,
                  child: AppPrimaryButton(
                    label: _step < 3 ? l10n.onboardingNext : l10n.onboardingStart,
                    onPressed: () {
                      if (_step < 3) {
                        setState(() => _step++);
                      } else {
                        _finish();
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeStep(
    BuildContext context,
    AppLocalizations l10n,
    AppDesignTokens tokens,
    ColorScheme scheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(Icons.explore_outlined, size: 36, color: scheme.primary),
        ),
        const SizedBox(height: 20),
        Text(
          l10n.onboardingWelcomeTitle,
          style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                fontSize: 32,
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.onboardingWelcomeBody,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                height: 1.45,
                color: tokens.inkSecondary,
              ),
        ),
        const SizedBox(height: 20),
        Container(
          width: double.infinity,
          padding: const EdgeInsetsDirectional.all(16),
          decoration: BoxDecoration(
            color: tokens.surfacePrimary,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.borderHairline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.shield_outlined, color: scheme.primary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.onboardingPrivacyPill,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppDisclaimerBanner(
          message: l10n.onboardingWellnessDisclaimer,
          icon: Icons.health_and_safety_outlined,
        ),
      ],
    );
  }

  Widget _buildGoalStep(
    BuildContext context,
    AppLocalizations l10n,
    AppDesignTokens tokens,
    ColorScheme scheme,
  ) {
    Widget goalCard({
      required GoalDirection value,
      required String title,
      required String subtitle,
      required IconData icon,
      required String id,
    }) {
      final selected = _goal == value;
      return Semantics(
        identifier: id,
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _goal = value;
              _manualKcalOverride = null;
            });
          },
          child: Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.all(16),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.12)
                  : tokens.surfacePrimary,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? scheme.primary : tokens.borderHairline,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  color: selected ? scheme.primary : tokens.inkSecondary,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: selected ? scheme.primary : tokens.inkMuted,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.onboardingGoalTitle,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.onboardingGoalSubtitle,
          style: TextStyle(fontSize: 15, color: tokens.inkSecondary),
        ),
        const SizedBox(height: 20),
        goalCard(
          value: GoalDirection.lose,
          title: l10n.goalLose,
          subtitle: l10n.goalLoseHint,
          icon: Icons.trending_down_rounded,
          id: 'goal_lose_option',
        ),
        const SizedBox(height: 12),
        goalCard(
          value: GoalDirection.maintain,
          title: l10n.goalMaintain,
          subtitle: l10n.goalMaintainHint,
          icon: Icons.balance_rounded,
          id: 'goal_maintain_option',
        ),
        const SizedBox(height: 12),
        goalCard(
          value: GoalDirection.gain,
          title: l10n.goalGain,
          subtitle: l10n.goalGainHint,
          icon: Icons.fitness_center_rounded,
          id: 'goal_gain_option',
        ),
      ],
    );
  }

  Widget _buildProfileStep(
    BuildContext context,
    AppLocalizations l10n,
    AppDesignTokens tokens,
    ColorScheme scheme,
  ) {
    Widget sliderCard({
      required String label,
      required String valueText,
      required double value,
      required double min,
      required double max,
      required int divisions,
      required ValueChanged<double> onChanged,
    }) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  valueText,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                    fontFeatures: NutritionFormatters.tabular,
                  ),
                ),
              ],
            ),
            Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.onboardingProfileTitle,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.onboardingProfileSubtitle,
          style: TextStyle(fontSize: 15, color: tokens.inkSecondary),
        ),
        const SizedBox(height: 16),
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
              Text(
                l10n.sexLabel,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n.sexFemale),
                    selected: _sex == BiologicalSex.female,
                    onSelected: (_) => setState(() => _sex = BiologicalSex.female),
                  ),
                  ChoiceChip(
                    label: Text(l10n.sexMale),
                    selected: _sex == BiologicalSex.male,
                    onSelected: (_) => setState(() => _sex = BiologicalSex.male),
                  ),
                  ChoiceChip(
                    label: Text(l10n.sexUnspecified),
                    selected: _sex == BiologicalSex.unspecified,
                    onSelected: (_) =>
                        setState(() => _sex = BiologicalSex.unspecified),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              sliderCard(
                label: l10n.ageLabel,
                valueText: '$_age',
                value: _age.toDouble(),
                min: 16,
                max: 85,
                divisions: 69,
                onChanged: (v) => setState(() => _age = v.round()),
              ),
              sliderCard(
                label: l10n.heightLabel,
                valueText: '${_heightCm.round()} cm',
                value: _heightCm,
                min: 140,
                max: 215,
                divisions: 75,
                onChanged: (v) => setState(() => _heightCm = v.roundToDouble()),
              ),
              sliderCard(
                label: l10n.currentWeightLabel,
                valueText: '${_currentWeightKg.toStringAsFixed(1)} kg',
                value: _currentWeightKg,
                min: 40,
                max: 160,
                divisions: 240,
                onChanged: (v) =>
                    setState(() => _currentWeightKg = (v * 2).round() / 2.0),
              ),
              sliderCard(
                label: l10n.targetWeightLabel,
                valueText: '${_targetWeightKg.toStringAsFixed(1)} kg',
                value: _targetWeightKg,
                min: 40,
                max: 160,
                divisions: 240,
                onChanged: (v) =>
                    setState(() => _targetWeightKg = (v * 2).round() / 2.0),
              ),
              Text(
                l10n.activityLabel,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  (ActivityLevel.sedentary, l10n.activitySedentary),
                  (ActivityLevel.light, l10n.activityLight),
                  (ActivityLevel.moderate, l10n.activityModerate),
                  (ActivityLevel.active, l10n.activityActive),
                  (ActivityLevel.veryActive, l10n.activityVeryActive),
                ].map((pair) {
                  return ChoiceChip(
                    label: Text(pair.$2),
                    selected: _activity == pair.$1,
                    onSelected: (_) => setState(() => _activity = pair.$1),
                  );
                }).toList(),
              ),
              if (_goal != GoalDirection.maintain) ...[
                const SizedBox(height: 16),
                Text(
                  l10n.paceLabel,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(l10n.paceGentle),
                      selected: _pace == PaceLevel.gentle,
                      onSelected: (_) => setState(() => _pace = PaceLevel.gentle),
                    ),
                    ChoiceChip(
                      label: Text(l10n.paceSteady),
                      selected: _pace == PaceLevel.steady,
                      onSelected: (_) => setState(() => _pace = PaceLevel.steady),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlanStep(
    BuildContext context,
    AppLocalizations l10n,
    AppDesignTokens tokens,
    ColorScheme scheme,
    bool useKj,
  ) {
    final rec = _recommendation;
    final activeKcal = _manualKcalOverride ?? rec.dailyKcalTarget;
    final preview = TdeeCalculator.applyManualKcalTarget(
      UserGoalProfile.defaultUnboarded.copyWith(goalDirection: _goal),
      activeKcal,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.onboardingPlanTitle,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          l10n.onboardingPlanSubtitle,
          style: TextStyle(fontSize: 15, color: tokens.inkSecondary),
        ),
        const SizedBox(height: 16),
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
              Text(
                l10n.todayGoal,
                style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 4),
              Text(
                NutritionFormatters.formatEnergy(
                  activeKcal.toDouble(),
                  useKilojoules: useKj,
                ),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                  fontFeatures: NutritionFormatters.tabular,
                ),
              ),
              Slider(
                value: activeKcal.toDouble().clamp(1200, 4000),
                min: 1200,
                max: 4000,
                divisions: 56,
                onChanged: (v) {
                  setState(() {
                    _manualKcalOverride = (v / 50).round() * 50;
                  });
                },
              ),
              const Divider(height: 24),
              Wrap(
                spacing: 16,
                runSpacing: 12,
                alignment: WrapAlignment.spaceAround,
                children: [
                  _MacroPillStat(
                    label: l10n.macroProtein,
                    value: '${preview.proteinTargetG} g',
                  ),
                  _MacroPillStat(
                    label: l10n.macroCarbs,
                    value: '${preview.carbsTargetG} g',
                  ),
                  _MacroPillStat(
                    label: l10n.macroFat,
                    value: '${preview.fatTargetG} g',
                  ),
                  _MacroPillStat(
                    label: l10n.waterTitle,
                    value: '${rec.waterTargetMl} ml',
                  ),
                ],
              ),
            ],
          ),
        ),
        if (rec.wasClampedToSafeFloor) ...[
          const SizedBox(height: 12),
          AppDisclaimerBanner(
            message: l10n.onboardingSafeFloorNote,
            icon: Icons.verified_user_outlined,
          ),
        ],
        const SizedBox(height: 12),
        AppDisclaimerBanner(
          message: l10n.onboardingWellnessDisclaimer,
          icon: Icons.info_outline,
        ),
      ],
    );
  }
}

class _MacroPillStat extends StatelessWidget {
  const _MacroPillStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            fontFeatures: NutritionFormatters.tabular,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
        ),
      ],
    );
  }
}
