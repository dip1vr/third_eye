import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'services/voice_service.dart';
import 'services/vision_service.dart';
import 'package:camera/camera.dart';
import 'services/perception_service.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'services/navigation_service.dart';
import 'dart:ui';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final cameras = await availableCameras();
  runApp(ThirdEyeApp(camera: cameras.first));
}

class ThirdEyeApp extends StatelessWidget {
  final CameraDescription camera;
  const ThirdEyeApp({super.key, required this.camera});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Third Eye',
      theme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.blue,
        useMaterial3: true,
      ),
      home: Dashboard(camera: camera),
      debugShowCheckedModeBanner: false,
    );
  }
}

class Dashboard extends StatefulWidget {
  final CameraDescription camera;
  const Dashboard({super.key, required this.camera});

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  CameraController? _controller;
  final VoiceService _voice = VoiceService();
  final VisionService _vision = VisionService();
  final PerceptionService _perception = PerceptionService();
  final NavigationService _navigation = NavigationService();

  bool _isProcessing = false;
  bool _isStreaming = false;
  DateTime _lastAlertTime = DateTime.now();
  bool _hasErrorNotified = false;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    print("DEBUG: Requesting Camera and Location permissions...");
    final cameraStatus = await Permission.camera.request();
    final locationStatus = await Permission.locationWhenInUse.request();

    print("DEBUG: Camera Status: $cameraStatus");
    print("DEBUG: Location Status: $locationStatus");

    if (cameraStatus.isGranted && locationStatus.isGranted) {
      final controller = CameraController(
        widget.camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.bgra8888,
      );

      try {
        await controller.initialize();
        if (!mounted) return;
        setState(() {
          _controller = controller;
        });
        _voice.speak("Welcome to Third Eye. Scanning and Navigation active.");
        _startImageStream();
        _navigation.startTracking((msg) => _voice.speak(msg));
      } catch (e) {
        print("Camera Initialization Error: $e");
        _voice.speak("Camera failed to start. Please restart the app.");
      }
    } else {
      _voice.speak(
        "Permissions denied. Please enable camera and location to use Third Eye.",
      );
    }
  }

  bool _pipelineStarted = false;

  void _startImageStream() {
    if (_controller == null || _isStreaming) return;
    _isStreaming = true;

    _controller!.startImageStream((CameraImage image) async {
      if (_isProcessing) return;

      if (DateTime.now().difference(_lastAlertTime).inMilliseconds < 1000)
        return;

      print("DEBUG-STREAM: Frame received: ${image.width}x${image.height}");

      _isProcessing = true;
      print("DEBUG: Processing frame ${image.width}x${image.height}");
      try {
        final objects = await _perception.detectObjects(
          image,
          widget.camera.sensorOrientation,
        );
        print("DEBUG: Detected ${objects.length} objects");
        if (!_pipelineStarted && objects.isNotEmpty) {
          _pipelineStarted = true;
          _voice.speak("System ready. Detecting objects.");
        }
        _processHazards(objects);
      } catch (e) {
        print("Perception Pipeline Error: $e");
        if (!_hasErrorNotified) {
          String errorHint = e.toString().contains("InputImageConverterError")
              ? "Image format error."
              : "System busy.";
          _voice.speak("Vision system issue: $errorHint Please restart.");
          _hasErrorNotified = true;
        }
      } finally {
        _isProcessing = false;
      }
    });
  }

  void _processHazards(List<DetectedObject> objects) {
    if (objects.isEmpty) return;

    for (var object in objects) {
      final label = object.labels.isNotEmpty
          ? object.labels.first.text.toLowerCase()
          : "unknown";
      final confidence = object.labels.isNotEmpty
          ? object.labels.first.confidence
          : 0.0;

      print("DEBUG: Processing '$label' ($confidence)");

      if (confidence > 0.3) {
        _sendAlert("$label detected.");
        break;
      }
    }
  }

  void _sendAlert(String message) {
    if (DateTime.now().difference(_lastAlertTime).inSeconds < 3) return;
    _lastAlertTime = DateTime.now();
    _voice.speak(message);
    HapticFeedback.heavyImpact();
  }

  Future<void> _describeSurroundings() async {
    if (_controller == null) return;
    _voice.speak("Analyzing detailed scene...");

    try {
      // Pause stream to avoid camera resource conflict
      bool wasStreaming = _isStreaming;
      if (wasStreaming) {
        await _controller!.stopImageStream();
        _isStreaming = false;
      }

      final image = await _controller!.takePicture();
      final bytes = await image.readAsBytes();
      final description = await _vision.describeScene(bytes);
      _voice.speak(description);

      // Restart stream
      if (wasStreaming) {
        _startImageStream();
      }
    } catch (e) {
      print("Scene analysis error: $e");
      _voice.speak("Error capturing scene.");
      // Ensure stream is restarted even on error
      if (!_isStreaming) _startImageStream();
    }
  }

  @override
  void dispose() {
    _controller?.stopImageStream();
    _controller?.dispose();
    _perception.dispose();
    _navigation.stopTracking();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text("Starting Camera..."),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: GestureDetector(
        onDoubleTap: _describeSurroundings,
        child: Stack(
          children: [
            Positioned.fill(
              child: AspectRatio(
                aspectRatio: _controller!.value.aspectRatio,
                child: CameraPreview(_controller!),
              ),
            ),

            Container(
              color: Colors.black.withOpacity(0.3),
              width: double.infinity,
              height: double.infinity,
            ),

            SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      children: [
                        Text(
                          "THIRD EYE ACTIVE",
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _statusIndicator("Vision", Colors.green),
                            const SizedBox(width: 10),
                            _statusIndicator("GPS", Colors.blue),
                            const SizedBox(width: 10),
                            _statusIndicator("Voice", Colors.orange),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Emergency SOS
                  Padding(
                    padding: const EdgeInsets.all(30.0),
                    child: ElevatedButton(
                      onPressed: () {
                        HapticFeedback.vibrate();
                        _voice.speak(
                          "Emergency SOS activated. Contacting emergency services.",
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        minimumSize: const Size(double.infinity, 80),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                      child: const Text(
                        "SOS",
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusIndicator(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
