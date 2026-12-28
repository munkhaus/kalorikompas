import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/local_food_library.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/nutrition_formatters.dart';

/// Offline searchable food & barcode library view used inside ScannerScreen.
class ScannerLibraryView extends StatelessWidget {
  const ScannerLibraryView({
    super.key,
    required this.searchController,
    required this.localeCode,
    required this.useKilojoules,
    required this.onQueryChanged,
    required this.onAddFood,
  });

  final TextEditingController searchController;
  final String localeCode;
  final bool useKilojoules;
  final VoidCallback onQueryChanged;
  final void Function(FoodItem item) onAddFood;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    final allResults = LocalFoodLibrary.search(searchController.text);
    final results = allResults.take(60).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          identifier: 'library_search_input',
          textField: true,
          child: TextField(
            controller: searchController,
            onChanged: (_) => onQueryChanged(),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: l10n.librarySearchHint,
              filled: true,
              fillColor: tokens.surfacePrimary,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: tokens.borderHairline),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${LocalFoodLibrary.totalCatalogCount} ${l10n.libraryCatalogCount}',
          style: TextStyle(
            fontSize: 12,
            color: tokens.inkSecondary,
            fontFeatures: NutritionFormatters.tabular,
          ),
        ),
        const SizedBox(height: 10),
        if (results.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.all(16),
            child: Text(
              l10n.libraryNoMatches,
              style: TextStyle(fontSize: 15, color: tokens.inkSecondary),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: tokens.surfacePrimary,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.borderHairline),
            ),
            child: Column(
              children: [
                for (var i = 0; i < results.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: tokens.borderHairline),
                  _LibraryFoodRow(
                    item: results[i],
                    localeCode: localeCode,
                    useKilojoules: useKilojoules,
                    onAdd: () => onAddFood(results[i]),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _LibraryFoodRow extends StatelessWidget {
  const _LibraryFoodRow({
    required this.item,
    required this.localeCode,
    required this.useKilojoules,
    required this.onAdd,
  });

  final FoodItem item;
  final String localeCode;
  final bool useKilojoules;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tokens = AppDesignTokens.of(context);
    final portionMacros = item.macrosForGrams(item.defaultPortionG);
    final energy = NutritionFormatters.formatEnergy(
      portionMacros.kcal,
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
                  item.localizedName(localeCode),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.localizedPortionLabel(localeCode)} · $energy · P ${portionMacros.proteinG.round()}g',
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
            identifier: 'library_add_${item.id}',
            button: true,
            child: IconButton(
              tooltip: l10n.addFoodAction,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () {
                HapticFeedback.lightImpact();
                onAdd();
              },
              icon: Icon(
                Icons.add_circle_outline_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
