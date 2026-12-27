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

class _CallMindDialerPageState extends State<CallMindDialerPage> with WidgetsBindingObserver {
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
  List<Map<String, dynamic>> _deviceContacts = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshDialerRole();
    _loadInitialDialNumber();
    _loadDeviceContacts();
    _callEvents = const EventChannel('callmind/telecom_events').receiveBroadcastStream().listen((event) {
      if (event is Map && event['event'] == 'contactsChanged') { _loadDeviceContacts(); }
      if (event is Map && event['event'] == 'dialIntent') {
        final number = event['number']?.toString() ?? '';
        if (number.isNotEmpty && mounted) _selectNumber(number);
      }
    }, onError: (Object _) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDialerRole();
      _loadDeviceContacts();
    }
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
        await _loadDeviceContacts();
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

  Future<void> _loadDeviceContacts() async {
    try {
      final rows = await _telecom.invokeListMethod<dynamic>('getContacts') ?? [];
      if (!mounted) return;
      setState(() => _deviceContacts = rows.whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row)).toList());
    } catch (_) {
      // Contact suggestions remain unavailable until the user grants permission.
    }
  }

  Future<void> _createContact() async {
    try {
      await _telecom.invokeMethod<bool>('createContact', {'number': _number});
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'Could not open contact creation.');
    }
  }

  Future<void> _saveNumberAsContact() async {
    if (_number.isEmpty) return;
    try {
      await _telecom.invokeMethod<bool>('createContact', {'number': _number});
      _showMessage('Complete saving the contact in your Contacts app.');
    } on PlatformException catch (error) {
      _showMessage(error.message ?? 'Could not open contact creation.');
    }
  }

  void _clearNumber() {
    _numberController.clear();
    setState(() {});
  }

  List<Map<String, dynamic>> get _matchingContacts {
    final query = _number.replaceAll(RegExp(r'\D'), '');
    if (query.length < 2) return const [];

    // Android can return one saved number in multiple display formats.
    // Deduplicate by normalized digits before showing suggestions.
    final unique = <String, Map<String, dynamic>>{};
    for (final contact in _deviceContacts) {
      final rawNumber = (contact['number'] ?? '').toString();
      final normalized = rawNumber.replaceAll(RegExp(r'\D'), '');
      final name = (contact['name'] ?? '').toString();
      if (normalized.isEmpty) continue;
      if (!normalized.contains(query) &&
          !name.toLowerCase().contains(_number.toLowerCase())) {
        continue;
      }
      unique.putIfAbsent(normalized, () => contact);
    }
    return unique.values.take(3).toList(growable: false);
  }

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
    WidgetsBinding.instance.removeObserver(this);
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
            if (_selectedTab == 2) IconButton(tooltip: 'Create contact', onPressed: _createContact, icon: const Icon(Icons.person_add_alt_1)),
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
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 38),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Fixed-height suggestions sit above the number and never
              // push the keypad off-screen when several contacts match.
              SizedBox(
                height: _matchingContacts.isEmpty ? 0 : 96,
                width: double.infinity,
                child: _matchingContacts.isEmpty
                    ? const SizedBox.shrink()
                    : ListView.separated(
                        padding: EdgeInsets.zero,
                        itemCount: _matchingContacts.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 2),
                        itemBuilder: (context, index) {
                          final contact = _matchingContacts[index];
                          final name = (contact['name'] ?? '').toString();
                          final number = (contact['number'] ?? '').toString();
                          return SizedBox(
                            height: 30,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _selectNumber(number),
                              child: Row(
                                children: [
                                  const Icon(Icons.person_outline_rounded,
                                      size: 18, color: _green),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      name.isEmpty ? number : name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      number,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              SizedBox(
                height: 58,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _numberController,
                        keyboardType: TextInputType.phone,
                        textAlign: TextAlign.center,
                        textAlignVertical: TextAlignVertical.center,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 29,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Enter number',
                          hintStyle: TextStyle(color: Colors.white38, fontSize: 22),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _number.isEmpty ? null : _removeDigit,
                        onLongPress: _number.isEmpty ? null : _clearNumber,
                        child: Tooltip(
                          message: 'Tap to delete. Hold to clear all.',
                          child: Icon(
                            Icons.backspace_outlined,
                            color: _number.isEmpty ? Colors.white24 : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_number.isNotEmpty && _matchingContacts.isEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: SizedBox(
                    height: 34,
                    child: TextButton.icon(
                      onPressed: _saveNumberAsContact,
                      icon: const Icon(Icons.person_add_alt_1, size: 17),
                      label: const Text('Create contact'),
                    ),
                  ),
                ),
              const SizedBox(height: 22),
              ...List.generate(4, (row) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(3, (column) {
                    if (row == 3 && column == 0) return _specialKey('*', onTap: () => _appendDigit('*'));
                    if (row == 3 && column == 2) return _specialKey('#', onTap: () => _appendDigit('#'));
                    if (row == 3) return _numberKey('0', '+');
                    final digit = _digits[row * 3 + column];
                    return _numberKey(digit, _letters[digit] ?? '');
                  }),
                ),
              )),
              const SizedBox(height: 14),
              SizedBox(
                width: 72,
                height: 72,
                child: FilledButton(
                  onPressed: _number.isEmpty || _isLaunchingCall ? null : _startCall,
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: const Color(0xFF06130D),
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                    elevation: 8,
                    shadowColor: _green.withValues(alpha: 0.32),
                  ),
                  child: _isLaunchingCall
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.call_rounded, size: 30),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _isDefaultDialer ? 'CallMind phone' : 'Set CallMind as your default phone app to place SIM calls.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white54),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numberKey(String digit, String letters) {
    return SizedBox(
      width: 82,
      height: 72,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: Ink(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF263632), Color(0xFF141D1B)],
            ),
            border: Border.all(color: const Color(0x5542D392)),
            boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 12, offset: Offset(0, 5))],
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => _appendDigit(digit),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(digit, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w500, color: Colors.white)),
                if (letters.isNotEmpty)
                  Text(letters, style: const TextStyle(fontSize: 9, letterSpacing: 1.1, color: Colors.white54, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _specialKey(String digit, {required VoidCallback onTap}) {
    return SizedBox(
      width: 82,
      height: 72,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: Ink(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF1B2926),
            border: Border.all(color: const Color(0x5542D392)),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(child: Text(digit, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w500, color: Colors.white))),
          ),
        ),
      ),
    );
  }

}
