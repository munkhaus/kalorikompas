import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/data/local_diary_repository.dart';
import 'core/services/food_catalog_loader.dart';
import 'core/state/app_state_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/home/screens/app_shell_screen.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FoodCatalogLoader.ensureLoaded();
  final prefs = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [
        localDiaryRepositoryProvider.overrideWithValue(
          LocalDiaryRepository(prefs),
        ),
      ],
      child: const KaloriKompasApp(),
    ),
  );
}

class KaloriKompasApp extends ConsumerWidget {
  const KaloriKompasApp({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appStateProvider);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (ctx) => AppLocalizations.of(ctx)?.appTitle ?? 'KaloriKompas',
      locale: Locale(state.localeCode),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: state.themeMode,
      theme: KaloriKompasTheme.light(),
      darkTheme: KaloriKompasTheme.dark(),
      home: AppShellScreen(initialTab: initialTab),
    );
  }
}
