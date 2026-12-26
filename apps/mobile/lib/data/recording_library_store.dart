import 'dart:convert';
import 'dart:io';

import '../domain/recording_entry.dart';

/// Persists recording metadata independently of the UI.
///
/// Writes use a temporary file followed by rename so an interrupted write is
/// less likely to corrupt the last valid library index.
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
    if (await indexFile.exists()) {
      await indexFile.delete();
    }
    await temporaryFile.rename(indexFile.path);
  }
}
