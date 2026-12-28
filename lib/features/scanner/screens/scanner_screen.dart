import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/clip_food_index.dart';
import '../../../core/domain/local_food_ai_engine.dart';
import '../../../core/domain/local_food_library.dart';
import '../../../core/domain/nutrition_models.dart';
import '../../../core/services/local_food_ai_service.dart';
import '../../../core/state/app_state_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/nutrition_formatters.dart';
import '../widgets/barcode_scanner_view.dart';
import '../widgets/scan_result_card.dart';
import '../widgets/scanner_library_view.dart';

enum ScannerMode { ai, barcode, ocr, library }

/// Flagship 100% on-device Local AI Food Scanner with:
/// - Two-Stage NanoDet-Plus + Apple MobileCLIP2-S0 (KKCL v3) multi-item & single-item AI
/// - Live EAN-13 / UPC barcode camera scanner + Open Food Facts offline-first lookup
/// - Interactive clarifying Q&A + live gram slider (`10 g – 800 g`)
/// - Offline nutrition-label OCR & searchable 1,500+ DTU Frida 5.5 food library
class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({
    super.key,
    this.initialMode = ScannerMode.ai,
    this.preferredSlot,
    required this.onMealLogged,
  });

  final ScannerMode initialMode;
  final MealSlot? preferredSlot;
  final VoidCallback onMealLogged;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  late ScannerMode _mode;
  late MealSlot _selectedSlot;
  FoodScanEstimate? _activeEstimate;
  Uint8List? _capturedPhotoBytes;
  Offset? _focusedPoint;
  bool _rememberLocally = true;
  bool _isAnalyzing = false;
  bool _isFocusing = false;

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _ocrController = TextEditingController();
  ParsedNutritionLabel? _parsedOcr;
  String? _ocrError;
  double _ocrGrams = 100.0;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _selectedSlot = widget.preferredSlot ?? _defaultSlotForTimeOfDay();
  }

  @override
  void didUpdateWidget(covariant ScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialMode != oldWidget.initialMode) {
      _mode = widget.initialMode;
    }
    if (widget.preferredSlot != null &&
        widget.preferredSlot != oldWidget.preferredSlot) {
      _selectedSlot = widget.preferredSlot!;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _ocrController.dispose();
    super.dispose();
  }

  MealSlot _defaultSlotForTimeOfDay() {
    final hour = DateTime.now().hour;
    if (hour < 10) return MealSlot.breakfast;
    if (hour < 15) return MealSlot.lunch;
    if (hour < 21) return MealSlot.dinner;
    return MealSlot.snack;
  }

  Future<void> _captureImage(ImageSource source) async {
    setState(() {
      _isAnalyzing = true;
      _focusedPoint = null;
    });
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) {
        if (mounted) setState(() => _isAnalyzing = false);
        return;
      }
      final bytes = await picked.readAsBytes();
      final estimate = await ref
          .read(localFoodAiServiceProvider)
          .analyzeImageBytes(bytes, mealSlot: _selectedSlot);
      if (mounted) {
        setState(() {
          _capturedPhotoBytes = bytes;
          _activeEstimate = estimate;
          _focusedPoint = null;
          _isAnalyzing = false;
        });
      }
    } on Object {
      if (mounted) {
        setState(() => _isAnalyzing = false);
      }
    }
  }

  Future<void> _handleFocusPhotoPoint(double normX, double normY) async {
    final bytes = _capturedPhotoBytes;
    final current = _activeEstimate;
    if (bytes == null || current == null || _isFocusing) return;
    setState(() {
      _isFocusing = true;
      _focusedPoint = Offset(normX, normY);
    });
    try {
      final focused = await ref
          .read(localFoodAiServiceProvider)
          .analyzeFocusedPoint(
            bytes,
            normX: normX,
            normY: normY,
            previous: current,
          );
      if (mounted) {
        setState(() {
          _activeEstimate = focused;
          _isFocusing = false;
        });
      }
    } on Object {
      if (mounted) setState(() => _isFocusing = false);
    }
  }

  void _runSamplePlate(SamplePlatePreset preset) {
    HapticFeedback.lightImpact();
    final estimate =
        ref.read(localFoodAiServiceProvider).analyzeSamplePlate(preset);
    setState(() {
      _capturedPhotoBytes = null;
      _focusedPoint = null;
      _activeEstimate = estimate;
      _mode = ScannerMode.ai;
    });
  }

  Future<void> _logActiveEstimate() async {
    final est = _activeEstimate;
    if (est == null) return;
    final state = ref.read(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final l10n = AppLocalizations.of(context)!;

    final entry = MealLogEntry(
      id: 'meal_${DateTime.now().microsecondsSinceEpoch}',
      date: state.selectedDate,
      slot: _selectedSlot,
      foodId: est.selectedFood.id,
      titleDa: est.selectedFood.nameDa,
      titleEn: est.selectedFood.nameEn,
      grams: est.estimatedGrams,
      macros: est.estimatedMacros,
      loggedAtUtc: DateTime.now().toUtc(),
      source: est.answers.isNotEmpty
          ? MealLogSource.aiScanGuided
          : MealLogSource.aiScan,
      aiConfidence: est.topSimilarity,
      uncertaintyKcalHalfWidth: est.uncertaintyHalfWidthKcal,
    );

    await controller.addMeal(entry);
    if (_rememberLocally && est.queryEmbedding.isNotEmpty) {
      await controller.rememberMealLocally(
        food: est.selectedFood,
        queryEmbedding: est.queryEmbedding,
        grams: est.estimatedGrams,
        macros: est.estimatedMacros,
      );
    }

    if (!mounted) return;
    setState(() => _activeEstimate = null);
    NutritionFormatters.showUndoSnackBar(
      context,
      message: '${l10n.mealLoggedUndo}: ${entry.localizedTitle(state.localeCode)}',
      undoLabel: l10n.undoAction,
      onUndo: () => controller.deleteMeal(entry.id),
    );
    widget.onMealLogged();
  }

  Future<void> _logPlateItems(List<DetectedPlateItem> items) async {
    if (items.isEmpty) return;
    final state = ref.read(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final l10n = AppLocalizations.of(context)!;
    final loggedIds = <String>[];

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final id = 'meal_${DateTime.now().microsecondsSinceEpoch}_$i';
      final entry = MealLogEntry(
        id: id,
        date: state.selectedDate,
        slot: _selectedSlot,
        foodId: item.food.id,
        titleDa: item.food.nameDa,
        titleEn: item.food.nameEn,
        grams: item.grams,
        macros: item.macros,
        loggedAtUtc: DateTime.now().toUtc(),
        source: MealLogSource.aiScan,
        aiConfidence: item.confidence,
      );
      await controller.addMeal(entry);
      loggedIds.add(id);
    }

    if (!mounted) return;
    setState(() => _activeEstimate = null);
    NutritionFormatters.showUndoSnackBar(
      context,
      message: '${l10n.mealLoggedUndo}: ${items.length} varer',
      undoLabel: l10n.undoAction,
      onUndo: () async {
        for (final id in loggedIds) {
          await controller.deleteMeal(id);
        }
      },
    );
    widget.onMealLogged();
  }

  Future<void> _logBarcodeFood(
    FoodItem item,
    double grams, {
    String? brand,
  }) async {
    final state = ref.read(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final l10n = AppLocalizations.of(context)!;
    final macros = item.macrosForGrams(grams);
    final suffix = (brand != null && brand.isNotEmpty) ? ' ($brand)' : '';

    final entry = MealLogEntry(
      id: 'meal_${DateTime.now().microsecondsSinceEpoch}',
      date: state.selectedDate,
      slot: _selectedSlot,
      foodId: item.id,
      titleDa: '${item.nameDa}$suffix',
      titleEn: '${item.nameEn}$suffix',
      grams: grams,
      macros: macros,
      loggedAtUtc: DateTime.now().toUtc(),
      source: MealLogSource.barcode,
    );

    await controller.addMeal(entry);
    if (!mounted) return;
    NutritionFormatters.showUndoSnackBar(
      context,
      message: '${l10n.mealLoggedUndo}: ${entry.localizedTitle(state.localeCode)}',
      undoLabel: l10n.undoAction,
      onUndo: () => controller.deleteMeal(entry.id),
    );
    widget.onMealLogged();
  }

  Future<void> _logFoodFromLibrary(FoodItem item) async {
    final state = ref.read(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final l10n = AppLocalizations.of(context)!;
    final macros = item.macrosForGrams(item.defaultPortionG);

    final entry = MealLogEntry(
      id: 'meal_${DateTime.now().microsecondsSinceEpoch}',
      date: state.selectedDate,
      slot: _selectedSlot,
      foodId: item.id,
      titleDa: item.nameDa,
      titleEn: item.nameEn,
      grams: item.defaultPortionG,
      macros: macros,
      loggedAtUtc: DateTime.now().toUtc(),
      source: MealLogSource.librarySearch,
    );

    await controller.addMeal(entry);
    if (!mounted) return;
    NutritionFormatters.showUndoSnackBar(
      context,
      message: '${l10n.mealLoggedUndo}: ${item.localizedName(state.localeCode)}',
      undoLabel: l10n.undoAction,
      onUndo: () => controller.deleteMeal(entry.id),
    );
    widget.onMealLogged();
  }

  Future<void> _logParsedOcr() async {
    final parsed = _parsedOcr;
    if (parsed == null) return;
    final state = ref.read(appStateProvider);
    final controller = ref.read(appStateProvider.notifier);
    final l10n = AppLocalizations.of(context)!;
    final macros = parsed.per100g.scaled(_ocrGrams / 100.0);

    final entry = MealLogEntry(
      id: 'meal_${DateTime.now().microsecondsSinceEpoch}',
      date: state.selectedDate,
      slot: _selectedSlot,
      foodId: 'ocr_label',
      titleDa: 'Scannet vare (næringstabel)',
      titleEn: 'Scanned item (nutrition label)',
      grams: _ocrGrams,
      macros: macros,
      loggedAtUtc: DateTime.now().toUtc(),
      source: MealLogSource.ocrLabel,
    );

    await controller.addMeal(entry);
    if (!mounted) return;
    setState(() => _parsedOcr = null);
    NutritionFormatters.showUndoSnackBar(
      context,
      message: '${l10n.mealLoggedUndo}: ${entry.localizedTitle(state.localeCode)}',
      undoLabel: l10n.undoAction,
      onUndo: () => controller.deleteMeal(entry.id),
    );
    widget.onMealLogged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(appStateProvider);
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
                l10n.scanScreenTitle,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),

              // 4-mode selector (AI / Barcode / Nutrition label OCR / Library)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Semantics(
                    identifier: 'scan_mode_ai',
                    button: true,
                    child: ChoiceChip(
                      label: Text(l10n.scanModeAi),
                      selected: _mode == ScannerMode.ai,
                      onSelected: (_) => setState(() => _mode = ScannerMode.ai),
                    ),
                  ),
                  Semantics(
                    identifier: 'scan_mode_barcode',
                    button: true,
                    child: ChoiceChip(
                      label: Text(l10n.scanModeBarcode),
                      selected: _mode == ScannerMode.barcode,
                      onSelected: (_) =>
                          setState(() => _mode = ScannerMode.barcode),
                    ),
                  ),
                  Semantics(
                    identifier: 'scan_mode_ocr',
                    button: true,
                    child: ChoiceChip(
                      label: Text(l10n.scanModeOcr),
                      selected: _mode == ScannerMode.ocr,
                      onSelected: (_) => setState(() => _mode = ScannerMode.ocr),
                    ),
                  ),
                  Semantics(
                    identifier: 'scan_mode_library',
                    button: true,
                    child: ChoiceChip(
                      label: Text(l10n.scanModeLibrary),
                      selected: _mode == ScannerMode.library,
                      onSelected: (_) =>
                          setState(() => _mode = ScannerMode.library),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Meal slot selector
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: MealSlot.values.map((slot) {
                  return ChoiceChip(
                    label: Text(NutritionFormatters.slotLabel(l10n, slot)),
                    selected: _selectedSlot == slot,
                    onSelected: (_) => setState(() => _selectedSlot = slot),
                  );
                }).toList(),
              ),

              const SizedBox(height: 16),

              if (_mode == ScannerMode.ai)
                _buildAiSection(context, l10n, state, tokens, scheme)
              else if (_mode == ScannerMode.barcode)
                BarcodeScannerView(
                  service: ref.read(openFoodFactsServiceProvider),
                  localeCode: state.localeCode,
                  useKilojoules: state.useKilojoules,
                  useOunces: state.useOunces,
                  onLogFood: _logBarcodeFood,
                )
              else if (_mode == ScannerMode.ocr)
                _buildOcrSection(context, l10n, state, tokens, scheme)
              else
                _buildLibrarySection(context, l10n, state, tokens, scheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiSection(
    BuildContext context,
    AppLocalizations l10n,
    AppState state,
    AppDesignTokens tokens,
    ColorScheme scheme,
  ) {
    final aiService = ref.read(localFoodAiServiceProvider);
    final est = _activeEstimate;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Capture card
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
              Row(
                children: [
                  Icon(Icons.shield_outlined, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.onboardingPrivacyPill,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Semantics(
                identifier: 'scan_take_photo_btn',
                button: true,
                child: AppPrimaryButton(
                  label: l10n.scanTakePhoto,
                  isLoading: _isAnalyzing,
                  onPressed: () => _captureImage(ImageSource.camera),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: Semantics(
                  identifier: 'scan_pick_gallery_btn',
                  button: true,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _isAnalyzing
                        ? null
                        : () => _captureImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(l10n.scanPickGallery),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Instant offline sample plates to test AI + clarifying questions
        Text(
          l10n.scanDemoTitle,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.scanDemoSubtitle,
          style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _SampleChip(
              id: 'sample_plate_grapes',
              label: l10n.sampleGrapes,
              onTap: () => _runSamplePlate(SamplePlatePreset.grapes),
            ),
            _SampleChip(
              id: 'sample_plate_mandarin',
              label: l10n.sampleMandarin,
              onTap: () => _runSamplePlate(SamplePlatePreset.mandarin),
            ),
            _SampleChip(
              id: 'sample_plate_salad',
              label: l10n.sampleSalad,
              onTap: () => _runSamplePlate(SamplePlatePreset.greenSalad),
            ),
            _SampleChip(
              id: 'sample_plate_pasta',
              label: l10n.samplePasta,
              onTap: () => _runSamplePlate(SamplePlatePreset.pastaBolognese),
            ),
            _SampleChip(
              id: 'sample_plate_oats',
              label: l10n.sampleOats,
              onTap: () => _runSamplePlate(SamplePlatePreset.oatmealBowl),
            ),
            _SampleChip(
              id: 'sample_plate_rye',
              label: l10n.sampleRyeEgg,
              onTap: () => _runSamplePlate(SamplePlatePreset.ryeBreadEgg),
            ),
            _SampleChip(
              id: 'sample_plate_dark',
              label: l10n.sampleDarkBlurry,
              onTap: () => _runSamplePlate(SamplePlatePreset.darkBlurryPlate),
            ),
          ],
        ),

        if (est != null) ...[
          const SizedBox(height: 20),

          if (est.isLikelyNotFood) ...[
            AppDisclaimerBanner(
              icon: Icons.no_food_outlined,
              message: l10n.photoCoachNotFood,
            ),
            const SizedBox(height: 12),
          ],

          if (est.qualityReport.hasWarning) ...[
            AppDisclaimerBanner(
              icon: Icons.wb_incandescent_outlined,
              message: switch (est.qualityReport.issue) {
                PhotoQualityIssue.tooDark => l10n.photoCoachTooDark,
                PhotoQualityIssue.overexposed => l10n.photoCoachOverexposed,
                PhotoQualityIssue.lowContrastOrBlurry => l10n.photoCoachBlurry,
                PhotoQualityIssue.none => '',
              },
            ),
            const SizedBox(height: 12),
          ],

          ScanResultCard(
            estimate: est,
            capturedPhotoBytes: _capturedPhotoBytes,
            localeCode: state.localeCode,
            useKilojoules: state.useKilojoules,
            useOunces: state.useOunces,
            rememberLocally: _rememberLocally,
            focusedPoint: _focusedPoint,
            isFocusing: _isFocusing,
            onTapPhotoPoint: _handleFocusPhotoPoint,
            onRememberChanged: (v) => setState(() => _rememberLocally = v),
            onSelectCandidate: (food) => setState(() {
              _activeEstimate = aiService.engine.selectCandidate(est, food);
            }),
            onApplyAnswer: (qId, optId) => setState(() {
              _activeEstimate = aiService.engine.applyAnswer(
                est,
                questionId: qId,
                optionId: optId,
              );
            }),
            onUpdateGrams: (grams) => setState(() {
              _activeEstimate = aiService.engine.updateGrams(est, grams);
            }),
            onLogSingle: _logActiveEstimate,
            onLogPlateItems: _logPlateItems,
            onSwitchToSearch: () => setState(() => _mode = ScannerMode.library),
          ),
        ],
      ],
    );
  }

  Widget _buildOcrSection(
    BuildContext context,
    AppLocalizations l10n,
    AppState state,
    AppDesignTokens tokens,
    ColorScheme scheme,
  ) {
    return Container(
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
            l10n.ocrTitle,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.ocrSubtitle,
            style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ocrController,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: l10n.ocrInputHint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(48, 44)),
                onPressed: () {
                  _ocrController.text =
                      'Næringsindhold pr. 100 g\nEnergi: 1480 kJ / 354 kcal\nFedt: 6,2 g\nKulhydrat: 58,0 g\nProtein: 13,5 g\nPortion: 60 g';
                  setState(() => _ocrError = null);
                },
                child: Text(l10n.ocrSampleBtn),
              ),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 44)),
                onPressed: () {
                  final parsed = NutritionLabelOcrParser.parse(_ocrController.text);
                  setState(() {
                    _parsedOcr = parsed;
                    if (parsed != null) {
                      _ocrGrams = parsed.servingGrams;
                      _ocrError = null;
                    } else {
                      _ocrError = l10n.ocrParseError;
                    }
                  });
                },
                child: Text(l10n.ocrParseBtn),
              ),
            ],
          ),
          if (_ocrError != null) ...[
            const SizedBox(height: 10),
            Text(
              _ocrError!,
              style: TextStyle(fontSize: 13, color: scheme.error),
            ),
          ],
          if (_parsedOcr != null) ...[
            const Divider(height: 24),
            Text(
              l10n.ocrParsedReady,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${l10n.portionGramsLabel}: ${NutritionFormatters.formatMass(_ocrGrams, useOunces: state.useOunces)} · ${NutritionFormatters.formatEnergy(_parsedOcr!.per100g.scaled(_ocrGrams / 100.0).kcal, useKilojoules: state.useKilojoules)}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                fontFeatures: NutritionFormatters.tabular,
              ),
            ),
            Slider(
              value: _ocrGrams.clamp(10, 500),
              min: 10,
              max: 500,
              divisions: 49,
              onChanged: (v) => setState(() => _ocrGrams = v.roundToDouble()),
            ),
            AppPrimaryButton(
              label: l10n.logMealPrimary,
              onPressed: _logParsedOcr,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLibrarySection(
    BuildContext context,
    AppLocalizations l10n,
    AppState state,
    AppDesignTokens tokens,
    ColorScheme scheme,
  ) {
    return ScannerLibraryView(
      searchController: _searchController,
      localeCode: state.localeCode,
      useKilojoules: state.useKilojoules,
      onQueryChanged: () => setState(() {}),
      onAddFood: _logFoodFromLibrary,
    );
  }
}

class _SampleChip extends StatelessWidget {
  const _SampleChip({
    required this.id,
    required this.label,
    required this.onTap,
  });

  final String id;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: id,
      button: true,
      child: ActionChip(
        label: Text(label),
        onPressed: onTap,
      ),
    );
  }
}
