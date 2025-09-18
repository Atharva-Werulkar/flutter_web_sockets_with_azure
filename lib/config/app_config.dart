// Configuration file for API keys and settings
import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConfig {
  // Azure Speech Services Configuration
  static String get azureSpeechKey => dotenv.env['AZURE_SPEECH_KEY'] ?? '';
  static String get azureSpeechRegion =>
      dotenv.env['AZURE_SPEECH_REGION'] ?? '';
  static String get azureSpeechLanguage =>
      dotenv.env['AZURE_SPEECH_LANGUAGE'] ?? '';

  // WebSocket Configuration
  static String get websocketUrl => dotenv.env['WEBSOCKET_URL'] ?? '';

  // Voice Configuration
  static int get maxRecordingDuration =>
      int.tryParse(dotenv.env['MAX_RECORDING_DURATION'] ?? '') ?? 50;
  static String get defaultLanguage =>
      dotenv.env['DEFAULT_LANGUAGE'] ?? 'en-US';
}
