# Architecture

## Goals
- Shared Android/iOS application with Flutter.
- All audio and language-model inference happens on the user's device.
- No application server, cloud ASR, cloud LLM, or telemetry containing conversation data.
- Audio sources are explicit user-initiated recording where the OS allows it, and user-selected imports.

## System overview

```text
User
  |
  v
Flutter presentation layer
  |-- Recording/import workflow
  |-- Transcript and notes review
  |-- Search, export, retention controls
  |
  v
Domain pipeline (platform-independent interfaces)
  |-- AudioSource
  |-- AudioNormalizer
  |-- VoiceActivityDetector
  |-- SpeechRecognizer
  |-- SpeakerAttributor (optional; confidence-aware)
  |-- ConversationSummarizer
  |
  v
On-device adapters
  |-- Native audio APIs
  |-- Whisper-compatible local ASR runtime
  |-- Quantized local summarization model
  |-- Encrypted local persistence
```

## Proposed pipeline

1. **Input** — capture only through an explicit, visible user action where supported; otherwise import a user-selected audio file.
2. **Normalization** — convert to the sample rate/channel format required by the selected model. Keep the original only if the user enables it.
3. **VAD and chunking** — identify speech regions and create bounded chunks while preserving offsets.
4. **ASR** — evaluate whisper.cpp on representative Android and iOS devices. Store segment text, timestamps, language, and confidence metadata when available.
5. **Speaker attribution** — optional diarization. Do not claim real-world identity from a voice; use neutral labels such as Speaker 1 and Speaker 2. Allow manual correction.
6. **Conversation understanding** — a local quantized LLM produces schema-constrained fields: title, topic, summary, key points, decisions, open questions, and action items. Every generated item should link to transcript evidence where possible.
7. **Review** — user edits and confirms generated notes. Never silently treat uncertain model output as fact.
8. **Persistence** — app-private storage, encryption with keys protected by Android Keystore / Apple Keychain, deletion controls and optional audio retention.

## Cross-platform strategy

Flutter provides the shared UI and domain layer. Native Android (Kotlin) and iOS (Swift) adapters will handle platform-specific audio APIs, background execution, secure key access, and model runtime integration. Use a narrow interface boundary so the ASR runtime can be replaced without rewriting the UI.

## Platform reality: call audio

The app cannot assume it can capture both sides of arbitrary cellular or third-party VoIP calls. Mobile operating systems sandbox applications and impose call-audio restrictions. iOS does not provide a general public API for a third-party app to tap cellular or another app's VoIP audio. Android behavior varies by OS version, OEM, role, and call path. Therefore:
- Do not implement covert or privileged capture workarounds.
- Do not claim universal call recording.
- Start with user-imported audio and an explicit in-app recorder for supported scenarios.
- Any integration with a calling/VoIP service must use that service's documented recording/export APIs and obtain required consent.

## Model selection and quality

Do not train ASR from scratch. Benchmark existing pretrained models first. Evaluate:
- Word error rate (WER) on consented test recordings.
- Names, numbers, dates, and domain vocabulary.
- Hindi/Punjabi/English and code-switching performance.
- Real-time factor, peak RAM, battery, thermal behavior, and model size.
- Summary factuality and evidence coverage.

Quantization is an inference optimization, not a guarantee of unchanged accuracy. Fine-tuning is a later experiment only if a measured gap exists and an appropriately licensed, consented dataset is available. Do not train on private user calls by default.

## Phased delivery

### Phase 0 — repository and CI
- Product specification, privacy requirements, Flutter scaffold, CI.
- Confirm clean Android and iOS builds.

### Phase 1 — audio MVP
- User-selected audio import.
- Visible in-app recording on supported devices.
- Playback, waveform/progress, cancellation and deletion.

### Phase 2 — local transcription
- Integrate mobile-compatible ASR runtime.
- Model download/import with checksum and license display.
- Offline transcription with timestamps and language selection.

### Phase 3 — notes
- Local summarizer and strict output schema.
- Topic, key points, decisions, action items, unresolved questions.
- Transcript-linked evidence and manual editing.

### Phase 4 — privacy and hardening
- Encrypted database and audio files.
- Key lifecycle, export/delete, crash-safe processing.
- Permission review, threat modeling, device and battery tests.

### Phase 5 — optional call-provider integrations
- Only documented integrations with clear consent and OS/service compliance.
