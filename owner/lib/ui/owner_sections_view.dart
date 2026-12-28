import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_widgets.dart';

// ============================================================================
// WEEKLY UPDATE HISTORY (OWN PHARMACY)
// ============================================================================
class WeeklyHistoryView extends StatefulWidget {
  const WeeklyHistoryView({super.key});
  @override
  State<WeeklyHistoryView> createState() => _WeeklyHistoryViewState();
}

class _WeeklyHistoryViewState extends State<WeeklyHistoryView> {
  bool _loading = true;
  List<dynamic> _history = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await OwnerApiClient.instance.get('/api/owner/weekly-history');
      if (mounted) {
        setState(() => _history = res['history'] as List<dynamic>? ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView(padding: const EdgeInsets.all(20), children: const [TwSkeletonList(rows: 5)]);
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Weekly Medicine Update History',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('Stay compliant by updating medicine stock every week.',
            style: TextStyle(fontSize: 13, color: TwColors.slate500)),
        const SizedBox(height: 16),
        if (_history.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No weekly updates recorded yet.')),
            ),
          )
        else
          ..._history.map((h) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: TwColors.emerald50,
                    child: Icon(Icons.check_circle_outline, color: TwColors.emerald600),
                  ),
                  title: Text('Week ${h['iso_week']}, ${h['iso_year']} (${h['week_start']} to ${h['week_end']})',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                  subtitle: Text(h['last_summary']?.toString() ?? '',
                      style: const TextStyle(fontSize: 12, color: TwColors.slate500)),
                  trailing: TwBadge(label: '${h['update_count']} updates'),
                ),
              )),
      ],
    );
  }
}

// ============================================================================
// REAL-TIME HELP CHAT BOX (SOCKET.IO WITH SUPER ADMIN)
// ============================================================================
class OwnerChatView extends StatefulWidget {
  const OwnerChatView({super.key, required this.pharmacyId});
  final String pharmacyId;

  @override
  State<OwnerChatView> createState() => _OwnerChatViewState();
}

class _OwnerChatViewState extends State<OwnerChatView> {
  bool _loading = true;
  List<dynamic> _messages = [];
  final _msgCtrl = TextEditingController();
  io.Socket? _socket;

  @override
  void initState() {
    super.initState();
    _initSocket();
    _load();
  }

  void _initSocket() {
    final token = OwnerApiClient.instance.token;
    if (token == null) return;
    _socket = io.io(
      ApiConfig.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({'token': token})
          .disableAutoConnect()
          .build(),
    );
    _socket!.on('chat:message', (data) {
      if (!mounted) return;
      setState(() => _messages.add(Map<String, dynamic>.from(data as Map)));
    });
    _socket!.connect();
  }

  @override
  void dispose() {
    _socket?.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await OwnerApiClient.instance
          .get('/api/chat/messages/${widget.pharmacyId}');
      if (mounted) {
        setState(() => _messages = res['messages'] as List<dynamic>? ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    if (_socket?.connected == true) {
      _socket!.emit('chat:send', {
        'pharmacyId': widget.pharmacyId,
        'message': text,
      });
    } else {
      await OwnerApiClient.instance.post('/api/chat/messages/${widget.pharmacyId}', {
        'message': text,
      });
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(20), child: TwSkeletonList(rows: 6));
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Column(
          children: [
            const ListTile(
              leading: Icon(Icons.support_agent_rounded, color: TwColors.emerald600),
              title: Text('Help Chat — Platform Super Admin',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              subtitle: Text('Connected via Socket.IO real-time messaging',
                  style: TextStyle(fontSize: 11)),
            ),
            const Divider(height: 1),
            Expanded(
              child: _messages.isEmpty
                  ? const Center(child: Text('Ask Super Admin for help anytime!'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(14),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) {
                        final m = _messages[i] as Map<String, dynamic>;
                        final mine = m['sender_role'] == 'owner';
                        return Align(
                          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            constraints: const BoxConstraints(maxWidth: 320),
                            decoration: BoxDecoration(
                              color: mine ? TwColors.emerald600 : TwColors.slate100,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(m['message']?.toString() ?? '',
                                    style: TextStyle(
                                        color: mine ? Colors.white : TwColors.slate900)),
                                const SizedBox(height: 2),
                                Text(m['sender_name']?.toString() ?? '',
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: mine ? Colors.white70 : TwColors.slate500)),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(hintText: 'Type your message...'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _send,
                    child: const Icon(Icons.send_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// LEGAL VIEW (PRIVACY POLICY & TERMS OF USE)
// ============================================================================
class LegalView extends StatelessWidget {
  const LegalView({super.key, required this.page});
  final String page;

  @override
  Widget build(BuildContext context) {
    final isPrivacy = page == 'privacy';
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(isPrivacy ? 'Privacy Policy' : 'Terms of Use',
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w700)),
                    const Divider(height: 24),
                    Text(
                      isPrivacy
                          ? 'Your uploaded pharmacy license and verification documents are automatically converted to .webp, stripped of EXIF data, and encrypted with AES-256-GCM before storage in Cloud Firestore. Raw images are never stored directly and cannot be read if leaked.\n\nYour public subdomain (<slug>.pharmahub.in) only exposes registration details, license number, and medicine stock in strict read-only mode.'
                          : '1. Newly registered pharmacy owners must change their temporary password within 24 hours before adding data.\n2. Complete your pharmacy profile and upload your drug license document before requesting subdomain release.\n3. Update medicine stock records weekly for monthly platform compliance audits.',
                      style: const TextStyle(
                          fontSize: 13.5, height: 1.55, color: TwColors.slate700),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
