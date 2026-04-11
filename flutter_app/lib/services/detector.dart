import 'dart:io';
import 'dart:isolate';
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
  static const int _inputSize = 640;
  static const double _confidenceThreshold = 0.35;
  static const double _iouThreshold = 0.45;
  static const List<String> _classNames = ['fish-basket'];

  /// Run detection on [imageFile] using a background Isolate to prevent UI lag.
  Future<DetectionResult> detect(File imageFile) async {
    // 1. Load assets and files on the main thread (Isolates can't access rootBundle)
    final modelData = await rootBundle.load(_modelAsset);
    final modelBytes = modelData.buffer.asUint8List();
    final imageBytes = await imageFile.readAsBytes();

    // 2. Spawn an isolate to do the heavy lifting
    return await Isolate.run(() => _runInference(modelBytes, imageBytes));
  }

  /// This function runs entirely in a separate thread.
  static DetectionResult _runInference(Uint8List modelBytes, Uint8List imageBytes) {
    final interpreter = Interpreter.fromBuffer(modelBytes);
    interpreter.allocateTensors();

    try {
      // Get the input shape required by the model
      // Shape is usually [1, height, width, channels]
      final inputShape = interpreter.getInputTensor(0).shape;
      final int modelHeight = inputShape[1];
      final int modelWidth = inputShape[2];

      final original = img.decodeImage(imageBytes);
      if (original == null) throw Exception('Could not decode image.');

      // Pre-process using the model's actual expected dimensions
      final resized = img.copyResize(
        original,
        width: modelWidth,
        height: modelHeight,
        interpolation: img.Interpolation.linear,
      );
      final inputTensor = _imageToInputTensor(resized);

      // Prepare output buffer
      final outputTensor = interpreter.getOutputTensor(0);
      final outputShape = outputTensor.shape;
      final outputData = List.generate(
        outputShape[0],
        (_) => List.generate(
          outputShape[1],
          (_) => List.filled(outputShape[2], 0.0),
        ),
      );

      // Run inference
      interpreter.run(inputTensor, outputData);

      // Post-process
      final detections = _postProcess(outputData[0], original.width, original.height);

      // Draw annotations
      final annotated = _drawDetections(img.Image.from(original), detections);
      final jpegBytes = img.encodeJpg(annotated, quality: 92);

      return DetectionResult(
        annotatedImageBytes: Uint8List.fromList(jpegBytes),
        detections: detections,
      );
    } finally {
      interpreter.close();
    }
  }

  static List<List<List<List<int>>>> _imageToInputTensor(img.Image image) {
    return List.generate(1, (_) {
      return List.generate(image.height, (y) {
        return List.generate(image.width, (x) {
          final pixel = image.getPixel(x, y);
          return [pixel.r.toInt(), pixel.g.toInt(), pixel.b.toInt()];
        });
      });
    });
  }

  static List<Detection> _postProcess(List<List<double>> output, int origW, int origH) {
    final numAnchors = output[0].length;
    final numBoxCoords = 4;
    final numClasses = output.length - numBoxCoords;
    final List<Detection> candidates = [];

    for (int i = 0; i < numAnchors; i++) {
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

      final cx = output[0][i] / _inputSize;
      final cy = output[1][i] / _inputSize;
      final w  = output[2][i] / _inputSize;
      final h  = output[3][i] / _inputSize;

      candidates.add(Detection(
        x: (cx - w / 2).clamp(0.0, 1.0),
        y: (cy - h / 2).clamp(0.0, 1.0),
        width: w.clamp(0.0, 1.0),
        height: h.clamp(0.0, 1.0),
        confidence: bestScore,
        classIndex: bestClass,
        label: bestClass < _classNames.length ? _classNames[bestClass] : 'class_$bestClass',
      ));
    }
    return _nms(candidates);
  }

  static List<Detection> _nms(List<Detection> detections) {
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

  static double _iou(Detection a, Detection b) {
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

  static img.Image _drawDetections(img.Image image, List<Detection> detections) {
    for (final det in detections) {
      final x1 = (det.x * image.width).round();
      final y1 = (det.y * image.height).round();
      final x2 = ((det.x + det.width) * image.width).round();
      final y2 = ((det.y + det.height) * image.height).round();
      final boxColor = img.ColorRgba8(0, 210, 190, 255);

      for (int t = 0; t < 3; t++) {
        img.drawRect(image, x1: x1 - t, y1: y1 - t, x2: x2 + t, y2: y2 + t, color: boxColor);
      }

      final label = '${det.label} ${(det.confidence * 100).toStringAsFixed(0)}%';
      final labelY = math.max(0, y1 - 22);
      img.fillRect(image, x1: x1, y1: labelY, x2: x1 + label.length * 8 + 8, y2: labelY + 22, color: img.ColorRgba8(0, 210, 190, 230));
      img.drawString(image, label, font: img.arial14, x: x1 + 4, y: labelY + 4, color: img.ColorRgba8(10, 10, 10, 255));
    }
    return image;
  }
}

class DetectionResult {
  final Uint8List annotatedImageBytes;
  final List<Detection> detections;
  const DetectionResult({required this.annotatedImageBytes, required this.detections});
  int get count => detections.length;
}
