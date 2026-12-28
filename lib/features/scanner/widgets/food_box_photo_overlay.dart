import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kit_ui/kit_ui.dart';

import '../../../core/domain/food_ensemble_fusion.dart';
import '../../../core/domain/local_food_library.dart';

/// Interactive photo preview preserving true aspect ratio so Stage-1 FoodSeg103
/// & ML Kit bounding boxes align pixel-for-pixel with collision-free food pills.
///
/// Supports 1-tap focus:
/// - Tapping an existing box selects that detected food immediately.
/// - Tapping anywhere else on the photo triggers a fast (~80 ms) focused crop
///   re-classification centered on the exact tapped food item.
class FoodBoxPhotoOverlay extends StatelessWidget {
  const FoodBoxPhotoOverlay({
    super.key,
    required this.photoBytes,
    required this.imageAspectRatio,
    required this.overlayBoxes,
    required this.selectedFoodId,
    required this.localeCode,
    required this.tapHintLabel,
    this.focusedPoint,
    this.isFocusing = false,
    this.onTapBox,
    this.onTapPhotoPoint,
  });

  final Uint8List photoBytes;
  final double imageAspectRatio;
  final List<FoodOverlayItem> overlayBoxes;
  final String selectedFoodId;
  final String localeCode;
  final String tapHintLabel;
  final Offset? focusedPoint;
  final bool isFocusing;
  final ValueChanged<FoodItem>? onTapBox;
  final void Function(double normX, double normY)? onTapPhotoPoint;

  void _handleTap(TapUpDetails details, BoxConstraints constraints) {
    if (isFocusing) return;
    final w = constraints.maxWidth;
    final h = constraints.maxHeight;
    if (w <= 0 || h <= 0) return;

    final nx = (details.localPosition.dx / w).clamp(0.0, 1.0);
    final ny = (details.localPosition.dy / h).clamp(0.0, 1.0);

    // Prefer the smallest enclosing detected box if the user tapped inside one.
    FoodOverlayItem? hit;
    for (final item in overlayBoxes) {
      final b = item.box;
      if (nx >= b.x1 && nx <= b.x2 && ny >= b.y1 && ny <= b.y2) {
        if (hit == null || b.area < hit.box.area) {
          hit = item;
        }
      }
    }

    HapticFeedback.selectionClick();
    if (hit != null && onTapBox != null) {
      onTapBox!(hit.food);
      return;
    }
    onTapPhotoPoint?.call(nx, ny);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppDesignTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final safeRatio = imageAspectRatio.isFinite
        ? imageAspectRatio.clamp(0.65, 2.0)
        : 4.0 / 3.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: safeRatio,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return GestureDetector(
                      key: const Key('food_box_photo_tap_surface'),
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) => _handleTap(details, constraints),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(
                            photoBytes,
                            fit: BoxFit.fill,
                          ),
                          if (overlayBoxes.isNotEmpty || focusedPoint != null)
                            CustomPaint(
                              key: const Key('food_box_overlay_painter'),
                              painter: _FoodBoxOverlayPainter(
                                overlayBoxes: overlayBoxes,
                                selectedFoodId: selectedFoodId,
                                localeCode: localeCode,
                                primaryColor: scheme.primary,
                                focusedPoint: focusedPoint,
                              ),
                            ),
                          if (isFocusing)
                            const ColoredBox(
                              color: Color(0x44000000),
                              child: Center(
                                child: SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              Icons.touch_app_outlined,
              size: 14,
              color: tokens.inkSecondary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                tapHintLabel,
                style: TextStyle(fontSize: 12, color: tokens.inkSecondary),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FoodBoxOverlayPainter extends CustomPainter {
  const _FoodBoxOverlayPainter({
    required this.overlayBoxes,
    required this.selectedFoodId,
    required this.localeCode,
    required this.primaryColor,
    required this.focusedPoint,
  });

  final List<FoodOverlayItem> overlayBoxes;
  final String selectedFoodId;
  final String localeCode;
  final Color primaryColor;
  final Offset? focusedPoint;

  @override
  void paint(Canvas canvas, Size size) {
    final placedPills = <Rect>[];

    for (final item in overlayBoxes.take(4)) {
      final b = item.box;
      final rect = Rect.fromLTWH(
        b.x1 * size.width,
        b.y1 * size.height,
        b.width * size.width,
        b.height * size.height,
      );
      if (rect.width < 14 || rect.height < 14) continue;

      final isSelected = item.food.id == selectedFoodId;
      final strokeColor = isSelected
          ? primaryColor
          : Colors.white.withValues(alpha: 0.92);
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(10));

      if (isSelected) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = primaryColor.withValues(alpha: 0.14)
            ..style = PaintingStyle.fill,
        );
      }
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.4 : 1.7,
      );

      final labelText =
          '${item.food.localizedName(localeCode)} · ${item.confidencePercent}%';
      final tp = TextPainter(
        text: TextSpan(
          text: labelText,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width * 0.58);

      final pillW = tp.width + 12;
      final pillH = tp.height + 6;
      final maxLeft = (size.width - pillW - 3.0).clamp(3.0, size.width);
      final maxTop = (size.height - pillH - 3.0).clamp(3.0, size.height);
      final pillLeft = rect.left.clamp(3.0, maxLeft);

      final candidateTops = <double>[
        if ((rect.top - pillH - 3.0) >= 3.0) rect.top - pillH - 3.0,
        (rect.top + 3.0).clamp(3.0, maxTop),
        (rect.bottom + 3.0).clamp(3.0, maxTop),
        (rect.bottom - pillH - 3.0).clamp(3.0, maxTop),
      ];

      Rect? chosenRect;
      for (final topCand in candidateTops) {
        final cand = Rect.fromLTWH(pillLeft, topCand, pillW, pillH);
        final collides = placedPills.any((p) => p.inflate(2.0).overlaps(cand));
        if (!collides) {
          chosenRect = cand;
          break;
        }
      }
      if (chosenRect == null) continue;

      placedPills.add(chosenRect);
      canvas.drawRRect(
        RRect.fromRectAndRadius(chosenRect, const Radius.circular(7)),
        Paint()
          ..color = isSelected
              ? primaryColor.withValues(alpha: 0.94)
              : const Color(0xD814171D),
      );
      tp.paint(canvas, Offset(chosenRect.left + 6, chosenRect.top + 3));
    }

    if (focusedPoint != null) {
      final center = Offset(
        focusedPoint!.dx * size.width,
        focusedPoint!.dy * size.height,
      );
      canvas.drawCircle(
        center,
        18,
        Paint()
          ..color = primaryColor.withValues(alpha: 0.22)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        center,
        18,
        Paint()
          ..color = primaryColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
      canvas.drawCircle(
        center,
        4,
        Paint()..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FoodBoxOverlayPainter oldDelegate) =>
      oldDelegate.overlayBoxes != overlayBoxes ||
      oldDelegate.selectedFoodId != selectedFoodId ||
      oldDelegate.localeCode != localeCode ||
      oldDelegate.focusedPoint != focusedPoint;
}
