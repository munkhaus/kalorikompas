import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;

/// Normalized bounding box `[0.0 .. 1.0]` detected by Stage-1 [NanoDetFoodDetector].
class DetectedFoodBox {
  const DetectedFoodBox({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.score,
    required this.label,
  });

  final double x1;
  final double y1;
  final double x2;
  final double y2;
  final double score;
  final String label;

  double get width => (x2 - x1).clamp(0.0, 1.0);
  double get height => (y2 - y1).clamp(0.0, 1.0);
  double get area => width * height;
}

/// Stage-1 Apache-2.0 on-device food & dish region detector (`NanoDet-Plus-M-416`, 2.44 MB WFP16).
///
/// Locates bowls, plates/cups, drinks, fruits, sandwiches, pizza, cake, and individual food items
/// on messy dining tables and tablecloths while explicitly ignoring tables, chairs, hands, and laptops.
class NanoDetFoodDetector {
  static const String modelAsset = 'assets/models/nanodet_food_detector_fp16.onnx';
  static const int inputSize = 416;
  static const int _numClasses = 80;
  static const int _regMax = 7;
  static const List<int> _strides = [8, 16, 32, 64];

  // COCO-80 food & food-container class IDs (excludes dining table=60, chair=56, person=0, etc.)
  static const Map<int, String> _foodCocoClasses = {
    39: 'bottle',
    40: 'wine glass',
    41: 'cup',
    45: 'bowl',
    46: 'banana',
    47: 'apple',
    48: 'sandwich',
    49: 'orange',
    50: 'broccoli',
    51: 'carrot',
    52: 'hot dog',
    53: 'pizza',
    54: 'donut',
    55: 'cake',
  };

  // NanoDet-Plus standard BGR normalization constants
  static const List<double> _bgrMean = [103.53, 116.28, 123.675];
  static const List<double> _bgrStd = [57.375, 57.12, 58.395];

  final OnnxRuntime _ort = OnnxRuntime();
  OrtSession? _session;
  bool _initialized = false;
  bool _unavailable = false;

  bool get isAvailable => _initialized && !_unavailable;

  Future<bool> ensureInitialized() async {
    if (_initialized) return !_unavailable;
    _initialized = true;
    try {
      try {
        _session = await _ort.createSessionFromAsset(
          modelAsset,
          options: OrtSessionOptions(
            intraOpNumThreads: 2,
            providers: const [OrtProvider.CPU],
            sessionConfigs: const {'mlas.disable_kleidiai': '1'},
          ),
        );
      } on Object {
        _session = await _ort.createSessionFromAsset(
          modelAsset,
          options: OrtSessionOptions(
            intraOpNumThreads: 2,
            providers: const [OrtProvider.CPU],
          ),
        );
      }
      return true;
    } on Object {
      _unavailable = true;
      return false;
    }
  }

  /// Runs Stage-1 object detection and returns up to [maxBoxes] non-overlapping
  /// food/drink bounding boxes in normalized `[0..1]` image coordinates.
  Future<List<DetectedFoodBox>> detectFoodBoxes(
    img.Image oriented, {
    double scoreThreshold = 0.30,
    int maxBoxes = 4,
  }) async {
    final ready = await ensureInitialized();
    final session = _session;
    if (!ready || session == null) return const [];

    final nchw = _preprocessBgr(oriented);
    OrtValue? inputTensor;
    Map<String, OrtValue>? outputs;
    try {
      inputTensor = await OrtValue.fromList(
        nchw,
        const [1, 3, inputSize, inputSize],
      );
      outputs = await session.run({'data': inputTensor});
      final outTensor = outputs['output'] ?? outputs.values.first;
      final flat = await outTensor.asFlattenedList();
      return _decodeOutput(
        flat,
        scoreThreshold: scoreThreshold,
        maxBoxes: maxBoxes,
      );
    } on Object {
      return const [];
    } finally {
      if (inputTensor != null) await inputTensor.dispose();
      if (outputs != null) {
        for (final v in outputs.values) {
          await v.dispose();
        }
      }
    }
  }

