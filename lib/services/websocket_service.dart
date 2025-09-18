import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:web_socket_channel/status.dart' as status;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../models/chat_message.dart';

enum ConnectionStatus { disconnected, connecting, connected, error }

class WebSocketService {
  WebSocketChannel? _channel;
  final StreamController<ChatMessage> _messageController =
      StreamController<ChatMessage>.broadcast();
  final StreamController<ConnectionStatus> _connectionController =
      StreamController<ConnectionStatus>.broadcast();

  ConnectionStatus _status = ConnectionStatus.disconnected;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectAttempts = 5;
  static const Duration _reconnectDelay = Duration(seconds: 3);
  static const Duration _pingInterval = Duration(seconds: 30);

  // Agent configuration
  String _agentId = 'demo3_874513'; // Default agent ID

  // Callback for handling audio responses
  Function(String)? _onAudioResponse;

  // Callback for handling cognitive activities
  Function(Map<String, dynamic>)? _onCognitiveActivity;

  // Getters
  Stream<ChatMessage> get messages => _messageController.stream;
  Stream<ConnectionStatus> get connectionStatus => _connectionController.stream;
  ConnectionStatus get currentStatus => _status;
  bool get isConnected => _status == ConnectionStatus.connected;
  String get agentId => _agentId;

  // Set callback for audio response handling
  void setAudioResponseCallback(Function(String) callback) {
    _onAudioResponse = callback;
  }

  // Set callback for cognitive activity handling
  void setCognitiveActivityCallback(Function(Map<String, dynamic>) callback) {
    _onCognitiveActivity = callback;
  }

  // Set the agent ID to use for conversations
  void setAgentId(String agentId) {
    _agentId = agentId;
    log('Agent ID set to: $agentId');
  }

  Future<void> connect({String? url}) async {
    if (_status == ConnectionStatus.connecting) return;

    _updateStatus(ConnectionStatus.connecting);

    try {
      final wsUrl =
          // "wss://conv-websocket-hzdjbhaxe5gfa8ev.canadacentral-01.azurewebsites.net/";
          "ws://10.133.133.234:8000";

      log('Connectirng to WebSocket: $wsUrl');

      _channel = WebSocketChannel.connect(Uri.parse(wsUrl));

      // Listen for connection establishment
      await _channel!.ready;
      _updateStatus(ConnectionStatus.connected);
      _reconnectAttempts = 0;

      log('WebSocket connected successfully');

      // Send agent management message as first message
      await _sendAgentSelectionMessage();

      // Start periodic ping to keep connection alive
      _startPingTimer();

      // Listen to incoming messages
      _channel!.stream.listen(
        _handleMessage,
        onError: _handleError,
        onDone: _handleDisconnection,
      );
    } catch (e) {
      log('WebSocket connection error: $e');
      _updateStatus(ConnectionStatus.error);
      _scheduleReconnect();
    }
  }

