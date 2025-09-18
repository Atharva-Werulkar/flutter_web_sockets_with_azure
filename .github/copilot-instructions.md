# Flutter Voice AI Chatbot - AI Coding Agent Guide

## Project Overview
A Flutter voice-enabled AI chatbot application using WebSocket communication. Features real-time voice input/output with speech-to-text and text-to-speech capabilities.

**Package name**: `com.example.flutter_web_sockets`  
**Current state**: Fully implemented voice chatbot with WebSocket backend communication

## Architecture & Structure

### Core Application Structure
- **`lib/main.dart`**: Complete chat interface with voice controls and message display
- **`lib/services/websocket_service.dart`**: WebSocket connection management with auto-reconnection
- **`lib/services/voice_service.dart`**: Speech-to-text and text-to-speech functionality
- **`lib/models/chat_message.dart`**: Data models for messages and WebSocket communication

### Key Components
1. **WebSocketService**: Handles connection, messaging, and state management
2. **VoiceService**: Manages speech recognition and synthesis
3. **ChatHomePage**: Main UI with message bubbles and voice controls
4. **ChatMessage & WebSocketMessage**: Data structures for communication

## Development Workflows

### Build & Run Commands
```bash
flutter run                    # Debug mode - connects to dummy echo server
flutter run --release         # Release mode
flutter build apk             # Android APK build
flutter build ios             # iOS build (macOS only)
flutter build web             # Web build (voice features may be limited)
```

### Dependencies Management
```bash
flutter pub get               # Install dependencies
flutter pub upgrade           # Update packages
flutter clean                # Clean build cache
```

## WebSocket Implementation Details

### Current Configuration
- **Dummy URL**: `wss://echo.websocket.org` (for testing)
- **Message Format**: JSON with `type` and `data` fields
- **Auto-reconnection**: 5 attempts with 3-second delays
- **Connection States**: disconnected, connecting, connected, error

### Message Protocol
```dart
// Outgoing message structure
{
  "type": "text_message" | "voice_message",
  "data": {
    "text": "message content",
    "timestamp": "ISO8601 string"
  }
}

// Expected response format
{
  "type": "text_response" | "voice_response", 
  "data": {
    "text": "AI response"
  }
}
```

### Updating WebSocket URL
To connect to your actual AI service, update `_dummyUrl` in `websocket_service.dart`:
```dart
static const String _dummyUrl = 'wss://your-ai-server.com/ws';
```

## Voice Features Implementation

### Speech Recognition
- **Package**: `speech_to_text: ^7.0.0`
- **Features**: Real-time transcription, partial results, 30-second listen timeout
- **Languages**: Supports multiple locales (default: en_US)

### Text-to-Speech  
- **Package**: `flutter_tts: ^4.0.2`
- **Features**: Automatic bot response playback, configurable speech rate/pitch
- **Platform Support**: Android, iOS native engines

### Voice States
- `idle`: Ready for input
- `listening`: Active speech recognition
- `speaking`: Playing TTS audio
- `processing`: Converting speech to text

## Platform Configuration

### Android Permissions (AndroidManifest.xml)
```xml
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.MICROPHONE" />
<uses-permission android:name="android.permission.BLUETOOTH" />
<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" />
<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />
```

### iOS Permissions (Info.plist)
```xml
<key>NSMicrophoneUsageDescription</key>
<string>This app needs access to the microphone for voice chat with the AI assistant.</string>
<key>NSSpeechRecognitionUsageDescription</key>
<string>This app needs access to speech recognition to convert your voice to text for the AI chat.</string>
```

## UI/UX Patterns

### Chat Interface
- **Message Bubbles**: User (right, blue) vs Bot (left, gray)
- **Voice Button**: Circular mic button that changes to stop when listening
- **Status Indicators**: Connection status in app bar, voice state banner
- **Auto-scroll**: Messages automatically scroll to bottom

### Voice Interaction Flow
1. User taps microphone → Starts listening
2. Real-time speech transcription shown
3. When user stops speaking → Processes and sends message
4. Bot response received → Automatic TTS playback
5. Ready for next interaction

## Integration Points

### Backend API Requirements
Your WebSocket server should:
- Accept JSON messages with `type` and `data` fields
- Return responses in same JSON format
- Handle both `text_message` and `voice_message` types
- Provide `text_response` for TTS playback

### Error Handling
- **Network errors**: Auto-reconnection with exponential backoff
- **Permission errors**: User-friendly error messages and retry prompts
- **Voice errors**: Graceful fallback to text input
- **TTS errors**: Silent failure with visual indicators

## Development Environment

### Required Tools
- **Flutter SDK**: `^3.9.0`
- **Platform Tools**: Android Studio/Xcode for native debugging
- **Permissions**: Microphone access required for testing

### Testing Considerations
- **Physical Device**: Voice features require real device (not emulator)
- **Network**: WebSocket connection needs internet access
- **Permissions**: Grant microphone permissions on first run

## Customization Guide

### Modifying Voice Settings
In `voice_service.dart`:
```dart
await _flutterTts.setSpeechRate(0.5);    // Adjust speech speed
await _flutterTts.setPitch(1.0);         // Adjust voice pitch
await _flutterTts.setLanguage("en-US");  // Change language
```

### Updating Message UI
Message bubbles in `main.dart` `_buildMessageBubble()` method can be customized for:
- Colors and styling
- Avatar images
- Timestamp formats
- Message status indicators

### Adding Authentication
To add auth headers to WebSocket connection:
```dart
_channel = WebSocketChannel.connect(
  Uri.parse(wsUrl),
  protocols: ['protocol'],
  // Add headers here if needed
);
```

Focus on maintaining voice interaction responsiveness and robust WebSocket connection handling for optimal user experience.