  static Float32List _preprocessBgr(img.Image oriented) {
    final resized = img.copyResize(
      oriented,
      width: inputSize,
      height: inputSize,
      interpolation: img.Interpolation.linear,
    );
    const plane = inputSize * inputSize;
    final out = Float32List(3 * plane);
    var pos = 0;
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final px = resized.getPixel(x, y);
        final b = px.bNormalized.toDouble() * 255.0;
        final g = px.gNormalized.toDouble() * 255.0;
        final r = px.rNormalized.toDouble() * 255.0;
        out[pos] = (b - _bgrMean[0]) / _bgrStd[0];
        out[plane + pos] = (g - _bgrMean[1]) / _bgrStd[1];
        out[2 * plane + pos] = (r - _bgrMean[2]) / _bgrStd[2];
        pos++;
      }
    }
    return out;
  }

  static List<DetectedFoodBox> _decodeOutput(
    List<dynamic> flat, {
    required double scoreThreshold,
    required int maxBoxes,
  }) {
    const rowWidth = _numClasses + 4 * (_regMax + 1); // 112
    final totalRows = flat.length ~/ rowWidth;
    if (totalRows <= 0) return const [];

    final rawBoxes = <DetectedFoodBox>[];
    var row = 0;
    for (final stride in _strides) {
      final grid = (inputSize / stride).ceil();
      for (var gy = 0; gy < grid; gy++) {
        for (var gx = 0; gx < grid; gx++) {
          if (row >= totalRows) break;
          final base = row * rowWidth;
          var bestClass = -1;
          var bestScore = scoreThreshold;
          for (final cid in _foodCocoClasses.keys) {
            final sc = (flat[base + cid] as num).toDouble();
            if (sc > bestScore) {
              bestScore = sc;
              bestClass = cid;
            }
          }
          if (bestClass >= 0) {
            final dists = List<double>.filled(4, 0.0);
            for (var side = 0; side < 4; side++) {
              final dBase = base + _numClasses + side * (_regMax + 1);
              var maxV = -1e9;
              for (var k = 0; k <= _regMax; k++) {
                final v = (flat[dBase + k] as num).toDouble();
                if (v > maxV) maxV = v;
              }
              var sumExp = 0.0;
              var weighted = 0.0;
              for (var k = 0; k <= _regMax; k++) {
                final e = math.exp((flat[dBase + k] as num).toDouble() - maxV);
                sumExp += e;
                weighted += e * k;
              }
              dists[side] = (sumExp > 0 ? weighted / sumExp : 0.0) * stride;
            }
            final cx = gx * stride.toDouble();
            final cy = gy * stride.toDouble();
            final x1 = ((cx - dists[0]) / inputSize).clamp(0.0, 1.0);
            final y1 = ((cy - dists[1]) / inputSize).clamp(0.0, 1.0);
            final x2 = ((cx + dists[2]) / inputSize).clamp(0.0, 1.0);
            final y2 = ((cy + dists[3]) / inputSize).clamp(0.0, 1.0);
            final box = DetectedFoodBox(
              x1: x1,
              y1: y1,
              x2: x2,
              y2: y2,
              score: bestScore,
              label: _foodCocoClasses[bestClass]!,
            );
            // Ignore microscopic noise (<2.5% area) or full-frame boxes (>92% area)
            if (box.area >= 0.025 && box.area <= 0.92) {
              rawBoxes.add(box);
            }
          }
          row++;
        }
      }
    }

    rawBoxes.sort((a, b) => b.score.compareTo(a.score));
    final kept = <DetectedFoodBox>[];
    for (final candidate in rawBoxes) {
      if (kept.length >= maxBoxes) break;
      var overlaps = false;
      for (final existing in kept) {
        if (_iou(candidate, existing) > 0.45) {
          overlaps = true;
          break;
        }
      }
      if (!overlaps) kept.add(candidate);
    }
    return kept;
  }

  static double _iou(DetectedFoodBox a, DetectedFoodBox b) {
    final ix1 = math.max(a.x1, b.x1);
    final iy1 = math.max(a.y1, b.y1);
    final ix2 = math.min(a.x2, b.x2);
    final iy2 = math.min(a.y2, b.y2);
    final inter = math.max(0.0, ix2 - ix1) * math.max(0.0, iy2 - iy1);
    final union = a.area + b.area - inter;
    return union <= 1e-9 ? 0.0 : inter / union;
  }

  Future<void> dispose() async {
    await _session?.close();
    _session = null;
  }
}