  Future<void> _sendAgentSelectionMessage() async {
    try {
      final agentMessage = {
        "type": "agent_management",
        "action": "start_conversation",
        //"agent_id": _agentId,
        "agent_id": "dementia_assistant",
      };

      final jsonString = jsonEncode(agentMessage);
      _channel!.sink.add(jsonString);

      log('Sent agent selection message: $_agentId');

      // Add system message to indicate agent selection
      final chatMessage = ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        text: '🤖 Agent selected: $_agentId',
        type: MessageType.system,
        timestamp: DateTime.now(),
        status: MessageStatus.received,
      );
      _messageController.add(chatMessage);
    } catch (e) {
      log('Error sending agent selection message: $e');
    }
  }

  void _handleMessage(dynamic message) {
    try {
      log('Received message: $message');

      if (message is String) {
        try {
          final jsonData = jsonDecode(message);
          final messageType = jsonData['type'] as String?;

          switch (messageType) {
            case 'status':
              // Handle status messages from server (e.g., "Connected - Ready for text messages!")
              final statusText =
                  jsonData['message'] as String? ?? 'Status update';
              log('Server status: $statusText');
              // Optionally add as system message
              final statusMessage = ChatMessage(
                id: DateTime.now().millisecondsSinceEpoch.toString(),
                text: statusText,
                type: MessageType.system,
                timestamp: DateTime.now(),
                status: MessageStatus.received,
              );
              _messageController.add(statusMessage);
              break;

            case 'transcription':
              // Handle transcription echo from server
              final transcriptionText = jsonData['text'] as String? ?? '';
              log('Transcription received: $transcriptionText');
              // Don't add to chat as it's just confirmation of what user said
              break;

            case 'response':
              // Handle AI text response with potential cognitive activities
              final responseText = jsonData['text'] as String? ?? '';
              if (responseText.isNotEmpty) {
                final chatMessage = ChatMessage(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  text: responseText,
                  type: MessageType.bot,
                  timestamp: DateTime.now(),
                  status: MessageStatus.received,
                );
                _messageController.add(chatMessage);
              }

              // Check for cognitive activities
              final actions = jsonData['actions'] as List<dynamic>?;
              final hasCognitiveActivity =
                  jsonData['has_cognitive_activity'] as bool? ?? false;

              if (hasCognitiveActivity &&
                  actions != null &&
                  actions.isNotEmpty) {
                // Find clock drawing activity
                for (var action in actions) {
                  if (action['type'] == 'clock_drawing') {
                    log('Clock drawing activity detected');
                    _onCognitiveActivity?.call(action);
                    break;
                  }
                }
              }
              break;

            case 'audio_response':
              // Handle audio response (base64 encoded audio)
              final audioData = jsonData['audio'] as String?;
              if (audioData != null && audioData.isNotEmpty) {
                log('Audio response received (${audioData.length} characters)');
                // Call the audio response callback if set
                _onAudioResponse?.call(audioData);
              }
              break;

            case 'agent_selected':
              // Handle agent response messages
              final agentText = jsonData['message'] as String? ?? '';
              if (agentText.isNotEmpty) {
                final chatMessage = ChatMessage(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  text: agentText,
                  type: MessageType.bot,
                  timestamp: DateTime.now(),
                  status: MessageStatus.received,
                );
                _messageController.add(chatMessage);
              }
              break;

            case 'pong':
              // Handle ping response
              log('Pong received - connection alive');
              break;

            case 'error':
              // Handle error messages from server
              final errorText =
                  jsonData['message'] as String? ?? 'Unknown error';
              log('Server error: $errorText');
              final errorMessage = ChatMessage(
                id: DateTime.now().millisecondsSinceEpoch.toString(),
                text: '❌ $errorText',
                type: MessageType.system,
                timestamp: DateTime.now(),
                status: MessageStatus.received,
              );
              _messageController.add(errorMessage);
              break;

            default:
              log('Unknown message type: $messageType');
              // Fallback - treat as regular text message
              final text = jsonData['text'] as String? ?? jsonData.toString();
              final chatMessage = ChatMessage(
                id: DateTime.now().millisecondsSinceEpoch.toString(),
                text: text,
                type: MessageType.bot,
                timestamp: DateTime.now(),
                status: MessageStatus.received,
              );
              _messageController.add(chatMessage);
          }
        } catch (jsonError) {
          // If not JSON, treat as plain text (fallback)
          log('Non-JSON message received: $message');
          final chatMessage = ChatMessage(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            text: message,
            type: MessageType.bot,
            timestamp: DateTime.now(),
            status: MessageStatus.received,
          );
          _messageController.add(chatMessage);
        }
      }
    } catch (e) {
      log('Error handling message: $e');
    }
  }

  void _handleError(error) {
    log('WebSocket error: $error');
    _updateStatus(ConnectionStatus.error);
    _scheduleReconnect();
  }

  void _handleDisconnection() {
    log('WebSocket disconnected');
    if (_status != ConnectionStatus.disconnected) {
      _updateStatus(ConnectionStatus.disconnected);
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      log('Max reconnection attempts reached');
      return;
    }

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(_reconnectDelay, () {
      _reconnectAttempts++;
      log('Reconnection attempt $_reconnectAttempts');
      connect();
    });
  }

  Future<void> sendTextMessage(String text) async {
    if (!isConnected) {
      log('Cannot send message: WebSocket not connected');
      return;
    }

    try {
      // Send message in the format expected by your server
      final message = {'type': 'text_message', 'text': text};
      final jsonString = jsonEncode(message);

      _channel!.sink.add(jsonString);
      log('Sent text message: $text');

      // Add user message to stream
      final chatMessage = ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        text: text,
        type: MessageType.user,
        timestamp: DateTime.now(),
        status: MessageStatus.sent,
      );
      _messageController.add(chatMessage);
    } catch (e) {
      log('Error sending text message: $e');
    }
  }

  Future<void> sendDrawing(
    String base64Image,
    String activityType,
    Map<String, dynamic> parameters,
  ) async {
    if (!isConnected) {
      log('Cannot send drawing: WebSocket not connected');
      return;
    }

    try {
      final message = {
        'type': 'cognitive_activity_response',
        'action': activityType,
        'drawing_data': base64Image,
        'parameters': parameters,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };

      final jsonString = jsonEncode(message);
      _channel!.sink.add(jsonString);

      final submitMessage = {
        'type': 'text_message',
        'text': 'Submitted drawing for $activityType activity',
      };

      final submitJson = jsonEncode(submitMessage);
      _channel!.sink.add(submitJson);

      log('Sent drawing data for $activityType activity');

      // Add system message to indicate drawing was submitted
      final chatMessage = ChatMessage(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        text: '✏️ Drawing submitted',
        type: MessageType.system,
        timestamp: DateTime.now(),
        status: MessageStatus.sent,
      );
      _messageController.add(chatMessage);
    } catch (e) {
      log('Error sending drawing: $e');
    }
  }

  Future<void> sendPing() async {
    if (!isConnected) {
      log('Cannot send ping: WebSocket not connected');
      return;
    }

    try {
      final message = {'type': 'ping'};
      final jsonString = jsonEncode(message);
      _channel!.sink.add(jsonString);
      log('Sent ping to keep connection alive');
    } catch (e) {
      log('Error sending ping: $e');
    }
  }

  Future<void> resetConversation() async {
    if (!isConnected) {
      log('Cannot reset conversation: WebSocket not connected');
      return;
    }

    try {
      final message = {'type': 'reset_conversation'};
      final jsonString = jsonEncode(message);
      _channel!.sink.add(jsonString);
      log('Sent reset conversation request');
    } catch (e) {
      log('Error resetting conversation: $e');
    }
  }

  Future<void> sendVoiceMessage(String audioData) async {
    if (!isConnected) {
      log('Cannot send voice message: WebSocket not connected');
      return;
    }

    try {
      // For binary audio data, send it directly as bytes
      // Your server expects binary audio chunks for voice input
      _channel!.sink.add(audioData);
      log('Sent voice audio data');
    } catch (e) {
      log('Error sending voice message: $e');
    }
  }

  Future<void> sendAudioChunk(List<int> audioBytes) async {
    if (!isConnected) {
      log('Cannot send audio chunk: WebSocket not connected');
      return;
    }

    try {
      // Send binary audio data directly to server for processing
      _channel!.sink.add(audioBytes);
      log('Sent audio chunk (${audioBytes.length} bytes)');
    } catch (e) {
      log('Error sending audio chunk: $e');
    }
  }

  void _updateStatus(ConnectionStatus status) {
    _status = status;
    _connectionController.add(status);
    log('WebSocket status updated: ${status.name}');
  }

  void _startPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(_pingInterval, (timer) {
      if (isConnected) {
        sendPing();
      } else {
        timer.cancel();
      }
    });
  }

  void _stopPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = null;
  }

  Future<void> disconnect() async {
    log('Disconnecting WebSocket');
    _reconnectTimer?.cancel();
    _stopPingTimer();
    _updateStatus(ConnectionStatus.disconnected);

    await _channel?.sink.close(status.normalClosure);
    _channel = null;
  }

  void dispose() {
    disconnect();
    _messageController.close();
    _connectionController.close();
    _reconnectTimer?.cancel();
    _stopPingTimer();
  }
}
