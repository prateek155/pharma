import 'package:flutter/material.dart';
import 'core/api_client.dart';
import 'core/tw_theme.dart';
import 'core/tw_widgets.dart';
import 'ui/admin_sections_view.dart';
import 'ui/login_screen.dart';
import 'ui/shell_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PharmaHubSuperAdminApp());
}

class PharmaHubSuperAdminApp extends StatefulWidget {
  const PharmaHubSuperAdminApp({super.key});

  @override
  State<PharmaHubSuperAdminApp> createState() => _PharmaHubSuperAdminAppState();
}

class _PharmaHubSuperAdminAppState extends State<PharmaHubSuperAdminApp> {
  bool _bootstrapping = true;
  Map<String, dynamic>? _user;
  String? _legalPage;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    await AdminApiClient.instance.loadToken();
    if (AdminApiClient.instance.token != null) {
      try {
        final res = await AdminApiClient.instance.get('/api/auth/me');
        final user = res['user'] as Map<String, dynamic>;
        if (user['role'] == 'super_admin') {
          _user = user;
        } else {
          await AdminApiClient.instance.setToken(null);
        }
      } catch (_) {
        await AdminApiClient.instance.setToken(null);
      }
    }
    if (mounted) setState(() => _bootstrapping = false);
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (_bootstrapping) {
      home = Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(32),
          children: const [
            Align(
              alignment: Alignment.centerLeft,
              child: TwSkeleton(width: 220, height: 28),
            ),
            SizedBox(height: 20),
            TwSkeletonCardGrid(count: 4),
            SizedBox(height: 20),
            TwSkeletonTable(rows: 5),
          ],
        ),
      );
    } else if (_legalPage != null) {
      home = Scaffold(
        appBar: AppBar(
          title: Text(_legalPage == 'privacy' ? 'Privacy Policy' : 'Terms of Use'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => setState(() => _legalPage = null),
          ),
        ),
        body: LegalView(page: _legalPage!),
      );
    } else if (_user == null) {
      home = LoginScreen(
        onLoginSuccess: (u) => setState(() => _user = u),
        onOpenLegal: (page) => setState(() => _legalPage = page),
      );
    } else {
      home = SuperAdminShell(
        user: _user!,
        onLogout: () => setState(() => _user = null),
      );
    }

    return MaterialApp(
      title: 'PharmaHub — Super Admin Console',
      debugShowCheckedModeBanner: false,
      theme: buildSuperAdminTheme(),
      home: home,
    );
  }
}
