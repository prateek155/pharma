import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_widgets.dart';

class AdminChatView extends StatefulWidget {
  const AdminChatView({super.key});

  @override
  State<AdminChatView> createState() => _AdminChatViewState();
}

class _AdminChatViewState extends State<AdminChatView> {
  bool _loading = true;
  List<dynamic> _conversations = [];
  String? _selectedPharmacyId;
  List<dynamic> _messages = [];
  final _msgCtrl = TextEditingController();
  io.Socket? _socket;

  @override
  void initState() {
    super.initState();
    _initSocket();
    _loadConversations();
  }

  void _initSocket() {
    final token = AdminApiClient.instance.token;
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
      final map = Map<String, dynamic>.from(data as Map);
      if (map['pharmacy_id'] == _selectedPharmacyId) {
        setState(() => _messages.add(map));
      }
      _loadConversations(silent: true);
    });
    _socket!.connect();
  }

  @override
  void dispose() {
    _socket?.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadConversations({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final res = await AdminApiClient.instance.get('/api/chat/conversations');
      final list = res['conversations'] as List<dynamic>? ?? [];
      if (mounted) {
        setState(() => _conversations = list);
        if (_selectedPharmacyId == null && list.isNotEmpty) {
          _selectPharmacy(list.first['pharmacyId'].toString());
        }
      }
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  Future<void> _selectPharmacy(String pharmacyId) async {
    setState(() => _selectedPharmacyId = pharmacyId);
    _socket?.emit('chat:join', pharmacyId);
    final res = await AdminApiClient.instance.get('/api/chat/messages/$pharmacyId');
    if (mounted) {
      setState(() => _messages = res['messages'] as List<dynamic>? ?? []);
    }
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _selectedPharmacyId == null) return;
    _msgCtrl.clear();
    if (_socket?.connected == true) {
      _socket!.emit('chat:send', {
        'pharmacyId': _selectedPharmacyId,
        'message': text,
      });
    } else {
      await AdminApiClient.instance.post('/api/chat/messages/$_selectedPharmacyId', {
        'message': text,
      });
      _selectPharmacy(_selectedPharmacyId!);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: TwSkeletonTable(rows: 7),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Row(
        children: [
          SizedBox(
            width: 280,
            child: Card(
              child: ListView(
                children: [
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Pharmacy Support Chats',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: TwColors.navy900)),
                  ),
                  Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: TwColors.blue50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TwColors.blue200),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.auto_delete_outlined,
                            size: 14, color: TwColors.blue600),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Auto-cleanup: chats older than 7 days delete automatically.',
                            style: TextStyle(
                                fontSize: 10.5,
                                color: TwColors.blue700,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  ..._conversations.map((c) {
                    final id = c['pharmacyId'].toString();
                    final selected = id == _selectedPharmacyId;
                    final unread = (c['unreadCount'] as num?)?.toInt() ?? 0;
                    return ListTile(
                      selected: selected,
                      selectedTileColor: TwColors.indigo50,
                      title: Text(c['pharmacyName'] ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      subtitle: Text(c['lastMessage'] ?? c['city'] ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11)),
                      trailing: unread > 0
                          ? CircleAvatar(
                              radius: 10,
                              backgroundColor: TwColors.indigo600,
                              child: Text('$unread',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 10)),
                            )
                          : null,
                      onTap: () => _selectPharmacy(id),
                    );
                  }),
                ],
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Card(
              child: Column(
                children: [
                  Expanded(
                    child: _messages.isEmpty
                        ? const Center(
                            child: Text('No messages yet. Say hello!',
                                style: TextStyle(color: TwColors.slate400)),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _messages.length,
                            itemBuilder: (_, i) {
                              final m = _messages[i] as Map<String, dynamic>;
                              final isAdmin = m['sender_role'] == 'super_admin';
                              return Align(
                                alignment: isAdmin
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 10),
                                  constraints: const BoxConstraints(maxWidth: 420),
                                  decoration: BoxDecoration(
                                    color: isAdmin
                                        ? TwColors.indigo600
                                        : TwColors.slate100,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        m['message']?.toString() ?? '',
                                        style: TextStyle(
                                          color: isAdmin
                                              ? Colors.white
                                              : TwColors.slate900,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        m['sender_name']?.toString() ?? '',
                                        style: TextStyle(
                                          color: isAdmin
                                              ? Colors.white70
                                              : TwColors.slate500,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            onSubmitted: (_) => _send(),
                            decoration: const InputDecoration(
                              hintText: 'Reply to pharmacy owner (real-time Socket.IO)...',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _send,
                          icon: const Icon(Icons.send_rounded, size: 16),
                          label: const Text('Send'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
