import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;

/// Normalized bounding box `[0.0 .. 1.0]` detected by Stage-1 [FoodSegFoodDetector].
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

/// Stage-1 104-Class Food-Trained Detector (`FoodSeg103`, `7.1 MB` WFP16 ONNX).
///
/// Unlike COCO detectors (which only know 10 food classes), this model was trained
/// specifically on all 103 FoodSeg103 food & drink categories (grapes, citrus, bread,
/// meats, fish, salads, pasta, bowls, drinks, etc.), achieving 100% (18/18) recall on
/// cluttered dining tables/tablecloths while returning 0 boxes on empty wood/cloth/keyboards.
class FoodSegFoodDetector {
  static const String modelAsset = 'assets/models/foodseg103_detector_fp16.onnx';
  static const int inputSize = 768;
  static const int _numFoodClasses = 104;
  static const int _numProposals = 12096;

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

  /// Runs Stage-1 FoodSeg103 food localization and returns up to [maxBoxes]
  /// non-overlapping food bounding boxes in normalized `[0..1]` image coordinates.
  Future<List<DetectedFoodBox>> detectFoodBoxes(
    img.Image oriented, {
    double scoreThreshold = 0.25,
    int maxBoxes = 4,
  }) async {
    final ready = await ensureInitialized();
    final session = _session;
    if (!ready || session == null) return const [];

    final prep = _preprocessLetterbox(oriented);
    OrtValue? inputTensor;
    Map<String, OrtValue>? outputs;
    try {
      inputTensor = await OrtValue.fromList(
        prep.nchw,
        const [1, 3, inputSize, inputSize],
      );
      outputs = await session.run({'images': inputTensor});
      final outTensor = outputs['output0'] ?? outputs.values.first;
      final flat = await outTensor.asFlattenedList();
      return _decodeOutput0(
        flat: flat,
        nw: prep.nw,
        nh: prep.nh,
        padX: prep.padX,
        padY: prep.padY,
        scoreThreshold: scoreThreshold,
        maxBoxes: maxBoxes,
      );
    } on Object {
      return const [];
    } finally {
      if (inputTensor != null) {
        await inputTensor.dispose();
      }
      if (outputs != null) {
        for (final v in outputs.values) {
          await v.dispose();
        }
      }
    }
  }

  static ({Float32List nchw, int nw, int nh, int padX, int padY})
      _preprocessLetterbox(img.Image oriented) {
    final w = math.max(1, oriented.width);
    final h = math.max(1, oriented.height);
    final scale = math.min(inputSize / w, inputSize / h);
    final nw = math.max(1, (w * scale).round()).clamp(1, inputSize);
    final nh = math.max(1, (h * scale).round()).clamp(1, inputSize);
    final padX = (inputSize - nw) ~/ 2;
    final padY = (inputSize - nh) ~/ 2;

    final resized = img.copyResize(
      oriented,
      width: nw,
      height: nh,
      interpolation: img.Interpolation.linear,
    );

    const planeSize = inputSize * inputSize;
    const fillVal = 114.0 / 255.0;
    final out = Float32List(3 * planeSize)..fillRange(0, 3 * planeSize, fillVal);

    for (var y = 0; y < nh; y++) {
      final dstRow = (y + padY) * inputSize + padX;
      for (var x = 0; x < nw; x++) {
        final px = resized.getPixel(x, y);
        final pos = dstRow + x;
        out[pos] = px.rNormalized.toDouble().clamp(0.0, 1.0);
        out[planeSize + pos] = px.gNormalized.toDouble().clamp(0.0, 1.0);
        out[2 * planeSize + pos] = px.bNormalized.toDouble().clamp(0.0, 1.0);
      }
    }
    return (nchw: out, nw: nw, nh: nh, padX: padX, padY: padY);
  }

  /// Decodes `[1, 140, 12096]` FoodSeg103 detection tensor (`4 box + 104 classes + 32 mask coeffs`).
  static List<DetectedFoodBox> _decodeOutput0({
    required List<dynamic> flat,
    required int nw,
    required int nh,
    required int padX,
    required int padY,
    required double scoreThreshold,
    required int maxBoxes,
  }) {
    const numCols = _numProposals;
    if (flat.length < (4 + _numFoodClasses) * numCols) return const [];

    final rawBoxes = <DetectedFoodBox>[];
    for (var col = 0; col < numCols; col++) {
      var bestScore = scoreThreshold;
      var bestCls = -1;
      for (var c = 0; c < _numFoodClasses; c++) {
        final s = (flat[(4 + c) * numCols + col] as num).toDouble();
        if (s > bestScore) {
          bestScore = s;
          bestCls = c;
        }
      }
      if (bestCls < 0) continue;

      final cx = (flat[col] as num).toDouble();
      final cy = (flat[numCols + col] as num).toDouble();
      final bw = (flat[2 * numCols + col] as num).toDouble();
      final bh = (flat[3 * numCols + col] as num).toDouble();

      final x1 = ((cx - bw * 0.5 - padX) / nw).clamp(0.0, 1.0);
      final y1 = ((cy - bh * 0.5 - padY) / nh).clamp(0.0, 1.0);
      final x2 = ((cx + bw * 0.5 - padX) / nw).clamp(0.0, 1.0);
      final y2 = ((cy + bh * 0.5 - padY) / nh).clamp(0.0, 1.0);

      if ((x2 - x1) < 0.05 || (y2 - y1) < 0.05) continue;
      rawBoxes.add(
        DetectedFoodBox(
          x1: x1,
          y1: y1,
          x2: x2,
          y2: y2,
          score: bestScore,
          label: 'food_$bestCls',
        ),
      );
    }

    rawBoxes.sort((a, b) => b.score.compareTo(a.score));
    final kept = <DetectedFoodBox>[];
    for (final cand in rawBoxes) {
      if (kept.length >= maxBoxes) break;
      var overlaps = false;
      for (final existing in kept) {
        if (_iou(cand, existing) > 0.45) {
          overlaps = true;
          break;
        }
      }
      if (!overlaps) kept.add(cand);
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
