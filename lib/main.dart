import 'dart:async';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'models/chat_message.dart';
import 'services/voice_service.dart';
import 'services/websocket_service.dart';
import 'widgets/drawing_canvas.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voice AI Chatbot',
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      home: const ChatHomePage(),
    );
  }
}

class ChatHomePage extends StatefulWidget {
  const ChatHomePage({super.key});

  @override
  State<ChatHomePage> createState() => _ChatHomePageState();
}

class _ChatHomePageState extends State<ChatHomePage>
    with WidgetsBindingObserver {
  final WebSocketService _webSocketService = WebSocketService();
  final VoiceService _voiceService = VoiceService();

  final List<ChatMessage> _messages = [];
  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  VoiceState _voiceState = VoiceState.idle;
  String _currentSpeechText = '';
  bool _isConversationActive = false;
  bool _hasAudioResponse = false; // Track if current response has audio
  String _selectedAgentId = 'dementia_assistant'; // Default agent ID

  // Drawing canvas state
  bool _showDrawingCanvas = false;
  Map<String, dynamic>? _currentDrawingActivity;

  StreamSubscription? _messageSubscription;
  StreamSubscription? _connectionSubscription;
  StreamSubscription? _speechSubscription;
  StreamSubscription? _voiceStateSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeServices().then((messages) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (var msg in messages) {
          _showSnackBar(msg['message'], isError: msg['isError']);
        }
      });
    });
  }

  Future<List<Map<String, dynamic>>> _initializeServices() async {
    final messages = <Map<String, dynamic>>[];

    // Configure OpenAI API key
    // if (!AppConfig.isOpenAIConfigured) {
    //   messages.add({
    //     'message':
    //         'OpenAI API key not configured. Voice transcription will not work.',
    //     'isError': true,
    //   });
    // } else {
    // VoiceService.configureOpenAI(AppConfig.openAIApiKey);
    // }

    // Initialize voice service
    final voiceInitialized = await _voiceService.initialize();
    if (!voiceInitialized) {
      messages.add({
        'message': 'Voice service initialization failed',
        'isError': true,
      });
    }

    // WebSocket will be connected when starting conversation
    // No longer connecting here

    return messages;
  }

  void _handleAudioResponse(String base64Audio) {
    setState(() {
      _hasAudioResponse = true;
    });
    _voiceService.playAudioResponse(base64Audio);
  }

  void _handleCognitiveActivity(Map<String, dynamic> activity) {
    log('Cognitive activity detected: ${activity['type']}');

    if (activity['type'] == 'clock_drawing') {
      setState(() {
        _currentDrawingActivity = activity;
        _showDrawingCanvas = true;
      });

      // Stop voice recording while drawing
      _voiceService.stopRecording();
    }
  }

  void _onDrawingSubmitted(String base64Image) {
    if (_currentDrawingActivity != null) {
      // Send drawing to WebSocket
      _webSocketService.sendDrawing(
        base64Image,
        _currentDrawingActivity!['activity_type'] ?? 'drawing',
        _currentDrawingActivity!['parameters'] ?? {},
      );

      // Hide drawing canvas
      setState(() {
        _showDrawingCanvas = false;
        _currentDrawingActivity = null;
      });

      // Resume voice recording after a short delay
      Future.delayed(const Duration(milliseconds: 1000), () {
        if (_isConversationActive && _voiceState == VoiceState.idle) {
          _startVoiceRecording();
        }
      });
    }
  }

  void _onDrawingCancelled() {
    setState(() {
      _showDrawingCanvas = false;
      _currentDrawingActivity = null;
    });

    // Resume voice recording
    if (_isConversationActive && _voiceState == VoiceState.idle) {
      _startVoiceRecording();
    }
  }

  String _getDrawingInstructions() {
    if (_currentDrawingActivity == null) return 'Draw on the canvas below';

    final parameters =
        _currentDrawingActivity!['parameters'] as Map<String, dynamic>?;
    if (parameters != null) {
      final format = parameters['format'] as String?;
      if (format != null) {
        return 'Please draw a clock and set the time to $format';
      }
    }

    return 'Please draw a clock as requested';
  }

  void _onNewMessage(ChatMessage message) {
    setState(() {
      _messages.add(message);
    });

    // Handle bot messages
    if (message.type == MessageType.bot && message.text.isNotEmpty) {
      // Reset audio response flag for new message
      _hasAudioResponse = false;

      // Use TTS as fallback after a short delay to allow audio response to be processed
      Future.delayed(const Duration(milliseconds: 100), () {
        log('Checking audio response for message: ${message.text}');
        if (!_hasAudioResponse && _voiceState == VoiceState.idle) {
          _voiceService.speak(message.text);
        }
      });
    }
  }

  void _onConnectionStatusChanged(ConnectionStatus status) {
    setState(() {
      _connectionStatus = status;
    });

    String message;
    bool isError = false;

    switch (status) {
      case ConnectionStatus.connected:
        message = 'Connected to AI chatbot';
        break;
      case ConnectionStatus.connecting:
        message = 'Connecting...';
        break;
      case ConnectionStatus.disconnected:
        message = 'Disconnected from server';
        isError = true;
        break;
      case ConnectionStatus.error:
        message = 'Connection error occurred';
        isError = true;
        break;
    }

    _showSnackBar(message, isError: isError);
  }

  void _onSpeechRecognized(String text) {
    setState(() {
      _currentSpeechText = text;
    });
  }

  void _onVoiceStateChanged(VoiceState state) {
    setState(() {
      _voiceState = state;
    });

    // When voice processing is complete, send the transcribed message
    if (state == VoiceState.processing && _currentSpeechText.isNotEmpty) {
      _sendMessage(_currentSpeechText);
      _currentSpeechText = '';
    }

    // Auto-start recording after AI finishes speaking (for continuous conversation)
    if (state == VoiceState.idle &&
        _isConversationActive &&
        _messages.isNotEmpty) {
      // Small delay before starting to listen again
      Future.delayed(const Duration(milliseconds: 100), () {
        if (_voiceState == VoiceState.idle && _isConversationActive) {
          _startVoiceRecording();
        }
      });
    }
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    await _webSocketService.sendTextMessage(text.trim());
  }

  void _startVoiceRecording() async {
    if (_voiceState == VoiceState.idle) {
      final started = await _voiceService.startRecording();
      if (!started) {
        _showSnackBar(
          'Could not start voice recording. Check microphone permissions.',
          isError: true,
        );
      }
    }
  }

  void _startConversation() async {
    // Set the selected agent ID before starting conversation
    _webSocketService.setAgentId(_selectedAgentId);

    // Connect to WebSocket
    await _webSocketService.connect();

    // Set audio response callback
    _webSocketService.setAudioResponseCallback(_handleAudioResponse);

    // Set cognitive activity callback
    _webSocketService.setCognitiveActivityCallback(_handleCognitiveActivity);

    // Subscribe to streams
    _messageSubscription = _webSocketService.messages.listen(_onNewMessage);
    _connectionSubscription = _webSocketService.connectionStatus.listen(
      _onConnectionStatusChanged,
    );
    _speechSubscription = _voiceService.speechStream.listen(
      _onSpeechRecognized,
    );
    _voiceStateSubscription = _voiceService.stateStream.listen(
      _onVoiceStateChanged,
    );

    setState(() {
      _isConversationActive = true;
    });
    // Start listening immediately when conversation begins
    _startVoiceRecording();
  }

  void _endConversation() {
    // Cancel all subscriptions
    _messageSubscription?.cancel();
    _connectionSubscription?.cancel();
    _speechSubscription?.cancel();
    _voiceStateSubscription?.cancel();

    _webSocketService.disconnect();
    setState(() {
      _isConversationActive = false;
      _messages.clear();
      _showDrawingCanvas = false; // Hide drawing canvas
      _currentDrawingActivity = null;
    });
    _voiceService.stopRecording();
    _voiceService.stopSpeaking();
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget mainContent;

    // Show start conversation screen if conversation is not active
    if (!_isConversationActive) {
      mainContent = _buildStartScreen();
    } else {
      // Show main conversation interface
      mainContent = _buildConversationScreen();
    }

    // Add drawing canvas overlay if needed
    return Stack(
      children: [
        mainContent,
        if (_showDrawingCanvas && _currentDrawingActivity != null)
          DrawingCanvas(
            title: 'Draw a Clock',
            instructions: _getDrawingInstructions(),
            parameters: _currentDrawingActivity!['parameters'] ?? {},
            onSubmitDrawing: _onDrawingSubmitted,
            onCancel: _onDrawingCancelled,
          ),
      ],
    );
  }

  Widget _buildStartScreen() {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.blue.shade50, Colors.white, Colors.blue.shade50],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // AI Assistant Avatar
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: Colors.blue.shade500,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.blue.withOpacity(0.3),
                      spreadRadius: 8,
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.smart_toy,
                  size: 60,
                  color: Colors.white,
                ),
              ),

              const SizedBox(height: 32),

              // Title
              const Text(
                'AI Voice Assistant',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),

              const SizedBox(height: 16),

              // Subtitle
              const Text(
                'Have a natural conversation with AI',
                style: TextStyle(fontSize: 16, color: Colors.grey),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              const Text(
                'Speak naturally - no need to press buttons',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey,
                  fontStyle: FontStyle.italic,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 48),

              // Connection Status
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _connectionStatus == ConnectionStatus.connected
                      ? Colors.green.withOpacity(0.1)
                      : Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _connectionStatus == ConnectionStatus.connected
                        ? Colors.green.withOpacity(0.3)
                        : Colors.red.withOpacity(0.3),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _connectionStatus == ConnectionStatus.connected
                          ? Icons.wifi
                          : _connectionStatus == ConnectionStatus.connecting
                          ? Icons.wifi_protected_setup
                          : Icons.wifi_off,
                      size: 16,
                      color: _connectionStatus == ConnectionStatus.connected
                          ? Colors.green[700]
                          : _connectionStatus == ConnectionStatus.connecting
                          ? Colors.orange[700]
                          : Colors.grey[600],
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _connectionStatus == ConnectionStatus.connected
                          ? 'Connected to AI'
                          : _connectionStatus == ConnectionStatus.connecting
                          ? 'Connecting...'
                          : 'Ready to connect',
                      style: TextStyle(
                        color: _connectionStatus == ConnectionStatus.connected
                            ? Colors.green[700]
                            : _connectionStatus == ConnectionStatus.connecting
                            ? Colors.orange[700]
                            : Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Agent Selection
              Container(
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.symmetric(horizontal: 32),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      spreadRadius: 2,
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Select AI Assistant',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedAgentId,
                      decoration: InputDecoration(
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: Colors.blue.shade500),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'dementia_assistant',
                          child: Row(
                            children: [
                              Icon(
                                Icons.elderly,
                                color: Colors.purple.shade400,
                              ),
                              const SizedBox(width: 12),
                              const Text('Dementia Assistant'),
                            ],
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'general_assistant',
                          child: Row(
                            children: [
                              Icon(
                                Icons.assistant,
                                color: Colors.blue.shade400,
                              ),
                              const SizedBox(width: 12),
                              const Text('General Assistant'),
                            ],
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'medical_assistant',
                          child: Row(
                            children: [
                              Icon(
                                Icons.medical_services,
                                color: Colors.red.shade400,
                              ),
                              const SizedBox(width: 12),
                              const Text('Medical Assistant'),
                            ],
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'therapy_assistant',
                          child: Row(
                            children: [
                              Icon(
                                Icons.psychology,
                                color: Colors.green.shade400,
                              ),
                              const SizedBox(width: 12),
                              const Text('Therapy Assistant'),
                            ],
                          ),
                        ),
                      ],
                      onChanged: (String? newValue) {
                        if (newValue != null) {
                          setState(() {
                            _selectedAgentId = newValue;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Start Conversation Button
              ElevatedButton(
                onPressed: _connectionStatus == ConnectionStatus.connecting
                    ? null
                    : _startConversation,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade500,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                  elevation: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_connectionStatus == ConnectionStatus.connecting)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      )
                    else
                      const Icon(Icons.call, size: 24),
                    const SizedBox(width: 12),
                    Text(
                      _connectionStatus == ConnectionStatus.connecting
                          ? 'Connecting...'
                          : 'Start Conversation',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConversationScreen() {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.call, size: 20),
            const SizedBox(width: 8),
            const Text('AI Assistant'),
          ],
        ),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          // End call button
          IconButton(
            icon: const Icon(Icons.call_end, color: Colors.red),
            onPressed: _endConversation,
            tooltip: 'End conversation',
          ),
          // Connection status with call-like styling
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _connectionStatus == ConnectionStatus.connected
                      ? Icons.call
                      : Icons.call_end,
                  color: _connectionStatus == ConnectionStatus.connected
                      ? Colors.green
                      : Colors.red,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  _connectionStatus == ConnectionStatus.connected
                      ? 'Connected'
                      : 'Disconnected',
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Theme.of(context).colorScheme.inversePrimary.withOpacity(0.1),
              Theme.of(context).scaffoldBackgroundColor,
            ],
          ),
        ),
        child: Column(
          children: [
            // Voice status indicator
            if (_voiceState != VoiceState.idle)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                color: _voiceState == VoiceState.recording
                    ? Colors.red.withOpacity(0.1)
                    : _voiceState == VoiceState.transcribing
                    ? Colors.orange.withOpacity(0.1)
                    : Colors.blue.withOpacity(0.1),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _voiceState == VoiceState.recording
                          ? Icons.mic
                          : _voiceState == VoiceState.transcribing
                          ? Icons.hourglass_empty
                          : _voiceState == VoiceState.speaking
                          ? Icons.volume_up
                          : Icons.hourglass_empty,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _voiceState == VoiceState.recording
                          ? 'Listening...'
                          : _voiceState == VoiceState.transcribing
                          ? 'Transcribing...'
                          : _voiceState == VoiceState.speaking
                          ? 'AI Speaking...'
                          : 'Processing...',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),

            // Main call interface - centered content
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Large animated voice visualizer
                    Container(
                      width: 200,
                      height: 200,
                      decoration: BoxDecoration(
                        color: _voiceState == VoiceState.recording
                            ? Colors.red
                            : _voiceState == VoiceState.transcribing
                            ? Colors.orange
                            : _voiceState == VoiceState.speaking
                            ? Colors.green
                            : Colors.blue.withOpacity(0.3),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color:
                                (_voiceState == VoiceState.recording
                                        ? Colors.red
                                        : _voiceState == VoiceState.transcribing
                                        ? Colors.orange
                                        : _voiceState == VoiceState.speaking
                                        ? Colors.green
                                        : Colors.blue)
                                    .withOpacity(0.3),
                            spreadRadius: _voiceState == VoiceState.recording
                                ? 12
                                : _voiceState == VoiceState.speaking
                                ? 8
                                : 4,
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(
                        _voiceState == VoiceState.recording
                            ? Icons.mic
                            : _voiceState == VoiceState.transcribing
                            ? Icons.hourglass_empty
                            : _voiceState == VoiceState.speaking
                            ? Icons.volume_up
                            : Icons.call,
                        color: Colors.white,
                        size: 80,
                      ),
                    ),

                    const SizedBox(height: 32),

                    // Status text
                    Text(
                      _voiceState == VoiceState.recording
                          ? 'Speak naturally...'
                          : _voiceState == VoiceState.transcribing
                          ? 'Processing your voice...'
                          : _voiceState == VoiceState.speaking
                          ? 'AI is responding...'
                          : 'Ready to listen',
                      style: TextStyle(
                        fontSize: 18,
                        color: Colors.grey[700],
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 16),

                    // Connection status
                    if (_connectionStatus != ConnectionStatus.connected)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.red.withOpacity(0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.warning, color: Colors.red, size: 16),
                            const SizedBox(width: 8),
                            Text(
                              'Connection Lost',
                              style: TextStyle(
                                color: Colors.red[700],
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 48),

                    // Call duration (placeholder)
                    Text(
                      '00:00',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom controls
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(
                  top: BorderSide(color: Colors.grey.withOpacity(0.3)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Mute button (placeholder)
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.mic_off, color: Colors.grey),
                      onPressed: () {}, // TODO: Implement mute
                    ),
                  ),

                  const SizedBox(width: 40),

                  // End call button - larger and more prominent
                  Container(
                    width: 80,
                    height: 80,
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.call_end, color: Colors.white),
                      iconSize: 32,
                      onPressed: _endConversation,
                    ),
                  ),

                  const SizedBox(width: 40),

                  // Speaker button (placeholder)
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.2),
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.volume_up, color: Colors.grey),
                      onPressed: () {}, // TODO: Implement speaker toggle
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _voiceService.stopRecording();
      _voiceService.stopSpeaking();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _messageSubscription?.cancel();
    _connectionSubscription?.cancel();
    _speechSubscription?.cancel();
    _voiceStateSubscription?.cancel();
    _webSocketService.dispose();
    _voiceService.dispose();
    super.dispose();
  }
}
