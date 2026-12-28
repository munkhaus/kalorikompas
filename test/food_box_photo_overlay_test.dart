import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kalorikompas/core/domain/food_ensemble_fusion.dart';
import 'package:kalorikompas/core/domain/local_food_library.dart';
import 'package:kalorikompas/core/theme/app_theme.dart';
import 'package:kalorikompas/features/scanner/widgets/food_box_photo_overlay.dart';

void main() {
  late Uint8List samplePng;

  setUpAll(() {
    final canvas = img.Image(width: 80, height: 60);
    img.fill(canvas, color: img.ColorRgb8(210, 195, 170));
    samplePng = Uint8List.fromList(img.encodePng(canvas));
  });

  testWidgets('tapping inside a detected box selects that food; tapping outside focuses point',
      (tester) async {
    final grapes = LocalFoodLibrary.findById('vindruer')!;
    final mandarin = LocalFoodLibrary.findById('mandarin')!;

    FoodItem? tappedBoxFood;
    Offset? tappedPoint;

    await tester.pumpWidget(
      MaterialApp(
        theme: KaloriKompasTheme.light(),
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: Scaffold(
            body: SizedBox(
              width: 340,
              child: FoodBoxPhotoOverlay(
                photoBytes: samplePng,
                imageAspectRatio: 4 / 3,
                overlayBoxes: [
                  FoodOverlayItem(
                    box: const DetectedFoodBox(
                      x1: 0.05,
                      y1: 0.05,
                      x2: 0.45,
                      y2: 0.55,
                      score: 0.91,
                      label: 'grape',
                      classId: 41,
                    ),
                    food: grapes,
                    confidence: 0.94,
                  ),
                  FoodOverlayItem(
                    box: const DetectedFoodBox(
                      x1: 0.55,
                      y1: 0.45,
                      x2: 0.95,
                      y2: 0.95,
                      score: 0.85,
                      label: 'orange',
                      classId: 44,
                    ),
                    food: mandarin,
                    confidence: 0.88,
                  ),
                ],
                selectedFoodId: grapes.id,
                localeCode: 'da',
                tapHintLabel: 'Tryk på en madvare på billedet for at fokusere',
                onTapBox: (f) => tappedBoxFood = f,
                onTapPhotoPoint: (nx, ny) => tappedPoint = Offset(nx, ny),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final surface = find.byKey(const Key('food_box_photo_tap_surface'));
    expect(surface, findsOneWidget);
    expect(find.byKey(const Key('food_box_overlay_painter')), findsOneWidget);

    final rect = tester.getRect(surface);
    // Tap inside mandarin box (0.75, 0.70)
    await tester.tapAt(
      Offset(rect.left + rect.width * 0.75, rect.top + rect.height * 0.70),
    );
    await tester.pump();
    expect(tappedBoxFood?.id, 'mandarin');
    expect(tappedPoint, isNull);

    // Tap empty region (0.80, 0.15) -> calls onTapPhotoPoint
    tappedBoxFood = null;
    await tester.tapAt(
      Offset(rect.left + rect.width * 0.80, rect.top + rect.height * 0.15),
    );
    await tester.pump();
    expect(tappedBoxFood, isNull);
    expect(tappedPoint, isNotNull);
    expect(tappedPoint!.dx, closeTo(0.80, 0.06));
    expect(tappedPoint!.dy, closeTo(0.15, 0.06));
  });
}
