# Privacy, consent, and data handling

Privacy is a product requirement, not a marketing claim. The agreed product architecture stores original recordings locally first and uses cloud AI only after the user has authorized processing.

## Data flow

- The app saves each supported recording in app-private storage before AI processing.
- Auto mode starts processing after recording stops only when the user has enabled cloud-processing consent.
- Manual mode waits for the user to tap **Generate AI Notes**.
- Both modes upload audio to the FastAPI service for server-side Whisper transcription and LLM analysis.
- Cloud processing means audio leaves the device. Do not describe the app as fully on-device, local-only, or zero-cloud.
- Offline recordings remain local and pending.
- Original recordings remain local after successful processing unless the user deletes them.

## Consent and recording controls

- Recording must be initiated by a clear user action.
- Show a persistent, understandable recording indicator and an immediate stop control.
- Obtain participant consent required by applicable law and platform rules.
- Explain cloud upload before enabling Auto mode and before the first Manual upload.
- Auto mode must not silently upload recordings created before cloud consent was granted.
- Switching modes must not silently upload existing recordings.
- Never record secretly, bypass OS privacy controls, or capture another app's audio through undocumented mechanisms.

## Call detection and unsupported recording

Call detection is separate from audio acquisition. A detected SIM, WhatsApp, or other VoIP call does not mean the app can access its audio.

- Use only documented OS APIs and supported integrations.
- Do not use private app APIs, hidden broadcasts, notification scraping, or Accessibility Service workarounds to capture calls.
- If the call is detected but no supported audio source exists, show **Recording unsupported**.
- Do not offer speakerphone recording as a workaround.
- Do not create an empty recording or imply that both sides of a call were captured when they were not.

## Local storage

- Store recordings and derived records in app-private storage.
- Encrypt recordings and sensitive local records at rest before production.
- Protect encryption keys with Android Keystore or Apple Keychain; never hardcode keys.
- Provide per-recording and bulk deletion of audio, transcripts, and summaries.
- Keep OS backup and cloud-sync behaviour under explicit user control.
- Avoid placing audio or transcript text in logs, crash reports, analytics, or notifications by default.

## Server processing

- Use HTTPS for uploads and API calls.
- Authenticate users and scope upload/job access to the owner.
- Validate file type, size, duration, and job ownership.
- Do not log audio, transcript text, or secrets.
- Define a short, explicit temporary-audio retention period and implement deletion after processing or cancellation.
- Provide a deletion path for server-side audio and derived data.
- Do not claim data is immediately or permanently deleted until that behaviour is implemented and tested.
- Keep model/provider selection and hosting costs transparent. Open-source models do not make compute free.

## Speaker identity

Diarization separates voices; it does not establish a person's legal identity. Use neutral labels such as Speaker 1 and Speaker 2. Do not implement voice identification or caller reputation features without a separate legal, privacy, and abuse review.

## Release gate

Before release:
- Verify upload consent and Auto/Manual behaviour with tests.
- Test cancellation, retry, and deletion.
- Verify server retention and deletion behaviour.
- Inspect network traffic to confirm only authorized content is uploaded.
- Audit logs, crash reports, and analytics for conversation data.
- Review Android/iOS permissions and call-detection policies.
- Have the consent flow and privacy notice reviewed for launch jurisdictions.
