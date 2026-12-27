import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

import '../domain/neural_food_fusion_engine.dart';

/// Real on-device Dual-Model TFLite Food Classifier running 100% locally on Android/iOS:
/// - Model 1: Google EfficientNet-Lite2 INT8 (260x260, 1,000 ImageNet classes: raw fruits/veggies/non-food)
/// - Model 2: Google AIY Vision Food V1 INT8 (192x192, 2,024 prepared food dish classes)
class TfliteFoodClassifier {
  Interpreter? _effInterpreter;
  Interpreter? _aiyInterpreter;
  List<String> _effLabels = const [];
  List<String> _aiyLabels = const [];
  bool _initialized = false;
  bool _available = false;

  bool get isAvailable => _available;

  Future<bool> ensureInitialized() async {
    if (_initialized) return _available;
    _initialized = true;
    try {
      final effData =
          await rootBundle.load('assets/models/efficientnet_lite2.tflite');
      final effLabelsRaw =
          await rootBundle.loadString('assets/models/imagenet_labels.txt');
      final aiyData = await rootBundle.load('assets/models/aiy_food_v1.tflite');
      final aiyLabelsRaw =
          await rootBundle.loadString('assets/models/aiy_food_v1_labels.txt');

      final effOpts = InterpreterOptions()..threads = 2;
      try {
        _effInterpreter = Interpreter.fromBuffer(
          effData.buffer.asUint8List(effData.offsetInBytes, effData.lengthInBytes),
          options: effOpts,
        );
      } finally {
        effOpts.delete();
      }

      final aiyOpts = InterpreterOptions()..threads = 2;
      try {
        _aiyInterpreter = Interpreter.fromBuffer(
          aiyData.buffer.asUint8List(aiyData.offsetInBytes, aiyData.lengthInBytes),
          options: aiyOpts,
        );
      } finally {
        aiyOpts.delete();
      }

      _effLabels = effLabelsRaw
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
      _aiyLabels = aiyLabelsRaw
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
      _available = _effInterpreter != null && _aiyInterpreter != null;
    } on Object {
      // Headless unit/widget tests on Linux without native libtensorflowlite_c.so
      // cleanly degrade without crashing.
      _available = false;
    }
    return _available;
  }

  /// Classifies an already-orientation-baked [img.Image] with BOTH real TFLite models.
  Future<({
    List<NeuralLabelPrediction> efficientNet,
    List<NeuralLabelPrediction> aiyFood,
  })?> classifyImage(img.Image orientedImage) async {
    final ready = await ensureInitialized();
    if (!ready || _effInterpreter == null || _aiyInterpreter == null) {
      return null;
    }

    final effTop = _runSingleQuantizedModel(
      interpreter: _effInterpreter!,
      labels: _effLabels,
      image: orientedImage,
      source: NeuralModelSource.efficientNetLite2,
      topK: 10,
    );

    final aiyTop = _runSingleQuantizedModel(
      interpreter: _aiyInterpreter!,
      labels: _aiyLabels,
      image: orientedImage,
      source: NeuralModelSource.aiyFoodV1,
      topK: 10,
    );

    return (efficientNet: effTop, aiyFood: aiyTop);
  }

  List<NeuralLabelPrediction> _runSingleQuantizedModel({
    required Interpreter interpreter,
    required List<String> labels,
    required img.Image image,
    required NeuralModelSource source,
    required int topK,
  }) {
    final inputShape = interpreter.getInputTensor(0).shape;
    final outputShape = interpreter.getOutputTensor(0).shape;
    final targetH = inputShape.length >= 3 ? inputShape[1] : 192;
    final targetW = inputShape.length >= 3 ? inputShape[2] : 192;
    final numClasses = outputShape.isNotEmpty ? outputShape.last : labels.length;

    // Center-crop square before resizing (preserves aspect ratio for round fruits & plates).
    final cropSize = math.min(image.width, image.height);
    final cropX = (image.width - cropSize) ~/ 2;
    final cropY = (image.height - cropSize) ~/ 2;
    final square = img.copyCrop(
      image,
      x: cropX,
      y: cropY,
      width: cropSize,
      height: cropSize,
    );
    final resized = img.copyResize(
      square,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.linear,
    );

    final inputBytes = Uint8List(targetH * targetW * 3);
    var offset = 0;
    for (var y = 0; y < targetH; y++) {
      for (var x = 0; x < targetW; x++) {
        final px = resized.getPixel(x, y);
        inputBytes[offset++] = px.r.toInt().clamp(0, 255);
        inputBytes[offset++] = px.g.toInt().clamp(0, 255);
        inputBytes[offset++] = px.b.toInt().clamp(0, 255);
      }
    }

    final outputBytes = Uint8List(numClasses);
    interpreter.run(
      inputBytes.buffer.asUint8List(),
      outputBytes.buffer.asUint8List(),
    );

    final outParams = interpreter.getOutputTensor(0).params;
    final scale = outParams.scale > 0 ? outParams.scale : (1.0 / 256.0);
    final zeroPoint = outParams.zeroPoint;

    final scored = <NeuralLabelPrediction>[];
    final count = math.min(numClasses, labels.length);
    for (var i = 0; i < count; i++) {
      final prob = ((outputBytes[i] - zeroPoint) * scale).clamp(0.0, 1.0);
      if (prob >= 0.02) {
        scored.add(
          NeuralLabelPrediction(
            label: labels[i],
            probability: prob,
            source: source,
          ),
        );
      }
    }
    scored.sort((a, b) => b.probability.compareTo(a.probability));
    return scored.length > topK ? scored.sublist(0, topK) : scored;
  }

  void dispose() {
    _effInterpreter?.close();
    _aiyInterpreter?.close();
    _effInterpreter = null;
    _aiyInterpreter = null;
    _available = false;
    _initialized = false;
  }
}
