import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import 'admin_sections_view.dart';
import 'chat_view.dart';
import 'clinics_admin_view.dart';
import 'core_admin_tables.dart';
import 'dashboard_view.dart';
import 'extra_admin_views.dart';
import 'pharmacies_view.dart';
import 'plans_domains_view.dart';

class SuperAdminShell extends StatefulWidget {
  const SuperAdminShell({
    super.key,
    required this.user,
    required this.onLogout,
  });

  final Map<String, dynamic> user;
  final VoidCallback onLogout;

  @override
  State<SuperAdminShell> createState() => _SuperAdminShellState();
}

class _SuperAdminShellState extends State<SuperAdminShell> {
  int _index = 0;

  // Exact sidebar order: Privacy & Terms removed, Expiry/Reports/Doctors/Settings added,
  // and NO Upgrade to Pro card at bottom!
  static const _items = [
    _NavItem('Dashboard', Icons.grid_view_rounded, section: 'PLATFORM'),
    _NavItem('Pharmacies', Icons.local_pharmacy_outlined, section: 'PHARMACY PORTAL'),
    _NavItem('All Users', Icons.people_outline_rounded),
    _NavItem('Audit Logs', Icons.policy_outlined),
    _NavItem('Update History', Icons.history_rounded),
    _NavItem('Subscriptions', Icons.account_balance_wallet_outlined),
    _NavItem('Plans & Domains', Icons.workspace_premium_outlined),
    _NavItem('Inquiries', Icons.mark_email_unread_outlined),
    _NavItem('Notifications', Icons.notifications_outlined),
    _NavItem('Chat Support', Icons.chat_bubble_outline_rounded),
    _NavItem('Doctors', Icons.medical_services_outlined),
    _NavItem('Expiry Management', Icons.event_busy_outlined),
    _NavItem('Reports & Analytics', Icons.bar_chart_rounded),
    _NavItem('Settings', Icons.settings_outlined),
    _NavItem('Clinics & Labs', Icons.local_hospital_outlined, section: 'CLINIC & LAB PORTAL'),
    _NavItem('Clinic Plans', Icons.card_membership_outlined),
    _NavItem('Clinic Inquiries', Icons.contact_mail_outlined),
  ];

  Widget _buildBody() {
    switch (_index) {
      case 0:
        return DashboardView(
          adminName: widget.user['full_name']?.toString() ?? 'Admin',
          onNavigate: (i) => setState(() => _index = i),
        );
      case 1:
        return const PharmaciesView();
      case 2:
        return const UsersView();
      case 3:
        return const AuditLogsView();
      case 4:
        return const ComplianceView();
      case 5:
        return const SubscriptionsView();
      case 6:
        return const PlansAndDomainsView();
      case 7:
        return const InquiriesView();
      case 8:
        return const NotificationControlView();
      case 9:
        return const AdminChatView();
      case 10:
        return const DoctorsView();
      case 11:
        return const ExpiryManagementView();
      case 12:
        return const ReportsAnalyticsView();
      case 13:
        return SettingsView(user: widget.user);
      case 14:
        return const ClinicsAdminView(key: ValueKey('clinics-0'), initialTab: 0);
      case 15:
        return const ClinicsAdminView(key: ValueKey('clinics-1'), initialTab: 1);
      case 16:
        return const ClinicsAdminView(key: ValueKey('clinics-2'), initialTab: 2);
      default:
        return SettingsView(user: widget.user);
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
          // Brand Logo Header — "pharmahub"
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
                  child: const Icon(Icons.add_rounded,
                      color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('pharmahub',
                          style: TextStyle(
                              color: TwColors.slate900,
                              fontWeight: FontWeight.w800,
                              fontSize: 16.5,
                              letterSpacing: -0.3)),
                      Text('Smart Pharmacy Management',
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: TwColors.slate500, fontSize: 10.5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              'MAIN MENU',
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
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final it = _items[i];
                  final active = _index == i;
                  final navBtn = Padding(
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
                                    color: Color(0x280D9488),
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              it.icon,
                              size: 19,
                              color: active ? Colors.white : TwColors.slate500,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                it.label,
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
                          ],
                        ),
                      ),
                    ),
                  );
                  if (it.section != null && i > 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
                          child: Text(
                            it.section!,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: TwColors.slate400,
                            ),
                          ),
                        ),
                        navBtn,
                      ],
                    );
                  }
                  return navBtn;
                },
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            dense: true,
            leading: const Icon(Icons.logout_rounded,
                size: 18, color: TwColors.rose600),
            title: const Text(
              'Logout',
              style: TextStyle(
                  color: TwColors.slate700,
                  fontSize: 13,
                  fontWeight: FontWeight.w600),
            ),
            onTap: () async {
              await AdminApiClient.instance.setToken(null);
              widget.onLogout();
            },
          ),
        ],
      ),
    );
  }

  Widget _topBar({required bool wide}) {
    final adminName = widget.user['full_name']?.toString() ?? 'Platform Owner';
    final initials = adminName
        .split(' ')
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e[0].toUpperCase())
        .join();

    return Container(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
      color: TwColors.slate50,
      child: Row(
        children: [
          if (!wide) ...[
            Builder(
              builder: (ctx) => IconButton(
                icon: const Icon(Icons.menu_rounded),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
            const SizedBox(width: 6),
          ],
          // Search Bar on LEFT with full rounded curve
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: TwColors.slate200),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A0F172A),
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: TextField(
                  onSubmitted: (_) => setState(() => _index = 1),
                  decoration: const InputDecoration(
                    hintText: 'Search pharmacies, users, logs...',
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
          const SizedBox(width: 12),
          // Right: Notification, Chat, and Rounded Platform Owner Dropdown (Profile + Logout)
          _TopIconButton(
            icon: Icons.notifications_none_rounded,
            tooltip: 'Notifications',
            onTap: () => setState(() => _index = 8),
          ),
          const SizedBox(width: 10),
          _TopIconButton(
            icon: Icons.chat_bubble_outline_rounded,
            tooltip: 'Chat Support',
            onTap: () => setState(() => _index = 9),
          ),
          const SizedBox(width: 12),
          _AttachedAccountMenu(
            wide: wide,
            name: adminName,
            role: 'Super Admin',
            initials: initials.isEmpty ? 'PA' : initials,
            onProfile: () => setState(() => _index = 13),
            onLogout: () async {
              await AdminApiClient.instance.setToken(null);
              widget.onLogout();
            },
          ),
        ],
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
                    Expanded(child: _buildBody()),
                  ],
                ),
              ),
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
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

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
            child: Icon(icon, size: 19, color: TwColors.slate600),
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
                      hoverBg: TwColors.teal50,
                      hoverIconColor: TwColors.teal700,
                      hoverTextColor: TwColors.teal700,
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
                  backgroundColor: TwColors.teal700,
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
  const _NavItem(this.label, this.icon, {this.section});
  final String label;
  final IconData icon;
  final String? section;
}
