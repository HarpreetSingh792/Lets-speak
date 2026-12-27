import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'phone_data_pages.dart';
import '../domain/dialer_contact_matcher.dart';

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
  final Map<String, Uint8List?> _contactPhotoCache = {};
  final Set<String> _photoLoadsInFlight = {};
  Map<String, Map<String, int>> _callStats = {};
  bool _showAllSuggestions = false;
  bool _showStarredOnly = false;
  bool _permissionsRequestedThisSession = false;
  bool _contactsPermissionGranted = false;
  bool _callLogPermissionGranted = false;
  late DialerContactMatcher _contactMatcher = DialerContactMatcher(const []);
  late DialerContactMatcher _starredContactMatcher = DialerContactMatcher(const []);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshDialerRole();
    _loadInitialDialNumber();
    _callEvents = const EventChannel('callmind/telecom_events').receiveBroadcastStream().listen((event) {
      if (_permissionsRequestedThisSession && event is Map && event['event'] == 'contactsChanged') { _loadDeviceContacts(); }
      if (_permissionsRequestedThisSession && event is Map && event['event'] == 'callLogChanged') { _loadCallStats(); }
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
      if (_permissionsRequestedThisSession) {
        _loadDeviceContacts();
        _loadCallStats();
      }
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
      final wasDefaultDialer = _isDefaultDialer;
      final held = await _telecom.invokeMethod<bool>('isDefaultDialer') ?? false;
      if (mounted) setState(() => _isDefaultDialer = held);

      // Contacts are useful even before CallMind becomes the default dialer.
      // Call-log access is requested separately by Android only when the
      // app holds the dialer role, as required by Android permission policy.
      if (!_permissionsRequestedThisSession || (held && !wasDefaultDialer)) {
        _permissionsRequestedThisSession = true;
        await _requestPhoneDataPermissions();
      }
    } on PlatformException catch (_) {
      if (mounted) setState(() => _isDefaultDialer = false);
      if (!_permissionsRequestedThisSession) {
        _permissionsRequestedThisSession = true;
        await _requestPhoneDataPermissions();
      }
    }
  }

  Future<void> _requestPhoneDataPermissions() async {
    try {
      final permissions = await _telecom.invokeMapMethod<String, bool>('requestDataPermissions');
      if (mounted) {
        setState(() {
          _contactsPermissionGranted = permissions?['contacts'] == true;
          _callLogPermissionGranted = permissions?['callLog'] == true;
        });
      }
      if (permissions?['contacts'] == true) await _loadDeviceContacts();
      if (permissions?['callLog'] == true) await _loadCallStats();
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? 'Phone data permissions were not granted.');
    }
  }

  Future<void> _loadCallStats() async {
    try {
      final rows = await _telecom.invokeListMethod<dynamic>('getRecentCalls') ?? [];
      final stats = <String, Map<String, int>>{};
      for (final raw in rows.whereType<Map>()) {
        final row = Map<String, dynamic>.from(raw);
        final key = DialerContactMatcher.normalizePhone((row['number'] ?? '').toString());
        if (key.isEmpty) continue;
        final current = stats.putIfAbsent(key, () => {'count': 0, 'last': 0});
        current['count'] = (current['count'] ?? 0) + 1;
        final date = (row['date'] as num?)?.toInt() ?? 0;
        if (date > (current['last'] ?? 0)) current['last'] = date;
      }
      if (!mounted) return;
      setState(() {
        _callStats = stats;
        _deviceContacts = _deviceContacts.map((contact) {
          final key = DialerContactMatcher.normalizePhone((contact['number'] ?? '').toString());
          final stat = stats[key];
          return {
            ...contact,
            'callCount': stat?['count'] ?? 0,
            'lastCalledAt': stat?['last'] ?? 0,
          };
        }).toList(growable: false);
        _rebuildContactMatchers();
      });
      _loadSuggestedPhotos();
    } catch (_) {
      // Call history is optional; number and name matching still work.
    }
  }

  Future<void> _requestDialerRole() async {
    try {
      await _telecom.invokeMethod<bool>('requestDefaultDialer');
      await _refreshDialerRole();
      if (_isDefaultDialer) {
        await _loadDeviceContacts();
        await _loadCallStats();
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
      setState(() {
        _contactsPermissionGranted = true;
        _deviceContacts = rows.whereType<Map>().map((row) {
          final contact = Map<String, dynamic>.from(row);
          final key = DialerContactMatcher.normalizePhone((contact['number'] ?? '').toString());
          final stat = _callStats[key];
          return {
            ...contact,
            'callCount': stat?['count'] ?? 0,
            'lastCalledAt': stat?['last'] ?? 0,
          };
        }).toList(growable: false);
        _rebuildContactMatchers();
      });
      _loadSuggestedPhotos();
    } catch (_) {
      // The keypad remains fully usable when Contacts permission is denied.
      if (mounted) setState(() => _contactsPermissionGranted = false);
    }
  }

  void _rebuildContactMatchers() {
    _contactMatcher = DialerContactMatcher(_deviceContacts);
    _starredContactMatcher = DialerContactMatcher(
      _deviceContacts.where((contact) => contact['starred'] == true || contact['starred'] == 'true'),
    );
  }

  DialerContactMatcher get _activeContactMatcher =>
      _showStarredOnly ? _starredContactMatcher : _contactMatcher;

  Future<void> _loadSuggestedPhotos() async {
    final candidates = _activeContactMatcher.findMatches(
      query: _number,
      limit: _showAllSuggestions ? 1000 : 3,
    );
    for (final contact in candidates) {
      final id = (contact['id'] ?? '').toString();
      if (id.isEmpty || _contactPhotoCache.containsKey(id) || !_photoLoadsInFlight.add(id)) continue;
      try {
        final bytes = await _telecom.invokeMethod<Uint8List>('getContactPhoto', {'contactId': id});
        if (mounted) setState(() => _contactPhotoCache[id] = bytes);
      } catch (_) {
        if (mounted) setState(() => _contactPhotoCache[id] = null);
      } finally {
        _photoLoadsInFlight.remove(id);
      }
    }
  }

  void _toggleStarredFilter() {
    setState(() {
      _showStarredOnly = !_showStarredOnly;
      _showAllSuggestions = false;
    });
    _loadSuggestedPhotos();
  }

  Future<void> _playDialTone(String digit) async {
    try {
      await _telecom.invokeMethod<bool>('playDialTone', {'digit': digit});
    } catch (_) {
      // Haptics and keypad entry still work if the device tone provider is unavailable.
    }
  }

  void _keyFeedback(String digit) {
    HapticFeedback.lightImpact();
    unawaited(_playDialTone(digit));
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
    HapticFeedback.mediumImpact();
    _numberController.clear();
    setState(() => _showAllSuggestions = false);
  }

  List<Map<String, dynamic>> get _allMatchingContacts {
    if (_number.isEmpty) return const [];
    return _activeContactMatcher.findMatches(query: _number, limit: 1000);
  }

  List<Map<String, dynamic>> get _matchingContacts {
    final all = _allMatchingContacts;
    return _showAllSuggestions ? all : all.take(3).toList(growable: false);
  }

  TextSpan _highlightMatch(String value, {required bool phoneNumber}) {
    final query = phoneNumber
        ? DialerContactMatcher.normalizePhone(_number)
        : _number.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (query.isEmpty) return TextSpan(text: value, style: const TextStyle(color: Colors.white));
    if (phoneNumber) {
      final rawDigits = value.replaceAll(RegExp(r'\D'), '');
      final digits = DialerContactMatcher.normalizePhone(value);
      final index = digits.indexOf(query);
      if (index < 0) return TextSpan(text: value, style: const TextStyle(color: Colors.white));
      final skippedPrefix = value.trim().startsWith('+91') ||
              (rawDigits.length == 12 && rawDigits.startsWith('91')) ||
              (rawDigits.length == 11 && rawDigits.startsWith('0'))
          ? 1
          : 0;
      final prefixDigits = value.trim().startsWith('+91') ||
              (rawDigits.length == 12 && rawDigits.startsWith('91'))
          ? 2
          : skippedPrefix;
      final matchStart = index + prefixDigits;
      var digitIndex = 0;
      final spans = <TextSpan>[];
      for (final char in value.split('')) {
        if (RegExp(r'\d').hasMatch(char)) {
          final matched = digitIndex >= matchStart && digitIndex < matchStart + query.length;
          spans.add(TextSpan(text: char, style: TextStyle(color: matched ? const Color(0xFF20C879) : Colors.white60)));
          digitIndex++;
        } else {
          spans.add(TextSpan(text: char, style: const TextStyle(color: Colors.white60)));
        }
      }
      return TextSpan(children: spans);
    }
    if (query.isEmpty) {
      final digitQuery = _number.replaceAll(RegExp(r'\D'), '');
      final t9 = DialerContactMatcher.toT9(value);
      final index = digitQuery.length >= 2 ? t9.indexOf(digitQuery) : -1;
      if (index < 0) {
        return TextSpan(text: value, style: const TextStyle(color: Colors.white));
      }
      var letterIndex = 0;
      return TextSpan(children: value.split('').map((character) {
        if (!RegExp(r'[a-zA-Z]').hasMatch(character)) {
          return TextSpan(text: character, style: const TextStyle(color: Colors.white));
        }
        final matched = letterIndex >= index && letterIndex < index + digitQuery.length;
        letterIndex++;
        return TextSpan(
          text: character,
          style: TextStyle(
            color: matched ? const Color(0xFF20C879) : Colors.white,
            fontWeight: matched ? FontWeight.w600 : FontWeight.w400,
          ),
        );
      }).toList());
    }
    final lower = value.toLowerCase();
    final index = lower.indexOf(query);
    if (index >= 0) {
      return TextSpan(children: [
        TextSpan(text: value.substring(0, index), style: const TextStyle(color: Colors.white)),
        TextSpan(text: value.substring(index, index + query.length), style: const TextStyle(color: Color(0xFF20C879), fontWeight: FontWeight.w600)),
        TextSpan(text: value.substring(index + query.length), style: const TextStyle(color: Colors.white)),
      ]);
    }
    return TextSpan(text: value, style: const TextStyle(color: Colors.white));
  }

  void _appendDigit(String digit) {
    if (digit != '+') _keyFeedback(digit);
    final characters = _numberController.text.split('');
    final selection = _numberController.selection;
    final start = selection.isValid ? selection.start : characters.length;
    final end = selection.isValid ? selection.end : characters.length;
    characters.replaceRange(start, end, [digit]);
    _numberController.value = TextEditingValue(
      text: characters.join(),
      selection: TextSelection.collapsed(offset: start + digit.length),
    );
    setState(() => _showAllSuggestions = false);
    _loadSuggestedPhotos();
  }

  void _removeDigit() {
    HapticFeedback.selectionClick();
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
    setState(() => _showAllSuggestions = false);
    _loadSuggestedPhotos();
  }

  Future<void> _startCall() => _placeCall(video: false);

  Future<void> _startVideoCall() => _placeCall(video: true);

  Future<void> _placeCall({required bool video}) async {
    if (_number.isEmpty || _isLaunchingCall) return;
    if (!_isDefaultDialer) {
      _showMessage('Set CallMind as the default dialer before placing calls here.');
      return;
    }
    setState(() => _isLaunchingCall = true);
    try {
      await _telecom.invokeMethod<bool>(
        video ? 'placeVideoCall' : 'placeCall',
        {'number': _number},
      );
    } on PlatformException catch (error) {
      if (mounted) {
        _showMessage(
          error.message ?? (video ? 'Video calling is unavailable for this number or SIM.' : 'Unable to place this call.'),
        );
      }
    } finally {
      if (mounted) setState(() => _isLaunchingCall = false);
    }
  }

  void _selectNumber(String number) {
    setState(() {
      _numberController.text = number;
      _numberController.selection = TextSelection.collapsed(offset: number.length);
      _selectedTab = 0;
      _showAllSuggestions = false;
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
            if (_selectedTab != 3)
              IconButton(
                tooltip: 'Add contact',
                onPressed: _number.isEmpty ? _createContact : _saveNumberAsContact,
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 25),
              ),
            if (_selectedTab != 3)
              IconButton(
                tooltip: _showStarredOnly ? 'Show all contacts' : 'Filter starred contacts',
                onPressed: _toggleStarredFilter,
                icon: Icon(
                  Icons.label_outline_rounded,
                  size: 25,
                  color: _showStarredOnly ? const Color(0xFF20C879) : Colors.white,
                ),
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
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(Icons.more_vert, size: 27),
                    Positioned(
                      right: -2,
                      top: 0,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF7A32),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
                onSelected: (value) {
                  if (value == 2) _requestDialerRole();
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
    final suggestions = _matchingContacts;
    final totalMatches = _allMatchingContacts.length;
    final hasAnySavedMatch = _contactMatcher.findMatches(query: _number, limit: 1).isNotEmpty;
    final showNewContact = _contactsPermissionGranted &&
        !_showStarredOnly &&
        _number.replaceAll(RegExp(r'\D'), '').length >= 2 && !hasAnySavedMatch;
    return LayoutBuilder(
      builder: (context, constraints) {
        final suggestionHeight = suggestions.isEmpty && !showNewContact
            ? 0.0
            : (showNewContact ? 50.0 : (_showAllSuggestions ? 190.0 : suggestions.length * 50.0 + (totalMatches > 3 ? 30.0 : 0.0)));
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 4),
          child: Column(
            children: [
              Expanded(
                flex: 5,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (suggestions.isNotEmpty || showNewContact)
                        SizedBox(
                          height: suggestionHeight,
                          width: double.infinity,
                          child: Column(
                            children: [
                              Expanded(
                                child: ListView.separated(
                                  padding: EdgeInsets.zero,
                                  itemCount: suggestions.length + (showNewContact ? 1 : 0),
                                  separatorBuilder: (_, __) => const SizedBox(height: 2),
                                  itemBuilder: (context, index) {
                                    if (index >= suggestions.length) {
                                      return SizedBox(
                                        height: 48,
                                        child: InkWell(
                                          onTap: _saveNumberAsContact,
                                          borderRadius: BorderRadius.circular(12),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 8),
                                            child: Row(
                                              children: [
                                                const CircleAvatar(
                                                  radius: 18,
                                                  backgroundColor: Color(0xFF242424),
                                                  child: Icon(Icons.person_outline, color: Colors.white70, size: 20),
                                                ),
                                                const SizedBox(width: 12),
                                                const Expanded(
                                                  child: Text('Save as new contact', style: TextStyle(color: Colors.white, fontSize: 14)),
                                                ),
                                                Text(_number, style: const TextStyle(color: Colors.white60, fontSize: 12)),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    final contact = suggestions[index];
                                    final id = (contact['id'] ?? '').toString();
                                    final name = (contact['name'] ?? '').toString();
                                    final number = (contact['number'] ?? '').toString();
                                    final photo = _contactPhotoCache[id];
                                    return SizedBox(
                                      height: 48,
                                      child: InkWell(
                                        onTap: () => _selectNumber(number),
                                        borderRadius: BorderRadius.circular(12),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 8),
                                          child: Row(
                                            children: [
                                              CircleAvatar(
                                                radius: 18,
                                                backgroundColor: const Color(0xFF173B2B),
                                                backgroundImage: photo == null ? null : MemoryImage(photo),
                                                child: photo == null
                                                    ? Text(
                                                        name.isEmpty ? ' ' : name.substring(0, 1).toUpperCase(),
                                                        style: const TextStyle(color: Color(0xFF7FE0AE), fontWeight: FontWeight.w600),
                                                      )
                                                    : null,
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Text.rich(
                                                  _highlightMatch(name.isEmpty ? number : name, phoneNumber: name.isEmpty),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              ConstrainedBox(
                                                constraints: const BoxConstraints(maxWidth: 128),
                                                child: Text.rich(
                                                  _highlightMatch(number, phoneNumber: true),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  textAlign: TextAlign.right,
                                                  style: const TextStyle(fontSize: 12),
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
                              if (totalMatches > 3)
                                SizedBox(
                                  height: 30,
                                  child: TextButton(
                                    onPressed: () => setState(() => _showAllSuggestions = !_showAllSuggestions),
                                    child: Text(_showAllSuggestions ? 'Show top matches' : 'Show all $totalMatches matches'),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      SizedBox(
                        height: 58,
                        child: Row(
                          children: [
                            const SizedBox(width: 28),
                            Expanded(
                              child: TextField(
                                controller: _numberController,
                                keyboardType: TextInputType.phone,
                                textAlign: TextAlign.center,
                                textAlignVertical: TextAlignVertical.center,
                                maxLines: 1,
                                showCursor: true,
                                cursorColor: const Color(0xFF20C879),
                                cursorWidth: 2,
                                style: const TextStyle(
                                  fontSize: 31,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w300,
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
                                onChanged: (_) {
                                  setState(() => _showAllSuggestions = false);
                                  _loadSuggestedPhotos();
                                },
                              ),
                            ),
                            const SizedBox(width: 28),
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
                          if (row == 3 && column == 0) return _numberKey('*', '');
                          if (row == 3 && column == 2) return _numberKey('#', '');
                          final digit = row == 3 ? '0' : _digits[row * 3 + column];
                          final letters = row == 3 ? '+' : (_letters[digit] ?? '');
                          return _numberKey(digit, letters, voicemail: digit == '1');
                        }),
                      ),
                    );
                  }),
                ),
              ),
              SizedBox(
                height: 92,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: 'Video call',
                      onPressed: _number.isEmpty || _isLaunchingCall ? null : _startVideoCall,
                      icon: const Icon(Icons.videocam_outlined, size: 28, color: Color(0xFF20C879)),
                    ),
                    SizedBox(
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
                    if (_number.isNotEmpty)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _removeDigit,
                        onLongPress: _clearNumber,
                        child: Semantics(
                          button: true,
                          label: 'Delete one digit. Hold to clear the entire number.',
                          child: const Padding(
                            padding: EdgeInsets.all(12),
                            child: Icon(Icons.backspace_outlined, color: Colors.white70, size: 25),
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 48),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _numberKey(String digit, String letters, {bool voicemail = false}) {
    return Expanded(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final keyHeight = constraints.maxHeight;
          final digitSize = (keyHeight * 0.62).clamp(22.0, 43.0);
          return Center(
            child: SizedBox(
              width: 76,
              height: keyHeight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _appendDigit(digit),
                onLongPress: digit == '0' ? () => _appendDigit('+') : null,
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
                    if (voicemail)
                      const Icon(Icons.voicemail_outlined, size: 13, color: Colors.white54)
                    else if (letters.isNotEmpty)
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
