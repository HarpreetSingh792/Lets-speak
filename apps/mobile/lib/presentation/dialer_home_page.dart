import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'phone_data_pages.dart';

/// Familiar Android dialer surface. CallMind's AI workspace is intentionally
/// kept behind a separate tab and retains its own glass visual identity.
class CallMindDialerPage extends StatefulWidget {
  const CallMindDialerPage({super.key, required this.libraryBuilder});

  final WidgetBuilder libraryBuilder;

  @override
  State<CallMindDialerPage> createState() => _CallMindDialerPageState();
}

class _CallMindDialerPageState extends State<CallMindDialerPage> {
  static const _green = Color(0xFF42D392);
  static const _digits = <String>[
    '1', '2', '3',
    '4', '5', '6',
    '7', '8', '9',
    '*', '0', '#',
  ];
  static const _letters = <String, String>{
    '2': 'ABC', '3': 'DEF', '4': 'GHI', '5': 'JKL',
    '6': 'MNO', '7': 'PQRS', '8': 'TUV', '9': 'WXYZ',
  };

  final _numberController = TextEditingController();
  int _selectedTab = 0;
  bool _isLaunchingCall = false;
  static const _telecom = MethodChannel('callmind/telecom');
  bool _isDefaultDialer = false;
  StreamSubscription<dynamic>? _callEvents;

  @override
  void initState() {
    super.initState();
    _refreshDialerRole();
    _loadInitialDialNumber();
    _callEvents = const EventChannel('callmind/telecom_events').receiveBroadcastStream().listen((event) {
      if (event is Map && event['event'] == 'dialIntent') {
        final number = event['number']?.toString() ?? '';
        if (number.isNotEmpty && mounted) _selectNumber(number);
      }
    }, onError: (Object _) {});
  }

  Future<void> _loadInitialDialNumber() async {
    try {
      final number = await _telecom.invokeMethod<String>('getInitialDialNumber');
      if (number != null && number.isNotEmpty && mounted) _selectNumber(number);
    } catch (_) {}
  }

  Future<void> _refreshDialerRole() async {
    try {
      final held = await _telecom.invokeMethod<bool>('isDefaultDialer') ?? false;
      if (mounted) setState(() => _isDefaultDialer = held);
    } on PlatformException catch (_) {
      if (mounted) setState(() => _isDefaultDialer = false);
    }
  }

