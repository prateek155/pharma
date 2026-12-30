import 'package:flutter/material.dart';
import '../core/clinic_api_client.dart';
import '../core/clinic_theme.dart';
import 'clinic_sections.dart';

class ClinicShell extends StatefulWidget {
  const ClinicShell({
    super.key,
    required this.user,
    required this.clinic,
    this.access,
    required this.onLogout,
    required this.onUpdated,
  });

  final Map<String, dynamic> user;
  final Map<String, dynamic> clinic;
  final Map<String, dynamic>? access;
  final VoidCallback onLogout;
  final void Function(Map<String, dynamic> clinic, Map<String, dynamic>? access) onUpdated;

  @override
  State<ClinicShell> createState() => _ClinicShellState();
}

class _ClinicNav {
  const _ClinicNav(this.id, this.label, this.icon, this.featureKey);
  final int id;
  final String label;
  final IconData icon;
  final String? featureKey;
}

class _ClinicShellState extends State<ClinicShell> {
  int _index = 0;

  static const _items = [
    _ClinicNav(0, 'Dashboard', Icons.grid_view_rounded, 'dashboard'),
    _ClinicNav(1, 'Services & Prices', Icons.medical_services_outlined, 'services'),
    _ClinicNav(2, 'Timings (Sun–Sat)', Icons.schedule_rounded, 'timings'),
    _ClinicNav(3, 'Online Bookings', Icons.event_available_rounded, 'online_booking'),
    _ClinicNav(4, 'Staff Roster', Icons.groups_outlined, 'staff_management'),
    _ClinicNav(5, 'Payment Records', Icons.payments_outlined, 'payments'),
    _ClinicNav(6, 'Profile & WhatsApp', Icons.storefront_outlined, null),
  ];

  List<_ClinicNav> get _visible {
    final list = widget.access?['enabledFeatures'];
    if (list is! List) return _items;
    final set = list.map((e) => e.toString()).toSet();
    return _items.where((it) => it.featureKey == null || set.contains(it.featureKey)).toList();
  }

  @override
  void initState() {
    super.initState();
    _ensureIndex();
  }

  @override
  void didUpdateWidget(covariant ClinicShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureIndex();
  }

  void _ensureIndex() {
    final v = _visible;
    if (v.isNotEmpty && !v.any((e) => e.id == _index)) {
      _index = v.first.id;
    }
  }

  Widget _body() {
    switch (_index) {
      case 0:
        return ClinicDashboardView(
          clinic: widget.clinic,
          onNavigate: (i) {
            if (_visible.any((n) => n.id == i)) setState(() => _index = i);
          },
        );
      case 1:
        return const ClinicServicesView();
      case 2:
        return const ClinicTimingsView();
      case 3:
        return const ClinicBookingsView();
      case 4:
        return const ClinicStaffView();
      case 5:
        return const ClinicPaymentsView();
      default:
        return ClinicProfileView(onUpdated: widget.onUpdated);
    }
  }

