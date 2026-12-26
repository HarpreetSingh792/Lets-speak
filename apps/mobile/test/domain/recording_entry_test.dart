import 'package:flutter_test/flutter_test.dart';
import 'package:callmind_mobile/domain/recording_entry.dart';

void main() {
  group('RecordingEntry', () {
    test('round trips processing state and metadata', () {
      final entry = RecordingEntry(
        id: 'rec-1',
        title: 'Team meeting',
        localPath: '/private/rec-1.m4a',
        createdAt: DateTime.utc(2026, 12, 26),
        durationSeconds: 125,
        source: 'In-app recording',
        processingStatus: RecordingProcessingStatus.queued,
      );

      final restored = RecordingEntry.fromJson(entry.toJson());

      expect(restored.id, entry.id);
      expect(restored.localPath, entry.localPath);
      expect(restored.processingStatus, RecordingProcessingStatus.queued);
      expect(restored.durationSeconds, 125);
    });

    test('reads the previous path field and defaults to local-only', () {
      final restored = RecordingEntry.fromJson({
        'id': 'legacy-1',
        'title': 'Legacy recording',
        'path': '/private/legacy.m4a',
        'createdAt': '2026-12-25T10:00:00.000Z',
        'durationSeconds': 42,
      });

      expect(restored.localPath, '/private/legacy.m4a');
      expect(restored.source, 'Imported audio');
      expect(restored.processingStatus, RecordingProcessingStatus.localOnly);
    });

    test('unknown processing states fail safe to local-only', () {
      final restored = RecordingEntry.fromJson({
        'id': 'rec-2',
        'title': 'Unknown state',
        'localPath': '/private/rec-2.m4a',
        'createdAt': '2026-12-25T10:00:00.000Z',
        'durationSeconds': 10,
        'source': 'Import',
        'processingStatus': 'futureState',
      });

      expect(restored.processingStatus, RecordingProcessingStatus.localOnly);
    });
  });
}
