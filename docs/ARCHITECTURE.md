# Architecture

## Product goals

- Flutter provides the shared presentation layer.
- Android is the first platform; iOS is a later platform adapter.
- Native Android Kotlin code owns Android-specific call-event and microphone integrations.
- Recordings are persisted locally before AI processing.
- AI transcription and conversation understanding run on a FastAPI backend when the user is online and has authorized upload.
- No multi-gigabyte AI model is bundled with the mobile app.
- Call detection, audio acquisition, local storage, and AI processing are independent modules.

## High-level system

```text
Flutter application
  |
  +-- Recording and import UI
  +-- Auto / Manual processing preference
  +-- Local recording library and playback
  +-- Transcript and notes review
  |
  v
Platform boundary (Flutter platform channels)
  |
  +-- Android Kotlin adapters (first)
  |     +-- CallDetectionProvider
  |     +-- CallAudioProvider
  |     +-- MicrophoneRecorder
  |
  +-- iOS Swift adapters (later)
  |
  v
Local audio repository
  +-- App-private audio files
  +-- Recording metadata and processing state
  +-- Pending upload queue
  |
  v
Processing policy
  +-- Auto: enqueue after recording stops
  +-- Manual: enqueue only after user taps Generate AI Notes
  +-- Both: require cloud-processing consent and network availability
  |
  v
HTTPS upload
  |
  v
FastAPI backend
  +-- Upload validation and job lifecycle
  +-- Server-side Whisper ASR
  +-- LLM conversation analysis
  +-- Retention and deletion controls
  |
  v
Flutter app stores transcript and structured notes locally
```

## Core domain interfaces

Keep the platform-neutral domain contracts in Dart and the platform-specific implementations behind adapters. Suggested concepts:

- `CallDetectionProvider`: emits call lifecycle events when the OS or an app integration provides them.
- `CallAudioProvider`: checks whether a given call type has a supported audio source and starts/stops that source.
- `AudioCapability`: describes supported, unsupported, or partially supported capture with a reason.
- `LocalAudioRepository`: persists original audio and metadata.
- `ProcessingPolicy`: evaluates Auto/Manual mode, consent, connectivity, and queue state.
- `TranscriptionRepository`: uploads authorized audio and retrieves processing results.

Do not make a successful call-detection event imply that audio capture is available.

## Phone app experience

The Android phone experience uses CallMind's own near-black glass surfaces with restrained emerald accents. Google Phone, Samsung Phone, and iPhone are functional references only; their visual layouts are not copied.

The phone workspace is split into Dial, Recents, Contacts, and AI Notes:
- Dial handles the generic and tel-scheme `ACTION_DIAL` intents and places SIM calls through Android Telecom.
- Recents reads the device call log only after the user grants call-history permission.
- Contacts reads device phone contacts only after the user grants contacts permission.
- Incoming and ongoing SIM calls are presented by the CallMind Telecom in-call service and a CallMind-styled call screen.
- Supported controls include answer, decline, hang up, mute, speaker routing, hold/unhold, and DTMF keypad. Device/OEM support can affect audio routing and call-control behaviour.

The default Phone role is distinct from the Caller ID & spam role. Do not request the latter unless a caller-identification/spam feature is actually implemented. Sideloaded builds may also require the user to explicitly allow Android restricted settings; CallMind cannot bypass this OS security step.

### Call recording capability

A third-party app holding the default dialer role does not thereby gain permission to capture both sides of a cellular call. Android's documented audio-input rules reserve voice-call capture for privileged, pre-installed apps with `CAPTURE_AUDIO_OUTPUT`. Therefore:
- Do not show a SIM call as recordable merely because it was detected or CallMind is the default dialer.
- Mark SIM-call recording as unsupported when no approved audio provider is available.
- Do not use speakerphone or microphone-only capture as a substitute for a complete two-party recording.
- Keep the existing explicit in-app microphone recorder and user-selected audio import separate from SIM call recording.

## Call detection

### Normal SIM calls

Investigate Android Telecom APIs, including the call-screening role where applicable. The implementation must respect role eligibility, OS-version behaviour, user permissions, and Play policy. A call-screening API is not a general call-audio API.

### WhatsApp and other VoIP calls

