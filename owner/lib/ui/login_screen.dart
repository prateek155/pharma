import 'dart:async';
import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';

class OwnerLoginScreen extends StatefulWidget {
  const OwnerLoginScreen({
    super.key,
    required this.onLoginSuccess,
    required this.onOpenLegal,
  });

  final void Function(Map<String, dynamic> payload) onLoginSuccess;
  final void Function(String page) onOpenLegal;

  @override
  State<OwnerLoginScreen> createState() => _OwnerLoginScreenState();
}

class _OwnerLoginScreenState extends State<OwnerLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _loginCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;
  int _lockSeconds = 0;
  Timer? _lockTimer;

  @override
  void dispose() {
    _lockTimer?.cancel();
    _loginCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _startLockCountdown(int seconds) {
    _lockTimer?.cancel();
    setState(() => _lockSeconds = seconds);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_lockSeconds <= 1) {
        t.cancel();
        setState(() {
          _lockSeconds = 0;
          _error = null;
        });
      } else {
        setState(() => _lockSeconds -= 1);
      }
    });
  }

  String _formatCountdown(int secs) {
    final m = secs ~/ 60;
    final s = secs % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _submit() async {
    if (_lockSeconds > 0) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await OwnerApiClient.instance.post('/api/auth/login', {
        'portal': 'owner',
        'loginId': _loginCtrl.text.trim(),
        'password': _passCtrl.text,
      });
      final user = res['user'] as Map<String, dynamic>;
      if (user['role'] != 'owner') {
        throw ApiException('Please sign in with a Pharmacy Owner account.');
      }
      await OwnerApiClient.instance.setToken(res['token'] as String);
      widget.onLoginSuccess(res);
    } catch (e) {
      if (e is ApiException && e.code == 'LOGIN_LOCKED') {
        _startLockCountdown(10 * 60);
      }
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openForgotPassword() async {
    final idCtrl = TextEditingController(text: _loginCtrl.text.trim());
    final tokenCtrl = TextEditingController();
    final newPassCtrl = TextEditingController();
    int step = 0;
    String? msg;
    String? err;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(step == 0 ? 'Forgot Password' : 'Reset Password'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (msg != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: TwColors.emerald50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TwColors.emerald200),
                    ),
                    child: Text(msg!, style: const TextStyle(fontSize: 12, color: TwColors.emerald700)),
                  ),
                if (err != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: TwColors.rose50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TwColors.rose200),
                    ),
                    child: Text(err!, style: const TextStyle(fontSize: 12, color: TwColors.rose700)),
                  ),
                if (step == 0)
                  TextField(
                    controller: idCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Registered Email or Login ID',
                      hintText: 'Enter your registered email',
                    ),
                  )
                else ...[
                  TextField(
                    controller: tokenCtrl,
                    decoration: const InputDecoration(labelText: 'Reset Token'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: newPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'New Password (min 8 chars)'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ElevatedButton(
              onPressed: () async {
                try {
                  setLocal(() => err = null);
                  if (step == 0) {
                    final res = await OwnerApiClient.instance.post(
                      '/api/auth/forgot-password',
                      {'identifier': idCtrl.text.trim()},
                    );
                    if (res['devResetToken'] != null) {
                      tokenCtrl.text = res['devResetToken'].toString();
                    }
                    setLocal(() {
                      msg = res['message']?.toString() ?? 'Reset token generated.';
                      step = 1;
                    });
                  } else {
                    await OwnerApiClient.instance.post('/api/auth/reset-password', {
                      'token': tokenCtrl.text.trim(),
                      'newPassword': newPassCtrl.text,
                    });
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                    }
                    if (mounted) {
                      TwToast.success(context, 'Password reset! Please sign in.');
                    }
                  }
                } catch (e) {
                  setLocal(() => err = e.toString());
                }
              },
              child: Text(step == 0 ? 'Send Reset Token' : 'Update Password'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TwColors.slate50,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x222563EB),
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.asset(
                              'assets/images/app_icon.png',
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                color: TwColors.indigo700,
                                child: const Icon(
                                  Icons.local_pharmacy_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('PharmaHub',
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: TwColors.slate900)),
                              Text('Pharmacy Owner Portal',
                                  style: TextStyle(
                                      fontSize: 12, color: TwColors.slate500)),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const Text('Sign in to your pharmacy',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      const Text(
                        'Manage medicines, daily billing, encrypted documents & weekly stock history.',
                        style: TextStyle(fontSize: 13, color: TwColors.slate500),
                      ),
                      const SizedBox(height: 18),
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: TwColors.rose50,
                            border: Border.all(color: TwColors.rose200),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(_error!,
                              style: const TextStyle(
                                  color: TwColors.rose700, fontSize: 13)),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _loginCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Login ID or Email',
                          hintText: 'Enter your login ID or email',
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _passCtrl,
                        obscureText: _obscure,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          suffixIcon: IconButton(
                            icon: Icon(
                                _obscure ? Icons.visibility_off : Icons.visibility,
                                size: 18),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) =>
                            (v == null || v.length < 4) ? 'Required' : null,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _openForgotPassword,
                          child: const Text('Forgot Password?',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ElevatedButton(
                        onPressed: (_loading || _lockSeconds > 0) ? null : _submit,
                        child: _loading
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : Text(_lockSeconds > 0
                                ? 'Locked (${_formatCountdown(_lockSeconds)})'
                                : 'Sign In'),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton(
                            onPressed: () => widget.onOpenLegal('privacy'),
                            child: const Text('Privacy Policy',
                                style: TextStyle(fontSize: 12)),
                          ),
                          const Text('•', style: TextStyle(color: TwColors.slate300)),
                          TextButton(
                            onPressed: () => widget.onOpenLegal('terms'),
                            child: const Text('Terms of Use',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
