# CallMind — conversation intelligence for Android and iOS

CallMind turns supported, user-authorized conversation recordings and imported audio into searchable transcripts and structured notes.

The mobile app uses Flutter for shared UI and native platform adapters for recording and call-event integration. Android is the first implementation target; iOS follows after the Android workflow is validated.

## Product decisions

- **Android first, iOS later.**
- Recordings are saved in app-private local storage before any AI processing.
- Users choose **Auto** or **Manual** processing mode.
- Auto mode queues a recording for cloud processing after recording stops, provided the user has enabled cloud processing consent and connectivity is available.
- Manual mode waits for the user to tap **Generate AI Notes**.
- Offline recordings remain local and pending.
- The original recording remains on the device after successful processing unless the user deletes it.
- Cloud AI uses a FastAPI service with server-side Whisper transcription and an LLM for structured conversation analysis.
- No multi-gigabyte AI model is bundled with the mobile app.
- Call detection and audio capture are separate capabilities. A detected call is not necessarily recordable.

## Call detection and recording limitations

The Android implementation will investigate supported Telecom APIs for eligible SIM-call events and supported OS signals for third-party VoIP apps. WhatsApp and other VoIP detection must be validated on real devices; universal detection is not promised.

Even when a call is detected, Android may not expose its audio to an ordinary third-party app. If no supported audio provider is available, the app displays **Recording unsupported**. It will not offer a speakerphone workaround or attempt covert capture.

The app supports explicit in-app microphone recording and user-selected audio imports. Any future calling-service integration must use documented APIs and obtain required consent.

## Processing flow

1. User records audio or imports an audio file.
2. The original audio is saved locally.
3. Auto mode queues processing after recording stops; Manual mode waits for the user's action.
4. The app checks consent and connectivity before upload.
5. Audio is sent over HTTPS to the FastAPI service.
6. Server-side Whisper generates a transcript.
7. An LLM extracts the topic, summary, key points, decisions, action items, and open questions.
8. Results are returned to the app and stored locally.
9. Temporary server-side audio handling follows a documented retention and deletion policy.

Cloud processing means audio leaves the device. The app must explain this before enabling Auto mode or starting a Manual upload. Do not describe the product as fully on-device or zero-cloud.

## Repository layout

- `apps/mobile` — Flutter application.
- `backend` — planned FastAPI service.
- `docs/ARCHITECTURE.md` — system design and delivery phases.
- `docs/PRIVACY.md` — consent, upload, retention, and deletion requirements.
- `.github/workflows/mobile-ci.yml` — mobile CI.

## Development status

The current mobile scaffold contains an in-app microphone recorder, audio import, playback, and a local audio library. AI processing, backend integration, native call detection, and call-audio providers are not yet implemented. CI must pass before treating the mobile scaffold as a validated build.

## Build

From the repository root:

```bash
cd apps/mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

An iOS build requires macOS and Xcode.

## Cost and model strategy

Whisper and the LLM will use open-source/self-hostable model options where practical. Open-source software does not make production inference or hosting free; compute and bandwidth costs must be measured before launch. Do not ship multi-gigabyte model weights inside the mobile application.

## Security

Never commit recordings, transcripts, model weights, API keys, signing keys, or secrets. See [Privacy and data handling](docs/PRIVACY.md).