Android does not expose a universal public API that reliably reports every third-party VoIP call. Investigate only documented OS signals and supported integration surfaces. Validate behaviour across Android versions and OEM devices. Do not rely on private WhatsApp APIs, hidden broadcasts, notification scraping, or Accessibility Service workarounds.

### Audio acquisition

Detection and audio capture are separate. Ordinary microphone recording does not guarantee access to both sides of a SIM or VoIP call. Privileged call-audio sources are not available to ordinary third-party apps. AudioPlaybackCapture is not a general voice-call capture mechanism.

The app may record an explicit in-app microphone session and import user-selected audio. A future call-specific provider may be added only when a documented, policy-compliant source is available.

If a call is detected but no supported audio provider exists, report **Recording unsupported**. Do not offer speakerphone as a fallback. Do not create an empty or misleading recording.

## Recording and storage lifecycle

1. Recording starts only after a clear user action and required permission/consent.
2. Recording stops on an explicit stop action or a supported session end event.
3. Persist the original audio in app-private storage.
4. Persist metadata, source type, duration, and processing state.
5. Never delete the original automatically after AI processing.
6. Allow users to delete audio and derived data explicitly.

## Auto and Manual processing modes

Both modes always save the original recording locally first.

- **Auto:** after recording stops and the local file is safely committed, enqueue cloud processing automatically if cloud-processing consent is enabled. If offline, keep the job pending and retry when connectivity returns. Never silently upload recordings created before consent was granted.
- **Manual:** leave the recording local until the user taps **Generate AI Notes**. Then verify consent and connectivity before upload.
- Changing modes does not silently upload existing recordings.
- Users can cancel pending jobs and delete local recordings/results.

Auto mode means automatic processing after recording ends. It does not mean continuous or unattended microphone activation.

## Backend processing

The FastAPI backend will expose versioned endpoints for upload initiation, upload completion, job status, transcript retrieval, structured notes, and deletion. Uploads use HTTPS and authenticated, scoped access. Validate content type, file size, duration, ownership, and job state.

Processing stages:

1. Validate and temporarily stage authorized audio.
2. Run server-side Whisper ASR.
3. Preserve segment timestamps and language metadata where available.
4. Run an LLM with a strict response schema:
   - title and main topic
   - concise summary
   - key points
   - decisions
   - action items with owner/deadline only when stated
   - open questions
5. Link extracted claims to transcript segments/timestamps where possible.
6. Return results to the client.
7. Delete temporary audio according to the documented retention policy.

Open-source models can reduce licensing/API dependencies, but server compute, bandwidth, and hosting still have costs. Do not promise free production inference.

## Privacy and security

- Explain that cloud processing sends audio off-device.
- Obtain explicit cloud-processing consent before enabling Auto mode or starting a Manual upload.
- Use TLS, authentication, scoped upload authorization, and server-side access controls.
- Do not log audio, transcript text, or secrets.
- Define and implement server retention/deletion before launch; do not claim immediate deletion until verified.
- Store local audio and derived data in app-private storage. Add at-rest encryption and key management before production.
- Provide cancellation, per-recording deletion, and account/data deletion workflows.
- Obtain legally required participant consent and show a visible recording indicator.
- Never implement covert recording or OS privacy-control bypasses.

## Delivery phases

### Phase 0 — repository and CI
- Align documentation with the agreed hybrid architecture.
- Fix Flutter analyzer/test failures.
- Confirm Android debug/release build in CI.

### Phase 1 — Android audio foundation
- Keep explicit in-app microphone recording and user-selected import.
- Add robust local metadata/storage lifecycle.
- Add Auto/Manual mode settings and processing-state model (no cloud upload until consent and backend exist).

### Phase 2 — call detection contracts
- Add common call event and audio capability domain models.
- Implement eligible SIM-call event detection in Kotlin.
- Investigate WhatsApp/VoIP signals separately; publish only verified support.
- Return Recording unsupported when audio is unavailable.

### Phase 3 — FastAPI backend
- Add authenticated upload and job APIs.
- Add consent-aware upload queue and retry handling.

### Phase 4 — server-side AI
- Integrate Whisper ASR.
- Add LLM structured conversation extraction and transcript evidence.

### Phase 5 — privacy and hardening
- Implement encryption, retention/deletion, security review, network tests, and device testing.

### Phase 6 — iOS
- Add Swift adapters only for capabilities supported by public iOS APIs.
- Preserve the same cross-platform domain contracts and clearly expose platform limitations.
