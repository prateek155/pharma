import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/api_client.dart';
import 'core/tw_theme.dart';
import 'ui/force_password_screen.dart';
import 'ui/login_screen.dart';
import 'ui/marketing/home_page.dart';
import 'ui/marketing/solution_pages.dart';
import 'ui/owner_sections_view.dart';
import 'ui/shell_screen.dart';
import 'ui/splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.white,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const PharmaHubOwnerApp());
}

class PharmaHubOwnerApp extends StatefulWidget {
  const PharmaHubOwnerApp({super.key});

  @override
  State<PharmaHubOwnerApp> createState() => _PharmaHubOwnerAppState();
}

class _PharmaHubOwnerAppState extends State<PharmaHubOwnerApp> {
  bool _bootstrapping = true;
  bool _showLogin = !kIsWeb; // Mobile APK opens straight to Login after animated splash
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _pharmacy;
  Map<String, dynamic>? _access;
  String? _legalPage;
  SolutionSpec? _activeSolution;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final minSplash = Future<void>.delayed(
      kIsWeb
          ? const Duration(milliseconds: 900)
          : const Duration(milliseconds: 1900),
    );
    await OwnerApiClient.instance.loadToken();
    if (OwnerApiClient.instance.token != null) {
      try {
        final res = await OwnerApiClient.instance.get('/api/auth/me');
        final user = res['user'] as Map<String, dynamic>;
        if (user['role'] == 'owner') {
          _user = user;
          _pharmacy = res['pharmacy'] as Map<String, dynamic>?;
          _access = res['access'] as Map<String, dynamic>?;
        } else {
          await OwnerApiClient.instance.setToken(null);
        }
      } catch (_) {
        await OwnerApiClient.instance.setToken(null);
      }
    }
    await minSplash;
    if (mounted) setState(() => _bootstrapping = false);
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (_bootstrapping) {
      home = const AnimatedSplashScreen();
    } else if (_legalPage != null) {
      home = Scaffold(
        appBar: AppBar(
          title:
              Text(_legalPage == 'privacy' ? 'Privacy Policy' : 'Terms of Use'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => setState(() => _legalPage = null),
          ),
        ),
        body: LegalView(page: _legalPage!),
      );
    } else if (_activeSolution != null) {
      home = SolutionDetailPage(
        spec: _activeSolution!,
        onBack: () => setState(() => _activeSolution = null),
        onSignIn: () => setState(() {
          _activeSolution = null;
          _showLogin = true;
        }),
        onSelectSolution: (s) => setState(() => _activeSolution = s),
      );
    } else if (_user == null && !_showLogin) {
      home = PharmaHomePage(
        onSignIn: () => setState(() => _showLogin = true),
        onOpenLegal: (page) => setState(() => _legalPage = page),
        onOpenSolution: (spec) => setState(() => _activeSolution = spec),
      );
    } else if (_user == null) {
      home = Stack(
        children: [
          OwnerLoginScreen(
            onLoginSuccess: (payload) => setState(() {
              _user = payload['user'] as Map<String, dynamic>;
              _pharmacy = payload['pharmacy'] as Map<String, dynamic>?;
              _access = payload['access'] as Map<String, dynamic>?;
              _showLogin = false;
            }),
            onOpenLegal: (page) => setState(() => _legalPage = page),
          ),
          if (kIsWeb)
            Positioned(
              top: 16,
              left: 16,
              child: SafeArea(
                child: TextButton.icon(
                  onPressed: () => setState(() => _showLogin = false),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Back to Home'),
                ),
              ),
            ),
        ],
      );
    } else if (_user!['must_change_password'] == true) {
      home = ForcePasswordChangeScreen(
        user: _user!,
        onPasswordUpdated: (u) => setState(() => _user = u),
        onLogout: () => setState(() {
          _user = null;
          _pharmacy = null;
          _access = null;
          _showLogin = !kIsWeb;
        }),
      );
    } else {
      home = OwnerShell(
        user: _user!,
        pharmacy: _pharmacy ?? {},
        access: _access,
        onAccessChanged: (a) => setState(() => _access = a),
        onPharmacyChanged: (p) => setState(() => _pharmacy = p),
        onLogout: () => setState(() {
          _user = null;
          _pharmacy = null;
          _access = null;
          _showLogin = !kIsWeb;
        }),
      );
    }

    return MaterialApp(
      title: 'PharmaHub',
      debugShowCheckedModeBanner: false,
      theme: buildOwnerTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: KeyedSubtree(
          key: ValueKey(_bootstrapping
              ? 'splash'
              : _user != null
                  ? (_user!['must_change_password'] == true ? 'pwd' : 'shell')
                  : _showLogin
                      ? 'login'
                      : 'home'),
          child: home,
        ),
      ),
    );
  }
}
