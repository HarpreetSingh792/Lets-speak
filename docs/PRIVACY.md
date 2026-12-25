# Privacy, consent, and data handling

Privacy is a product requirement, not a marketing claim.

## Data-flow commitment

The intended production architecture processes audio, transcripts, embeddings, and summaries locally on the device. The app must not transmit conversation content to our servers because the product has no conversation-processing backend.

The initial scaffold does not yet implement recording, transcription, encryption, or model inference. Do not describe those protections as implemented until the corresponding code has been reviewed and tested.

## Recording requirements

- Recording must be initiated by a clear user action.
- Show a persistent, understandable recording indicator and an immediate stop control.
- Obtain the consent required by the applicable law and the call platform.
- Never record secretly, bypass OS privacy controls, or capture another app's audio through undocumented mechanisms.
- Explain that participants may need to be notified or provide consent depending on jurisdiction and context.
- Provide a way to cancel processing and delete the source audio.

## Storage requirements

- Store files in app-private storage.
- Encrypt recordings and sensitive local records at rest.
- Protect encryption keys with Android Keystore or Apple Keychain; do not hardcode keys.
- Keep backups and OS cloud-sync behavior under explicit user control. A strict local-only promise requires disabling or clearly configuring cloud backup for sensitive app data.
- Provide per-recording and bulk deletion, including derived transcripts and summaries.
- Avoid placing audio or transcript text in logs, crash reports, analytics, notifications, or clipboard by default.

## Network policy

- No cloud transcription or summarization APIs.
- No upload of audio, transcripts, summaries, speaker embeddings, or conversation-derived metadata.
- Model downloads may use a network connection only after user initiation and with the model source, size, and license shown. Downloaded model files remain on device.
- CI may build source code but must never receive user recordings or model files.

## Speaker identity

Diarization separates voices; it does not establish a person's legal identity. Use neutral speaker labels. Do not build voice identification or caller reputation features without a separate legal, privacy, and abuse review.

## Release gate

Before release, verify network behavior with packet inspection, test deletion and backup behavior, audit logs, review platform permissions, and have the consent flow and privacy notice reviewed for launch jurisdictions.
