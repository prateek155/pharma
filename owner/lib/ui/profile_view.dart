import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class ProfileView extends StatefulWidget {
  const ProfileView({super.key, required this.onProfileUpdated});
  final void Function(Map<String, dynamic> pharmacy) onProfileUpdated;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  bool _loading = true;
  bool _saving = false;
  bool _uploadingDoc = false;
  Map<String, dynamic>? _pharmacy;
  List<dynamic> _documents = [];

  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  final _regCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  bool _appNotif = true;
  bool _whatsappNotif = false;
  String? _licenseDocId;
  String? _shopPhotoDocId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await OwnerApiClient.instance.get('/api/owner/profile');
      final p = res['pharmacy'] as Map<String, dynamic>;
      _pharmacy = p;
      _documents = res['documents'] as List<dynamic>? ?? [];
      _emailCtrl.text = p['email']?.toString() ?? '';
      _addressCtrl.text = p['address']?.toString() ?? '';
      _pincodeCtrl.text = p['pincode']?.toString() ?? '';
      _regCtrl.text = p['shop_registration_no']?.toString() ?? '';
      _licenseCtrl.text = p['license_no']?.toString() ?? '';
      _licenseDocId = p['license_doc_id']?.toString();
      _shopPhotoDocId = p['shop_photo_doc_id']?.toString();
      _appNotif = p['app_notifications_enabled'] != false;
      _whatsappNotif = p['whatsapp_notifications_enabled'] == true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickAndUpload(String category) async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (xfile == null) return;

    setState(() => _uploadingDoc = true);
    try {
      final bytes = await xfile.readAsBytes();
      final res = await OwnerApiClient.instance.uploadEncryptedDocument(
        bytes: bytes,
        filename: xfile.name,
        category: category,
        mimeType: xfile.mimeType ?? 'image/jpeg',
      );
      final doc = res['document'] as Map<String, dynamic>;
      setState(() {
        if (category == 'license') {
          _licenseDocId = doc['id'].toString();
        } else if (category == 'shop_photo') {
          _shopPhotoDocId = doc['id'].toString();
        }
        _documents.insert(0, doc);
      });
      if (mounted) {
        TwToast.success(
          context,
          'Converted to .webp, AES-256-GCM encrypted & stored in Firestore vault!',
        );
      }
    } catch (e) {
      if (mounted) {
        TwToast.error(context, e.toString());
      }
    } finally {
      if (mounted) setState(() => _uploadingDoc = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final res = await OwnerApiClient.instance.put('/api/owner/profile', {
        'email': _emailCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'pincode': _pincodeCtrl.text.trim(),
        'shop_registration_no': _regCtrl.text.trim(),
        'license_no': _licenseCtrl.text.trim(),
        if (_licenseDocId != null) 'license_doc_id': _licenseDocId,
        if (_shopPhotoDocId != null) 'shop_photo_doc_id': _shopPhotoDocId,
        'app_notifications_enabled': _appNotif,
        'whatsapp_notifications_enabled': _whatsappNotif,
      });
      final updated = res['pharmacy'] as Map<String, dynamic>;
      setState(() => _pharmacy = updated);
      widget.onProfileUpdated(updated);
      if (mounted) {
        TwToast.success(
          context,
          updated['profile_completed'] == true
              ? 'Profile completed! Super Admin can now release your public subdomain.'
              : 'Profile saved. Upload your license document to complete verification.',
        );
      }
    } catch (e) {
      if (mounted) {
        TwToast.error(context, e.toString());
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: const [TwSkeletonList(rows: 8)],
      );
    }

    final completed = _pharmacy?['profile_completed'] == true;
    final subStatus = _pharmacy?['subdomain_status']?.toString() ?? 'PENDING';

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Pharmacy Profile & Verification',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                        Text(
                          '${_pharmacy?['name']} • ${_pharmacy?['city']}, ${_pharmacy?['state']}',
                          style: const TextStyle(fontSize: 13, color: TwColors.slate500),
                        ),
                      ],
                    ),
                    TwBadge(
                      label: completed
                          ? 'Verified • Subdomain $subStatus'
                          : 'Action Required: Incomplete',
                      color: completed ? TwColors.emerald700 : TwColors.amber700,
                      bg: completed ? TwColors.emerald50 : TwColors.amber50,
                      border: completed ? TwColors.emerald200 : TwColors.amber200,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Business Email *'),
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(builder: (_, c) {
                          final wide = c.maxWidth > 540;
                          final reg = TextField(
                            controller: _regCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Shop Registration Number *'),
                          );
                          final lic = TextField(
                            controller: _licenseCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Drug License Number *'),
                          );
                          if (wide) {
                            return Row(children: [
                              Expanded(child: reg),
                              const SizedBox(width: 12),
                              Expanded(child: lic),
                            ]);
                          }
                          return Column(children: [reg, const SizedBox(height: 12), lic]);
                        }),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _addressCtrl,
                          decoration: const InputDecoration(labelText: 'Shop Address'),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _pincodeCtrl,
                          decoration: const InputDecoration(labelText: 'Pincode'),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: TwColors.slate50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: TwColors.slate200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.enhanced_encryption_rounded,
                                      size: 18, color: TwColors.emerald600),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Encrypted Document Vault (.webp + AES-256-GCM)',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w700, fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Images are auto-converted to .webp, stripped of EXIF, encrypted with per-pharmacy keys, and stored as unreadable chunks in Firestore.',
                                style: TextStyle(fontSize: 12, color: TwColors.slate600),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _uploadingDoc
                                        ? null
                                        : () => _pickAndUpload('license'),
                                    icon: const Icon(Icons.upload_file_rounded, size: 16),
                                    label: Text(_licenseDocId != null
                                        ? 'License Uploaded (Replace)'
                                        : 'Upload Drug License *'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _uploadingDoc
                                        ? null
                                        : () => _pickAndUpload('shop_photo'),
                                    icon: const Icon(Icons.storefront_rounded, size: 16),
                                    label: Text(_shopPhotoDocId != null
                                        ? 'Shop Photo Uploaded'
                                        : 'Upload Shop Photo'),
                                  ),
                                ],
                              ),
                              if (_documents.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Text(
                                  '${_documents.length} encrypted document(s) safely stored in vault.',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: TwColors.emerald700,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('App Notifications',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          subtitle: const Text(
                              'Receive low stock, expiry & weekly update reminders'),
                          value: _appNotif,
                          onChanged: (v) => setState(() => _appNotif = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('WhatsApp Notifications',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          subtitle: const Text(
                              'Receive weekly compliance & subdomain release alerts on WhatsApp'),
                          value: _whatsappNotif,
                          onChanged: (v) => setState(() => _whatsappNotif = v),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton(
                          onPressed: _saving ? null : _save,
                          child: Text(_saving ? 'Saving...' : 'Save & Complete Profile'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
