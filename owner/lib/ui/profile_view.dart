import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class ProfileView extends StatefulWidget {
  const ProfileView({
    super.key,
    this.access,
    this.onAccessUpdated,
    required this.onProfileUpdated,
  });

  final Map<String, dynamic>? access;
  final ValueChanged<Map<String, dynamic>>? onAccessUpdated;
  final void Function(Map<String, dynamic> pharmacy) onProfileUpdated;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  bool _loading = true;
  bool _saving = false;
  String? _uploadingCategory;
  Map<String, dynamic>? _pharmacy;
  Map<String, dynamic>? _access;
  List<dynamic> _documents = [];
  List<Map<String, dynamic>> _templates = [];

  final _emailCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _pincodeCtrl = TextEditingController();
  final _regCtrl = TextEditingController();
  final _licenseCtrl = TextEditingController();
  final _licHolderCtrl = TextEditingController();
  final _licTypeCtrl = TextEditingController();
  final _licAuthorityCtrl = TextEditingController();
  final _licIssueCtrl = TextEditingController();
  final _licValidCtrl = TextEditingController();
  final _pharmNameCtrl = TextEditingController();
  final _pharmQualCtrl = TextEditingController();
  final _pharmRegCtrl = TextEditingController();
  final _pharmAuthCtrl = TextEditingController();
  final _waNumberCtrl = TextEditingController();
  final _waMessageCtrl = TextEditingController();

  bool _appNotif = true;
  bool _whatsappNotif = false;
  String? _pharmacistPhotoDocId;
  String? _licenseDocId;
  String? _shopPhotoDocId;
  String _selectedTemplate = 'classic_blue';

  bool _hasFeature(String key) {
    final list = (_access ?? widget.access)?['enabledFeatures'];
    if (list is List) return list.map((e) => e.toString()).contains(key);
    return true;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _pincodeCtrl.dispose();
    _regCtrl.dispose();
    _licenseCtrl.dispose();
    _licHolderCtrl.dispose();
    _licTypeCtrl.dispose();
    _licAuthorityCtrl.dispose();
    _licIssueCtrl.dispose();
    _licValidCtrl.dispose();
    _pharmNameCtrl.dispose();
    _pharmQualCtrl.dispose();
    _pharmRegCtrl.dispose();
    _pharmAuthCtrl.dispose();
    _waNumberCtrl.dispose();
    _waMessageCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await OwnerApiClient.instance.get('/api/owner/profile');
      final p = res['pharmacy'] as Map<String, dynamic>;
      _pharmacy = p;
      _access = (res['access'] as Map<String, dynamic>?) ?? widget.access;
      if (_access != null && widget.onAccessUpdated != null) {
        widget.onAccessUpdated!(_access!);
      }
      _documents = res['documents'] as List<dynamic>? ?? [];
      _templates = (res['templates'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      _emailCtrl.text = p['email']?.toString() ?? '';
      _addressCtrl.text = p['address']?.toString() ?? '';
      _pincodeCtrl.text = p['pincode']?.toString() ?? '';
      _regCtrl.text = p['shop_registration_no']?.toString() ?? '';
      _licenseCtrl.text = p['license_no']?.toString() ?? '';
      _licHolderCtrl.text = p['license_holder_name']?.toString() ?? '';
      _licTypeCtrl.text = p['license_type']?.toString() ?? '';
      _licAuthorityCtrl.text = p['issuing_authority']?.toString() ?? '';
      _licIssueCtrl.text = p['license_issue_date']?.toString().split('T').first ?? '';
      _licValidCtrl.text = p['license_valid_until']?.toString().split('T').first ?? '';
      _pharmNameCtrl.text = p['pharmacist_name']?.toString() ?? '';
      _pharmQualCtrl.text = p['pharmacist_qualification']?.toString() ?? '';
      _pharmRegCtrl.text = p['pharmacist_reg_no']?.toString() ?? '';
      _pharmAuthCtrl.text = p['pharmacist_authority']?.toString() ?? '';
      _waNumberCtrl.text = p['whatsapp_number']?.toString() ?? '';
      _waMessageCtrl.text = p['whatsapp_message']?.toString() ?? '';
      _pharmacistPhotoDocId = p['pharmacist_photo_doc_id']?.toString();
      _licenseDocId = p['license_doc_id']?.toString();
      _shopPhotoDocId = p['shop_photo_doc_id']?.toString();
      _selectedTemplate = p['storefront_template']?.toString() ?? 'basic_compliance';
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

    setState(() => _uploadingCategory = category);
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
        if (category == 'pharmacist_photo') {
          _pharmacistPhotoDocId = doc['id'].toString();
        } else if (category == 'license') {
          _licenseDocId = doc['id'].toString();
        } else if (category == 'shop_photo') {
          _shopPhotoDocId = doc['id'].toString();
        }
        _documents.insert(0, doc);
      });
      if (mounted) {
        TwToast.success(
          context,
          'Converted to .webp, AES-256-GCM encrypted & saved securely!',
        );
      }
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _uploadingCategory = null);
    }
  }

  Future<void> _previewTemplate(String templateId) async {
    final slug = _pharmacy?['slug']?.toString() ?? '';
    if (slug.isEmpty) return;
    final url = Uri.parse(
        '${ApiConfig.baseUrl}/p/$slug?previewTemplate=${Uri.encodeComponent(templateId)}');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      TwToast.info(context, url.toString(), title: 'Preview URL');
    }
  }

  Color _parseHex(String? hex) {
    final clean = (hex ?? '#2563EB').replaceAll('#', '');
    if (clean.length == 6) {
      return Color(int.parse('FF$clean', radix: 16));
    }
    return TwColors.indigo700;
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
        'license_holder_name': _licHolderCtrl.text.trim().isEmpty ? null : _licHolderCtrl.text.trim(),
        'license_type': _licTypeCtrl.text.trim().isEmpty ? null : _licTypeCtrl.text.trim(),
        'issuing_authority': _licAuthorityCtrl.text.trim().isEmpty ? null : _licAuthorityCtrl.text.trim(),
        'license_issue_date': _licIssueCtrl.text.trim().isEmpty ? null : _licIssueCtrl.text.trim(),
        'license_valid_until': _licValidCtrl.text.trim().isEmpty ? null : _licValidCtrl.text.trim(),
        'pharmacist_name': _pharmNameCtrl.text.trim().isEmpty ? null : _pharmNameCtrl.text.trim(),
        'pharmacist_qualification': _pharmQualCtrl.text.trim().isEmpty ? null : _pharmQualCtrl.text.trim(),
        'pharmacist_reg_no': _pharmRegCtrl.text.trim().isEmpty ? null : _pharmRegCtrl.text.trim(),
        'pharmacist_authority': _pharmAuthCtrl.text.trim().isEmpty ? null : _pharmAuthCtrl.text.trim(),
        'whatsapp_number': _waNumberCtrl.text.trim(),
        'whatsapp_message': _waMessageCtrl.text.trim(),
        'storefront_template': _selectedTemplate,
        if (_pharmacistPhotoDocId != null)
          'pharmacist_photo_doc_id': _pharmacistPhotoDocId,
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
              ? 'Profile saved & verified! Public website settings updated.'
              : 'Profile saved. Upload the mandatory Pharmacist Photo to complete verification.',
        );
      }
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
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
    final planName = _access?['planName']?.toString() ?? 'Starter';
    final planExpiresAt = _access?['planExpiresAt']?.toString();
    final canWhatsapp = _hasFeature('whatsapp_button');
    final canPremiumTpl = _hasFeature('premium_templates');

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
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
                        const Text('Pharmacy Profile & Public Store',
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                        Text(
                          '${_pharmacy?['name']} • ${_pharmacy?['city']}, ${_pharmacy?['state']}',
                          style: const TextStyle(fontSize: 13, color: TwColors.slate500),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        TwBadge(
                          label: planExpiresAt != null
                              ? '$planName • Exp ${planExpiresAt.substring(0, planExpiresAt.length >= 10 ? 10 : planExpiresAt.length)}'
                              : '$planName Plan',
                          color: _access?['planExpired'] == true
                              ? TwColors.rose700
                              : TwColors.indigo700,
                          bg: _access?['planExpired'] == true
                              ? TwColors.rose50
                              : TwColors.indigo50,
                          border: _access?['planExpired'] == true
                              ? TwColors.rose200
                              : const Color(0xFFBFDBFE),
                        ),
                        TwBadge(
                          label: completed
                              ? 'Verified • Subdomain $subStatus'
                              : 'Action Required: Upload Pharmacist Photo',
                          color: completed ? TwColors.emerald700 : TwColors.amber700,
                          bg: completed ? TwColors.emerald50 : TwColors.amber50,
                          border: completed ? TwColors.emerald200 : TwColors.amber200,
                        ),
                      ],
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

                        // OFFICIAL LICENSE DETAILS (Shown on public 5-section License Details card)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: TwColors.indigo50.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: TwColors.indigo100),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.verified_outlined, size: 18, color: TwColors.indigo700),
                                  SizedBox(width: 8),
                                  Text(
                                    'Official License Details (Public Subdomain)',
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              LayoutBuilder(builder: (_, c) {
                                final wide = c.maxWidth > 540;
                                final holder = TextField(
                                  controller: _licHolderCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'License Holder Name',
                                    fillColor: Colors.white,
                                  ),
                                );
                                final ltype = TextField(
                                  controller: _licTypeCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'License Type (e.g. Form 20 / Form 21)',
                                    fillColor: Colors.white,
                                  ),
                                );
                                if (wide) {
                                  return Row(children: [
                                    Expanded(child: holder),
                                    const SizedBox(width: 10),
                                    Expanded(child: ltype),
                                  ]);
                                }
                                return Column(children: [holder, const SizedBox(height: 10), ltype]);
                              }),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _licAuthorityCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Issuing Authority (e.g. State FSDA)',
                                  fillColor: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _licIssueCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Issue Date (YYYY-MM-DD)',
                                        fillColor: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _licValidCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Valid Until (YYYY-MM-DD)',
                                        fillColor: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // REGISTERED PHARMACIST DETAILS (Shown on public Pharmacist card)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: TwColors.emerald50.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: TwColors.emerald200),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.badge_outlined, size: 18, color: TwColors.emerald700),
                                  SizedBox(width: 8),
                                  Text(
                                    'Registered Pharmacist Details (Public Subdomain)',
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              LayoutBuilder(builder: (_, c) {
                                final wide = c.maxWidth > 540;
                                final pname = TextField(
                                  controller: _pharmNameCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Pharmacist Full Name',
                                    fillColor: Colors.white,
                                  ),
                                );
                                final pqual = TextField(
                                  controller: _pharmQualCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Qualification (e.g. B. Pharma / D. Pharma)',
                                    fillColor: Colors.white,
                                  ),
                                );
                                if (wide) {
                                  return Row(children: [
                                    Expanded(child: pname),
                                    const SizedBox(width: 10),
                                    Expanded(child: pqual),
                                  ]);
                                }
                                return Column(children: [pname, const SizedBox(height: 10), pqual]);
                              }),
                              const SizedBox(height: 10),
                              LayoutBuilder(builder: (_, c) {
                                final wide = c.maxWidth > 540;
                                final preg = TextField(
                                  controller: _pharmRegCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Registration No. (e.g. REG/12345)',
                                    fillColor: Colors.white,
                                  ),
                                );
                                final pauth = TextField(
                                  controller: _pharmAuthCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'State Pharmacy Council / Authority',
                                    fillColor: Colors.white,
                                  ),
                                );
                                if (wide) {
                                  return Row(children: [
                                    Expanded(child: preg),
                                    const SizedBox(width: 10),
                                    Expanded(child: pauth),
                                  ]);
                                }
                                return Column(children: [preg, const SizedBox(height: 10), pauth]);
                              }),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // ENCRYPTED DOCUMENT VAULT — Pharmacist Photo COMPULSORY, License & Shop Optional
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
                                'Pharmacist photo is COMPULSORY for verification. Drug License & Shop Registration photos are optional.',
                                style: TextStyle(fontSize: 12, color: TwColors.slate600),
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: _uploadingCategory != null
                                        ? null
                                        : () => _pickAndUpload('pharmacist_photo'),
                                    icon: _uploadingCategory == 'pharmacist_photo'
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2, color: Colors.white),
                                          )
                                        : Icon(
                                            _pharmacistPhotoDocId != null
                                                ? Icons.verified_user_rounded
                                                : Icons.person_outline_rounded,
                                            size: 16,
                                          ),
                                    label: Text(_pharmacistPhotoDocId != null
                                        ? 'Pharmacist Photo Uploaded ✓'
                                        : 'Upload Pharmacist Photo *'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _uploadingCategory != null
                                        ? null
                                        : () => _pickAndUpload('license'),
                                    icon: _uploadingCategory == 'license'
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const Icon(Icons.upload_file_rounded, size: 16),
                                    label: Text(_licenseDocId != null
                                        ? 'License Uploaded (Optional)'
                                        : 'Drug License Photo (Optional)'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _uploadingCategory != null
                                        ? null
                                        : () => _pickAndUpload('shop_photo'),
                                    icon: _uploadingCategory == 'shop_photo'
                                        ? const SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const Icon(Icons.storefront_rounded, size: 16),
                                    label: Text(_shopPhotoDocId != null
                                        ? 'Shop Photo Uploaded (Optional)'
                                        : 'Shop / Reg Photo (Optional)'),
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

                        // PUBLIC WEBSITE WHATSAPP NUMBER
                        if (canWhatsapp) ...[
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFBBF7D0)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  children: [
                                    Icon(Icons.chat_rounded,
                                        size: 18, color: Color(0xFF15803D)),
                                    SizedBox(width: 8),
                                    Text(
                                      'Public Website WhatsApp Contact',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: Color(0xFF14532D),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Visitors on your public subdomain can tap the WhatsApp button to message this number directly.',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF166534)),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _waNumberCtrl,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(
                                    labelText: 'WhatsApp Number (e.g. 919829011223)',
                                    fillColor: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _waMessageCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Default Greeting Message (Optional)',
                                    fillColor: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // PUBLIC STOREFRONT TEMPLATE SELECTOR
                        if (_templates.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          const Text(
                            'Public Website Template',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Choose how your public medicine catalog subdomain looks to visitors.',
                            style: TextStyle(fontSize: 12, color: TwColors.slate500),
                          ),
                          const SizedBox(height: 10),
                          LayoutBuilder(builder: (_, c) {
                            final cols = c.maxWidth > 620 ? 3 : 1;
                            return GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                mainAxisExtent: 112,
                              ),
                              itemCount: _templates.length,
                              itemBuilder: (_, i) {
                                final tpl = _templates[i];
                                final id = tpl['id'].toString();
                                final isPremium = tpl['isPremium'] == true;
                                final locked = isPremium && !canPremiumTpl;
                                final selected = _selectedTemplate == id;
                                final accent = _parseHex(tpl['accent']?.toString());

                                return InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: locked
                                      ? () => TwToast.warning(
                                            context,
                                            'Upgrade plan to unlock "${tpl['name']}".',
                                          )
                                      : () => setState(() => _selectedTemplate = id),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: selected ? TwColors.indigo50 : Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: selected ? accent : TwColors.slate200,
                                        width: selected ? 2 : 1,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: accent,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                tpl['name'].toString(),
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w800),
                                              ),
                                            ),
                                            if (locked)
                                              const Icon(Icons.lock_outline_rounded,
                                                  size: 14, color: TwColors.amber700)
                                            else if (selected)
                                              Icon(Icons.check_circle_rounded,
                                                  size: 16, color: accent),
                                          ],
                                        ),
                                        Text(
                                          tpl['subtitle']?.toString() ?? '',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              fontSize: 11, color: TwColors.slate500),
                                        ),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              isPremium ? 'PRO' : 'FREE',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                color: isPremium
                                                    ? TwColors.amber700
                                                    : TwColors.emerald700,
                                              ),
                                            ),
                                            if (_pharmacy?['subdomain_status'] == 'ACTIVE')
                                              InkWell(
                                                onTap: () => _previewTemplate(id),
                                                child: const Text(
                                                  'Preview',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: TwColors.indigo700,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          }),
                        ],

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
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_saving) ...[
                                const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Text(_saving ? 'Saving...' : 'Save & Complete Profile'),
                            ],
                          ),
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
