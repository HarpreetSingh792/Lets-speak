/// Platform-neutral models for call detection and audio acquisition.
///
/// These contracts do not imply that Android or iOS can detect or record every
/// call type. Platform adapters must report unsupported capabilities honestly.
enum CallType {
  sim,
  whatsapp,
  otherVoip,
  inApp,
  importedAudio,
}

enum CallEventState {
  incoming,
  outgoing,
  ringing,
  active,
  ended,
  missed,
  unknown,
}

enum CaptureSupport {
  supported,
  unsupported,
  unknown,
}

enum AudioSourceKind {
  microphone,
  documentedCallAudio,
  importedFile,
}

class CallEvent {
  const CallEvent({
    required this.id,
    required this.type,
    required this.state,
    required this.occurredAt,
  });

  final String id;
  final CallType type;
  final CallEventState state;
  final DateTime occurredAt;
}

/// Describes whether an audio source is actually available for this call.
///
/// A detected call must never be treated as proof that its audio is accessible.
class AudioCapability {
  const AudioCapability({
    required this.support,
    this.source,
    this.reason,
  });

  final CaptureSupport support;
  final AudioSourceKind? source;
  final String? reason;

  bool get canRecord => support == CaptureSupport.supported;

  factory AudioCapability.unsupported(String reason) => AudioCapability(
        support: CaptureSupport.unsupported,
        reason: reason,
      );
}

/// Emits call lifecycle events only for call types the platform can observe.
abstract interface class CallDetectionProvider {
  Stream<CallEvent> get events;

  Future<bool> canObserve(CallType callType);
}

/// Acquires audio only through a documented, OS-permitted source.
///
/// Implementations must return an unsupported capability instead of using
/// speakerphone capture, private APIs, or accessibility-based workarounds.
abstract interface class CallAudioProvider {
  Future<AudioCapability> checkAvailability(CallType callType);

  Future<void> startRecording({
    required String sessionId,
    required CallType callType,
  });

  /// Returns the saved local file path, or null if no recording was produced.
  Future<String?> stopRecording();
}