  Widget _sidebar({required bool wide, required List<_ClinicNav> visible, required String planName}) {
    return Container(
      width: 250,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: ClinicColors.border)),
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
                    gradient: ClinicColors.brandGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.biotech_rounded, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.clinic['name']?.toString() ?? 'ClinicHub',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                          color: ClinicColors.navy,
                        ),
                      ),
                      Text(
                        '$planName Plan',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10.5, color: ClinicColors.muted),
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
              'CLINIC MENU',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
                color: ClinicColors.muted,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: visible.length,
              itemBuilder: (_, i) {
                final it = visible[i];
                final active = _index == it.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => _index = it.id);
                      if (!wide) Navigator.pop(context);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10.5),
                      decoration: BoxDecoration(
                        gradient: active ? ClinicColors.brandGradient : null,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: active
                            ? const [
                                BoxShadow(
                                  color: Color(0x280F766E),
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
                            color: active ? Colors.white : ClinicColors.muted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              it.label,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                color: active ? Colors.white : ClinicColors.body,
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
        ],
      ),
    );
  }

  Widget _topBar({required bool wide, required String planName}) {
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
        border: Border(bottom: BorderSide(color: ClinicColors.border)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(wide ? 20 : 12, wide ? 12 : 8, wide ? 20 : 12, wide ? 10 : 8),
          child: Row(
            children: [
              if (!wide) ...[
                Builder(
                  builder: (ctx) => IconButton(
                    icon: const Icon(Icons.menu_rounded, color: ClinicColors.navy),
                    onPressed: () => Scaffold.of(ctx).openDrawer(),
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'ClinicHub',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ClinicColors.navy),
                ),
              ] else
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Container(
                      height: 42,
                      decoration: BoxDecoration(
                        color: ClinicColors.canvas,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: ClinicColors.border),
                      ),
                      child: TextField(
                        onSubmitted: (_) {
                          if (_visible.any((n) => n.id == 1)) setState(() => _index = 1);
                        },
                        decoration: const InputDecoration(
                          hintText: 'Search services, tests...',
                          hintStyle: TextStyle(fontSize: 13, color: ClinicColors.muted),
                          prefixIcon: Icon(Icons.search_rounded, size: 18, color: ClinicColors.muted),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        ),
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              if (wide) ...[
                ClinicBadge(label: widget.clinic['entity_type']?.toString() ?? 'CLINIC'),
                const SizedBox(width: 10),
              ],
              _ClinicAccountMenu(
                wide: wide,
                name: ownerName,
                role: '$planName Plan',
                initials: initials.isEmpty ? 'CH' : initials,
                onProfile: () => setState(() => _index = 6),
                onLogout: () async {
                  await ClinicApiClient.instance.setToken(null);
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
    final visible = _visible;
    final expired = widget.access?['planExpired'] == true;
    final planName = widget.access?['planName']?.toString() ?? 'Basic';
    final mobileNav = visible.take(5).toList();
    final mobileIdx = mobileNav.indexWhere((e) => e.id == _index);

    return LayoutBuilder(builder: (_, c) {
      final wide = c.maxWidth >= 920;
      return Scaffold(
        drawer: wide ? null : Drawer(child: _sidebar(wide: false, visible: visible, planName: planName)),
        body: Row(
          children: [
            if (wide) _sidebar(wide: true, visible: visible, planName: planName),
            Expanded(
              child: Column(
                children: [
                  _topBar(wide: wide, planName: planName),
                  if (expired)
                    Container(
                      width: double.infinity,
                      color: ClinicColors.roseSoft,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded, size: 18, color: ClinicColors.rose),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Your $planName plan has expired. Your data is safe — contact Super Admin to renew.',
                              style: const TextStyle(color: ClinicColors.rose, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(child: _body()),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: wide || mobileNav.length < 2
            ? null
            : NavigationBar(
                selectedIndex: mobileIdx >= 0 ? mobileIdx : 0,
                onDestinationSelected: (i) => setState(() => _index = mobileNav[i].id),
                destinations: mobileNav
                    .map((e) => NavigationDestination(icon: Icon(e.icon), label: e.label.split(' ').first))
                    .toList(),
              ),
      );
    });
  }
}

class _ClinicAccountMenu extends StatelessWidget {
  const _ClinicAccountMenu({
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
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      offset: const Offset(0, 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: ClinicColors.border),
      ),
      onSelected: (v) {
        if (v == 'profile') onProfile();
        if (v == 'logout') onLogout();
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'profile',
          child: Row(children: [
            Icon(Icons.storefront_outlined, size: 18, color: ClinicColors.teal700),
            SizedBox(width: 8),
            Text('Profile & WhatsApp'),
          ]),
        ),
        PopupMenuItem(
          value: 'logout',
          child: Row(children: [
            Icon(Icons.logout_rounded, size: 18, color: ClinicColors.rose),
            SizedBox(width: 8),
            Text('Logout', style: TextStyle(color: ClinicColors.rose, fontWeight: FontWeight.w700)),
          ]),
        ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: ClinicColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: ClinicColors.teal700,
              child: Text(initials, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
            ),
            if (wide) ...[
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ClinicColors.navy)),
                  Text(role, style: const TextStyle(fontSize: 10.5, color: ClinicColors.muted)),
                ],
              ),
            ],
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: ClinicColors.muted),
          ],
        ),
      ),
    );
  }
}
