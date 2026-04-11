import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

// YOLO11n detection result for a single bounding box
class Detection {
  final double x, y, width, height; // normalised [0,1] relative to original image
  final double confidence;
  final int classIndex;
  final String label;

  const Detection({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.confidence,
    required this.classIndex,
    required this.label,
  });
}

class FishDetector {
  static const String _modelAsset = 'assets/models/int8.tflite';

  // YOLO11n INT8 expects 640×640 input
  static const int _inputSize = 640;
  static const double _confidenceThreshold = 0.35;
  static const double _iouThreshold = 0.45;

  // Class names – single-class model trained on fish baskets
  static const List<String> _classNames = ['fish-basket'];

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
  /// Run detection on [imageFile] and return the annotated image bytes (JPEG).
  Future<DetectionResult> detect(File imageFile) async {
    await init();

    final rawBytes = await imageFile.readAsBytes();
    final original = img.decodeImage(rawBytes);
    if (original == null) throw Exception('Could not decode image.');

    // Pre-process
    final resized = img.copyResize(
      original,
      width: _inputSize,
      height: _inputSize,
      interpolation: img.Interpolation.linear,
    );
    final inputTensor = _imageToInputTensor(resized);

    // Prepare output buffer: YOLO11n → [1, 5+num_classes, 8400]
    // For a single-class model that is [1, 5, 8400].
    // We query the actual shape at runtime to be safe.
    final outputShape = _interpreter!.getOutputTensor(0).shape;
    final outputData = List.generate(
      outputShape[0],
      (_) => List.generate(
        outputShape[1],
        (_) => List.filled(outputShape[2], 0.0),
      ),
    );

    // Run inference
    _interpreter!.run(inputTensor, outputData);

    // Post-process
    final detections = _postProcess(outputData[0], original.width, original.height);

    // Draw annotations on a copy of the original image
    final annotated = _drawDetections(img.Image.from(original), detections);
    final jpegBytes = img.encodeJpg(annotated, quality: 92);

    return DetectionResult(
      annotatedImageBytes: Uint8List.fromList(jpegBytes),
      detections: detections,
    );
  }

  // ─── Pre-process ──────────────────────────────────────────────────────────
  List<List<List<List<int>>>> _imageToInputTensor(img.Image image) {
    return List.generate(1, (_) {
      return List.generate(image.height, (y) {
        return List.generate(image.width, (x) {
          final pixel = image.getPixel(x, y);
          // INT8 model expects uint8 [0,255]
          return [
            pixel.r.toInt(),
            pixel.g.toInt(),
            pixel.b.toInt(),
          ];
        });
      });
    });
  }

  // ─── Post-process ─────────────────────────────────────────────────────────
  /// Decodes YOLO11 output tensor of shape [5+C, 8400] into [Detection] list.
  List<Detection> _postProcess(
    List<List<double>> output, // [5+C, 8400]
    int origW,
    int origH,
  ) {
    final numAnchors = output[0].length;        // 8400
    final numBoxCoords = 4;                      // cx, cy, w, h
    final numClasses = output.length - numBoxCoords;

    final List<Detection> candidates = [];

    for (int i = 0; i < numAnchors; i++) {
      // Find best class
      int bestClass = 0;
      double bestScore = 0;
      for (int c = 0; c < numClasses; c++) {
        final score = output[numBoxCoords + c][i];
        if (score > bestScore) {
          bestScore = score;
          bestClass = c;
        }
      }

      if (bestScore < _confidenceThreshold) continue;

      // YOLO outputs are normalised to the *input* size (640×640)
      final cx = output[0][i] / _inputSize;
      final cy = output[1][i] / _inputSize;
      final w  = output[2][i] / _inputSize;
      final h  = output[3][i] / _inputSize;

      final x = (cx - w / 2).clamp(0.0, 1.0);
      final y = (cy - h / 2).clamp(0.0, 1.0);

      candidates.add(Detection(
        x: x,
        y: y,
        width: w.clamp(0.0, 1.0),
        height: h.clamp(0.0, 1.0),
        confidence: bestScore,
        classIndex: bestClass,
        label: bestClass < _classNames.length
            ? _classNames[bestClass]
            : 'class_$bestClass',
      ));
    }

    return _nms(candidates);
  }

  // ─── Non-maximum suppression ───────────────────────────────────────────────
  List<Detection> _nms(List<Detection> detections) {
    detections.sort((a, b) => b.confidence.compareTo(a.confidence));
    final kept = <Detection>[];

    for (final det in detections) {
      bool suppressed = false;
      for (final k in kept) {
        if (_iou(det, k) > _iouThreshold) {
          suppressed = true;
          break;
        }
      }
      if (!suppressed) kept.add(det);
    }
    return kept;
  }

  double _iou(Detection a, Detection b) {
    final ax2 = a.x + a.width;
    final ay2 = a.y + a.height;
    final bx2 = b.x + b.width;
    final by2 = b.y + b.height;

    final ix1 = math.max(a.x, b.x);
    final iy1 = math.max(a.y, b.y);
    final ix2 = math.min(ax2, bx2);
    final iy2 = math.min(ay2, by2);

    if (ix2 <= ix1 || iy2 <= iy1) return 0.0;

    final intersection = (ix2 - ix1) * (iy2 - iy1);
    final union = a.width * a.height + b.width * b.height - intersection;
    return union <= 0 ? 0.0 : intersection / union;
  }

  // ─── Draw annotations ─────────────────────────────────────────────────────
  img.Image _drawDetections(img.Image image, List<Detection> detections) {
    for (final det in detections) {
      final x1 = (det.x * image.width).round();
      final y1 = (det.y * image.height).round();
      final x2 = ((det.x + det.width) * image.width).round();
      final y2 = ((det.y + det.height) * image.height).round();

      // Box colour: vivid cyan-teal
      final boxColor = img.ColorRgba8(0, 210, 190, 255);
      const thickness = 3;

      // Draw rectangle border (multiple lines for thickness)
      for (int t = 0; t < thickness; t++) {
        img.drawRect(
          image,
          x1: x1 - t, y1: y1 - t, x2: x2 + t, y2: y2 + t,
          color: boxColor,
        );
      }

      // Label text background
      final label =
          '${det.label}  ${(det.confidence * 100).toStringAsFixed(0)}%';
      final labelY = math.max(0, y1 - 22);

      img.fillRect(
        image,
        x1: x1,
        y1: labelY,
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

class DetectionResult {
  final Uint8List annotatedImageBytes;
  final List<Detection> detections;

  const DetectionResult({
    required this.annotatedImageBytes,
    required this.detections,
  });

  int get count => detections.length;
}
