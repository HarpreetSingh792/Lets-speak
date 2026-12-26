import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Familiar Android dialer surface. CallMind's AI workspace is intentionally
/// kept behind a separate tab and retains its own glass visual identity.
class CallMindDialerPage extends StatefulWidget {
  const CallMindDialerPage({super.key, required this.libraryBuilder});

  final WidgetBuilder libraryBuilder;

  @override
  State<CallMindDialerPage> createState() => _CallMindDialerPageState();
}

class _CallMindDialerPageState extends State<CallMindDialerPage> {
  static const _green = Color(0xFF16834A);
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
  bool _isLaunchingCall = false;\n  static const _telecom = MethodChannel('callmind/telecom');\n  bool _isDefaultDialer = false;\n\n  @override\n  void initState() {\n    super.initState();\n    _refreshDialerRole();\n  }\n\n  Future<void> _refreshDialerRole() async {\n    try {\n      final held = await _telecom.invokeMethod<bool>('isDefaultDialer') ?? false;\n      if (mounted) setState(() => _isDefaultDialer = held);\n    } on PlatformException catch (_) {\n      if (mounted) setState(() => _isDefaultDialer = false);\n    }\n  }\n\n  Future<void> _requestDialerRole() async {\n    try {\n      await _telecom.invokeMethod<bool>('requestDefaultDialer');\n      await _refreshDialerRole();\n      if (mounted) _showMessage(_isDefaultDialer ? 'CallMind is now the default dialer.' : 'Choose CallMind in the Android role prompt to continue.');\n    } on PlatformException catch (error) {\n      if (mounted) _showMessage(error.message ?? 'Could not request the dialer role.');\n    }\n  }

  String get _number => _numberController.text.trim();

  void _appendDigit(String digit) {
    _numberController.text += digit;
    _numberController.selection = TextSelection.collapsed(
      offset: _numberController.text.length,
    );
    setState(() {});
  }

  void _removeDigit() {
    final value = _numberController.text;
    if (value.isEmpty) return;
    _numberController.text = value.substring(0, value.length - 1);
    _numberController.selection = TextSelection.collapsed(
      offset: _numberController.text.length,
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

