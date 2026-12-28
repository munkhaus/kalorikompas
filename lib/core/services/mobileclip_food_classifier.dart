import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:image/image.dart' as img;

import '../domain/clip_food_index.dart';
import 'foodseg_food_detector.dart';

/// Real 100% on-device Apple MobileCLIP2-S2 WFP16 vision encoder (35M params) running via ONNX Runtime
/// with **Two-Stage FoodSeg103 Region Cropping + 4-Crop Multi-Scale + Foreground Saliency**:
/// - Stage-1 boxes: exact 104-class FoodSeg103 food bounding boxes (+12% margin)
/// - Crop 0: Full center square (`100%`) — large plates & close-ups
/// - Crop 1: Plate-focused zoom (`68%`) — strips away tablecloth & dining table
/// - Crop 2: Tight center zoom (`46%`) — isolates small fruit/portions on big plates
/// - Crop 3: Foreground-saliency zoom (`52%`) — tracks off-center food via border contrast
class MobileClipFoodClassifier {
  static const String modelAsset =
      'assets/models/mobileclip2_s2_vision_fp16.onnx';
  static const String indexAsset = 'assets/models/food_clip_index.bin';
  static const int inputSize = 256;
  static const int cropCount = 4;

  final OnnxRuntime _ort = OnnxRuntime();
  OrtSession? _session;
  ClipFoodIndex? _index;
  bool _initialized = false;
  bool _unavailable = false;
  String? _lastError;

  bool get isAvailable => _initialized && !_unavailable;
  ClipFoodIndex? get index => _index;
  String? get lastError => _lastError;

