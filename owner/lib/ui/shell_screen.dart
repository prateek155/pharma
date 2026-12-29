import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import 'daily_sales_view.dart';
import 'dashboard_view.dart';
import 'medicines_view.dart';
import 'notifications_view.dart';
import 'owner_sections_view.dart';
import 'profile_view.dart';
import 'settings_view.dart';
import 'staff_view.dart';
import 'suppliers_view.dart';

class OwnerShell extends StatefulWidget {
  const OwnerShell({
    super.key,
    required this.user,
    required this.pharmacy,
    required this.onLogout,
    required this.onPharmacyChanged,
  });

  final Map<String, dynamic> user;
  final Map<String, dynamic> pharmacy;
  final VoidCallback onLogout;
  final void Function(Map<String, dynamic> pharmacy) onPharmacyChanged;

  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int _index = 0;
  int _unreadNotifs = 0;
  io.Socket? _notifSocket;

  // Audit Logs REMOVED, Logout REMOVED from sidebar,
  // Suppliers, Staff Management & Settings ADDED!
  static const _nav = [
    _NavItem('Dashboard', Icons.grid_view_rounded),          // 0
    _NavItem('Medicines', Icons.medication_outlined),        // 1
    _NavItem('Daily Sales', Icons.edit_note_rounded),        // 2
    _NavItem('Suppliers', Icons.local_shipping_outlined),    // 3
    _NavItem('Staff Management', Icons.badge_outlined),      // 4
    _NavItem('History', Icons.history_rounded),              // 5
    _NavItem('Help Chat', Icons.chat_bubble_outline_rounded),// 6
    _NavItem('Notifications', Icons.notifications_outlined), // 7
    _NavItem('Profile', Icons.store_outlined),               // 8
    _NavItem('Settings', Icons.settings_outlined),           // 9
  ];

  @override
  void initState() {
    super.initState();
    _loadUnreadCount();
    _listenForNotifications();
  }

