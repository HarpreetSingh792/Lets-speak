import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

typedef PhoneNumberCallback = void Function(String number);

class RecentCallsPage extends StatelessWidget {
  const RecentCallsPage({super.key, required this.onCall});
  final PhoneNumberCallback onCall;

  @override
  Widget build(BuildContext context) => _PhoneDataPage(
        title: 'Recent calls',
        subtitle: 'Your device call history',
        method: 'getRecentCalls',
        onCall: onCall,
        isRecentCalls: true,
      );
}

class ContactsPage extends StatelessWidget {
  const ContactsPage({super.key, required this.onCall});
  final PhoneNumberCallback onCall;

  @override
  Widget build(BuildContext context) => _PhoneDataPage(
        title: 'Contacts',
        subtitle: 'People saved on your device',
        method: 'getContacts',
        onCall: onCall,
        isRecentCalls: false,
      );
}

class _PhoneDataPage extends StatefulWidget {
  const _PhoneDataPage({
    required this.title,
    required this.subtitle,
    required this.method,
    required this.onCall,
    required this.isRecentCalls,
  });

  final String title;
  final String subtitle;
  final String method;
  final PhoneNumberCallback onCall;
  final bool isRecentCalls;

  @override
  State<_PhoneDataPage> createState() => _PhoneDataPageState();
}

class _SwipeToCallBackground extends StatelessWidget {
  const _SwipeToCallBackground({required this.alignment});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Container(
        alignment: alignment,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        color: const Color(0xFF123D2B),
        child: const Icon(Icons.call_rounded, color: Color(0xFF42D392), size: 25),
      );
}

class _PhoneDataPageState extends State<_PhoneDataPage> with WidgetsBindingObserver {
  static const _channel = MethodChannel('callmind/telecom');
  static const _green = Color(0xFF42D392);
  late Future<List<Map<String, dynamic>>> _items;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _items = _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _channel.invokeListMethod<dynamic>(widget.method) ?? [];
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _items = next);
    await next;
  }

  Future<void> _requestPermissions() async {
    try {
      await _channel.invokeMethod<Map<dynamic, dynamic>>('requestDataPermissions');
      await _refresh();
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message ?? 'Permission request failed.')),
        );
      }
    }
  }

  String _callType(dynamic raw) {
    switch (raw) {
      case 1: return 'Incoming';
      case 2: return 'Outgoing';
      case 3: return 'Missed';
      case 4: return 'Voicemail';
      case 5: return 'Rejected';
      case 6: return 'Blocked';
      default: return 'Call';
    }
  }

  String _dateLabel(dynamic raw) {
    final millis = raw is num ? raw.toInt() : 0;
    if (millis <= 0) return '';
    final date = DateTime.fromMillisecondsSinceEpoch(millis);
    final now = DateTime.now();
    if (date.year == now.year && date.month == now.month && date.day == now.day) {
      return 'Today, ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    }
    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w700, color: Colors.white)),
                  const SizedBox(height: 5),
                  Text(widget.subtitle, style: const TextStyle(color: Colors.white60)),
                  const SizedBox(height: 18),
                  TextField(
                    onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: widget.isRecentCalls ? 'Search call history' : 'Search contacts',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(Icons.search, color: _green),
                      filled: true,
                      fillColor: const Color(0xFF171717),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF16A765), width: 1)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _items,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: _green));
                  }
                  if (snapshot.hasError) {
                    return _permissionState(snapshot.error.toString());
                  }
                  final rows = (snapshot.data ?? []).where((row) {
                    final name = (row['name'] ?? '').toString().toLowerCase();
                    final number = (row['number'] ?? '').toString().toLowerCase();
                    return name.contains(_query) || number.contains(_query);
                  }).toList();
                  if (rows.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          _query.isEmpty
                              ? (widget.isRecentCalls ? 'No recent calls found on this device.' : 'No contacts with phone numbers found.')
                              : 'No matches found.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white60, height: 1.5),
                        ),
                      ),
                    );
                  }
                  return RefreshIndicator(
                    color: _green,
                    onRefresh: _refresh,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, thickness: 1, color: Color(0x22FFFFFF)),
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final name = (row['name'] ?? '').toString();
                        final number = (row['number'] ?? '').toString();
                        final title = name.isNotEmpty ? name : number;
                        final subtitle = widget.isRecentCalls
                            ? '$number  •  ${_callType(row['type'])}  •  ${_dateLabel(row['date'])}'
                            : number;
                        final callRow = ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                          minLeadingWidth: 42,
                          leading: CircleAvatar(
                            radius: 21,
                            backgroundColor: const Color(0xFF242424),
                            child: Icon(
                              widget.isRecentCalls ? Icons.call_rounded : Icons.person_outline_rounded,
                              color: Colors.white70,
                              size: 21,
                            ),
                          ),
                          title: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 16),
                          ),
                          subtitle: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white60, fontSize: 13),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!widget.isRecentCalls)
                                IconButton(
                                  tooltip: 'Edit contact',
                                  onPressed: row['id'] == null ? null : () async {
                                    try {
                                      await _channel.invokeMethod<bool>('editContact', {'contactId': row['id'].toString()});
                                    } on PlatformException catch (error) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(error.message ?? 'Could not edit contact.')),
                                      );
                                    }
                                  },
                                  icon: const Icon(Icons.edit_outlined, color: Colors.white70, size: 21),
                                ),
                              IconButton(
                                tooltip: 'Call $number',
                                onPressed: number.isEmpty ? null : () => widget.onCall(number),
                                icon: const Icon(Icons.call_rounded, color: Color(0xFF16A765), size: 22),
                              ),
                            ],
                          ),
                        );
                        if (!widget.isRecentCalls || number.isEmpty) return callRow;
                        return Dismissible(
                          key: ValueKey('recent-${row['date'] ?? index}-$number-$index'),
                          direction: DismissDirection.horizontal,
                          background: const _SwipeToCallBackground(alignment: Alignment.centerLeft),
                          secondaryBackground: const _SwipeToCallBackground(alignment: Alignment.centerRight),
                          confirmDismiss: (_) async {
                            widget.onCall(number);
                            return false;
                          },
                          child: callRow,
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permissionState(String error) {
    final denied = error.contains('CONTACTS_PERMISSION') || error.contains('CALL_LOG_PERMISSION');
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, color: _green, size: 38),
            const SizedBox(height: 12),
            Text(
              denied ? 'Permission needed' : 'Could not load phone data',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              denied
                  ? 'Allow ${widget.isRecentCalls ? 'Call history' : 'Contacts'} access to show this information.'
                  : 'Please try again. If the problem continues, check the app permissions in Android Settings.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, height: 1.4),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _requestPermissions,
              style: FilledButton.styleFrom(backgroundColor: _green, foregroundColor: const Color(0xFF07120C)),
              child: const Text('Grant permission / Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
