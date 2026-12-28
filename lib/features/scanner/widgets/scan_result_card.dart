import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/clip_food_index.dart';
import '../../../core/domain/local_food_ai_engine.dart';
import '../../../core/domain/local_food_library.dart';
import '../../../core/domain/nutrition_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/nutrition_formatters.dart';
import 'food_box_photo_overlay.dart';

/// Displays an active Local AI [FoodScanEstimate] with:
/// - Interactive Rydde-style [FoodBoxPhotoOverlay] (bounding boxes + tap-to-focus)
/// - Active 3-Engine badge (`FoodSeg103 + ML Kit + MobileCLIP2-S2`) + inference ms
/// - Live portion gram slider (`10 g – 800 g`)
/// - Multi-item plate breakdown + `+ Tilføj tilbehør` catalog picker
/// - Top-3 visual candidates & tailored clarifying Q&A
class ScanResultCard extends StatefulWidget {
  const ScanResultCard({
    super.key,
    required this.estimate,
    required this.capturedPhotoBytes,
    required this.localeCode,
    required this.useKilojoules,
    required this.useOunces,
    required this.rememberLocally,
    required this.onRememberChanged,
    required this.onSelectCandidate,
    required this.onApplyAnswer,
    required this.onUpdateGrams,
    required this.onLogSingle,
    required this.onLogPlateItems,
    required this.onSwitchToSearch,
    this.focusedPoint,
    this.isFocusing = false,
    this.onTapPhotoPoint,
  });

  final FoodScanEstimate estimate;
  final Uint8List? capturedPhotoBytes;
  final String localeCode;
  final bool useKilojoules;
  final bool useOunces;
  final bool rememberLocally;
  final ValueChanged<bool> onRememberChanged;
  final ValueChanged<FoodItem> onSelectCandidate;
  final void Function(String questionId, String optionId) onApplyAnswer;
  final ValueChanged<double> onUpdateGrams;
  final VoidCallback onLogSingle;
  final ValueChanged<List<DetectedPlateItem>> onLogPlateItems;
  final VoidCallback onSwitchToSearch;
  final Offset? focusedPoint;
  final bool isFocusing;
  final void Function(double normX, double normY)? onTapPhotoPoint;

  @override
  State<ScanResultCard> createState() => _ScanResultCardState();
}

class _ScanResultCardState extends State<ScanResultCard> {
  late List<DetectedPlateItem> _plateItems;

  @override
  void initState() {
    super.initState();
    _plateItems = List<DetectedPlateItem>.from(widget.estimate.detectedPlateItems);
  }

