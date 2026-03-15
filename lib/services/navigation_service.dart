import 'package:geolocator/geolocator.dart';
import 'dart:async';

class NavigationService {
  StreamSubscription<Position>? _positionStream;
  Position? _currentPosition;
  double _lastHeading = 0;

  Future<void> startTracking(Function(String) onInstruction) async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    _positionStream =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 5,
          ),
        ).listen((Position position) {
          _currentPosition = position;
          _processNavigation(onInstruction);
        });
  }

  void _processNavigation(Function(String) onInstruction) {
    if (_currentPosition == null) return;

    // Logic for path following would go here.
    // For now, we provide simple orientation and movement feedback.
    final speed = _currentPosition!.speed;
    if (speed > 0.5) {
      final heading = _currentPosition!.heading;
      if ((heading - _lastHeading).abs() > 20) {
        if (heading > _lastHeading) {
          onInstruction("Slight right.");
        } else {
          onInstruction("Slight left.");
        }
        _lastHeading = heading;
      }
    }
  }

  void stopTracking() {
    _positionStream?.cancel();
  }
}
