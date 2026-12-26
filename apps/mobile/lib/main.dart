import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'presentation/dialer_home_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CallMindApp());
}

class CallMindApp extends StatelessWidget {
  const CallMindApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CallMind',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B7CFF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF10111A),
        useMaterial3: true,
        cardTheme: CardThemeData(
          color: const Color(0xFF1A1C29),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFF2B2D3D)),
          ),
        ),
      ),
      home: CallMindDialerPage(
        libraryBuilder: (_) => const AudioHomePage(),
      ),
    );
  }
}

class AudioEntry {
  const AudioEntry({
    required this.id,
    required this.title,
    required this.path,
    required this.createdAt,
    required this.durationSeconds,
    required this.source,
  });

  final String id;
  final String title;
  final String path;
  final DateTime createdAt;
  final int durationSeconds;
  final String source;

  Map<String, Object> toJson() => {
        'id': id,
        'title': title,
        'path': path,
        'createdAt': createdAt.toIso8601String(),
        'durationSeconds': durationSeconds,
        'source': source,
      };

  factory AudioEntry.fromJson(Map<String, dynamic> json) => AudioEntry(
        id: json['id'] as String,
        title: json['title'] as String,
        path: json['path'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        durationSeconds: json['durationSeconds'] as int? ?? 0,
        source: json['source'] as String? ?? 'Imported audio',
      );
}

class AudioHomePage extends StatefulWidget {
  const AudioHomePage({super.key});

  @override
  State<AudioHomePage> createState() => _AudioHomePageState();
}

class _AudioHomePageState extends State<AudioHomePage> {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _player = AudioPlayer();
  final List<AudioEntry> _entries = [];

  Timer? _recordingTimer;
  Duration _elapsed = Duration.zero;
  bool _isRecording = false;
  bool _isBusy = false;
  String? _activeEntryId;

  @override
  void initState() {
    super.initState();
    _loadLibrary();
  }

  Future<Directory> _recordingsDirectory() async {
    final root = await getApplicationDocumentsDirectory();
    final directory = Directory('${root.path}${Platform.pathSeparator}recordings');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<File> _libraryIndex() async {
    final root = await getApplicationDocumentsDirectory();
    return File('${root.path}${Platform.pathSeparator}callmind_library.json');
  }

  Future<void> _loadLibrary() async {
    try {
      final index = await _libraryIndex();
      if (!await index.exists()) return;
      final decoded = jsonDecode(await index.readAsString()) as List<dynamic>;
      final loaded = decoded
          .map((item) => AudioEntry.fromJson(item as Map<String, dynamic>))
          .where((entry) => File(entry.path).existsSync())
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _entries.addAll(loaded));
    } catch (_) {
      _showMessage('Could not read the local audio library.');
    }
  }

  Future<void> _saveLibrary() async {
    final index = await _libraryIndex();
    await index.writeAsString(
      jsonEncode(_entries.map((entry) => entry.toJson()).toList()),
      flush: true,
    );
  }

