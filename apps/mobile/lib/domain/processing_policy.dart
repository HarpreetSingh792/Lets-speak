/// User-selected AI processing behaviour.
enum ProcessingMode {
  auto,
  manual,
}

enum ProcessingBlockReason {
  noLocalRecording,
  cloudConsentRequired,
  waitingForManualRequest,
  offline,
  ready,
}

/// Inputs needed to decide whether a locally saved recording may be uploaded.
class ProcessingContext {
  const ProcessingContext({
    required this.mode,
    required this.hasLocalRecording,
    required this.cloudConsentGranted,
    required this.isOnline,
    required this.userRequestedProcessing,
  });

  final ProcessingMode mode;
  final bool hasLocalRecording;
  final bool cloudConsentGranted;
  final bool isOnline;
  final bool userRequestedProcessing;
}

class ProcessingDecision {
  const ProcessingDecision({
    required this.shouldQueue,
    required this.canUploadNow,
    required this.reason,
  });

  /// Whether processing should be queued, including while offline.
  final bool shouldQueue;

  /// Whether a queued job can be uploaded immediately.
  final bool canUploadNow;

  final ProcessingBlockReason reason;
}

/// Evaluates Auto/Manual behaviour without performing any network operation.
///
/// Auto mode queues after the local recording is saved. Manual mode queues
/// only after an explicit user request. Both modes require cloud consent.
ProcessingDecision evaluateProcessingPolicy(ProcessingContext context) {
  if (!context.hasLocalRecording) {
    return const ProcessingDecision(
      shouldQueue: false,
      canUploadNow: false,
      reason: ProcessingBlockReason.noLocalRecording,
    );
  }

  if (!context.cloudConsentGranted) {
    return const ProcessingDecision(
      shouldQueue: false,
      canUploadNow: false,
      reason: ProcessingBlockReason.cloudConsentRequired,
    );
  }

  if (context.mode == ProcessingMode.manual &&
      !context.userRequestedProcessing) {
    return const ProcessingDecision(
      shouldQueue: false,
      canUploadNow: false,
      reason: ProcessingBlockReason.waitingForManualRequest,
    );
  }

  if (!context.isOnline) {
    return const ProcessingDecision(
      shouldQueue: true,
      canUploadNow: false,
      reason: ProcessingBlockReason.offline,
    );
  }

  return const ProcessingDecision(
    shouldQueue: true,
    canUploadNow: true,
    reason: ProcessingBlockReason.ready,
  );
}
