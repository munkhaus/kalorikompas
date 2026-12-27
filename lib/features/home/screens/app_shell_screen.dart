import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/nutrition_models.dart';
import '../../../core/state/app_state_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../calendar/screens/calendar_screen.dart';
import '../../onboarding/screens/onboarding_screen.dart';
import '../../scanner/screens/scanner_screen.dart';
import '../../settings/screens/settings_screen.dart';
import '../../stats/screens/stats_screen.dart';
import '../../today/screens/today_screen.dart';

/// Root navigation shell switching between Onboarding (first run) and the
/// 5 calm root destinations: Today, Scan food, Calendar, Statistics, Settings.
class AppShellScreen extends ConsumerStatefulWidget {
  const AppShellScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<AppShellScreen> createState() => _AppShellScreenState();
}

class _AppShellScreenState extends ConsumerState<AppShellScreen> {
  late int _tabIndex;
  ScannerMode _scannerMode = ScannerMode.ai;
  MealSlot? _preferredSlot;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab;
  }

  void _openScanner({
    ScannerMode mode = ScannerMode.ai,
    MealSlot? slot,
  }) {
    setState(() {
      _scannerMode = mode;
      _preferredSlot = slot;
      _tabIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStateProvider);
    if (!state.profile.onboardingCompleted) {
      return const OnboardingScreen();
    }

    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          TodayScreen(
            onOpenScanner: (slot) =>
                _openScanner(mode: ScannerMode.ai, slot: slot),
            onOpenLibrarySearch: (slot) =>
                _openScanner(mode: ScannerMode.library, slot: slot),
          ),
          ScannerScreen(
            initialMode: _scannerMode,
            preferredSlot: _preferredSlot,
            onMealLogged: () => setState(() => _tabIndex = 0),
          ),
          CalendarScreen(
            onAddForSelectedDate: () => _openScanner(mode: ScannerMode.ai),
          ),
          const StatsScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) {
          HapticFeedback.selectionClick();
          setState(() => _tabIndex = idx);
        },
        destinations: [
          NavigationDestination(
            icon: Semantics(
              identifier: 'nav_today',
              child: const Icon(Icons.today_outlined),
            ),
            selectedIcon: const Icon(Icons.today_rounded),
            label: l10n.navToday,
          ),
          NavigationDestination(
            icon: Semantics(
              identifier: 'nav_scan',
              child: const Icon(Icons.center_focus_weak_rounded),
            ),
            selectedIcon: const Icon(Icons.center_focus_strong_rounded),
            label: l10n.navScan,
          ),
          NavigationDestination(
            icon: Semantics(
              identifier: 'nav_calendar',
              child: const Icon(Icons.calendar_month_outlined),
            ),
            selectedIcon: const Icon(Icons.calendar_month_rounded),
            label: l10n.navCalendar,
          ),
          NavigationDestination(
            icon: Semantics(
              identifier: 'nav_stats',
              child: const Icon(Icons.insights_outlined),
            ),
            selectedIcon: const Icon(Icons.insights_rounded),
            label: l10n.navStats,
          ),
          NavigationDestination(
            icon: Semantics(
              identifier: 'nav_settings',
              child: const Icon(Icons.tune_outlined),
            ),
            selectedIcon: const Icon(Icons.tune_rounded),
            label: l10n.navSettings,
          ),
        ],
      ),
    );
  }
}