  Future<void> _startRecording() async {
    if (_isBusy || _isRecording) return;
    setState(() => _isBusy = true);
    try {
      final permitted = await _recorder.hasPermission();
      if (!permitted) {
        _showMessage('Microphone permission was not granted.');
        return;
      }
      final directory = await _recordingsDirectory();
      final filename = 'recording_${DateTime.now().millisecondsSinceEpoch}.m4a';
      final path = '${directory.path}${Platform.pathSeparator}$filename';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );
      _elapsed = Duration.zero;
      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _elapsed += const Duration(seconds: 1));
      });
      if (mounted) setState(() => _isRecording = true);
    } catch (error) {
      _showMessage('Could not start recording: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _stopRecording() async {
    if (!_isRecording || _isBusy) return;
    setState(() => _isBusy = true);
    _recordingTimer?.cancel();
    try {
      final path = await _recorder.stop();
      if (path != null && await File(path).exists()) {
        final now = DateTime.now();
        final entry = AudioEntry(
          id: now.microsecondsSinceEpoch.toString(),
          title: 'Recording ${_dateLabel(now)}',
          path: path,
          createdAt: now,
          durationSeconds: _elapsed.inSeconds,
          source: 'In-app recording',
        );
        setState(() => _entries.insert(0, entry));
        await _saveLibrary();
        _showMessage('Recording saved on this device.');
      }
    } catch (error) {
      _showMessage('Could not save recording: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isRecording = false;
          _isBusy = false;
          _elapsed = Duration.zero;
        });
      }
    }
  }

  Future<void> _importAudio() async {
    if (_isBusy || _isRecording) return;
    setState(() => _isBusy = true);
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.audio,
      );
      if (files.isEmpty) return;

      final directory = await _recordingsDirectory();
      for (final picked in files) {
        final bytes = await picked.readAsBytes();
        if (bytes.isEmpty) continue;
        final safeName = picked.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        final id = DateTime.now().microsecondsSinceEpoch.toString();
        final path = '${directory.path}${Platform.pathSeparator}${id}_$safeName';
        await File(path).writeAsBytes(bytes, flush: true);
        _entries.insert(
          0,
          AudioEntry(
            id: id,
            title: picked.name,
            path: path,
            createdAt: DateTime.now(),
            durationSeconds: 0,
            source: 'Imported audio',
          ),
        );
      }
      if (mounted) setState(() {});
      await _saveLibrary();
      _showMessage('Audio imported into your on-device library.');
    } catch (error) {
      _showMessage('Audio import failed: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _playEntry(AudioEntry entry) async {
    try {
      final isCurrentEntry = _activeEntryId == entry.id;
      if (isCurrentEntry && _player.playing) {
        await _player.pause();
        return;
      }

      if (!isCurrentEntry) {
        await _player.setFilePath(entry.path);
        if (mounted) setState(() => _activeEntryId = entry.id);
      } else if (_player.processingState == ProcessingState.completed) {
        // A completed player stays at the end until explicitly repositioned.
        await _player.seek(Duration.zero);
      }

      // play() completes only when playback ends, so don't await it here.
      unawaited(_player.play());
    } catch (error) {
      _showMessage('Could not play this audio file: $error');
    }
  }

  Future<void> _deleteEntry(AudioEntry entry) async {
    if (_activeEntryId == entry.id) {
      await _player.stop();
      _activeEntryId = null;
    }
    try {
      final file = File(entry.path);
      if (await file.exists()) await file.delete();
      if (mounted) setState(() => _entries.removeWhere((item) => item.id == entry.id));
      await _saveLibrary();
      _showMessage('Audio and its library entry were deleted.');
    } catch (error) {
      _showMessage('Could not delete audio: $error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _dateLabel(DateTime date) {
    final local = date.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final suffix = local.hour >= 12 ? 'PM' : 'AM';
    return '${local.day}/${local.month} $hour:$minute $suffix';
  }

  String _durationLabel(int seconds) {
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0
        ? '$hours:$minutes:$secs'
        : '$minutes:$secs';
  }

  @override
  void dispose() {
    _recordingTimer?.cancel();
    unawaited(_recorder.dispose());
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.graphic_eq_rounded, color: Color(0xFFB8ADFF)),
            SizedBox(width: 10),
            Text('CallMind', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Privacy information',
            onPressed: _showPrivacyInfo,
            icon: const Icon(Icons.shield_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text(
              'Your conversations.\nYour private memory.',
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.12,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              'Capture or import audio. Original files are saved on your device first.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Colors.white70,
                  ),
            ),
            const SizedBox(height: 24),
            _buildRecorderCard(),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: (_isBusy || _isRecording) ? null : _importAudio,
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Import audio'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Your audio',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                Text(
                  '${_entries.length} FILE${_entries.length == 1 ? '' : 'S'}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Colors.white54,
                        letterSpacing: 1.2,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_entries.isEmpty) _buildEmptyLibrary(),
            ..._entries.map(_buildAudioTile),
            const SizedBox(height: 24),
            _buildPipelineCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildRecorderCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _isRecording
                        ? Colors.red.withValues(alpha: 0.16)
                        : const Color(0xFF8B7CFF).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    _isRecording ? Icons.mic : Icons.mic_none_rounded,
                    color: _isRecording ? Colors.redAccent : const Color(0xFFB8ADFF),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isRecording ? 'Recording in progress' : 'New recording',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _isRecording ? 'Microphone is active' : 'Only starts when you press record',
                        style: const TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (_isRecording)
                  const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 14),
              ],
            ),
            const SizedBox(height: 26),
            Center(
              child: Text(
                _durationLabel(_elapsed.inSeconds),
                style: const TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w300,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: FilledButton.icon(
                onPressed: _isBusy ? null : (_isRecording ? _stopRecording : _startRecording),
                icon: Icon(_isRecording ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(_isBusy
                    ? 'Please wait…'
                    : (_isRecording ? 'Stop and save' : 'Start recording')),
                style: FilledButton.styleFrom(
                  backgroundColor: _isRecording
                      ? const Color(0xFFB83F55)
                      : const Color(0xFF7565E8),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Recording is visible and user-controlled. Get the required consent '
              'from everyone before recording.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyLibrary() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 18),
      decoration: BoxDecoration(
        color: const Color(0xFF171925),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2B2D3D)),
      ),
      child: const Column(
        children: [
          Icon(Icons.library_music_outlined, size: 34, color: Colors.white38),
          SizedBox(height: 10),
          Text('No audio yet', style: TextStyle(fontWeight: FontWeight.w600)),
          SizedBox(height: 5),
          Text(
            'Your recordings and imported files will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioTile(AudioEntry entry) {
    final isActive = _activeEntryId == entry.id;
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFF8B7CFF).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(Icons.audio_file_outlined, color: Color(0xFFB8ADFF)),
        ),
        title: Text(
          entry.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          '${entry.source} • ${_dateLabel(entry.createdAt)} • ${_durationLabel(entry.durationSeconds)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white54, fontSize: 10),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StreamBuilder<PlayerState>(
              stream: _player.playerStateStream,
              builder: (context, snapshot) {
                final playerState = snapshot.data;
                final isPlaying = isActive &&
                    (playerState?.playing ?? false) &&
                    playerState?.processingState != ProcessingState.completed;
                return IconButton(
                  tooltip: isPlaying ? 'Pause' : 'Play from start or resume',
                  onPressed: () => _playEntry(entry),
                  icon: Icon(
                    isPlaying ? Icons.pause_circle : Icons.play_circle,
                    color: const Color(0xFFB8ADFF),
                    size: 30,
                  ),
                );
              },
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'delete') _deleteEntry(entry);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'delete', child: Text('Delete audio')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPipelineCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.auto_awesome, color: Color(0xFFB8ADFF), size: 19),
                SizedBox(width: 8),
                Text('Cloud AI pipeline', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 14),
            _pipelineStep('01', 'Audio capture and import', 'Available in this build', true),
            _pipelineStep('02', 'Whisper transcription (server-side)', 'Planned', false),
            _pipelineStep('03', 'LLM summaries and action items', 'Planned', false),
            _pipelineStep('04', 'Save transcript and notes locally', 'Planned', false),
          ],
        ),
      ),
    );
  }

  Widget _pipelineStep(String number, String title, String status, bool complete) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(number, style: const TextStyle(
            color: Color(0xFFB8ADFF), fontWeight: FontWeight.w700)),
          const SizedBox(width: 12),
          Expanded(child: Text(title, style: const TextStyle(fontSize: 13))),
          Text(status, style: TextStyle(
            color: complete ? Colors.greenAccent : Colors.white38, fontSize: 10)),
        ],
      ),
    );
  }

  void _showPrivacyInfo() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: const Color(0xFF1A1C29),
      builder: (context) => const Padding(
        padding: EdgeInsets.fromLTRB(22, 8, 22, 30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Local recording, optional cloud AI',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            SizedBox(height: 10),
            Text(
              'Recordings and imported files are saved in app-private storage first. '
              'Cloud transcription and AI notes are not connected in this build. '
              'When cloud processing is introduced, audio will leave this device '
              'only after you enable or initiate processing with clear consent. '
              'Do not record anyone without the consent required by applicable law.',
              style: TextStyle(height: 1.5, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