  Future<void> _loadUnreadCount() async {
    try {
      final res = await OwnerApiClient.instance.get('/api/owner/notifications');
      if (mounted) {
        setState(() => _unreadNotifs = (res['unreadCount'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {}
  }

  void _listenForNotifications() {
    final token = OwnerApiClient.instance.token;
    if (token == null) return;
    _notifSocket = io.io(
      ApiConfig.baseUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .setAuth({'token': token})
          .disableAutoConnect()
          .build(),
    );
    _notifSocket!.on('notification:new', (data) {
      if (!mounted) return;
      final map = Map<String, dynamic>.from(data as Map);
      setState(() => _unreadNotifs += 1);
      TwToast.info(
        context,
        '${map['message'] ?? ''}',
        title: map['title']?.toString() ?? 'Reminder',
        duration: const Duration(seconds: 7),
        actionLabel: 'View',
        onAction: () => setState(() => _index = 7),
      );
    });
    _notifSocket!.connect();
  }

  @override
  void dispose() {
    _notifSocket?.dispose();
    super.dispose();
  }

  Widget _body() {
    switch (_index) {
      case 0:
        return OwnerDashboardView(
          ownerName: widget.user['full_name']?.toString() ?? 'Owner',
          onNavigate: (i) {
            // Map Profile shortcut from Dashboard banner cleanly to index 8
            setState(() => _index = i == 7 ? 8 : i);
          },
        );
      case 1:
        return const MedicinesView();
      case 2:
        return DailySalesView(pharmacy: widget.pharmacy);
      case 3:
        return const SuppliersView();
      case 4:
        return const StaffManagementView();
      case 5:
        return const WeeklyHistoryView();
      case 6:
        return OwnerChatView(pharmacyId: widget.pharmacy['id'].toString());
      case 7:
        return OwnerNotificationsView(
          onUnreadChanged: (c) {
            if (mounted) setState(() => _unreadNotifs = c);
          },
        );
      case 8:
        return ProfileView(onProfileUpdated: widget.onPharmacyChanged);
      default:
        return OwnerSettingsView(
          user: widget.user,
          pharmacy: widget.pharmacy,
          onBackToDashboard: () => setState(() => _index = 0),
          onAccountDeletedLogout: widget.onLogout,
        );
    }
  }

  Widget _sidebar({bool isDrawer = false}) {
    return Container(
      width: 248,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: TwColors.slate200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: TwColors.activePillGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.local_pharmacy_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.pharmacy['name']?.toString() ?? 'pharmahub',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: TwColors.slate900,
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const Text(
                        'pharmahub Owner Portal',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: TwColors.slate500, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              'STORE MENU',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: TwColors.slate400,
              ),
            ),
          ),
          Expanded(
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _nav.length,
                itemBuilder: (_, i) {
                  final active = _index == i;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() => _index = i);
                        if (isDrawer) Navigator.pop(context);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          gradient: active ? TwColors.activePillGradient : null,
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: active
                              ? const [
                                  BoxShadow(
                                    color: Color(0x283730A3),
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _nav[i].icon,
                              size: 19,
                              color: active ? Colors.white : TwColors.slate500,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _nav[i].label,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight:
                                      active ? FontWeight.w700 : FontWeight.w500,
                                  color: active
                                      ? Colors.white
                                      : TwColors.slate700,
                                ),
                              ),
                            ),
                            if (i == 7 && _unreadNotifs > 0)
                              CircleAvatar(
                                radius: 10,
                                backgroundColor: TwColors.rose600,
                                child: Text(
                                  '$_unreadNotifs',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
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
          ),
        ],
      ),
    );
  }

  Widget _topBar({required bool wide}) {
    final ownerName = widget.user['full_name']?.toString() ?? 'Owner';
    final initials = ownerName
        .split(' ')
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e[0].toUpperCase())
        .join();

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: TwColors.slate200)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            wide ? 20 : 12,
            wide ? 12 : 8,
            wide ? 20 : 12,
            wide ? 10 : 8,
          ),
          child: Row(
            children: [
              if (!wide) ...[
                Builder(
                  builder: (ctx) => IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.menu_rounded, color: TwColors.slate800),
                    onPressed: () => Scaffold.of(ctx).openDrawer(),
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'PharmaHub',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: TwColors.slate900,
                    letterSpacing: -0.3,
                  ),
                ),
              ] else
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: TwColors.slate50,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: TwColors.slate200),
                      ),
                      child: TextField(
                        onSubmitted: (_) => setState(() => _index = 1),
                        decoration: const InputDecoration(
                          hintText: 'Search medicines, invoices...',
                          hintStyle:
                              TextStyle(fontSize: 13, color: TwColors.slate400),
                          prefixIcon: Icon(Icons.search_rounded,
                              size: 19, color: TwColors.slate400),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                        ),
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              if (!wide) ...[
                _TopIconButton(
                  icon: Icons.search_rounded,
                  tooltip: 'Search Medicines',
                  onTap: () => setState(() => _index = 1),
                ),
                const SizedBox(width: 6),
              ],
              _TopIconButton(
                icon: Icons.notifications_none_rounded,
                tooltip: 'Notifications',
                badgeCount: _unreadNotifs,
                onTap: () => setState(() => _index = 7),
              ),
              SizedBox(width: wide ? 8 : 6),
              _TopIconButton(
                icon: Icons.chat_bubble_outline_rounded,
                tooltip: 'Help Chat',
                onTap: () => setState(() => _index = 6),
              ),
              SizedBox(width: wide ? 10 : 6),
              _AttachedAccountMenu(
                wide: wide,
                name: ownerName,
                role: 'Pharmacy Owner',
                initials: initials.isEmpty ? 'OW' : initials,
                onProfile: () => setState(() => _index = 8),
                onLogout: () async {
                  await OwnerApiClient.instance.setToken(null);
                  widget.onLogout();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 960;
        return Scaffold(
          drawer: wide ? null : Drawer(child: _sidebar(isDrawer: true)),
          body: Row(
            children: [
              if (wide) _sidebar(),
              Expanded(
                child: Column(
                  children: [
                    _topBar(wide: wide),
                    Expanded(child: _body()),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: _index <= 4 ? _index : 0,
                  onDestinationSelected: (i) => setState(() => _index = i),
                  destinations: const [
                    NavigationDestination(
                        icon: Icon(Icons.grid_view_outlined), label: 'Home'),
                    NavigationDestination(
                        icon: Icon(Icons.medication_outlined), label: 'Stock'),
                    NavigationDestination(
                        icon: Icon(Icons.receipt_long_outlined), label: 'Billing'),
                    NavigationDestination(
                        icon: Icon(Icons.local_shipping_outlined), label: 'Suppliers'),
                    NavigationDestination(
                        icon: Icon(Icons.badge_outlined), label: 'Staff'),
                  ],
                ),
        );
      },
    );
  }
}

class _TopIconButton extends StatelessWidget {
  const _TopIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: TwColors.slate200),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 10,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: Badge(
                isLabelVisible: badgeCount > 0,
                label: Text('$badgeCount'),
                child: Icon(icon, size: 19, color: TwColors.slate600),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AttachedAccountMenu extends StatefulWidget {
  const _AttachedAccountMenu({
    required this.wide,
    required this.name,
    required this.role,
    required this.initials,
    required this.onProfile,
    required this.onLogout,
  });

  final bool wide;
  final String name;
  final String role;
  final String initials;
  final VoidCallback onProfile;
  final Future<void> Function() onLogout;

  @override
  State<_AttachedAccountMenu> createState() => _AttachedAccountMenuState();
}

class _AttachedAccountMenuState extends State<_AttachedAccountMenu> {
  final LayerLink _link = LayerLink();
  final GlobalKey _triggerKey = GlobalKey();
  OverlayEntry? _entry;
  bool _open = false;

  void _toggle() {
    if (_open) {
      _close();
    } else {
      _show();
    }
  }

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted && _open) setState(() => _open = false);
  }

  void _show() {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final size = box.size;
    final menuWidth = widget.wide ? size.width : 176.0;
    final dx = widget.wide ? 0.0 : size.width - menuWidth;

    _entry = OverlayEntry(
      builder: (_) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _close,
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: Offset(dx, size.height - 1),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: menuWidth,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: widget.wide
                      ? const BorderRadius.vertical(bottom: Radius.circular(22))
                      : BorderRadius.circular(18),
                  border: const Border(
                    left: BorderSide(color: TwColors.slate200),
                    right: BorderSide(color: TwColors.slate200),
                    bottom: BorderSide(color: TwColors.slate200),
                    top: BorderSide(color: TwColors.slate100),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x180F172A),
                      blurRadius: 16,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _DropdownHoverItem(
                      icon: Icons.person_outline_rounded,
                      label: 'Profile',
                      iconColor: TwColors.slate700,
                      textColor: TwColors.slate900,
                      hoverBg: TwColors.indigo50,
                      hoverIconColor: TwColors.indigo700,
                      hoverTextColor: TwColors.indigo700,
                      onTap: () {
                        _close();
                        widget.onProfile();
                      },
                    ),
                    const Divider(height: 1, color: TwColors.slate100),
                    _DropdownHoverItem(
                      icon: Icons.logout_rounded,
                      label: 'Logout',
                      iconColor: TwColors.rose600,
                      textColor: TwColors.rose600,
                      hoverBg: const Color(0xFFFEE2E2),
                      hoverIconColor: TwColors.rose700,
                      hoverTextColor: TwColors.rose700,
                      onTap: () async {
                        _close();
                        await widget.onLogout();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_entry!);
    setState(() => _open = true);
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _toggle,
          child: Container(
            key: _triggerKey,
            height: 44,
            padding: EdgeInsets.fromLTRB(6, 4, widget.wide ? 12 : 8, 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: _open && widget.wide
                  ? const BorderRadius.vertical(top: Radius.circular(22))
                  : BorderRadius.circular(22),
              border: _open && widget.wide
                  ? const Border(
                      top: BorderSide(color: TwColors.slate200),
                      left: BorderSide(color: TwColors.slate200),
                      right: BorderSide(color: TwColors.slate200),
                    )
                  : Border.all(color: TwColors.slate200),
              boxShadow: _open
                  ? const []
                  : const [
                      BoxShadow(
                        color: Color(0x0A0F172A),
                        blurRadius: 10,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: TwColors.indigo700,
                  child: Text(
                    widget.initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                if (widget.wide) ...[
                  const SizedBox(width: 9),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: TwColors.slate900,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        widget.role,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: TwColors.slate500,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                ],
                AnimatedRotation(
                  turns: _open ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  child: const Icon(Icons.keyboard_arrow_down_rounded,
                      size: 18, color: TwColors.slate500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DropdownHoverItem extends StatefulWidget {
  const _DropdownHoverItem({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.textColor,
    required this.hoverBg,
    required this.hoverIconColor,
    required this.hoverTextColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final Color textColor;
  final Color hoverBg;
  final Color hoverIconColor;
  final Color hoverTextColor;
  final VoidCallback onTap;

  @override
  State<_DropdownHoverItem> createState() => _DropdownHoverItemState();
}

class _DropdownHoverItemState extends State<_DropdownHoverItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          color: _hovered ? widget.hoverBg : Colors.white,
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: _hovered ? widget.hoverIconColor : widget.iconColor,
              ),
              const SizedBox(width: 10),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: _hovered ? widget.hoverTextColor : widget.textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem(this.label, this.icon);
  final String label;
  final IconData icon;
}
