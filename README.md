# CallMind — private, on-device conversation intelligence

CallMind is a local-first mobile app for turning **user-provided, lawfully recorded or imported audio** into searchable transcripts and structured conversation notes.

The project targets Android and iOS from a shared Flutter codebase. Audio processing is designed to run entirely on the device. There is no application backend and no cloud transcription or LLM API in the product architecture.

> **Important platform limitation:** this app does not promise automatic capture of every cellular or third-party VoIP call. Android and iOS restrict access to call audio, and third-party apps generally cannot silently tap another app's call stream. The initial product supports in-app recording where the OS permits it, plus importing audio files that the user is authorized to process. Any call-recording workflow must be visible and obtain required consent.

## Product principles

- On-device processing by default; no audio, transcript, or summary upload.
- Explicit recording controls and clear recording-state indicators.
- User-controlled retention, export, and deletion.
- No hidden monitoring or covert recording.
- Cross-platform UI with native platform adapters where supported.

## Planned pipeline

1. Audio input: visible in-app recording (when supported) or user-selected audio import.
2. Preprocessing: format normalization, voice activity detection, chunking.
3. ASR: local Whisper-family inference via a mobile-compatible runtime (evaluate whisper.cpp).
4. Conversation analysis: timestamps, optional speaker diarization, topic/key-point/action extraction using a quantized on-device language model.
5. Storage: encrypted local database and app-private audio files.
6. UX: transcript review, summaries, search, export, retention controls.

## Repository layout

- `apps/mobile` — Flutter application (Android + iOS).
- `docs/ARCHITECTURE.md` — system design and implementation phases.
- `docs/PRIVACY.md` — privacy and consent requirements.
- `.github/workflows/mobile-ci.yml` — CI checks and platform build jobs.

## Development status

This repository initialization establishes the product specification and CI scaffold. It is **not yet a working recorder or AI transcription app**. Model integration, audio capture/import, local inference, encryption, and device testing are subsequent implementation milestones.

## Build

Install Flutter stable, then:

```bash
cd apps/mobile
flutter pub get
flutter analyze
flutter test
```

Generate native platform folders if they are not present:

```bash
flutter create . --platforms=android,ios
```

Build Android APK:

```bash
flutter build apk --release
```

Build iOS (requires macOS and Xcode):

```bash
flutter build ios --release --no-codesign
```

## Model and licensing

Do not bundle model weights until their licenses, redistribution terms, device memory footprint, latency, and language performance have been reviewed. Benchmark English, Hindi, Punjabi, and code-switching audio before selecting a default model. Fine-tuning is deferred until a measured quality gap and a properly licensed, consented dataset exist.

## Security

Never commit recordings, transcripts, model weights, signing keys, provisioning profiles, or secrets. See [Privacy and safety](docs/PRIVACY.md).
