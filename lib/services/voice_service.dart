import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:audioplayers/audioplayers.dart';
import 'package:azure_speech_recognition_null_safety_fix/azure_speech_recognition_null_safety_fix.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/app_config.dart';

enum VoiceState { idle, recording, transcribing, speaking, processing }

class VoiceService {
  static final VoiceService _instance = VoiceService._internal();
  factory VoiceService() => _instance;
  VoiceService._internal();

  // Azure Speech Recognition instance
  late AzureSpeechRecognition _azureSpeech;

  late FlutterTts _flutterTts;
  late AudioPlayer _audioPlayer;

  final StreamController<String> _speechController =
      StreamController<String>.broadcast();
  final StreamController<VoiceState> _stateController =
      StreamController<VoiceState>.broadcast();

  VoiceState _currentState = VoiceState.idle;
  bool _isInitialized = false;
  String _currentTranscription = '';
  Timer? _recordingTimeoutTimer;

  // Getters
  Stream<String> get speechStream => _speechController.stream;
  Stream<VoiceState> get stateStream => _stateController.stream;
  VoiceState get currentState => _currentState;
  bool get isInitialized => _isInitialized;

  Future<bool> initialize() async {
    if (_isInitialized) return true;

    try {
      log('Initializing VoiceService with Azure Speech Recognition...');

      // // Check Azure configuration
      // if (!AppConfig.isAzureConfigured) {
      //   log(
      //     'Azure Speech Services not configured. Please update app_config.dart',
      //   );
      //   return false;
      // }

      // Initialize Azure Speech Recognition
      _azureSpeech = AzureSpeechRecognition();
      AzureSpeechRecognition.initialize(
        AppConfig.azureSpeechKey,
        AppConfig.azureSpeechRegion,
        lang: AppConfig.azureSpeechLanguage,
        timeout: "3000",
      );

      log(
        'Azure Speech Recognition initialized with region: ${AppConfig.azureSpeechRegion}',
      );

      // Initialize Text-to-Speech
      _flutterTts = FlutterTts();
      await _flutterTts.setLanguage(AppConfig.azureSpeechLanguage);
      await _flutterTts.setSpeechRate(0.5);
      await _flutterTts.setVolume(1.0);
      await _flutterTts.setPitch(1.0);

      // Set up TTS handlers
      _flutterTts.setStartHandler(() {
        _updateState(VoiceState.speaking);
      });

      _flutterTts.setCompletionHandler(() {
        _updateState(VoiceState.idle);
      });

      _flutterTts.setErrorHandler((msg) {
        log('TTS Error: $msg');
        _updateState(VoiceState.idle);
      });

      // Initialize Audio Player for playing server audio responses
      _audioPlayer = AudioPlayer();
      await _setupAudioPlayer();

      // Check microphone permission
      final micPermission = await Permission.microphone.request();
      if (micPermission != PermissionStatus.granted) {
        log('Microphone permission not granted');
        return false;
      }

      _isInitialized = true;
      _updateState(VoiceState.idle);
      log('Voice service initialized successfully with Azure STT');
      return true;
    } catch (e) {
      log('Error initializing voice service: $e');
      return false;
    }
  }

  Future<void> _setupAudioPlayer() async {
    // Set up audio player event handlers
    _audioPlayer.onPlayerStateChanged.listen((state) {
      if (state == PlayerState.playing) {
        _updateState(VoiceState.speaking);
      } else if (state == PlayerState.completed ||
          state == PlayerState.stopped) {
        _updateState(VoiceState.idle);
      }
    });

    _audioPlayer.onPlayerComplete.listen((event) {
      _updateState(VoiceState.idle);
    });
  }

  Future<bool> requestMicrophonePermission() async {
    final status = await Permission.microphone.request();
    return status == PermissionStatus.granted;
  }

