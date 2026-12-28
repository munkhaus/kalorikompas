import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;

import '../domain/food_ensemble_fusion.dart';

export '../domain/food_ensemble_fusion.dart' show DetectedFoodBox;

/// Stage-1 103-Class Food-Trained Detector (`FoodSeg103`, `7.1 MB` WFP16 ONNX).
///
/// Trained specifically on all 103 FoodSeg103 food & drink categories (`1..103`;
/// class `0 = background` is explicitly skipped!), returning both exact normalized
/// bounding boxes AND real FoodSeg103 class IDs/names for 3-engine ensemble fusion.
///
/// Uses native Flutter Skia `ui.instantiateImageCodec` for ~10 ms hardware decode
/// + letterbox resize on Android/iOS (with pure-Dart fallback for headless tests)
/// and keeps the lightweight 7.1 MB ONNX session warm across scans for instant
/// repeated detections without cold-load stalls.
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
            intraOpNumThreads: 4,
            interOpNumThreads: 1,
            providers: const [OrtProvider.CPU],
            sessionConfigs: const {'mlas.disable_kleidiai': '1'},
          ),
        );
      } on Object {
        _session = await _ort.createSessionFromAsset(
          modelAsset,
          options: OrtSessionOptions(
            intraOpNumThreads: 4,
            interOpNumThreads: 1,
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

  /// Fast native-decoded path: uses Skia `ui.instantiateImageCodec` directly to
  /// letterbox-resize encoded JPEG/PNG bytes to `(nw, nh)` in ~10 ms on mobile.
  Future<List<DetectedFoodBox>> detectFoodBoxesFromBytes(
    Uint8List rawBytes, {
    required int naturalWidth,
    required int naturalHeight,
    double scoreThreshold = 0.26,
    int maxBoxes = 4,
  }) async {
    final ready = await ensureInitialized();
    final session = _session;
    if (!ready || session == null || rawBytes.isEmpty) return const [];

    final prep = await _preprocessLetterboxNative(
      rawBytes,
      naturalWidth: naturalWidth,
      naturalHeight: naturalHeight,
    );
    if (prep == null) return const [];
    return _runDetection(
      session: session,
      prep: prep,
      scoreThreshold: scoreThreshold,
      maxBoxes: maxBoxes,
    );
  }

  /// Runs Stage-1 FoodSeg103 food localization on an already-decoded [img.Image].
  Future<List<DetectedFoodBox>> detectFoodBoxes(
    img.Image oriented, {
    double scoreThreshold = 0.26,
    int maxBoxes = 4,
  }) async {
    final ready = await ensureInitialized();
    final session = _session;
    if (!ready || session == null) return const [];

    final prep = _preprocessLetterbox(oriented);
    return _runDetection(
      session: session,
      prep: prep,
      scoreThreshold: scoreThreshold,
      maxBoxes: maxBoxes,
    );
  }

  Future<List<DetectedFoodBox>> _runDetection({
    required OrtSession session,
    required ({Float32List nchw, int nw, int nh, int padX, int padY}) prep,
    required double scoreThreshold,
    required int maxBoxes,
  }) async {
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
      return decodeOutput0(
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

  static Future<({Float32List nchw, int nw, int nh, int padX, int padY})?>
      _preprocessLetterboxNative(
    Uint8List rawBytes, {
    required int naturalWidth,
    required int naturalHeight,
  }) async {
    final w = math.max(1, naturalWidth);
    final h = math.max(1, naturalHeight);
    final scale = math.min(inputSize / w, inputSize / h);
    final nw = math.max(1, (w * scale).round()).clamp(1, inputSize);
    final nh = math.max(1, (h * scale).round()).clamp(1, inputSize);

    ui.Codec? codec;
    ui.FrameInfo? frame;
    try {
      codec = await ui.instantiateImageCodec(
        rawBytes,
        targetWidth: nw,
        targetHeight: nh,
      );
      frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) return null;

      final pixels = byteData.buffer.asUint8List();
      final actualW = frame.image.width;
      final actualH = frame.image.height;
      if (pixels.length < actualW * actualH * 4) return null;

      final realPadX = (inputSize - actualW) ~/ 2;
      final realPadY = (inputSize - actualH) ~/ 2;
      const planeSize = inputSize * inputSize;
      const fillVal = 114.0 / 255.0;
      const inv255 = 1.0 / 255.0;
      final out = Float32List(3 * planeSize)
        ..fillRange(0, 3 * planeSize, fillVal);

      for (var y = 0; y < actualH; y++) {
        final dstRow = (y + realPadY) * inputSize + realPadX;
        final srcRow = y * actualW;
        for (var x = 0; x < actualW; x++) {
          final srcOff = (srcRow + x) * 4;
          final pos = dstRow + x;
          out[pos] = pixels[srcOff] * inv255;
          out[planeSize + pos] = pixels[srcOff + 1] * inv255;
          out[2 * planeSize + pos] = pixels[srcOff + 2] * inv255;
        }
      }
      return (
        nchw: out,
        nw: actualW,
        nh: actualH,
        padX: realPadX,
        padY: realPadY,
      );
    } on Object {
      return null;
    } finally {
      frame?.image.dispose();
      codec?.dispose();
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
    final out = Float32List(3 * planeSize)
      ..fillRange(0, 3 * planeSize, fillVal);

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
  ///
  /// Explicitly skips class `0` (`background`) and preserves the true FoodSeg103
  /// `classId` (`1..103`) and human-readable `label` for 3-engine ensemble fusion.
  static List<DetectedFoodBox> decodeOutput0({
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

    // Fast column-major scan over real food classes 1..103 (skipping class 0 = background).
    final bestScores = Float32List(numCols);
    final bestClasses = Int16List(numCols);
    for (var c = 1; c < _numFoodClasses; c++) {
      final rowOff = (4 + c) * numCols;
      for (var col = 0; col < numCols; col++) {
        final s = (flat[rowOff + col] as num).toDouble();
        if (s > scoreThreshold && s > bestScores[col]) {
          bestScores[col] = s;
          bestClasses[col] = c;
        }
      }
    }

    final rawBoxes = <DetectedFoodBox>[];
    for (var col = 0; col < numCols; col++) {
      final bestCls = bestClasses[col];
      if (bestCls <= 0) continue;

      final cx = (flat[col] as num).toDouble();
      final cy = (flat[numCols + col] as num).toDouble();
      final bw = (flat[2 * numCols + col] as num).toDouble();
      final bh = (flat[3 * numCols + col] as num).toDouble();

      final x1 = ((cx - bw * 0.5 - padX) / nw).clamp(0.0, 1.0);
      final y1 = ((cy - bh * 0.5 - padY) / nh).clamp(0.0, 1.0);
      final x2 = ((cx + bw * 0.5 - padX) / nw).clamp(0.0, 1.0);
      final y2 = ((cy + bh * 0.5 - padY) / nh).clamp(0.0, 1.0);

      if ((x2 - x1) < 0.05 || (y2 - y1) < 0.05) continue;
      final clsName = FoodEnsembleFusion.foodSegClassName(bestCls);
      rawBoxes.add(
        DetectedFoodBox(
          x1: x1,
          y1: y1,
          x2: x2,
          y2: y2,
          score: bestScores[col].toDouble(),
          label: clsName.isNotEmpty ? clsName : 'food_$bestCls',
          classId: bestCls,
          source: 'foodseg103',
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
