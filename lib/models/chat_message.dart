enum MessageType { user, bot, system }

enum MessageStatus { sending, sent, failed, received }

class ChatMessage {
  final String id;
  final String text;
  final MessageType type;
  final DateTime timestamp;
  final MessageStatus status;

  const ChatMessage({
    required this.id,
    required this.text,
    required this.type,
    required this.timestamp,
    this.status = MessageStatus.received,
  });

  ChatMessage copyWith({
    String? id,
    String? text,
    MessageType? type,
    DateTime? timestamp,
    MessageStatus? status,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      text: text ?? this.text,
      type: type ?? this.type,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'type': type.name,
      'timestamp': timestamp.toIso8601String(),
      'status': status.name,
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String,
      text: json['text'] as String,
      type: MessageType.values.firstWhere((e) => e.name == json['type']),
      timestamp: DateTime.parse(json['timestamp'] as String),
      status: MessageStatus.values.firstWhere((e) => e.name == json['status']),
    );
  }
}

class WebSocketMessage {
  final String type;
  final Map<String, dynamic> data;

  const WebSocketMessage({
    required this.type,
    required this.data,
  });

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'data': data,
    };
  }

  factory WebSocketMessage.fromJson(Map<String, dynamic> json) {
    return WebSocketMessage(
      type: json['type'] as String,
      data: json['data'] as Map<String, dynamic>,
    );
  }

  factory WebSocketMessage.textMessage(String text) {
    return WebSocketMessage(
      type: 'text_message',
      data: {
        'text': text,
        'timestamp': DateTime.now().toIso8601String(),
      },
    );
  }

  factory WebSocketMessage.voiceMessage(String audioData) {
    return WebSocketMessage(
      type: 'voice_message',
      data: {
        'audio': audioData,
        'timestamp': DateTime.now().toIso8601String(),
      },
    );
  }
}