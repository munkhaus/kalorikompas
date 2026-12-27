import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/tdee_calculator.dart';
import '../../../core/services/local_vlm_service.dart';
import '../../../core/state/app_state_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/nutrition_formatters.dart';

/// Settings & Privacy screen: goal editing, theme/language/units,
/// on-device AI memory control, GDPR JSON/CSV export, disclaimer, and reset.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _openGoalEditor(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.read(appStateProvider);
    var kcal = state.profile.dailyKcalTarget;

    final confirmed = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final preview =
                TdeeCalculator.applyManualKcalTarget(state.profile, kcal);
            return Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.settingsEditGoals,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    NutritionFormatters.formatEnergy(
                      kcal.toDouble(),
                      useKilojoules: state.useKilojoules,
                    ),
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(ctx).colorScheme.primary,
                      fontFeatures: NutritionFormatters.tabular,
                    ),
                  ),
                  Slider(
                    value: kcal.toDouble().clamp(1200, 4000),
                    min: 1200,
                    max: 4000,
                    divisions: 56,
                    onChanged: (v) =>
                        setSheetState(() => kcal = (v / 50).round() * 50),
                  ),
                  Text(
                    '${l10n.macroProtein}: ${preview.proteinTargetG}g · ${l10n.macroCarbs}: ${preview.carbsTargetG}g · ${l10n.macroFat}: ${preview.fatTargetG}g',
                    style: const TextStyle(
                      fontSize: 13,
                      fontFeatures: NutritionFormatters.tabular,
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppPrimaryButton(
                    label: l10n.saveAction,
                    onPressed: () => Navigator.of(ctx).pop(kcal),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (confirmed != null) {
      final updated =
          TdeeCalculator.applyManualKcalTarget(state.profile, confirmed);
      await ref.read(appStateProvider.notifier).updateGoalProfile(updated);
    }
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsResetConfirmTitle),
        content: Text(l10n.settingsResetConfirmBody),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 44)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirmAction),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(appStateProvider.notifier).resetAllData();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final tokens = AppDesignTokens.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: tokens.surfaceCanvas,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.settingsTitle,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),

              // Goals section
              AppSectionHeader(title: l10n.settingsGoalsSection),
              _SettingsGroupCard(
                children: [
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(l10n.settingsEditGoals),
                    subtitle: Text(
                      NutritionFormatters.formatEnergy(
                        state.profile.dailyKcalTarget.toDouble(),
                        useKilojoules: state.useKilojoules,
                      ),
                      style: const TextStyle(
                        fontFeatures: NutritionFormatters.tabular,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openGoalEditor(context, ref),
                  ),
                  Divider(height: 1, color: tokens.borderHairline),
                  ListTile(
                    leading: const Icon(Icons.explore_outlined),
                    title: Text(l10n.settingsRerunOnboarding),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      controller.updateGoalProfile(
                        state.profile.copyWith(onboardingCompleted: false),
                      );
                    },
                  ),
                ],
              ),

              // Appearance & units
              AppSectionHeader(title: l10n.settingsAppearanceSection),
              _SettingsGroupCard(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.settingsLanguage,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('Dansk'),
                              selected: state.localeCode == 'da',
                              onSelected: (_) => controller.setLocale('da'),
                            ),
                            ChoiceChip(
                              label: const Text('English'),
                              selected: state.localeCode == 'en',
                              onSelected: (_) => controller.setLocale('en'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.settingsTheme,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(l10n.themeSystem),
                              selected: state.themeMode == ThemeMode.system,
                              onSelected: (_) =>
                                  controller.setThemeMode(ThemeMode.system),
                            ),
                            ChoiceChip(
                              label: Text(l10n.themeLight),
                              selected: state.themeMode == ThemeMode.light,
                              onSelected: (_) =>
                                  controller.setThemeMode(ThemeMode.light),
                            ),
                            ChoiceChip(
                              label: Text(l10n.themeDark),
                              selected: state.themeMode == ThemeMode.dark,
                              onSelected: (_) =>
                                  controller.setThemeMode(ThemeMode.dark),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.settingsEnergyUnit,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('kcal'),
                              selected: !state.useKilojoules,
                              onSelected: (_) =>
                                  controller.setUnits(useKilojoules: false),
                            ),
                            ChoiceChip(
                              label: const Text('kJ'),
                              selected: state.useKilojoules,
                              onSelected: (_) =>
                                  controller.setUnits(useKilojoules: true),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.settingsWeightUnit,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('g'),
                              selected: !state.useOunces,
                              onSelected: (_) =>
                                  controller.setUnits(useOunces: false),
                            ),
                            ChoiceChip(
                              label: const Text('oz'),
                              selected: state.useOunces,
                              onSelected: (_) =>
                                  controller.setUnits(useOunces: true),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Local AI & Privacy
              AppSectionHeader(title: l10n.settingsAiPrivacySection),
              _SettingsGroupCard(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.memory_rounded),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.settingsLearnedMeals,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${state.learnedMealsCount}',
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
                        const SizedBox(height: 8),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 44),
                              shape: const StadiumBorder(),
                            ),
                            onPressed: state.learnedMealsCount == 0
                                ? null
                                : () => controller.clearLearnedMeals(),
                            child: Text(l10n.settingsClearMemory),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: tokens.borderHairline),
                  ListTile(
                    leading: const Icon(Icons.download_outlined),
                    title: Text(l10n.settingsExportJson),
                    trailing: const Icon(Icons.copy_rounded, size: 18),
                    onTap: () async {
                      await Clipboard.setData(
                        ClipboardData(text: controller.exportJson()),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            duration: const Duration(milliseconds: 5000),
                            content: Text(l10n.settingsExportCopied),
                          ),
                        );
                      }
                    },
                  ),
                  Divider(height: 1, color: tokens.borderHairline),
                  ListTile(
                    leading: const Icon(Icons.table_chart_outlined),
                    title: Text(l10n.settingsExportCsv),
                    trailing: const Icon(Icons.copy_rounded, size: 18),
                    onTap: () async {
                      await Clipboard.setData(
                        ClipboardData(text: controller.exportCsv()),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            duration: const Duration(milliseconds: 5000),
                            content: Text(l10n.settingsExportCopied),
                          ),
                        );
                      }
                    },
                  ),
                  Divider(height: 1, color: tokens.borderHairline),
                  _DualEngineAiTile(vlmService: ref.read(localVlmServiceProvider)),
                  Divider(height: 1, color: tokens.borderHairline),
                  ListTile(
                    leading: Icon(Icons.delete_forever_outlined,
                        color: scheme.error),
                    title: Text(
                      l10n.settingsResetData,
                      style: TextStyle(color: scheme.error),
                    ),
                    onTap: () => _confirmReset(context, ref),
                  ),
                ],
              ),

              const SizedBox(height: 16),
              AppDisclaimerBanner(
                message: l10n.onboardingWellnessDisclaimer,
                icon: Icons.health_and_safety_outlined,
              ),
              const SizedBox(height: 10),
              Text(
                l10n.settingsDataAttribution,
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DualEngineAiTile extends StatefulWidget {
  const _DualEngineAiTile({required this.vlmService});
  final LocalVlmService vlmService;

  @override
  State<_DualEngineAiTile> createState() => _DualEngineAiTileState();
}

class _DualEngineAiTileState extends State<_DualEngineAiTile> {
  LocalAiEngineMode _mode = LocalAiEngineMode.fastTwoStage;
  bool _packDownloaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final status = await widget.vlmService.loadStatus();
    if (!mounted) return;
    setState(() {
      _mode = status.mode;
      _packDownloaded = status.packDownloaded;
    });
  }

  Future<void> _selectMode(LocalAiEngineMode mode) async {
    await widget.vlmService.setMode(mode);
    if (!mounted) return;
    setState(() => _mode = mode);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  l10n.settingsAiEngineTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(l10n.settingsAiEngineFast),
                selected: _mode == LocalAiEngineMode.fastTwoStage,
                onSelected: (_) => _selectMode(LocalAiEngineMode.fastTwoStage),
              ),
              ChoiceChip(
                label: Text(l10n.settingsAiEngineVlm),
                selected: _mode == LocalAiEngineMode.deepLocalVlm,
                onSelected: (_) => _selectMode(LocalAiEngineMode.deepLocalVlm),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _mode == LocalAiEngineMode.fastTwoStage
                ? l10n.settingsAiEngineFastNote
                : '${l10n.settingsAiEngineVlmNote}${_packDownloaded ? '' : ' (~${LocalVlmService.estimatedPackSizeMb} MB)'}',
            style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
          ),
        ],
      ),
    );
  }
}

class _SettingsGroupCard extends StatelessWidget {
  const _SettingsGroupCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    return Material(
      color: tokens.surfacePrimary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}
