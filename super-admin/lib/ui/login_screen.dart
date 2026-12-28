import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/api_client.dart';
import '../core/tw_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onLoginSuccess,
    required this.onOpenLegal,
  });

  final void Function(Map<String, dynamic> user) onLoginSuccess;
  final void Function(String page) onOpenLegal;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _panelLavender = Color(0xFFBCC4E8);
  static const _primaryBtn = Color(0xFF6878C9);
  static const _fieldBorder = Color(0xFFE5E7EB);
  static const _fieldFocused = Color(0xFF6878C9);
  static const _hintText = Color(0xFFAEB4C2);
  static const _subtleText = Color(0xFF9CA3AF);

  final _formKey = GlobalKey<FormState>();
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _captchaCtrl = TextEditingController();
  bool _loading = false;
  bool _loadingCaptcha = true;
  bool _obscure = true;
  String? _captchaId;
  String? _captchaQuestion;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCaptcha();
  }

  @override
  void dispose() {
    _loginCtrl.dispose();
    _passCtrl.dispose();
    _captchaCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCaptcha() async {
    setState(() {
      _loadingCaptcha = true;
      _captchaCtrl.clear();
    });
    try {
      final res = await AdminApiClient.instance.get('/api/auth/admin-captcha');
      if (mounted) {
        setState(() {
          _captchaId = res['challengeId']?.toString();
          _captchaQuestion = res['question']?.toString();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _captchaQuestion = 'Retry';
          _error = 'Cannot load security question from ${ApiConfig.baseUrl}: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _loadingCaptcha = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_captchaId == null || _captchaCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Please solve the security math question.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await AdminApiClient.instance.post('/api/auth/login', {
        'portal': 'super_admin',
        'loginId': _loginCtrl.text.trim(),
        'password': _passCtrl.text,
        'captchaId': _captchaId,
        'captchaAnswer': _captchaCtrl.text.trim(),
      });
      final user = res['user'] as Map<String, dynamic>;
      if (user['role'] != 'super_admin') {
        throw ApiException('Only Super Admin accounts may access this portal.');
      }
      await AdminApiClient.instance.setToken(res['token'] as String);
      widget.onLoginSuccess(user);
    } catch (e) {
      setState(() => _error = e.toString());
      // Server captcha is single-use: always fetch a fresh challenge after failure
      await _loadCaptcha();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _underlineDecoration({
    required String hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: _hintText,
        fontSize: 15,
        fontWeight: FontWeight.w400,
      ),
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.only(top: 10, bottom: 12),
      suffixIcon: suffixIcon,
      suffixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      border: const UnderlineInputBorder(
        borderSide: BorderSide(color: _fieldBorder, width: 1.2),
      ),
      enabledBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: _fieldBorder, width: 1.2),
      ),
      focusedBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: _fieldFocused, width: 1.6),
      ),
      errorBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: Color(0xFFE11D48), width: 1.2),
      ),
      focusedErrorBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: Color(0xFFE11D48), width: 1.6),
      ),
    );
  }

  Widget _leftPanel() {
    return Container(
      color: _panelLavender,
      padding: const EdgeInsets.fromLTRB(36, 36, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Circular white logo badge matching reference
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.local_hospital_rounded,
                color: Color(0xFF475579),
                size: 28,
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'We at PharmaHub are\nalways fully focused on\npowering your pharmacy.',
            style: TextStyle(
              color: Colors.white,
              fontSize: 21,
              height: 1.38,
              fontWeight: FontWeight.w500,
              fontFamily: 'Georgia',
              letterSpacing: 0.1,
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Image.asset(
                  'assets/images/login_illustration.jpg',
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.medical_services_rounded,
                    size: 140,
                    color: Color(0xFF3E4A6B),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rightFormPanel({required bool isWide}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: isWide
            ? const BorderRadius.horizontal(left: Radius.circular(36))
            : BorderRadius.circular(28),
      ),
      child: Stack(
        children: [
          // Top-right subtle language label (matching reference)
          const Positioned(
            top: 26,
            right: 32,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'English(US)',
                  style: TextStyle(
                    fontSize: 12,
                    color: _subtleText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                SizedBox(width: 4),
                Icon(Icons.arrow_drop_down_rounded,
                    size: 16, color: _subtleText),
              ],
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 64 : 28,
                vertical: 56,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 410),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Login',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 36),
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1F2),
                            border: Border.all(color: const Color(0xFFFECDD3)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: Color(0xFFBE123C),
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],
                      TextFormField(
                        controller: _loginCtrl,
                        keyboardType: TextInputType.emailAddress,
                        style: const TextStyle(
                          fontSize: 15,
                          color: Color(0xFF1E293B),
                        ),
                        decoration: _underlineDecoration(hint: 'Email:'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Enter your email'
                            : null,
                      ),
                      const SizedBox(height: 26),
                      TextFormField(
                        controller: _passCtrl,
                        obscureText: _obscure,
                        onFieldSubmitted: (_) => _submit(),
                        style: const TextStyle(
                          fontSize: 15,
                          color: Color(0xFF1E293B),
                        ),
                        decoration: _underlineDecoration(
                          hint: 'Password:',
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: _hintText,
                              size: 20,
                            ),
                            tooltip:
                                _obscure ? 'Show password' : 'Hide password',
                          ),
                        ),
                        validator: (v) => (v == null || v.length < 4)
                            ? 'Enter your password'
                            : null,
                      ),
                      const SizedBox(height: 26),
                      // Server-side Security Math Challenge (single-use)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _fieldBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.shield_outlined,
                                size: 18, color: _primaryBtn),
                            const SizedBox(width: 8),
                            if (_loadingCaptcha)
                              const TwSkeleton(width: 92, height: 18)
                            else
                              Text(
                                _captchaQuestion ?? '—',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            IconButton(
                              tooltip: 'New question',
                              constraints: const BoxConstraints(
                                  minWidth: 30, minHeight: 30),
                              padding: EdgeInsets.zero,
                              onPressed: _loadingCaptcha ? null : _loadCaptcha,
                              icon: const Icon(Icons.refresh_rounded,
                                  size: 18, color: _subtleText),
                            ),
                            const Spacer(),
                            SizedBox(
                              width: 84,
                              child: TextFormField(
                                controller: _captchaCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                      RegExp(r'^-?\d*'))
                                ],
                                onFieldSubmitted: (_) => _submit(),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Ans',
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 8),
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                        ? 'Required'
                                        : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 30),
                      SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryBtn,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                          onPressed: _loading ? null : _submit,
                          child: _loading
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Login'),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () => widget.onOpenLegal('privacy'),
                            style: TextButton.styleFrom(
                              foregroundColor: _subtleText,
                              textStyle: const TextStyle(fontSize: 11.5),
                            ),
                            child: const Text('Privacy Policy'),
                          ),
                          const Text('•',
                              style: TextStyle(color: Color(0xFFD1D5DB))),
                          TextButton(
                            onPressed: () => widget.onOpenLegal('terms'),
                            style: TextButton.styleFrom(
                              foregroundColor: _subtleText,
                              textStyle: const TextStyle(fontSize: 11.5),
                            ),
                            child: const Text('Terms of Use'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _panelLavender,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 780;
          if (!isWide) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: _rightFormPanel(isWide: false),
                ),
              ),
            );
          }

          return Row(
            children: [
              Expanded(flex: 42, child: _leftPanel()),
              Expanded(flex: 58, child: _rightFormPanel(isWide: true)),
            ],
          );
        },
      ),
    );
  }
}