  Future<bool> startRecording() async {
    if (!_isInitialized) {
      log('Voice service not initialized');
      return false;
    }

    if (_currentState == VoiceState.recording) {
      return true;
    }

    // Stop any ongoing speech
    if (_currentState == VoiceState.speaking) {
      await stopSpeaking();
    }

    try {
      log('Starting Azure Speech Recognition...');
      _updateState(VoiceState.recording);

      // Set up Azure Speech Recognition callbacks
      _azureSpeech.setFinalTranscription((text) {
        log('Final transcription received: $text');
        _currentTranscription = text.trim();
        if (_currentTranscription.isNotEmpty) {
          _speechController.add(_currentTranscription);
          _updateState(VoiceState.processing);
        } else {
          _updateState(VoiceState.idle);
        }
        _cancelRecordingTimeout();
      });

      // Start Azure simple voice recognition
      AzureSpeechRecognition.simpleVoiceRecognition();

      log('Azure Speech Recognition started successfully');
      _updateState(VoiceState.recording);

      // Set a timeout to stop recording if no speech is detected
      _recordingTimeoutTimer = Timer(Duration(seconds: 30), () {
        log('Recording timeout - stopping Azure Speech Recognition');
        stopRecording();
      });

      return true;
    } catch (e) {
      log('Error starting Azure Speech Recognition: $e');
      _updateState(VoiceState.idle);
      return false;
    }
  }

  void _cancelRecordingTimeout() {
    _recordingTimeoutTimer?.cancel();
    _recordingTimeoutTimer = null;
  }

  Future<void> stopRecording() async {
    if (_currentState != VoiceState.recording) return;

    try {
      log('Stopping Azure Speech Recognition...');
      _updateState(VoiceState.transcribing);
      _cancelRecordingTimeout();

      //stop the microphone input
      //stop the mic

      // Note: For simple voice recognition, it stops automatically on silence
      // No explicit stop method needed for simpleVoiceRecognition

      log('Azure Speech Recognition will stop on silence detection');
    } catch (e) {
      log('Error with Azure Speech Recognition: $e');
      _updateState(VoiceState.idle);
    }
  }

  // Legacy method for backward compatibility
  Future<bool> startListening() async {
    return await startRecording();
  }

  // Legacy method for backward compatibility
  Future<void> stopListening() async {
    await stopRecording();
  }

  Future<void> playAudioResponse(String base64Audio) async {
    if (!_isInitialized) {
      log('Voice service not initialized');
      return;
    }

    try {
      // Don't stop recording - allow overlapping for natural conversation flow
      // Only stop TTS if it's currently speaking
      if (_currentState == VoiceState.speaking) {
        await _flutterTts.stop();
      }

      log('Playing audio response from server (optimized)...');

      // Immediate state change for better UX
      _updateState(VoiceState.speaking);

      // Decode base64 audio data
      final audioBytes = base64Decode(base64Audio);
      log('Decoded audio data: ${audioBytes.length} bytes');

      // Use BytesSource for faster, memory-based playback (no file I/O)
      await _audioPlayer.play(BytesSource(audioBytes));
      log('Playing server audio response from memory');

      // No file cleanup needed since we're using memory-based playback
    } catch (e) {
      log('Error playing audio response: $e');
      _updateState(VoiceState.idle);
    }
  }

  Future<void> speak(String text) async {
    if (!_isInitialized) {
      log('Voice service not initialized');
      return;
    }

    if (text.trim().isEmpty) return;

    try {
      // Stop recording if active
      if (_currentState == VoiceState.recording) {
        await stopRecording();
      }

      _updateState(VoiceState.speaking);
      await _flutterTts.speak(text);
      log('Speaking: $text');
    } catch (e) {
      log('Error speaking text: $e');
      _updateState(VoiceState.idle);
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _flutterTts.stop();
      await _audioPlayer.stop();
      _updateState(VoiceState.idle);
      log('Stopped speaking');
    } catch (e) {
      log('Error stopping speech: $e');
    }
  }

  void _updateState(VoiceState state) {
    _currentState = state;
    _stateController.add(state);
    log('Voice state updated: ${state.name}');
  }

  Future<void> setLanguage(String localeId) async {
    await _flutterTts.setLanguage(localeId.replaceAll('_', '-'));
  }

  // Method to configure Azure Speech Services
  static void configureAzure(String speechKey, String region) {
    log('Azure Speech Services configured for region: $region');
  }

  void dispose() {
    log('Disposing VoiceService...');
    _recordingTimeoutTimer?.cancel();
    _cancelRecordingTimeout();
    stopRecording();
    stopSpeaking();
    // Azure simple voice recognition stops automatically
    _speechController.close();
    _stateController.close();
    _audioPlayer.dispose();
    _isInitialized = false;
  }
}
