import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

// Single basket detection result
class Detection {
  // Absolute pixel coordinates on the *original* image
  final double x1, y1, x2, y2;
  final double confidence;
  final int classIndex;
  final String label;

  const Detection({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.confidence,
    required this.classIndex,
    required this.label,
  });
}

class DetectionResult {
  final Uint8List annotatedImageBytes;
  final List<Detection> detections;

  const DetectionResult({
    required this.annotatedImageBytes,
    required this.detections,
  });

  int get count => detections.length;
}

class FishDetector {
  static const String _modelAsset = 'assets/models/int8.tflite';

  // Model was trained and exported at imgsz=416
  static const int _inputSize = 416;
  static const double _confidenceThreshold = 0.35;

  // Single-class model: class 0 = "Basket"
  static const List<String> _classNames = ['Basket'];

  Interpreter? _interpreter;
  bool _isInitialised = false;

  // ─── Initialise ────────────────────────────────────────────────────────────
  Future<void> init() async {
    if (_isInitialised) return;
    final data = await rootBundle.load(_modelAsset);
    final bytes = data.buffer.asUint8List();
    _interpreter = Interpreter.fromBuffer(bytes);
    _interpreter!.allocateTensors();
    _isInitialised = true;
  }

  void dispose() {
    _interpreter?.close();
    _isInitialised = false;
  }

  // ─── Public entry point ────────────────────────────────────────────────────
  // The INT8 model was exported with nms=True, so:
  //   Input  : [1, 416, 416, 3]  float32, normalised to [0, 1]
  //   Output : [1, 300, 6]       float32
  //            each row → [x1, y1, x2, y2, confidence, class_id]
  //            coordinates are in 416×416 pixel space
  Future<DetectionResult> detect(File imageFile) async {
    await init();

    final rawBytes = await imageFile.readAsBytes();
    final original = img.decodeImage(rawBytes);
    if (original == null) throw Exception('Could not decode image.');

    // Resize to model input
    final resized = img.copyResize(
      original,
      width: _inputSize,
      height: _inputSize,
      interpolation: img.Interpolation.linear,
    );

    // Build float32 tensor [1, 416, 416, 3] normalised to [0, 1]
    final inputTensor = List.generate(1, (_) =>
      List.generate(_inputSize, (y) =>
        List.generate(_inputSize, (x) {
          final pixel = resized.getPixel(x, y);
          return [
            pixel.r / 255.0,
            pixel.g / 255.0,
            pixel.b / 255.0,
          ];
        }),
      ),
    );

    // Output buffer [1, 300, 6]
    final outputTensor = [
      List.generate(300, (_) => List.filled(6, 0.0)),
    ];

    _interpreter!.run(inputTensor, outputTensor);

    final detections = _parseOutput(
      outputTensor[0],
      original.width,
      original.height,
    );

    final annotated = _drawDetections(img.Image.from(original), detections);
    final jpegBytes = img.encodeJpg(annotated, quality: 92);

    return DetectionResult(
      annotatedImageBytes: Uint8List.fromList(jpegBytes),
      detections: detections,
    );
  }

  // ─── Parse output ─────────────────────────────────────────────────────────
  // Output row: [x1, y1, x2, y2, confidence, class_id] in 416-px space.
  // Scale to original image dimensions and filter by confidence.
  List<Detection> _parseOutput(
    List<List<double>> output, // [300, 6]
    int origW,
    int origH,
  ) {
    final scaleX = origW / _inputSize;
    final scaleY = origH / _inputSize;
    final detections = <Detection>[];

    for (final row in output) {
      final confidence = row[4];
      if (confidence < _confidenceThreshold) continue;

      final classIndex = row[5].round().clamp(0, _classNames.length - 1);

      final x1 = (row[0] * scaleX).clamp(0.0, origW.toDouble());
      final y1 = (row[1] * scaleY).clamp(0.0, origH.toDouble());
      final x2 = (row[2] * scaleX).clamp(0.0, origW.toDouble());
      final y2 = (row[3] * scaleY).clamp(0.0, origH.toDouble());

      // Skip degenerate boxes
      if (x2 <= x1 || y2 <= y1) continue;

      detections.add(Detection(
        x1: x1, y1: y1, x2: x2, y2: y2,
        confidence: confidence,
        classIndex: classIndex,
        label: _classNames[classIndex],
      ));
    }

    return detections;
  }

  // ─── Draw bounding boxes ──────────────────────────────────────────────────
  img.Image _drawDetections(img.Image image, List<Detection> detections) {
    for (final det in detections) {
      final x1 = det.x1.round();
      final y1 = det.y1.round();
      final x2 = det.x2.round();
      final y2 = det.y2.round();

      // Cyan-teal box
      final boxColor = img.ColorRgba8(0, 210, 190, 255);
      const thickness = 3;

      for (int t = 0; t < thickness; t++) {
        img.drawRect(
          image,
          x1: x1 - t, y1: y1 - t,
          x2: x2 + t, y2: y2 + t,
          color: boxColor,
        );
      }

      // Label background + text
      final label =
          '${det.label}  ${(det.confidence * 100).toStringAsFixed(0)}%';
      final labelY = math.max(0, y1 - 22);

      img.fillRect(
        image,
        x1: x1, y1: labelY,
        x2: x1 + label.length * 8 + 8,
        y2: labelY + 22,
        color: img.ColorRgba8(0, 210, 190, 230),
      );

      img.drawString(
        image,
        label,
        font: img.arial14,
        x: x1 + 4,
        y: labelY + 4,
        color: img.ColorRgba8(10, 10, 10, 255),
      );
    }
    return image;
  }
}
