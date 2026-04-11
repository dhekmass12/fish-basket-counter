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
  // Matches the notebook's conf=0.25 used during test inference
  static const double _confidenceThreshold = 0.25;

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
  // The TFLite NMS layer outputs normalized coordinates [0, 1]:
  //   row = [x1, y1, x2, y2, confidence, class_id]
  // where x/y values are relative to the input image size.
  // Multiply by the original image dimensions to get absolute pixel coords.
  List<Detection> _parseOutput(
    List<List<double>> output, // [300, 6]
    int origW,
    int origH,
  ) {
    final detections = <Detection>[];

    for (final row in output) {
      final confidence = row[4];
      if (confidence < _confidenceThreshold) continue;

      final classIndex = row[5].round().clamp(0, _classNames.length - 1);

      // Coordinates are normalised → scale directly to original image pixels
      final x1 = (row[0] * origW).clamp(0.0, origW.toDouble());
      final y1 = (row[1] * origH).clamp(0.0, origH.toDouble());
      final x2 = (row[2] * origW).clamp(0.0, origW.toDouble());
      final y2 = (row[3] * origH).clamp(0.0, origH.toDouble());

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
  // Box thickness and label size are proportional to image width so they
  // remain visible on high-resolution camera photos.
  img.Image _drawDetections(img.Image image, List<Detection> detections) {
    // Scale stroke width to image size (min 3 px, ~0.5 % of width)
    final thickness = math.max(3, (image.width * 0.005).round());
    final font = image.width > 1000 ? img.arial48 : img.arial24;
    final labelPad = image.width > 1000 ? 12 : 6;
    final labelH = image.width > 1000 ? 52 : 28;
    final charW = image.width > 1000 ? 26 : 14;

    final boxColor = img.ColorRgba8(0, 210, 190, 255);
    final bgColor = img.ColorRgba8(0, 180, 160, 220);
    final textColor = img.ColorRgba8(10, 10, 10, 255);

    for (final det in detections) {
      final x1 = det.x1.round();
      final y1 = det.y1.round();
      final x2 = det.x2.round();
      final y2 = det.y2.round();

      // Draw box border (multiple offset rects for thickness)
      for (int t = 0; t < thickness; t++) {
        img.drawRect(
          image,
          x1: x1 - t, y1: y1 - t,
          x2: x2 + t, y2: y2 + t,
          color: boxColor,
        );
      }

      // Label: "Basket  87%"
      final label =
          '${det.label}  ${(det.confidence * 100).toStringAsFixed(0)}%';
      final labelY = math.max(0, y1 - labelH);
      final labelW = label.length * charW + labelPad * 2;

      img.fillRect(
        image,
        x1: x1, y1: labelY,
        x2: x1 + labelW, y2: labelY + labelH,
        color: bgColor,
      );

      img.drawString(
        image,
        label,
        font: font,
        x: x1 + labelPad,
        y: labelY + labelPad,
        color: textColor,
      );
    }
    return image;
  }
}
