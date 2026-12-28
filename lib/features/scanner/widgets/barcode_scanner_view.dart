import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kit_ui/kit_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/domain/local_food_library.dart';
import '../../../core/services/open_food_facts_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/nutrition_formatters.dart';

/// Live EAN-13 / UPC barcode camera scanner + manual barcode lookup backed by
/// offline [LocalFoodLibrary] and [OpenFoodFactsService].
class BarcodeScannerView extends StatefulWidget {
  const BarcodeScannerView({
    super.key,
    required this.service,
    required this.localeCode,
    required this.useKilojoules,
    required this.useOunces,
    required this.onLogFood,
  });

  final OpenFoodFactsService service;
  final String localeCode;
  final bool useKilojoules;
  final bool useOunces;
  final Future<void> Function(FoodItem item, double grams, {String? brand}) onLogFood;

  @override
  State<BarcodeScannerView> createState() => _BarcodeScannerViewState();
}

class _BarcodeScannerViewState extends State<BarcodeScannerView> {
  final TextEditingController _codeController = TextEditingController();
  bool _cameraActive = false;
  bool _isLoading = false;
  String? _lastScannedCode;
  BarcodeLookupResult? _result;
  double _grams = 100.0;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _lookup(String rawCode) async {
    final cleaned = rawCode.trim();
    if (cleaned.isEmpty || _isLoading) return;
    setState(() {
      _isLoading = true;
      _cameraActive = false;
      _lastScannedCode = cleaned;
    });
    final res = await widget.service.lookupBarcode(cleaned);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _result = res;
      _grams = res.item?.defaultPortionG ?? 100.0;
    });
  }

  void _onBarcodeDetected(BarcodeCapture capture) {
    for (final b in capture.barcodes) {
      final raw = b.rawValue?.trim();
      if (raw != null && raw.length >= 8 && raw != _lastScannedCode) {
        HapticFeedback.mediumImpact();
        _codeController.text = raw;
        _lookup(raw);
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final foundItem = _result?.item;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                l10n.barcodeTitle,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.barcodeSubtitle,
                style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
              ),
              const SizedBox(height: 14),
              if (_cameraActive) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: 210,
                    width: double.infinity,
                    child: MobileScanner(
                      onDetect: _onBarcodeDetected,
                      errorBuilder: (ctx, err) => Container(
                        color: tokens.surfaceCanvas,
                        alignment: Alignment.center,
                        padding: const EdgeInsetsDirectional.all(16),
                        child: Text(
                          err.errorDetails?.message ?? l10n.barcodeManualHint,
                          style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Semantics(
                identifier: 'barcode_camera_toggle_btn',
                button: true,
                child: AppPrimaryButton(
                  label: _cameraActive ? l10n.barcodeStopCamera : l10n.barcodeStartCamera,
                  isLoading: _isLoading,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() {
                      _cameraActive = !_cameraActive;
                      if (_cameraActive) _lastScannedCode = null;
                    });
                  },
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      identifier: 'barcode_manual_input',
                      textField: true,
                      child: TextField(
                        controller: _codeController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          hintText: l10n.barcodeManualHint,
                          filled: true,
                          fillColor: tokens.surfaceCanvas,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide(color: tokens.borderHairline),
                          ),
                        ),
                        onSubmitted: _lookup,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Semantics(
                    identifier: 'barcode_lookup_btn',
                    button: true,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _isLoading ? null : () => _lookup(_codeController.text),
                      child: Text(l10n.barcodeLookupBtn),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_result != null && _result!.errorMessage != null) ...[
          const SizedBox(height: 12),
          AppDisclaimerBanner(
            icon: Icons.qr_code_scanner_rounded,
            message: _result!.errorMessage!,
          ),
        ],
        if (foundItem != null) ...[
          const SizedBox(height: 16),
          _buildResultCard(context, l10n, tokens, scheme, foundItem),
        ],
      ],
    );
  }

  Widget _buildResultCard(
    BuildContext context,
    AppLocalizations l10n,
    AppDesignTokens tokens,
    ColorScheme scheme,
    FoodItem item,
  ) {
    final macros = item.macrosForGrams(_grams);
    final sourceLabel = _result!.fromOfflineCache
        ? l10n.barcodeOfflineBadge
        : l10n.barcodeOnlineBadge;

    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.all(18),
      decoration: BoxDecoration(
        color: tokens.surfacePrimary,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.primary, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Icon(Icons.qr_code_2_rounded, size: 18, color: scheme.primary),
              Text(
                '$sourceLabel · ${_result!.barcode}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                  fontFeatures: NutritionFormatters.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.localizedName(widget.localeCode),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          if (_result!.brand != null && _result!.brand!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              _result!.brand!,
              style: TextStyle(fontSize: 13, color: tokens.inkSecondary),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            NutritionFormatters.formatEnergy(
              macros.kcal,
              useKilojoules: widget.useKilojoules,
            ),
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
              fontFeatures: NutritionFormatters.tabular,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              Text(
                '${l10n.macroProtein}: ${macros.proteinG.round()} g',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: NutritionFormatters.tabular,
                ),
              ),
              Text(
                '${l10n.macroCarbs}: ${macros.carbsG.round()} g',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: NutritionFormatters.tabular,
                ),
              ),
              Text(
                '${l10n.macroFat}: ${macros.fatG.round()} g',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: NutritionFormatters.tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${l10n.gramSliderLabel}: ${NutritionFormatters.formatMass(_grams, useOunces: widget.useOunces)}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFeatures: NutritionFormatters.tabular,
            ),
          ),
          Slider(
            value: _grams.clamp(10.0, 800.0),
            min: 10.0,
            max: 800.0,
            divisions: 158,
            onChanged: (v) => setState(() => _grams = (v / 5).round() * 5.0),
          ),
          const SizedBox(height: 8),
          Semantics(
            identifier: 'barcode_log_meal_cta',
            button: true,
            child: AppPrimaryButton(
              label: l10n.logMealPrimary,
              onPressed: () async {
                await widget.onLogFood(item, _grams, brand: _result!.brand);
                if (mounted) {
                  setState(() {
                    _result = null;
                    _codeController.clear();
                  });
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
