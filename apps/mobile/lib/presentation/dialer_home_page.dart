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
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF16A765),
          surface: Colors.black,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
      ),
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 56,
          title: _selectedTab == 3
              ? const Text('AI Notes', style: TextStyle(fontWeight: FontWeight.w600))
              : null,
          leading: _selectedTab == 3
              ? IconButton(
                  tooltip: 'Back to phone',
                  onPressed: () => setState(() => _selectedTab = 0),
                  icon: const Icon(Icons.arrow_back),
                )
              : null,
          actions: [
            if (_selectedTab == 0 && _number.isNotEmpty)
              IconButton(
                tooltip: 'Add number to contacts',
                onPressed: _saveNumberAsContact,
                icon: const Icon(Icons.person_add_alt_1_outlined),
              ),
            if (_selectedTab == 2)
              IconButton(
                tooltip: 'Create contact',
                onPressed: _createContact,
                icon: const Icon(Icons.person_add_alt_1_outlined),
              ),
            if (_selectedTab != 3)
              IconButton(
                tooltip: 'Search contacts',
                onPressed: () => setState(() => _selectedTab = 2),
                icon: const Icon(Icons.search, size: 29),
              ),
            if (_selectedTab != 3)
              IconButton(
                tooltip: 'AI Notes',
                onPressed: () => setState(() => _selectedTab = 3),
                icon: const Icon(Icons.auto_awesome_outlined, size: 25),
              ),
            if (_selectedTab != 3)
              PopupMenuButton<int>(
                tooltip: 'More options',
                icon: const Icon(Icons.more_vert, size: 27),
                onSelected: (value) {
                  if (value == 2) {
                    _requestDialerRole();
                  }
                },
                itemBuilder: (context) => [
                  if (!_isDefaultDialer)
                    const PopupMenuItem(value: 2, child: Text('Set as default phone app')),
                ],
              ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          top: false,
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
        bottomNavigationBar: _selectedTab == 3
            ? null
            : NavigationBarTheme(
                data: NavigationBarThemeData(
                  height: 76,
                  backgroundColor: Colors.black,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: const Color(0xFF123D2B),
                  iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>(
                    (states) => IconThemeData(
                      color: states.contains(WidgetState.selected)
                          ? const Color(0xFF42D392)
                          : const Color(0xFF858585),
                    ),
                  ),
                  labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
                    (states) => TextStyle(
                      color: states.contains(WidgetState.selected)
                          ? Colors.white
                          : const Color(0xFF858585),
                      fontSize: 12,
                      fontWeight: states.contains(WidgetState.selected)
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                child: NavigationBar(
                  height: 76,
                  backgroundColor: Colors.black,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor: const Color(0xFF123D2B),
                  elevation: 0,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  selectedIndex: _selectedTab,
                  onDestinationSelected: (index) => setState(() => _selectedTab = index),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.dialpad_rounded, size: 25),
                      selectedIcon: Icon(Icons.dialpad_rounded, size: 25),
                      label: 'Keypad',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.call_rounded, size: 25),
                      selectedIcon: Icon(Icons.call_rounded, size: 25),
                      label: 'Recents',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.person_outline_rounded, size: 27),
                      selectedIcon: Icon(Icons.person_outline_rounded, size: 27),
                      label: 'Contacts',
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildKeypad() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
          child: Column(
            children: [
              Expanded(
                flex: 5,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_matchingContacts.isNotEmpty)
                        SizedBox(
                          height: 64,
                          width: double.infinity,
                          child: ListView.separated(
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
                                  onTap: () => _selectNumber(number),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 18),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 132,
                                          child: Text(
                                            name.isEmpty ? number : name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            number,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.left,
                                            style: const TextStyle(
                                              color: Colors.white60,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      SizedBox(
                        height: 54,
                        child: Row(
                          children: [
                            const SizedBox(width: 38),
                            Expanded(
                              child: TextField(
                                controller: _numberController,
                                keyboardType: TextInputType.phone,
                                textAlign: TextAlign.center,
                                textAlignVertical: TextAlignVertical.center,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 30,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w400,
                                  color: Colors.white,
                                ),
                                decoration: const InputDecoration(
                                  hintText: '',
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
                              width: 38,
                              child: _number.isEmpty
                                  ? const SizedBox.shrink()
                                  : GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: _removeDigit,
                                      onLongPress: _clearNumber,
                                      child: const Semantics(
                                        button: true,
                                        label: 'Delete one digit. Hold to clear the entire number.',
                                        child: Icon(
                                          Icons.backspace_outlined,
                                          color: Colors.white70,
                                          size: 22,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                flex: 5,
                child: Column(
                  children: List.generate(4, (row) {
                    return Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: List.generate(3, (column) {
                          if (row == 3 && column == 0) {
                            return _numberKey('*', '');
                          }
                          if (row == 3 && column == 2) {
                            return _numberKey('#', '');
                          }
                          final digit = row == 3 ? '0' : _digits[row * 3 + column];
                          final letters = row == 3 ? '+' : (_letters[digit] ?? '');
                          return _numberKey(digit, letters);
                        }),
                      ),
                    );
                  }),
                ),
              ),
              SizedBox(
                height: 92,
                child: Center(
                  child: SizedBox(
                    width: 70,
                    height: 70,
                    child: FilledButton(
                      onPressed: _number.isEmpty || _isLaunchingCall ? null : _startCall,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF12A765),
                        disabledBackgroundColor: const Color(0xFF12A765),
                        foregroundColor: Colors.white,
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                        elevation: 0,
                      ),
                      child: _isLaunchingCall
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.call_rounded, size: 34),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _numberKey(String digit, String letters) {
    return Expanded(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final keyHeight = constraints.maxHeight;
          final digitSize = (keyHeight * 0.62).clamp(22.0, 43.0);
          return Center(
            child: SizedBox(
              width: 76,
              height: keyHeight,
              child: InkWell(
                onTap: () => _appendDigit(digit),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      digit,
                      style: TextStyle(
                        fontSize: digitSize,
                        height: 1.0,
                        fontWeight: FontWeight.w300,
                        color: Colors.white,
                      ),
                    ),
                    if (letters.isNotEmpty)
                      Text(
                        letters,
                        style: TextStyle(
                          fontSize: (keyHeight * 0.22).clamp(9.0, 14.0),
                          height: 1.0,
                          letterSpacing: 0.7,
                          color: Colors.white60,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

}
