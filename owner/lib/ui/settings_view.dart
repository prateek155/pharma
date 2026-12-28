import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class OwnerSettingsView extends StatelessWidget {
  const OwnerSettingsView({
    super.key,
    required this.user,
    required this.pharmacy,
    required this.onBackToDashboard,
    required this.onAccountDeletedLogout,
  });

  final Map<String, dynamic> user;
  final Map<String, dynamic> pharmacy;
  final VoidCallback onBackToDashboard;
  final VoidCallback onAccountDeletedLogout;

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    bool deleting = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: TwColors.rose600, size: 26),
              SizedBox(width: 10),
              Expanded(child: Text('Delete Account Permanently')),
            ],
          ),
          content: const SizedBox(
            width: 390,
            child: Text(
              'Are you sure you want to delete the account permanently?\n\nOnce confirmed, your session will end, a deletion request will be sent to Super Admin, and you will no longer be able to access any pharmacy data or screens.',
              style: TextStyle(fontSize: 13.5, height: 1.5, color: TwColors.slate700),
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: deleting
                  ? null
                  : () {
                      Navigator.pop(ctx);
                      onBackToDashboard(); // "No" -> Back to Dashboard
                    },
              child: const Text('No'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: TwColors.rose600,
                foregroundColor: Colors.white,
              ),
              onPressed: deleting
                  ? null
                  : () async {
                      setLocal(() => deleting = true);
                      try {
                        await OwnerApiClient.instance
                            .post('/api/owner/account/delete-request', {
                          'reason': 'Confirmed permanent deletion from Settings page',
                        });
                        await OwnerApiClient.instance.setToken(null);
                        if (ctx.mounted) Navigator.pop(ctx);
                        onAccountDeletedLogout(); // "Yes" -> Logout & block data access
                      } catch (e) {
                        setLocal(() => deleting = false);
                        if (ctx.mounted) {
                          TwToast.error(ctx, e.toString());
                        }
                      }
                    },
              child: Text(deleting ? 'Deleting...' : 'Yes'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Settings',
            style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
        const Text('Manage account preferences, legal documents, and account deletion.',
            style: TextStyle(fontSize: 13, color: TwColors.slate500)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Account Information',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: TwColors.indigo50,
                    child: Icon(Icons.store_rounded, color: TwColors.indigo700),
                  ),
                  title: Text(pharmacy['name']?.toString() ?? 'Pharmacy',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${user['full_name'] ?? 'Owner'} • ${user['login_id'] ?? ''}',
                  ),
                  trailing: TwBadge(
                    label: pharmacy['subdomain_status']?.toString() ?? 'PENDING',
                    color: TwColors.indigo800,
                    bg: TwColors.indigo50,
                    border: TwColors.indigo100,
                  ),
                ),
                const Divider(),
                Wrap(
                  spacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          launchUrl(Uri.parse('${ApiConfig.baseUrl}/privacy-policy')),
                      icon: const Icon(Icons.privacy_tip_outlined, size: 16),
                      label: const Text('Privacy Policy'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          launchUrl(Uri.parse('${ApiConfig.baseUrl}/terms-of-use')),
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('Terms of Use'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: TwColors.rose200),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Danger Zone — Delete Account',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: TwColors.rose700,
                        )),
                    SizedBox(height: 4),
                    Text(
                      'Permanently deactivate this pharmacy account and notify Super Admin.',
                      style: TextStyle(fontSize: 13, color: TwColors.slate600),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: TwColors.rose600,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => _confirmDeleteAccount(context),
                  icon: const Icon(Icons.delete_forever_rounded, size: 18),
                  label: const Text('Delete Account'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