  Future<void> _requestDialerRole() async {
    try {
      await _telecom.invokeMethod<bool>('requestDefaultDialer');
      await _refreshDialerRole();
      if (_isDefaultDialer) {
        final permissions = await _telecom.invokeMapMethod<String, bool>('requestDataPermissions');
        final contactsGranted = permissions?['contacts'] ?? false;
        final callLogGranted = permissions?['callLog'] ?? false;
        if (mounted) {
          _showMessage(
            contactsGranted && callLogGranted
                ? 'CallMind is default. Contacts and call history access granted.'
                : 'CallMind is default. Enable Contacts and Call history permissions to sync your phone data.',
          );
        }
      } else if (mounted) {
        _showMessage('CallMind was not selected as the default dialer.');
      }
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? 'Could not request the dialer role.');
    }
  }

  String get _number => _numberController.text.trim();

  void _appendDigit(String digit) {
    final characters = _numberController.text.split('');
    final selection = _numberController.selection;
    final start = selection.isValid ? selection.start : characters.length;
    final end = selection.isValid ? selection.end : characters.length;
    characters.replaceRange(start, end, [digit]);
    _numberController.value = TextEditingValue(
      text: characters.join(),
      selection: TextSelection.collapsed(offset: start + digit.length),
    );
    setState(() {});
  }

  void _removeDigit() {
    final characters = _numberController.text.split('');
    if (characters.isEmpty) return;

    final selection = _numberController.selection;
    var start = selection.isValid ? selection.start : characters.length;
    var end = selection.isValid ? selection.end : characters.length;

    if (start == end) {
      if (start > 0) {
        start -= 1;
      } else if (start < characters.length) {
        end = start + 1;
      } else {
        return;
      }
    }

    characters.removeRange(start, end);
    _numberController.value = TextEditingValue(
      text: characters.join(),
      selection: TextSelection.collapsed(offset: start),
    );
    setState(() {});
  }

  Future<void> _startCall() async {
    if (_number.isEmpty || _isLaunchingCall) return;
    if (!_isDefaultDialer) {
      _showMessage('Set CallMind as the default dialer before placing calls here.');
      return;
    }
    setState(() => _isLaunchingCall = true);
    try {
      await _telecom.invokeMethod<bool>('placeCall', {'number': _number});
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? 'Unable to place this call.');
    } finally {
      if (mounted) setState(() => _isLaunchingCall = false);
    }
  }

  void _selectNumber(String number) {
    setState(() {
      _numberController.text = number;
      _numberController.selection = TextSelection.collapsed(offset: number.length);
      _selectedTab = 0;
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _callEvents?.cancel();
    _numberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF42D392),
          brightness: Brightness.dark,
          surface: const Color(0xFF111817),
        ),
        scaffoldBackgroundColor: const Color(0xFF0D1112),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0D1112),
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
      ),
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 20,
          title: const Row(
            children: [
              Icon(Icons.call_rounded, color: _green),
              SizedBox(width: 10),
              Text('CallMind', style: TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          actions: [
            if (!_isDefaultDialer) TextButton(onPressed: _requestDialerRole, child: const Text('Set default')),
            IconButton(
              tooltip: 'Open AI recordings and notes',
              onPressed: () => setState(() => _selectedTab = 3),
              icon: const Icon(Icons.auto_awesome_outlined),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: IndexedStack(
            index: _selectedTab,
            children: [
              _buildKeypad(),
              RecentCallsPage(onCall: _selectNumber),
              ContactsPage(onCall: _selectNumber),
              widget.libraryBuilder(context),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedTab,
          onDestinationSelected: (index) => setState(() => _selectedTab = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dialpad_rounded),
              label: 'Dial',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              label: 'Recents',
            ),
            NavigationDestination(
              icon: Icon(Icons.contacts_outlined),
              label: 'Contacts',
            ),
            NavigationDestination(
              icon: Icon(Icons.auto_awesome_outlined),
              label: 'AI Notes',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeypad() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
            child: Column(
              children: [
                SizedBox(
                  height: 58,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _numberController,
                          keyboardType: TextInputType.phone,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            letterSpacing: 1.3,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Enter number',
                            border: InputBorder.none,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete at cursor',
                        onPressed: _number.isEmpty ? null : _removeDigit,
                        icon: const Icon(Icons.backspace_outlined),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 22),
                const SizedBox(height: 8),
                ...List.generate(4, (row) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: List.generate(3, (column) {
                        if (row == 3 && column == 0) {
                          return _specialKey('*', onTap: () => _appendDigit('*'));
                        }
                        if (row == 3 && column == 2) {
                          return _specialKey('#', onTap: () => _appendDigit('#'));
                        }
                        if (row == 3) return _numberKey('0', '');
                        final digit = _digits[row * 3 + column];
                        return _numberKey(digit, _letters[digit] ?? '');
                      }),
                    ),
                  );
                }),
                const SizedBox(height: 12),
                SizedBox(
                  width: 68,
                  height: 68,
                  child: FilledButton(
                    onPressed: _number.isEmpty || _isLaunchingCall ? null : _startCall,
                    style: FilledButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    child: _isLaunchingCall
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.call_rounded, size: 29),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _isDefaultDialer
                      ? 'Default phone app'
                      : 'Set CallMind as your phone app to place SIM calls. If Android blocks it, allow restricted settings in App info and retry.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white54,
                      ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _numberKey(String digit, String letters) {
    return SizedBox(
      width: 82,
      height: 70,
      child: Material(
        color: const Color(0xFF17201F),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _appendDigit(digit),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(digit, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w500, color: Colors.white)),
              if (letters.isNotEmpty)
                Text(
                  letters,
                  style: const TextStyle(
                    fontSize: 9,
                    letterSpacing: 1.1,
                    color: Colors.white54,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _specialKey(String digit, {required VoidCallback onTap}) {
    return SizedBox(
      width: 82,
      height: 70,
      child: Material(
        color: const Color(0xFF17201F),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Center(
            child: Text(digit, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w500)),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: _green),
            const SizedBox(height: 16),
            Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          ],
        ),
      ),
    );
  }
}
