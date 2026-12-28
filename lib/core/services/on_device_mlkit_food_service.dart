import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';

import '../domain/food_ensemble_fusion.dart';

typedef MlKitFoodDelegate = Future<
    ({
      List<MlKitSceneLabel> labels,
      List<DetectedFoodBox> boxes,
    })> Function(
  Uint8List imageBytes,
  int imageWidth,
  int imageHeight,
);

/// Fast, warm 100% offline Google ML Kit Image Labeling (400 classes) +
/// Object Detection service (~2–3 MB bundled, zero downloads).
///
/// Unlike cold-loading engines, this service keeps the tiny ML Kit detectors
/// warm across scans (~35–60 ms on Android/iOS) and runs cleanly in parallel
/// with Stage-1 FoodSeg103 without blocking headless Dart/widget tests.
class OnDeviceMlKitFoodService {
  OnDeviceMlKitFoodService({
    MlKitFoodDelegate? delegate,
  }) : _delegate = delegate;

  final MlKitFoodDelegate? _delegate;
  ImageLabeler? _imageLabeler;
  ObjectDetector? _objectDetector;
  bool _unavailable = false;

  bool get canRun =>
      _delegate != null ||
      (!_unavailable && !kIsWeb && (Platform.isAndroid || Platform.isIOS));

  Future<
      ({
        List<MlKitSceneLabel> labels,
        List<DetectedFoodBox> boxes,
      })> analyze({
    required Uint8List imageBytes,
    required int imageWidth,
    required int imageHeight,
  }) async {
    if (imageBytes.isEmpty || imageWidth <= 0 || imageHeight <= 0) {
      return (
        labels: const <MlKitSceneLabel>[],
        boxes: const <DetectedFoodBox>[],
      );
    }
    if (_delegate != null) {
      return _delegate(imageBytes, imageWidth, imageHeight);
    }
    if (!canRun) {
      return (
        labels: const <MlKitSceneLabel>[],
        boxes: const <DetectedFoodBox>[],
      );
    }

    File? tempFile;
    try {
      final stamp = DateTime.now().microsecondsSinceEpoch;
      tempFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}kk_mlkit_$stamp.jpg',
      );
      await tempFile.writeAsBytes(imageBytes, flush: true);

      final inputImage = InputImage.fromFilePath(tempFile.path);
      _imageLabeler ??= ImageLabeler(
        options: ImageLabelerOptions(confidenceThreshold: 0.50),
      );
      _objectDetector ??= ObjectDetector(
        options: ObjectDetectorOptions(
          mode: DetectionMode.single,
          classifyObjects: true,
          multipleObjects: true,
        ),
      );

      final results = await Future.wait<dynamic>([
        _imageLabeler!.processImage(inputImage),
        _objectDetector!.processImage(inputImage),
      ]);

      final rawLabels = results[0] as List<ImageLabel>;
      final rawObjects = results[1] as List<DetectedObject>;

      final labels = rawLabels
          .map(
            (l) => MlKitSceneLabel(
              label: l.label,
              confidence: l.confidence,
            ),
          )
          .toList(growable: false);

      final invW = 1.0 / imageWidth;
      final invH = 1.0 / imageHeight;
      final boxes = <DetectedFoodBox>[];
      for (final obj in rawObjects) {
        final rect = obj.boundingBox;
        final x1 = (rect.left * invW).clamp(0.0, 1.0);
        final y1 = (rect.top * invH).clamp(0.0, 1.0);
        final x2 = (rect.right * invW).clamp(0.0, 1.0);
        final y2 = (rect.bottom * invH).clamp(0.0, 1.0);
        if ((x2 - x1) < 0.06 || (y2 - y1) < 0.06) continue;

        var label = 'object';
        var conf = 0.50;
        if (obj.labels.isNotEmpty) {
          final best = obj.labels.reduce(
            (a, b) => a.confidence >= b.confidence ? a : b,
          );
          label = best.text;
          conf = best.confidence;
        }
        boxes.add(
          DetectedFoodBox(
            x1: x1,
            y1: y1,
            x2: x2,
            y2: y2,
            score: conf,
            label: label,
            source: 'mlkit',
          ),
        );
      }

      return (labels: labels, boxes: boxes);
    } on MissingPluginException {
      _unavailable = true;
      return (
        labels: const <MlKitSceneLabel>[],
        boxes: const <DetectedFoodBox>[],
      );
    } on PlatformException {
      return (
        labels: const <MlKitSceneLabel>[],
        boxes: const <DetectedFoodBox>[],
      );
    } on UnsupportedError {
      _unavailable = true;
      return (
        labels: const <MlKitSceneLabel>[],
        boxes: const <DetectedFoodBox>[],
      );
    } on Object {
      return (
        labels: const <MlKitSceneLabel>[],
        boxes: const <DetectedFoodBox>[],
      );
    } finally {
      if (tempFile != null) {
        try {
          if (tempFile.existsSync()) {
            tempFile.deleteSync();
          }
        } on Object {
          // Best-effort cleanup of temp JPEG.
        }
      }
    }
  }

  Future<void> dispose() async {
    await _imageLabeler?.close();
    await _objectDetector?.close();
    _imageLabeler = null;
    _objectDetector = null;
  }
}
