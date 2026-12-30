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
        return ClinicDashboardView(clinic: widget.clinic);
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

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final expired = widget.access?['planExpired'] == true;
    final planName = widget.access?['planName']?.toString() ?? 'Basic';

    return LayoutBuilder(builder: (_, c) {
      final wide = c.maxWidth >= 900;
      final sidebar = Container(
        width: 244,
        color: Colors.white,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(gradient: ClinicColors.brandGradient, borderRadius: BorderRadius.circular(11)),
                    child: const Icon(Icons.biotech_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(widget.clinic['name']?.toString() ?? 'ClinicHub', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text('$planName Plan', style: const TextStyle(fontSize: 11, color: ClinicColors.muted)),
                    ]),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: visible.map((it) {
                  final active = _index == it.id;
                  return ListTile(
                    selected: active,
                    selectedTileColor: ClinicColors.teal50,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    leading: Icon(it.icon, size: 19, color: active ? ClinicColors.teal700 : ClinicColors.muted),
                    title: Text(it.label, style: TextStyle(fontSize: 13, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? ClinicColors.teal900 : ClinicColors.body)),
                    onTap: () {
                      setState(() => _index = it.id);
                      if (!wide) Navigator.pop(context);
                    },
                  );
                }).toList(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: OutlinedButton.icon(
                onPressed: () async {
                  await ClinicApiClient.instance.setToken(null);
                  widget.onLogout();
                },
                icon: const Icon(Icons.logout_rounded, size: 16),
                label: const Text('Logout'),
              ),
            ),
          ],
        ),
      );

      final mobileNav = visible.take(5).toList();
      final mobileIdx = mobileNav.indexWhere((e) => e.id == _index);

      return Scaffold(
        drawer: wide ? null : Drawer(child: sidebar),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          title: Text(widget.clinic['name']?.toString() ?? 'ClinicHub', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ClinicBadge(label: widget.clinic['entity_type']?.toString() ?? 'CLINIC'),
            ),
          ],
        ),
        body: Row(
          children: [
            if (wide) sidebar,
            Expanded(
              child: Column(
                children: [
                  if (expired)
                    Container(
                      width: double.infinity,
                      color: ClinicColors.roseSoft,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Text(
                        'Your $planName plan has expired. Please contact Super Admin to renew.',
                        style: const TextStyle(color: ClinicColors.rose, fontSize: 12, fontWeight: FontWeight.w700),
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
