import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'dart:ui';
import 'dart:typed_data';

class PerceptionService {
  late ObjectDetector _objectDetector;
  bool _isInitialized = false;

  PerceptionService() {
    _initDetector();
  }

  Future<void> _initDetector() async {
    final options = ObjectDetectorOptions(
      mode: DetectionMode.stream,
      classifyObjects: true,
      multipleObjects: true,
    );
    _objectDetector = ObjectDetector(options: options);
    _isInitialized = true;
  }

  Future<List<DetectedObject>> detectObjects(
    CameraImage image,
    int sensorOrientation,
  ) async {
    if (!_isInitialized) return [];

    try {
      final inputImage = _inputImageFromCameraImage(image, sensorOrientation);
      if (inputImage == null) return [];

      final objects = await _objectDetector.processImage(inputImage);

      if (objects.isEmpty) {
        // Log basic frame info if nothing detected
        print(
          "DEBUG-VISION: 0 objects in ${image.width}x${image.height} frame. Format: ${image.format.group}",
        );
      } else {
        for (var obj in objects) {
          final labels = obj.labels
              .map((l) => "${l.text} (${l.confidence.toStringAsFixed(2)})")
              .join(", ");
          print(
            "DEBUG-VISION: Detected at [${obj.boundingBox.left.toInt()}, ${obj.boundingBox.top.toInt()}] Labels: $labels",
          );
        }
      }

      return objects;
    } catch (e) {
      print("ML Kit Detection Error: $e");
      rethrow;
    }
  }

  InputImage? _inputImageFromCameraImage(
    CameraImage image,
    int sensorOrientation,
  ) {
    if (image.planes.isEmpty) return null;

    final int width = image.width;
    final int height = image.height;

    InputImageRotation rotation;
    switch (sensorOrientation) {
      case 0:
        rotation = InputImageRotation.rotation0deg;
        break;
      case 90:
        rotation = InputImageRotation.rotation90deg;
        break;
      case 180:
        rotation = InputImageRotation.rotation180deg;
        break;
      case 270:
        rotation = InputImageRotation.rotation270deg;
        break;
      default:
        rotation = InputImageRotation.rotation90deg;
    }

    if (image.format.group == ImageFormatGroup.bgra8888) {
      final plane = image.planes.first;
      return InputImage.fromBytes(
        bytes: plane.bytes,
        metadata: InputImageMetadata(
          size: Size(width.toDouble(), height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.bgra8888,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
    }

    try {
      final bytes = _convertToNV21(image);
      return InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(width.toDouble(), height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: width,
        ),
      );
    } catch (e) {
      print("Conversion error: $e");
      return null;
    }
  }

  Uint8List _convertToNV21(CameraImage image) {
    final int width = image.width;
    final int height = image.height;
    final int ySize = width * height;
    final int uvSize = (width ~/ 2) * (height ~/ 2) * 2;
    final Uint8List nv21 = Uint8List(ySize + uvSize);

    final yPlane = image.planes[0];
    final int yRowStride = yPlane.bytesPerRow;
    for (int y = 0; y < height; y++) {
      nv21.setRange(y * width, (y + 1) * width, yPlane.bytes, y * yRowStride);
    }

    final uPlane = image.planes[1];
    final vPlane = image.planes[2];
    final int uvWidth = width ~/ 2;
    final int uvHeight = height ~/ 2;
    final int uvRowStride = uPlane.bytesPerRow;
    final int? uvPixelStride = uPlane.bytesPerPixel;

    int pos = ySize;
    for (int y = 0; y < uvHeight; y++) {
      for (int x = 0; x < uvWidth; x++) {
        final int uvIndex = y * uvRowStride + x * (uvPixelStride ?? 1);
        nv21[pos++] = vPlane.bytes[uvIndex];
        nv21[pos++] = uPlane.bytes[uvIndex];
      }
    }
    return nv21;
  }

  void dispose() {
    _objectDetector.close();
  }
}
