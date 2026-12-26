import 'dart:convert';
import 'dart:io';

import '../domain/processing_preferences.dart';

/// Stores Auto/Manual mode and cloud consent separately from audio files.
class ProcessingPreferencesStore {
  ProcessingPreferencesStore(this.file);

  final File file;

  Future<ProcessingPreferences> load() async {
    if (!await file.exists()) return const ProcessingPreferences();
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) {
      throw const FormatException('Processing preferences must be a JSON object.');
    }
    return ProcessingPreferences.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  Future<void> save(ProcessingPreferences preferences) async {
    await file.parent.create(recursive: true);
    final temporaryFile = File('${file.path}.tmp');
    await temporaryFile.writeAsString(
      jsonEncode(preferences.toJson()),
      flush: true,
    );
    await temporaryFile.rename(file.path);
  }
}
