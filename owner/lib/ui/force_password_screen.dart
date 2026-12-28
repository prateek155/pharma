import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';

/// Mandatory 24-hour password change gate enforced before the owner
/// can add or modify any medicine, billing, or profile data.
class ForcePasswordChangeScreen extends StatefulWidget {
  const ForcePasswordChangeScreen({
    super.key,
    required this.user,
    required this.onPasswordUpdated,
    required this.onLogout,
  });

  final Map<String, dynamic> user;
  final void Function(Map<String, dynamic> updatedUser) onPasswordUpdated;
  final VoidCallback onLogout;

  @override
  State<ForcePasswordChangeScreen> createState() =>
      _ForcePasswordChangeScreenState();
}

class _ForcePasswordChangeScreenState extends State<ForcePasswordChangeScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _submit() async {
    final p1 = _passCtrl.text;
    final p2 = _confirmCtrl.text;
    if (p1.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters long.');
      return;
    }
    if (p1 != p2) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await OwnerApiClient.instance.post('/api/auth/change-password', {
        'newPassword': p1,
      });
      widget.onPasswordUpdated(res['user'] as Map<String, dynamic>);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final deadline = widget.user['password_change_deadline']?.toString();
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: TwColors.amber50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: TwColors.amber200),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_clock_rounded,
                              color: TwColors.amber600),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '24-Hour Security Rule: Update your temporary password before adding any data.${deadline != null ? '\nDeadline: $deadline' : ''}',
                              style: const TextStyle(
                                  fontSize: 12, color: TwColors.amber700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text('Set New Password',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 14),
                    if (_error != null) ...[
                      Text(_error!,
                          style: const TextStyle(
                              color: TwColors.rose600, fontSize: 13)),
                      const SizedBox(height: 10),
                    ],
                    TextField(
                      controller: _passCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                          labelText: 'New Password (min 8 chars)'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirmCtrl,
                      obscureText: true,
                      onSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                          labelText: 'Confirm New Password'),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _loading ? null : _submit,
                      child: Text(_loading ? 'Updating...' : 'Update Password & Continue'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await OwnerApiClient.instance.setToken(null);
                        widget.onLogout();
                      },
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
