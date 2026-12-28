import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_widgets.dart';

/// Displays all notifications sent by Super Admin (via FCM + real-time portal inbox).
class OwnerNotificationsView extends StatefulWidget {
  const OwnerNotificationsView({super.key, this.onUnreadChanged});
  final void Function(int unreadCount)? onUnreadChanged;

  @override
  State<OwnerNotificationsView> createState() => _OwnerNotificationsViewState();
}

class _OwnerNotificationsViewState extends State<OwnerNotificationsView> {
  bool _loading = true;
  List<dynamic> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await OwnerApiClient.instance.get('/api/owner/notifications');
      final list = res['notifications'] as List<dynamic>? ?? [];
      final unread = (res['unreadCount'] as num?)?.toInt() ?? 0;
      if (mounted) {
        setState(() => _items = list);
        widget.onUnreadChanged?.call(unread);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(String id) async {
    await OwnerApiClient.instance.post('/api/owner/notifications/$id/read', {});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd MMM yyyy, hh:mm a');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Notifications & Reminders',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Messages and weekly compliance reminders sent by Super Admin via FCM.',
              style: TextStyle(fontSize: 13, color: TwColors.slate500)),
          const SizedBox(height: 16),
          if (_loading)
            const TwSkeletonList(rows: 5)
          else if (_items.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: Text('No notifications received yet.')),
              ),
            )
          else
            ..._items.map((raw) {
              final n = raw as Map<String, dynamic>;
              final isRead = n['is_read'] == true;
              final dt = DateTime.tryParse(n['created_at']?.toString() ?? '');
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                color: isRead ? Colors.white : TwColors.emerald50,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        isRead ? TwColors.slate100 : TwColors.emerald600,
                    child: Icon(
                      Icons.notifications_active_rounded,
                      size: 18,
                      color: isRead ? TwColors.slate500 : Colors.white,
                    ),
                  ),
                  title: Text(
                    n['title']?.toString() ?? 'Notification',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isRead ? FontWeight.w600 : FontWeight.w700,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(n['message']?.toString() ?? '',
                          style: const TextStyle(
                              fontSize: 13, color: TwColors.slate800)),
                      const SizedBox(height: 4),
                      Text(
                        '${n['sender_name'] ?? 'Super Admin'} • ${dt != null ? df.format(dt.toLocal()) : ''}',
                        style: const TextStyle(
                            fontSize: 11, color: TwColors.slate500),
                      ),
                    ],
                  ),
                  trailing: isRead
                      ? const TwBadge(
                          label: 'Read',
                          color: TwColors.slate600,
                          bg: TwColors.slate100,
                          border: TwColors.slate200,
                        )
                      : TextButton(
                          onPressed: () => _markRead(n['id'].toString()),
                          child: const Text('Mark read'),
                        ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
