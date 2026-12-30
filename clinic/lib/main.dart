import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'core/clinic_api_client.dart';
import 'core/clinic_theme.dart';
import 'ui/clinic_home_page.dart';
import 'ui/clinic_login_screen.dart';
import 'ui/clinic_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ClinicHubApp());
}

class ClinicHubApp extends StatefulWidget {
  const ClinicHubApp({super.key});
  @override
  State<ClinicHubApp> createState() => _ClinicHubAppState();
}

class _ClinicHubAppState extends State<ClinicHubApp> {
  bool _loading = true;
  bool _showLogin = !kIsWeb;
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _clinic;
  Map<String, dynamic>? _access;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    await ClinicApiClient.instance.loadToken();
    if (ClinicApiClient.instance.token != null) {
      try {
        final res = await ClinicApiClient.instance.get('/api/auth/me');
        final u = res['user'] as Map<String, dynamic>;
        if (u['role'] == 'clinic_owner') {
          _user = u;
          _clinic = res['clinic'] as Map<String, dynamic>?;
          _access = res['access'] as Map<String, dynamic>?;
        } else {
          await ClinicApiClient.instance.setToken(null);
        }
      } catch (_) {
        await ClinicApiClient.instance.setToken(null);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    Widget page;
    if (_loading) {
      page = const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (_user == null && !_showLogin) {
      page = ClinicHomePage(onSignIn: () => setState(() => _showLogin = true));
    } else if (_user == null) {
      page = Stack(
        children: [
          ClinicLoginScreen(
            onLoginSuccess: (payload) => setState(() {
              _user = payload['user'] as Map<String, dynamic>;
              _clinic = payload['clinic'] as Map<String, dynamic>?;
              _access = payload['access'] as Map<String, dynamic>?;
              _showLogin = false;
            }),
          ),
          if (kIsWeb)
            Positioned(
              top: 14,
              left: 14,
              child: TextButton.icon(
                onPressed: () => setState(() => _showLogin = false),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Back to Home'),
              ),
            ),
        ],
      );
    } else {
      page = ClinicShell(
        user: _user!,
        clinic: _clinic ?? {},
        access: _access,
        onUpdated: (c, a) => setState(() {
          _clinic = c;
          if (a != null) _access = a;
        }),
        onLogout: () => setState(() {
          _user = null;
          _clinic = null;
          _access = null;
          _showLogin = !kIsWeb;
        }),
      );
    }

    return MaterialApp(
      title: 'ClinicHub — Clinic & Medical Labs',
      debugShowCheckedModeBanner: false,
      theme: buildClinicTheme(),
      home: page,
    );
  }
}
