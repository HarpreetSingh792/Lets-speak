import 'dart:convert';
import 'dart:io';

import '../domain/recording_entry.dart';

/// Persists recording metadata independently of the UI.
///
/// The temporary file is renamed over the index after it has been flushed,
/// keeping the previous index intact if serialization or writing fails.
class RecordingLibraryStore {
  RecordingLibraryStore(this.indexFile);

  final File indexFile;

  Future<List<RecordingEntry>> load() async {
    if (!await indexFile.exists()) return const [];

    final decoded = jsonDecode(await indexFile.readAsString());
    if (decoded is! List) {
      throw const FormatException('Recording library must be a JSON list.');
    }

    final entries = decoded
        .map((item) => RecordingEntry.fromJson(
              Map<String, dynamic>.from(item as Map),
            ))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  Future<void> save(List<RecordingEntry> entries) async {
    await indexFile.parent.create(recursive: true);
    final temporaryFile = File('${indexFile.path}.tmp');
    final payload = jsonEncode(entries.map((entry) => entry.toJson()).toList());

    await temporaryFile.writeAsString(payload, flush: true);
    await temporaryFile.rename(indexFile.path);
  }
}
