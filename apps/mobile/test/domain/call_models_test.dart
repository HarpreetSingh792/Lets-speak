import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/domain/call_models.dart';

void main() {
  test('unsupported audio capability cannot be recorded', () {
    final capability = AudioCapability.unsupported(
      'The operating system does not expose call audio.',
    );

    expect(capability.canRecord, isFalse);
    expect(capability.support, CaptureSupport.unsupported);
    expect(capability.source, isNull);
  });

  test('call detection event does not imply audio availability', () {
    final event = CallEvent(
      id: 'call-1',
      type: CallType.whatsapp,
      state: CallEventState.ended,
      occurredAt: DateTime.utc(2026, 12, 26),
    );
    final capability = AudioCapability.unsupported(
      'No supported audio source is available.',
    );

    expect(event.type, CallType.whatsapp);
    expect(capability.canRecord, isFalse);
  });
}
