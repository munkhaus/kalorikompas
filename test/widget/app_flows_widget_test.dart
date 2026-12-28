import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalorikompas/core/data/local_diary_repository.dart';
import 'package:kalorikompas/core/domain/nutrition_models.dart';
import 'package:kalorikompas/core/state/app_state_controller.dart';
import 'package:kalorikompas/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ProviderScope> buildTestApp({bool onboarded = false}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = LocalDiaryRepository(prefs);
    if (onboarded) {
      await repo.saveProfile(
        UserGoalProfile.defaultUnboarded.copyWith(
          onboardingCompleted: true,
          disclaimerAccepted: true,
        ),
      );
    }
    return ProviderScope(
      overrides: [
        localDiaryRepositoryProvider.overrideWithValue(repo),
      ],
      child: const KaloriKompasApp(),
    );
  }

  testWidgets('Full 4-step goal onboarding transitions cleanly to Today diary', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final app = await buildTestApp(onboarded: false);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(find.text('Velkommen til KaloriKompas'), findsOneWidget);

    // Step 0 -> 1 -> 2 -> 3 -> Complete
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Fortsæt'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Din personlige plan'), findsOneWidget);
    await tester.tap(find.text('Start min plan'));
    await tester.pumpAndSettle();

    expect(find.text('I dag'), findsWidgets);
    expect(find.text('Scan mad med lokal AI'), findsOneWidget);
  });

  testWidgets('Local AI scan + clarifying Q&A narrows uncertainty and logs meal with 5s Undo', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final app = await buildTestApp(onboarded: true);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    // Tap primary Scan CTA from Today
    await tester.tap(find.text('Scan mad med lokal AI'));
    await tester.pumpAndSettle();

    // Run offline sample plate (Pasta bolognese)
    final pastaChip = find.text('Pasta bolognese');
    await tester.ensureVisible(pastaChip);
    await tester.tap(pastaChip);
    await tester.pumpAndSettle();

    expect(find.text('Afklarende spørgsmål'), findsOneWidget);
    expect(find.text('Hvor stor er portionen?'), findsOneWidget);

    // Answer clarifying question ("Stor")
    final largeOption = find.textContaining('Stor ·');
    await tester.ensureVisible(largeOption);
    await tester.tap(largeOption);
    await tester.pumpAndSettle();

    // Log meal
    final logBtn = find.text('Log måltid');
    await tester.ensureVisible(logBtn);
    await tester.tap(logBtn);
    await tester.pumpAndSettle();

    // Back on Today with Undo snackbar and logged entry
    expect(find.text('Fortryd'), findsOneWidget);
    expect(find.text('Pasta bolognese'), findsOneWidget);
  });

  testWidgets('Dark blurry sample plate surfaces photo coaching guidance', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final app = await buildTestApp(onboarded: true);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scan mad med lokal AI'));
    await tester.pumpAndSettle();

    final darkChip = find.text('Mørkt / sløret billede');
    await tester.ensureVisible(darkChip);
    await tester.tap(darkChip);
    await tester.pumpAndSettle();

    expect(find.textContaining('Billedet er meget mørkt'), findsOneWidget);
    expect(find.text('Er det en af disse?'), findsOneWidget);
  });
}
