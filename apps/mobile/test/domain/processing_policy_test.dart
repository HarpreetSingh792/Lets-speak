import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/domain/processing_policy.dart';

void main() {
  ProcessingContext context({
    ProcessingMode mode = ProcessingMode.auto,
    bool hasLocalRecording = true,
    bool cloudConsentGranted = true,
    bool isOnline = true,
    bool userRequestedProcessing = false,
  }) {
    return ProcessingContext(
      mode: mode,
      hasLocalRecording: hasLocalRecording,
      cloudConsentGranted: cloudConsentGranted,
      isOnline: isOnline,
      userRequestedProcessing: userRequestedProcessing,
    );
  }

  test('Auto mode queues after recording is saved and consent exists', () {
    final decision = evaluateProcessingPolicy(context());

    expect(decision.shouldQueue, isTrue);
    expect(decision.canUploadNow, isTrue);
    expect(decision.reason, ProcessingBlockReason.ready);
  });

  test('Manual mode waits until the user requests processing', () {
    final decision = evaluateProcessingPolicy(
      context(mode: ProcessingMode.manual),
    );

    expect(decision.shouldQueue, isFalse);
    expect(decision.reason, ProcessingBlockReason.waitingForManualRequest);
  });

  test('Manual mode queues after explicit user request', () {
    final decision = evaluateProcessingPolicy(
      context(
        mode: ProcessingMode.manual,
        userRequestedProcessing: true,
      ),
    );

    expect(decision.shouldQueue, isTrue);
    expect(decision.canUploadNow, isTrue);
  });

  test('Auto mode keeps an offline job queued for later', () {
    final decision = evaluateProcessingPolicy(
      context(isOnline: false),
    );

    expect(decision.shouldQueue, isTrue);
    expect(decision.canUploadNow, isFalse);
    expect(decision.reason, ProcessingBlockReason.offline);
  });

  test('No mode can upload before cloud consent is granted', () {
    final decision = evaluateProcessingPolicy(
      context(cloudConsentGranted: false),
    );

    expect(decision.shouldQueue, isFalse);
    expect(decision.canUploadNow, isFalse);
    expect(decision.reason, ProcessingBlockReason.cloudConsentRequired);
  });

  test('A recording must exist locally before it can be queued', () {
    final decision = evaluateProcessingPolicy(
      context(hasLocalRecording: false),
    );

    expect(decision.shouldQueue, isFalse);
    expect(decision.reason, ProcessingBlockReason.noLocalRecording);
  });
}