  /// Lazily loads the ONNX vision model and KKCL v3 binary dual-layer hybrid index.
  /// Safe in headless Dart/widget tests where native ONNX Runtime isn't present.
  Future<bool> ensureInitialized() async {
    if (_initialized) return !_unavailable;
    _initialized = true;
    try {
      final indexBytes = await rootBundle.load(indexAsset);
      _index = ClipFoodIndex.parse(
        indexBytes.buffer.asUint8List(
          indexBytes.offsetInBytes,
          indexBytes.lengthInBytes,
        ),
      );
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
        // Fallback without sessionConfigs if an older/custom ORT build rejects the key.
        _session = await _ort.createSessionFromAsset(
          modelAsset,
          options: OrtSessionOptions(
            intraOpNumThreads: 4,
            interOpNumThreads: 1,
            providers: const [OrtProvider.CPU],
          ),
        );
      }
      _lastError = null;
      return true;
    } on Object catch (e) {
      _unavailable = true;
      _lastError = e.toString();
      return false;
    }
  }

  /// Extracts 4 unit-L2-normalized 512-D MobileCLIP2 embeddings (Full, Mid 68%, Tight 46%,
  /// and Saliency-Focused 52%) in a single batched ONNX call (with automatic per-crop fallback).
  Future<({List<List<double>> embeddings, ClipFoodIndex index})?> embedMultiCrop(
    img.Image oriented,
  ) async {
    final ready = await ensureInitialized();
    final session = _session;
    final idx = _index;
    if (!ready || session == null || idx == null) return null;

    final crops = build4Crops(oriented);
    final vectors = await _encodeCropsWithFallback(session, crops);
    if (vectors == null || vectors.isEmpty) return null;
    _lastError = null;
    return (embeddings: vectors, index: idx);
  }

  /// Crops each Stage-1 [DetectedFoodBox] (+12% margin) and encodes all regions in
  /// one batched ONNX call (`[K, 3, 256, 256]`) with automatic per-crop fallback.
  Future<({List<List<double>> embeddings, ClipFoodIndex index})?> embedRegions(
    img.Image oriented,
    List<DetectedFoodBox> boxes,
  ) async {
    if (boxes.isEmpty) return null;
    final ready = await ensureInitialized();
    final session = _session;
    final idx = _index;
    if (!ready || session == null || idx == null) return null;

    final crops = <Float32List>[
      for (final box in boxes) preprocessBoxToNchw(oriented, box),
    ];
    final vectors = await _encodeCropsWithFallback(session, crops);
    if (vectors == null || vectors.isEmpty) return null;
    _lastError = null;
    return (embeddings: vectors, index: idx);
  }

  /// Fast (~80 ms) 2-crop focused encoding centered on a user-tapped `(normX, normY)`
  /// point on the captured photo (tight 40% + medium 60% crop around the tapped food).
  Future<({List<List<double>> embeddings, ClipFoodIndex index})?> embedFocusedPoint(
    img.Image oriented, {
    required double normX,
    required double normY,
  }) async {
    final ready = await ensureInitialized();
    final session = _session;
    final idx = _index;
    if (!ready || session == null || idx == null) return null;

    final cx = normX.clamp(0.10, 0.90);
    final cy = normY.clamp(0.10, 0.90);
    final crops = <Float32List>[
      preprocessCropToNchw(oriented, fraction: 0.42, centerX: cx, centerY: cy),
      preprocessCropToNchw(oriented, fraction: 0.62, centerX: cx, centerY: cy),
    ];
    final vectors = await _encodeCropsWithFallback(session, crops);
    if (vectors == null || vectors.isEmpty) return null;
    _lastError = null;
    return (embeddings: vectors, index: idx);
  }

  Future<List<List<double>>?> _encodeCropsWithFallback(
    OrtSession session,
    List<Float32List> crops,
  ) async {
    final batched = await _runBatch(session, crops);
    if (batched != null && batched.length == crops.length) {
      return batched;
    }
    final sequential = <List<double>>[];
    for (final crop in crops) {
      final single = await _runBatch(session, [crop]);
      if (single != null && single.isNotEmpty) {
        sequential.add(single.first);
      }
    }
    return sequential.isEmpty ? null : sequential;
  }

  Future<List<List<double>>?> _runBatch(
    OrtSession session,
    List<Float32List> nchwCrops,
  ) async {
    const singleLen = 3 * inputSize * inputSize;
    final batchSize = nchwCrops.length;
    final flatInput = Float32List(batchSize * singleLen);
    for (var i = 0; i < batchSize; i++) {
      flatInput.setRange(i * singleLen, (i + 1) * singleLen, nchwCrops[i]);
    }

    OrtValue? inputTensor;
    Map<String, OrtValue>? outputs;
    try {
      inputTensor = await OrtValue.fromList(
        flatInput,
        [batchSize, 3, inputSize, inputSize],
      );
      outputs = await session.run({'pixel_values': inputTensor});
      final embedsTensor = outputs['image_embeds'] ?? outputs.values.first;
      final flatOut = await embedsTensor.asFlattenedList();
      final dim = flatOut.length ~/ batchSize;
      if (dim <= 0) return null;

      final result = <List<double>>[];
      for (var i = 0; i < batchSize; i++) {
        final start = i * dim;
        final vec = List<double>.generate(
          dim,
          (d) => (flatOut[start + d] as num).toDouble(),
        );
        result.add(_l2Normalize(vec));
      }
      return result;
    } on Object catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      if (inputTensor != null) {
        await inputTensor.dispose();
      }
      if (outputs != null) {
        for (final value in outputs.values) {
          await value.dispose();
        }
      }
    }
  }

  /// Fast (<1 ms) 32x32 border-contrast foreground saliency locator.
  /// Estimates background RGB from the outer 3-pixel border ring (table / tablecloth)
  /// and locates the center-of-mass of the most contrasting foreground food object.
  static ({double fx, double fy}) locateForegroundCenter(img.Image oriented) {
    const grid = 32;
    final sm = img.copyResize(
      oriented,
      width: grid,
      height: grid,
      interpolation: img.Interpolation.linear,
    );

    final rBorder = <double>[];
    final gBorder = <double>[];
    final bBorder = <double>[];
    final rGrid = Float32List(grid * grid);
    final gGrid = Float32List(grid * grid);
    final bGrid = Float32List(grid * grid);

    for (var y = 0; y < grid; y++) {
      for (var x = 0; x < grid; x++) {
        final px = sm.getPixel(x, y);
        final r = px.rNormalized.toDouble().clamp(0.0, 1.0);
        final g = px.gNormalized.toDouble().clamp(0.0, 1.0);
        final b = px.bNormalized.toDouble().clamp(0.0, 1.0);
        final idx = y * grid + x;
        rGrid[idx] = r;
        gGrid[idx] = g;
        bGrid[idx] = b;
        if (y < 3 || y >= grid - 3 || x < 3 || x >= grid - 3) {
          rBorder.add(r);
          gBorder.add(g);
          bBorder.add(b);
        }
      }
    }

    double median(List<double> vals) {
      if (vals.isEmpty) return 0.5;
      vals.sort();
      return vals[vals.length ~/ 2];
    }

    final bgR = median(rBorder);
    final bgG = median(gBorder);
    final bgB = median(bBorder);

    final innerDists = <double>[];
    final distGrid = Float32List(grid * grid);
    for (var y = 3; y < grid - 3; y++) {
      for (var x = 3; x < grid - 3; x++) {
        final idx = y * grid + x;
        final dr = rGrid[idx] - bgR;
        final dg = gGrid[idx] - bgG;
        final db = bGrid[idx] - bgB;
        final d = math.sqrt(dr * dr + dg * dg + db * db);
        distGrid[idx] = d;
        innerDists.add(d);
      }
    }
    if (innerDists.isEmpty) return (fx: 0.5, fy: 0.5);
    innerDists.sort();
    final p65 = innerDists[(innerDists.length * 0.65).floor().clamp(0, innerDists.length - 1)];

    var sumW = 0.0;
    var sumX = 0.0;
    var sumY = 0.0;
    for (var y = 3; y < grid - 3; y++) {
      for (var x = 3; x < grid - 3; x++) {
        final excess = distGrid[y * grid + x] - p65;
        if (excess <= 0) continue;
        final w = excess * excess;
        sumW += w;
        sumX += x * w;
        sumY += y * w;
      }
    }
    if (sumW < 1e-6) return (fx: 0.5, fy: 0.5);
    final fx = (sumX / sumW / (grid - 1)).clamp(0.22, 0.78);
    final fy = (sumY / sumW / (grid - 1)).clamp(0.22, 0.78);
    return (fx: fx, fy: fy);
  }

  /// Generates 4 MobileCLIP NCHW Float32 crops (`[0.0 .. 1.0]`):
  /// 1) 100% center, 2) 68% center, 3) 46% tight center, 4) 52% foreground saliency.
  static List<Float32List> build4Crops(img.Image oriented) {
    final saliency = locateForegroundCenter(oriented);
    final specs = [
      (1.0, 0.5, 0.5),
      (0.68, 0.5, 0.5),
      (0.46, 0.5, 0.5),
      (0.52, saliency.fx, saliency.fy),
    ];
    return [
      for (final (frac, fx, fy) in specs)
        preprocessCropToNchw(oriented, fraction: frac, centerX: fx, centerY: fy),
    ];
  }

  /// Crops a square region (`fraction * min(w, h)`) around `(centerX, centerY)`,
  /// bilinearly resizes to `256x256`, and writes NCHW Float32 `[0.0 .. 1.0]`.
  static Float32List preprocessCropToNchw(
    img.Image oriented, {
    double fraction = 1.0,
    double centerX = 0.5,
    double centerY = 0.5,
  }) {
    final w = oriented.width;
    final h = oriented.height;
    final shortest = math.min(w, h);
    final img.Image prepared;
    if (shortest <= 0) {
      prepared = img.Image(width: inputSize, height: inputSize);
    } else {
      final side = math.max(32, (shortest * fraction).round()).clamp(1, shortest);
      final cx = (w * centerX).round();
      final cy = (h * centerY).round();
      final left = (cx - side ~/ 2).clamp(0, math.max(0, w - side)).toInt();
      final top = (cy - side ~/ 2).clamp(0, math.max(0, h - side)).toInt();
      final cropped = img.copyCrop(
        oriented,
        x: left,
        y: top,
        width: side,
        height: side,
      );
      prepared = img.copyResize(
        cropped,
        width: inputSize,
        height: inputSize,
        interpolation: img.Interpolation.linear,
      );
    }

    const planeSize = inputSize * inputSize;
    final out = Float32List(3 * planeSize);
    var pos = 0;
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final px = prepared.getPixel(x, y);
        out[pos] = px.rNormalized.toDouble().clamp(0.0, 1.0);
        out[planeSize + pos] = px.gNormalized.toDouble().clamp(0.0, 1.0);
        out[2 * planeSize + pos] = px.bNormalized.toDouble().clamp(0.0, 1.0);
        pos++;
      }
    }
    return out;
  }

  /// Crops a Stage-1 normalized [DetectedFoodBox] with +10% context margin.
  ///
  /// For elongated items (`aspect > 1.55`, e.g. banana, carrot, baguette, sausage),
  /// pads the tight crop onto a square mean-RGB canvas before resizing to `256x256`
  /// so aspect ratio is preserved WITHOUT pulling neighboring plate foods into the crop.
  static Float32List preprocessBoxToNchw(
    img.Image oriented,
    DetectedFoodBox box,
  ) {
    final w = oriented.width;
    final h = oriented.height;
    if (w <= 0 || h <= 0) {
      return Float32List(3 * inputSize * inputSize);
    }
    final bw = (box.x2 - box.x1).clamp(0.05, 1.0);
    final bh = (box.y2 - box.y1).clamp(0.05, 1.0);
    final padX = bw * 0.10;
    final padY = bh * 0.10;
    final x1 = ((box.x1 - padX).clamp(0.0, 0.95) * w).round();
    final y1 = ((box.y1 - padY).clamp(0.0, 0.95) * h).round();
    final x2 = ((box.x2 + padX).clamp(0.05, 1.0) * w).round();
    final y2 = ((box.y2 + padY).clamp(0.05, 1.0) * h).round();
    final cw = math.max(16, x2 - x1).clamp(1, w - x1).toInt();
    final ch = math.max(16, y2 - y1).clamp(1, h - y1).toInt();
    final cropped = img.copyCrop(oriented, x: x1, y: y1, width: cw, height: ch);

    final aspect = math.max(cw / math.max(1, ch), ch / math.max(1, cw));
    final img.Image prepared;
    if (aspect <= 1.55) {
      prepared = img.copyResize(
        cropped,
        width: inputSize,
        height: inputSize,
        interpolation: img.Interpolation.linear,
      );
    } else {
      // Compute fast subsampled mean RGB so letterbox borders blend naturally.
      var sumR = 0;
      var sumG = 0;
      var sumB = 0;
      var cnt = 0;
      final stepX = math.max(1, cw ~/ 12);
      final stepY = math.max(1, ch ~/ 12);
      for (var y = 0; y < ch; y += stepY) {
        for (var x = 0; x < cw; x += stepX) {
          final p = cropped.getPixel(x, y);
          sumR += p.r.toInt();
          sumG += p.g.toInt();
          sumB += p.b.toInt();
          cnt++;
        }
      }
      final mr = cnt > 0 ? (sumR ~/ cnt).clamp(0, 255) : 124;
      final mg = cnt > 0 ? (sumG ~/ cnt).clamp(0, 255) : 116;
      final mb = cnt > 0 ? (sumB ~/ cnt).clamp(0, 255) : 104;

      final scale = inputSize / math.max(cw, ch);
      final rw = math.max(1, (cw * scale).round()).clamp(1, inputSize);
      final rh = math.max(1, (ch * scale).round()).clamp(1, inputSize);
      final resized = img.copyResize(
        cropped,
        width: rw,
        height: rh,
        interpolation: img.Interpolation.linear,
      );
      final canvas = img.Image(width: inputSize, height: inputSize);
      img.fill(canvas, color: img.ColorRgb8(mr, mg, mb));
      img.compositeImage(
        canvas,
        resized,
        dstX: (inputSize - rw) ~/ 2,
        dstY: (inputSize - rh) ~/ 2,
      );
      prepared = canvas;
    }

    const planeSize = inputSize * inputSize;
    final out = Float32List(3 * planeSize);
    var pos = 0;
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final px = prepared.getPixel(x, y);
        out[pos] = px.rNormalized.toDouble().clamp(0.0, 1.0);
        out[planeSize + pos] = px.gNormalized.toDouble().clamp(0.0, 1.0);
        out[2 * planeSize + pos] = px.bNormalized.toDouble().clamp(0.0, 1.0);
        pos++;
      }
    }
    return out;
  }

  static List<double> _l2Normalize(List<double> raw) {
    var normSq = 0.0;
    for (final v in raw) {
      normSq += v * v;
    }
    if (normSq <= 1e-12) return raw;
    final inv = 1.0 / math.sqrt(normSq);
    return List<double>.generate(raw.length, (i) => raw[i] * inv);
  }

  Future<void> dispose() async {
    await _session?.close();
    _session = null;
  }
}
