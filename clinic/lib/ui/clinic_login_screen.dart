import 'package:flutter/material.dart';
import '../core/clinic_api_client.dart';
import '../core/clinic_theme.dart';

class ClinicLoginScreen extends StatefulWidget {
  const ClinicLoginScreen({super.key, required this.onLoginSuccess});
  final void Function(Map<String, dynamic> payload) onLoginSuccess;

  @override
  State<ClinicLoginScreen> createState() => _ClinicLoginScreenState();
}

class _ClinicLoginScreenState extends State<ClinicLoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ClinicApiClient.instance.post('/api/auth/login', {
        'portal': 'clinic_owner',
        'loginId': _emailCtrl.text.trim(),
        'password': _passCtrl.text,
      });
      await ClinicApiClient.instance.setToken(res['token'].toString());
      widget.onLoginSuccess(res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgotPassword() async {
    final idCtrl = TextEditingController(text: _emailCtrl.text.trim());
    bool sending = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Forgot Password'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Enter your registered Clinic/Lab email address. A password reset link will be sent to your mail.',
                  style: TextStyle(fontSize: 12.5, color: ClinicColors.body),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(labelText: 'Registered Email *'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: sending ? null : () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: sending
                  ? null
                  : () async {
                      if (idCtrl.text.trim().isEmpty) return;
                      setLocal(() => sending = true);
                      try {
                        final res = await ClinicApiClient.instance.post(
                          '/api/auth/forgot-password',
                          {'identifier': idCtrl.text.trim()},
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showClinicToast(
                            context,
                            res['message']?.toString() ?? 'Password reset mail sent!',
                          );
                        }
                      } catch (e) {
                        setLocal(() => sending = false);
                        if (ctx.mounted) showClinicToast(ctx, e.toString(), error: true);
                      }
                    },
              child: Text(sending ? 'Sending...' : 'Send Reset Link'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (_, c) {
        final wide = c.maxWidth >= 820;
        final formCard = Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Clinic & Lab Login', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: ClinicColors.navy)),
                  const SizedBox(height: 6),
                  const Text('Sign in strictly with your Clinic or Medical Lab account.', style: TextStyle(fontSize: 13, color: ClinicColors.muted)),
                  const SizedBox(height: 22),
                  if (_error != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: ClinicColors.roseSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: ClinicColors.rose.withValues(alpha: 0.3)),
                      ),
                      child: Text(_error!, style: const TextStyle(color: ClinicColors.rose, fontSize: 12.5)),
                    ),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email Address'),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscure,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _forgotPassword,
                      child: const Text('Forgot Password?'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    child: Text(_loading ? 'Signing in...' : 'Sign In'),
                  ),
                ],
              ),
            ),
          ),
        );

        if (!wide) return formCard;
        return Row(
          children: [
            Expanded(
              child: Container(
                decoration: const BoxDecoration(gradient: ClinicColors.brandGradient),
                padding: const EdgeInsets.all(48),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.biotech_rounded, color: Colors.white, size: 54),
                    SizedBox(height: 20),
                    Text('ClinicHub\nby PharmaHub', style: TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900, height: 1.1)),
                    SizedBox(height: 12),
                    Text(
                      'Dedicated portal for Clinics & Diagnostic Labs — isolated data, online bookings, services, timings & manual payment records.',
                      style: TextStyle(color: Colors.white70, fontSize: 15, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: formCard),
          ],
        );
      }),
    );
  }
}
