import 'dart:typed_data';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'config.dart';

class VisionService {
  late final GenerativeModel _model;

  VisionService() {
    _model = GenerativeModel(
      model: Config.geminiModel,
      apiKey: Config.geminiApiKey,
    );
  }

  Future<String> describeScene(Uint8List imageBytes) async {
    try {
      final content = [
        Content.multi([
          DataPart('image/jpeg', imageBytes),
          TextPart(
            'You are a guide for a blind person. Briefly and clearly describe the scene ahead. '
            'Focus on immediate hazards, path availability, and interesting landmarks. '
            'Keep it under 20 words and be very direct.',
          ),
        ]),
      ];

      print('Calling Gemini API for scene description...');
      final response = await _model.generateContent(content);
      return response.text ?? "I'm having trouble seeing right now.";
    } catch (e) {
      print('Gemini Full Error: $e');
      return "Vision system error. ${e.toString().split(':').last}";
    }
  }
}