  @override
  void didUpdateWidget(covariant ScanResultCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.estimate.selectedFood.id != widget.estimate.selectedFood.id &&
        widget.estimate.detectedPlateItems != oldWidget.estimate.detectedPlateItems) {
      _plateItems = List<DetectedPlateItem>.from(widget.estimate.detectedPlateItems);
    }
  }

  Future<void> _openAddSideSheet() async {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    var query = '';
    final picked = await showModalBottomSheet<FoodItem>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final matches = LocalFoodLibrary.search(query).take(35).toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  20,
                  16,
                  20,
                  MediaQuery.of(ctx).viewInsets.bottom + 20,
                ),
                child: SizedBox(
                  height: 440,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.addSideItemAction,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        autofocus: false,
                        onChanged: (v) => setSheetState(() => query = v),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: l10n.librarySearchHint,
                          filled: true,
                          fillColor: tokens.surfacePrimary,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.separated(
                          itemCount: matches.length,
                          separatorBuilder: (_, __) =>
                              Divider(height: 1, color: tokens.borderHairline),
                          itemBuilder: (ctx, idx) {
                            final item = matches[idx];
                            final m = item.macrosForGrams(item.defaultPortionG);
                            return ListTile(
                              title: Text(
                                item.localizedName(widget.localeCode),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${item.localizedPortionLabel(widget.localeCode)} · ${NutritionFormatters.formatEnergy(m.kcal, useKilojoules: widget.useKilojoules)}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontFeatures: NutritionFormatters.tabular,
                                ),
                              ),
                              trailing: const Icon(Icons.add_circle_outline_rounded),
                              onTap: () => Navigator.of(ctx).pop(item),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (picked == null || !mounted) return;
    setState(() {
      if (_plateItems.isEmpty) {
        _plateItems.add(
          DetectedPlateItem(
            food: widget.estimate.selectedFood,
            grams: widget.estimate.estimatedGrams,
            confidence: widget.estimate.topSimilarity,
            selected: true,
          ),
        );
      }
      _plateItems.add(
        DetectedPlateItem(
          food: picked,
          grams: picked.defaultPortionG,
          confidence: 1.0,
          selected: true,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final est = widget.estimate;
    final hasMultiPlate = _plateItems.length >= 2;
    final activePlateItems = _plateItems.where((i) => i.selected).toList();

    NutritionMacros plateTotal = const NutritionMacros(
      kcal: 0,
      proteinG: 0,
      carbsG: 0,
      fatG: 0,
    );
    if (hasMultiPlate) {
      for (final p in activePlateItems) {
        plateTotal = plateTotal + p.macros;
      }
    }

    return Material(
      color: tokens.surfacePrimary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: est.confidenceTier == ConfidenceTier.high
              ? scheme.primary
              : (isDark
                  ? KaloriKompasTheme.warmAmberDark
                  : KaloriKompasTheme.warmAmberLight),
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.capturedPhotoBytes != null) ...[
              FoodBoxPhotoOverlay(
                photoBytes: widget.capturedPhotoBytes!,
                imageAspectRatio: est.imageAspectRatio,
                overlayBoxes: est.overlayBoxes,
                selectedFoodId: est.selectedFood.id,
                localeCode: widget.localeCode,
                tapHintLabel: l10n.photoTapToFocusHint,
                focusedPoint: widget.focusedPoint,
                isFocusing: widget.isFocusing,
                onTapBox: widget.onSelectCandidate,
                onTapPhotoPoint: widget.onTapPhotoPoint,
              ),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  est.confidenceTier == ConfidenceTier.high
                      ? Icons.verified_outlined
                      : Icons.help_outline_rounded,
                  size: 18,
                  color: est.confidenceTier == ConfidenceTier.high
                      ? scheme.primary
                      : (isDark
                          ? KaloriKompasTheme.warmAmberDark
                          : KaloriKompasTheme.warmAmberLight),
                ),
                Text(
                  switch (est.confidenceTier) {
                    ConfidenceTier.high => l10n.confidenceHigh,
                    ConfidenceTier.medium => l10n.confidenceMedium,
                    ConfidenceTier.low => l10n.confidenceLow,
                  },
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (est.activeEngineLabel.isNotEmpty)
                  Text(
                    est.inferenceMs > 0
                        ? '· ${est.activeEngineLabel} · ${est.inferenceMs} ms'
                        : '· ${est.activeEngineLabel}',
                    style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
                  ),
              ],
            ),
            if (est.matchedFromPersonalMemory) ...[
              const SizedBox(height: 6),
              Text(
                l10n.memoryMatchBadge,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ],
            if (est.rawNeuralSummary.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${l10n.neuralDetectedPrefix}: ${est.rawNeuralSummary}',
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              est.selectedFood.localizedName(widget.localeCode),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '${l10n.localAiEstimateBadge} · ${NutritionFormatters.formatMass(est.estimatedGrams, useOunces: widget.useOunces)}',
              style: TextStyle(
                fontSize: 13,
                color: tokens.inkSecondary,
                fontFeatures: NutritionFormatters.tabular,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  NutritionFormatters.formatEnergy(
                    hasMultiPlate ? plateTotal.kcal : est.estimatedMacros.kcal,
                    useKilojoules: widget.useKilojoules,
                  ),
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                    fontFeatures: NutritionFormatters.tabular,
                  ),
                ),
                if (!hasMultiPlate)
                  Text(
                    '(${NutritionFormatters.formatEnergyNumber(est.minKcalRange.toDouble(), useKilojoules: widget.useKilojoules)}–${NutritionFormatters.formatEnergy(est.maxKcalRange.toDouble(), useKilojoules: widget.useKilojoules)} · ±${est.uncertaintyPercent}%)',
                    style: TextStyle(
                      fontSize: 13,
                      color: tokens.inkSecondary,
                      fontFeatures: NutritionFormatters.tabular,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Text(
                  '${l10n.macroProtein}: ${(hasMultiPlate ? plateTotal.proteinG : est.estimatedMacros.proteinG).round()} g',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: NutritionFormatters.tabular,
                  ),
                ),
                Text(
                  '${l10n.macroCarbs}: ${(hasMultiPlate ? plateTotal.carbsG : est.estimatedMacros.carbsG).round()} g',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: NutritionFormatters.tabular,
                  ),
                ),
                Text(
                  '${l10n.macroFat}: ${(hasMultiPlate ? plateTotal.fatG : est.estimatedMacros.fatG).round()} g',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures: NutritionFormatters.tabular,
                  ),
                ),
              ],
            ),

            // Live portion gram slider (single-item mode)
            if (!hasMultiPlate) ...[
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    l10n.gramSliderLabel,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    NutritionFormatters.formatMass(
                      est.estimatedGrams,
                      useOunces: widget.useOunces,
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                      fontFeatures: NutritionFormatters.tabular,
                    ),
                  ),
                ],
              ),
              Slider(
                value: est.estimatedGrams.clamp(10.0, 800.0),
                min: 10.0,
                max: 800.0,
                divisions: 158,
                onChanged: (v) => widget.onUpdateGrams((v / 5).round() * 5.0),
              ),
            ],

            // Multi-item plate breakdown (auto-populated by Stage-1 NanoDet or user sides)
            if (hasMultiPlate) ...[
              const Divider(height: 24),
              Text(
                l10n.plateItemsTitle,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                l10n.plateItemsSubtitle,
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _plateItems.length; i++) ...[
                _buildPlateItemRow(context, i, tokens, scheme),
              ],
            ],

            // Add side item button (always available for multi-item meals)
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 44),
                  shape: const StadiumBorder(),
                ),
                onPressed: _openAddSideSheet,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(l10n.addSideItemAction),
              ),
            ),

            // Candidate disambiguation when multiple foods are plausible
            if (est.candidates.length > 1) ...[
              const Divider(height: 24),
              Text(
                l10n.candidatesTitle,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: est.candidates.map((cand) {
                  final isSelected = cand.food.id == est.selectedFood.id;
                  return ChoiceChip(
                    label: Text(
                      '${cand.food.localizedName(widget.localeCode)} (${cand.confidencePercent}%)',
                    ),
                    selected: isSelected,
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      widget.onSelectCandidate(cand.food);
                    },
                  );
                }).toList(),
              ),
            ],

            // Guided Clarifying Questions (live-updating kcal & narrowing uncertainty)
            if (est.questions.isNotEmpty) ...[
              const Divider(height: 24),
              Text(
                l10n.clarifyingTitle,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                l10n.clarifyingSubtitle,
                style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 12),
              for (final q in est.questions) ...[
                Text(
                  q.localizedPrompt(widget.localeCode),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  q.localizedWhy(widget.localeCode),
                  style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: q.options.map((opt) {
                    final chosen = est.answers[q.id] == opt.id;
                    return Semantics(
                      identifier: 'qa_${q.id}_${opt.id}',
                      button: true,
                      selected: chosen,
                      child: ChoiceChip(
                        label: Text(
                          '${opt.localizedLabel(widget.localeCode)} · ${opt.localizedHint(widget.localeCode)}',
                        ),
                        selected: chosen,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          widget.onApplyAnswer(q.id, opt.id);
                        },
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
              ],
            ],

            // Local memory toggle
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                l10n.rememberMealToggle,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                l10n.rememberMealSubtitle,
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
              value: widget.rememberLocally,
              onChanged: widget.onRememberChanged,
            ),

            const SizedBox(height: 12),
            Semantics(
              identifier: 'scan_log_meal_cta',
              button: true,
              child: AppPrimaryButton(
                label: hasMultiPlate
                    ? '${l10n.logAllPlateItems} (${activePlateItems.length})'
                    : l10n.logMealPrimary,
                onPressed: hasMultiPlate
                    ? (activePlateItems.isEmpty
                        ? null
                        : () => widget.onLogPlateItems(activePlateItems))
                    : widget.onLogSingle,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
                onPressed: widget.onSwitchToSearch,
                child: Text(l10n.switchToSearch),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlateItemRow(
    BuildContext context,
    int index,
    AppDesignTokens tokens,
    ColorScheme scheme,
  ) {
    final item = _plateItems[index];
    final m = item.macros;
    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 8),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 12, 6),
      decoration: BoxDecoration(
        color: tokens.surfaceCanvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.borderHairline),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Checkbox(
                value: item.selected,
                onChanged: (v) {
                  setState(() {
                    _plateItems[index] = item.copyWith(selected: v ?? true);
                  });
                },
              ),
              Expanded(
                child: Text(
                  item.food.localizedName(widget.localeCode),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                NutritionFormatters.formatEnergy(
                  m.kcal,
                  useKilojoules: widget.useKilojoules,
                ),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                  fontFeatures: NutritionFormatters.tabular,
                ),
              ),
            ],
          ),
          Row(
            children: [
              const SizedBox(width: 12),
              Text(
                NutritionFormatters.formatMass(
                  item.grams,
                  useOunces: widget.useOunces,
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: tokens.inkSecondary,
                  fontFeatures: NutritionFormatters.tabular,
                ),
              ),
              Expanded(
                child: Slider(
                  value: item.grams.clamp(10.0, 600.0),
                  min: 10.0,
                  max: 600.0,
                  divisions: 118,
                  onChanged: (v) {
                    setState(() {
                      _plateItems[index] =
                          item.copyWith(grams: (v / 5).round() * 5.0);
                    });
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
