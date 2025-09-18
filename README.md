# Flutter Voice AI Chatbot (Azure Speech & WebSockets)

>An easy-to-use, cross-platform Flutter app for real-time voice chat with an AI assistant, powered by Azure Speech Services and WebSockets.

---

## 🚀 Features

- 🎤 **Voice Recording**: Record up to 50 seconds of audio
- 🗣️ **Speech-to-Text**: Accurate transcription using Azure Cognitive Services
- 💬 **Real-Time Chat**: Communicate with an AI backend via WebSockets
- 🔊 **Text-to-Speech**: Hear AI responses automatically
- 🖥️ **Cross-Platform**: Android, iOS, Web, Desktop
- 🔒 **Secure Config**: All secrets managed in a `.env` file

---

## 🛠️ Getting Started

### 1. Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.9.0 or newer)
- An Azure account with Speech resource ([Get keys here](https://portal.azure.com/))
- A running WebSocket server (see your backend requirements)

### 2. Clone the Repository

```bash
git clone https://github.com/Atharva-Werulkar/flutter_web_sockets_with_azure.git
cd flutter_web_sockets_with_azure
```

### 3. Install Dependencies

```bash
flutter pub get
```

### 4. Configure Environment Variables

Copy the example environment file and fill in your actual values:

```bash
cp .env.example .env
```

Then edit `.env` with your real credentials:

```env
AZURE_SPEECH_KEY=your-azure-speech-key
AZURE_SPEECH_REGION=your-azure-region
AZURE_SPEECH_LANGUAGE=en-US
WEBSOCKET_URL=ws://your-server:port
MAX_RECORDING_DURATION=50
DEFAULT_LANGUAGE=en-US
```

> **Security Note:** Never commit your `.env` file to version control. It's already in `.gitignore`.

### 5. Run the App

```bash
flutter run
```

---

## 📱 How to Use

1. **Start the app** and connect to your WebSocket backend.
2. **Tap and hold the microphone button** to record your voice (red = recording).
3. **Release to transcribe** (orange = Azure Speech processing).
4. **Wait for the AI response** (played back via TTS and shown in chat).
5. **Type messages** as an alternative to voice input.

---

## 🔑 Permissions

- **Android**: Microphone and Internet permissions are handled automatically.
- **iOS**: Microphone permission is requested at runtime.

---

## 🔄 Voice Interaction Flow

1. **Record** → Tap mic button (red)
2. **Transcribe** → Orange = Azure Speech processing
3. **Send** → Message sent to AI via WebSocket
4. **Receive** → AI response played via TTS

---

## 🧩 Technology Stack

- **Flutter**: UI framework
- **Azure Speech Services**: Speech-to-text
- **WebSocket**: Real-time communication
- **Flutter TTS**: Text-to-speech
- **Record**: Audio recording
- **flutter_dotenv**: Environment variable management

---

## ❓ Troubleshooting

- Make sure your `.env` file is present and filled out correctly.
- Ensure your Azure Speech key and region are valid.
- Check your WebSocket server is running and accessible.
- For platform-specific issues, see the [Flutter docs](https://docs.flutter.dev/).

---

## 📄 License

This project is licensed under the MIT License.
