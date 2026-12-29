import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class StaffManagementView extends StatefulWidget {
  const StaffManagementView({super.key});
  @override
  State<StaffManagementView> createState() => _StaffManagementViewState();
}

class _StaffManagementViewState extends State<StaffManagementView> {
  int _tab = 0; // 0 = Staff, 1 = Daily Attendance, 2 = Date Range Report, 3 = Salaries
  bool _loading = true;
  String _date = DateFormat('yyyy-MM-dd').format(DateTime.now());
  String _rangeFrom = DateFormat('yyyy-MM-01').format(DateTime.now());
  String _rangeTo = DateFormat('yyyy-MM-dd').format(DateTime.now());

  List<dynamic> _staff = [];
  List<dynamic> _attendance = [];
  List<dynamic> _rangeSummary = [];
  List<dynamic> _salaries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        OwnerApiClient.instance.get('/api/owner/staff'),
        OwnerApiClient.instance.get('/api/owner/staff/attendance?date=$_date'),
        OwnerApiClient.instance.get(
            '/api/owner/staff/attendance/summary?from=$_rangeFrom&to=$_rangeTo'),
        OwnerApiClient.instance.get('/api/owner/staff/salaries'),
      ]);
      if (mounted) {
        setState(() {
          _staff = results[0]['staff'] as List<dynamic>? ?? [];
          _attendance = results[1]['attendance'] as List<dynamic>? ?? [];
          _rangeSummary = results[2]['summary'] as List<dynamic>? ?? [];
          _salaries = results[3]['salaries'] as List<dynamic>? ?? [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDateRange() async {
    final start = DateTime.tryParse(_rangeFrom) ?? DateTime.now();
    final end = DateTime.tryParse(_rangeTo) ?? DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      initialDateRange: DateTimeRange(start: start, end: end),
    );
    if (picked != null) {
      setState(() {
        _rangeFrom = DateFormat('yyyy-MM-dd').format(picked.start);
        _rangeTo = DateFormat('yyyy-MM-dd').format(picked.end);
      });
      _load();
    }
  }

  Future<void> _addStaffDialog() async {
    final nameCtrl = TextEditingController();
    final roleCtrl = TextEditingController(text: 'Dispensing Assistant');
    final phoneCtrl = TextEditingController();
    final salaryCtrl = TextEditingController(text: '12000');
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Staff Member'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name *'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: roleCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Role / Designation'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration:
                              const InputDecoration(labelText: 'Phone Number *'),
                          validator: (v) => (v == null || v.trim().length < 6)
                              ? 'Required'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: salaryCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Monthly Salary ₹'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setLocal(() => saving = true);
                      try {
                        await OwnerApiClient.instance.post('/api/owner/staff', {
                          'name': nameCtrl.text.trim(),
                          'role_title': roleCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'monthly_salary':
                              double.tryParse(salaryCtrl.text.trim()) ?? 0,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setLocal(() => saving = false);
                          TwToast.error(ctx, e.toString());
                        }
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.person_add_alt_1_rounded, size: 17),
              label: Text(saving ? 'Saving...' : 'Save Staff'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _markAttendance(String staffId, String status) async {
    await OwnerApiClient.instance.post('/api/owner/staff/attendance', {
      'staff_id': staffId,
      'attendance_date': _date,
      'status': status,
    });
    _load();
  }

  void _showStaffDateHistory(Map<String, dynamic> row) {
    final records = (row['records'] as List<dynamic>? ?? []);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${row['name']} — Attendance Details'),
        content: SizedBox(
          width: 440,
          height: 340,
          child: records.isEmpty
              ? const Center(
                  child: Text('No attendance marked in this date range.',
                      style: TextStyle(color: TwColors.slate500)),
                )
              : ListView.separated(
                  itemCount: records.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = records[i] as Map<String, dynamic>;
                    final st = r['status']?.toString() ?? '';
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.calendar_today_outlined,
                          size: 16, color: TwColors.indigo700),
                      title: Text(r['date']?.toString() ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      trailing: _statusBadge(st),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _recordSalaryDialog() async {
    if (_staff.isEmpty) {
      TwToast.warning(context, 'Add a staff member first.');
      return;
    }
    String staffId = _staff.first['id'].toString();
    final monthCtrl =
        TextEditingController(text: DateFormat('yyyy-MM').format(DateTime.now()));
    final amountCtrl = TextEditingController(
      text: _staff.first['monthly_salary']?.toString() ?? '0',
    );
    final paidDateCtrl =
        TextEditingController(text: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    String status = 'PAID';
    String mode = 'CASH';
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Record Staff Salary'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: staffId,
                    decoration: const InputDecoration(labelText: 'Staff Member'),
                    items: _staff
                        .map((s) => DropdownMenuItem(
                              value: s['id'].toString(),
                              child: Text(s['name'].toString()),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      final match = _staff.firstWhere((s) => s['id'].toString() == v);
                      setLocal(() {
                        staffId = v;
                        amountCtrl.text = match['monthly_salary']?.toString() ?? '0';
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: monthCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Month (YYYY-MM)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: amountCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Amount (₹)'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: const ['PAID', 'PENDING']
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setLocal(() => status = v!),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: mode,
                        decoration: const InputDecoration(labelText: 'Mode'),
                        items: const ['CASH', 'UPI', 'BANK_TRANSFER']
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setLocal(() => mode = v!),
                      ),
                    ),
                  ]),
                  if (status == 'PAID') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: paidDateCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Paid Date (YYYY-MM-DD)'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        await OwnerApiClient.instance
                            .post('/api/owner/staff/salaries', {
                          'staff_id': staffId,
                          'salary_month': monthCtrl.text.trim(),
                          'amount': double.tryParse(amountCtrl.text.trim()) ?? 0,
                          'status': status,
                          'paid_date':
                              status == 'PAID' ? paidDateCtrl.text.trim() : null,
                          'payment_mode': mode,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setLocal(() => saving = false);
                          TwToast.error(ctx, e.toString());
                        }
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_rounded, size: 17),
              label: Text(saving ? 'Saving...' : 'Save Record'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _load();
  }

  TwBadge _statusBadge(String? status) {
    if (status == 'PRESENT') {
      return const TwBadge(
        label: 'Present',
        color: TwColors.emerald700,
        bg: TwColors.emerald50,
        border: TwColors.emerald200,
      );
    }
    if (status == 'ABSENT') {
      return const TwBadge(
        label: 'Absent',
        color: TwColors.rose700,
        bg: TwColors.rose50,
        border: TwColors.rose200,
      );
    }
    if (status == 'HALF_DAY') {
      return const TwBadge(
        label: 'Half Day',
        color: TwColors.amber700,
        bg: TwColors.amber50,
        border: TwColors.amber200,
      );
    }
    return const TwBadge(
      label: 'Not Marked',
      color: TwColors.slate600,
      bg: TwColors.slate100,
      border: TwColors.slate200,
    );
  }

  Widget _topStripKpi(String title, String value, String sub, Color accent) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TwColors.slate200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 3.5, color: accent),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5,
                          color: TwColors.slate500,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: TwColors.slate900)),
                  ),
                  Text(sub,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10.5, color: TwColors.slate400)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabPill(String label, int index) {
    final active = _tab == index;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => setState(() => _tab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? TwColors.indigo700 : TwColors.slate100,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : TwColors.slate700,
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty);
    final chars = parts.take(2).map((e) => e[0].toUpperCase()).join();
    return chars.isEmpty ? 'S' : chars;
  }

  @override
  Widget build(BuildContext context) {
    final presentToday = _attendance.where((a) => a['status'] == 'PRESENT').length;
    final monthlyPayroll = _staff.fold<double>(
      0,
      (sum, s) => sum + ((s['monthly_salary'] as num?)?.toDouble() ?? 0),
    );
    final pendingSalaries = _salaries.where((s) => s['status'] == 'PENDING').length;
    final currency = NumberFormat.currency(symbol: '₹', decimalDigits: 0);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Header + Primary Action
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Staff Management',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: TwColors.slate900)),
                SizedBox(height: 2),
                Text(
                    'Manage staff profiles, mark daily attendance, view monthly date-range reports & track salaries.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            Wrap(
              spacing: 10,
              children: [
                if (_tab == 3)
                  ElevatedButton.icon(
                    onPressed: _recordSalaryDialog,
                    icon: const Icon(Icons.payments_outlined, size: 17),
                    label: const Text('Record Salary'),
                  )
                else
                  ElevatedButton.icon(
                    onPressed: _addStaffDialog,
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                    label: const Text('Add Staff'),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),

        // 4 Top-Strip ERP KPI Cards (clean 2x2 compact grid on mobile!)
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth > 900 ? 4 : 2;
            final compact = c.maxWidth < 540;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: cols,
              crossAxisSpacing: compact ? 10 : 14,
              mainAxisSpacing: compact ? 10 : 14,
              childAspectRatio: cols == 4 ? 2.0 : (compact ? 1.65 : 2.3),
              children: [
                _topStripKpi('Total Staff', '${_staff.length}',
                    'Active team members', TwColors.indigo700),
                _topStripKpi('Present Today', '$presentToday / ${_staff.length}',
                    'Date: $_date', TwColors.emerald500),
                _topStripKpi('Monthly Payroll', currency.format(monthlyPayroll),
                    'Combined base salary', TwColors.violet600),
                _topStripKpi('Pending Salaries', '$pendingSalaries',
                    'Awaiting payout', TwColors.rose600),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // SINGLE UNIFIED ROUNDED CARD
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pill Tabs + Date / Range Picker inside Card
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _tabPill('Staff Members', 0),
                        _tabPill('Daily Attendance', 1),
                        _tabPill('Monthly / Date Range', 2),
                        _tabPill('Salary Records', 3),
                      ],
                    ),
                    if (_tab == 1)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: DateTime.tryParse(_date) ?? DateTime.now(),
                            firstDate: DateTime(2024),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) {
                            _date = DateFormat('yyyy-MM-dd').format(picked);
                            _load();
                          }
                        },
                        icon: const Icon(Icons.calendar_today_rounded, size: 15),
                        label: Text('Date: $_date'),
                      ),
                    if (_tab == 2)
                      OutlinedButton.icon(
                        onPressed: _pickDateRange,
                        icon: const Icon(Icons.date_range_rounded, size: 16),
                        label: Text('$_rangeFrom → $_rangeTo'),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeletonTable(rows: 5),
                )
              else if (_tab == 0)
                _staff.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text('No staff members added yet.',
                              style: TextStyle(color: TwColors.slate500)),
                        ),
                      )
                    : TwFullWidthDataTable(
                        columns: const [
                          DataColumn(label: Text('STAFF MEMBER')),
                          DataColumn(label: Text('ROLE')),
                          DataColumn(label: Text('PHONE')),
                          DataColumn(label: Text('MONTHLY SALARY')),
                        ],
                        rows: _staff
                            .map((s) => DataRow(cells: [
                                  DataCell(Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircleAvatar(
                                        radius: 16,
                                        backgroundColor: TwColors.indigo700,
                                        child: Text(
                                          _initials(s['name']?.toString() ?? ''),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(s['name']?.toString() ?? '',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700)),
                                    ],
                                  )),
                                  DataCell(Text(s['role_title']?.toString() ?? '')),
                                  DataCell(Text(s['phone']?.toString() ?? '',
                                      style: const TextStyle(
                                          fontFamily: 'monospace'))),
                                  DataCell(Text(
                                    currency.format(s['monthly_salary'] ?? 0),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  )),
                                ]))
                            .toList(),
                      )
              else if (_tab == 1)
                _attendance.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text('Add staff members to mark attendance.',
                              style: TextStyle(color: TwColors.slate500)),
                        ),
                      )
                    : TwFullWidthDataTable(
                        columns: const [
                          DataColumn(label: Text('STAFF')),
                          DataColumn(label: Text('ROLE')),
                          DataColumn(label: Text('STATUS')),
                          DataColumn(label: Text('MARK ATTENDANCE')),
                        ],
                        rows: _attendance.map((a) {
                          final status = a['status']?.toString();
                          final id = a['staff_id'].toString();
                          return DataRow(cells: [
                            DataCell(Text(a['name']?.toString() ?? '',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700))),
                            DataCell(Text(a['role_title']?.toString() ?? '')),
                            DataCell(_statusBadge(status)),
                            DataCell(Wrap(
                              spacing: 6,
                              children: [
                                _attButton('Present', status == 'PRESENT',
                                    TwColors.emerald600,
                                    () => _markAttendance(id, 'PRESENT')),
                                _attButton('Half Day', status == 'HALF_DAY',
                                    TwColors.amber600,
                                    () => _markAttendance(id, 'HALF_DAY')),
                                _attButton('Absent', status == 'ABSENT',
                                    TwColors.rose600,
                                    () => _markAttendance(id, 'ABSENT')),
                              ],
                            )),
                          ]);
                        }).toList(),
                      )
              else if (_tab == 2)
                _rangeSummary.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text('No staff members found for this date range.',
                              style: TextStyle(color: TwColors.slate500)),
                        ),
                      )
                    : TwFullWidthDataTable(
                        columns: const [
                          DataColumn(label: Text('STAFF MEMBER')),
                          DataColumn(label: Text('PRESENT')),
                          DataColumn(label: Text('HALF DAY')),
                          DataColumn(label: Text('ABSENT')),
                          DataColumn(label: Text('DAYS MARKED')),
                          DataColumn(label: Text('ATTENDANCE %')),
                          DataColumn(label: Text('HISTORY')),
                        ],
                        rows: _rangeSummary.map((raw) {
                          final r = raw as Map<String, dynamic>;
                          final pct = (r['attendancePercent'] as num?)?.toInt() ?? 0;
                          return DataRow(cells: [
                            DataCell(Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(r['name']?.toString() ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                Text(r['role_title']?.toString() ?? '',
                                    style: const TextStyle(
                                        fontSize: 11.5,
                                        color: TwColors.slate500)),
                              ],
                            )),
                            DataCell(TwBadge(
                              label: '${r['presentCount'] ?? 0}',
                              color: TwColors.emerald700,
                              bg: TwColors.emerald50,
                              border: TwColors.emerald200,
                            )),
                            DataCell(TwBadge(
                              label: '${r['halfDayCount'] ?? 0}',
                              color: TwColors.amber700,
                              bg: TwColors.amber50,
                              border: TwColors.amber200,
                            )),
                            DataCell(TwBadge(
                              label: '${r['absentCount'] ?? 0}',
                              color: TwColors.rose700,
                              bg: TwColors.rose50,
                              border: TwColors.rose200,
                            )),
                            DataCell(Text('${r['totalMarked'] ?? 0} days')),
                            DataCell(SizedBox(
                              width: 110,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: pct / 100,
                                        minHeight: 7,
                                        backgroundColor: TwColors.slate100,
                                        color: pct >= 80
                                            ? TwColors.emerald500
                                            : pct >= 50
                                                ? TwColors.amber600
                                                : TwColors.rose600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text('$pct%',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12)),
                                ],
                              ),
                            )),
                            DataCell(OutlinedButton(
                              onPressed: () => _showStaffDateHistory(r),
                              child: const Text('View Dates'),
                            )),
                          ]);
                        }).toList(),
                      )
              else
                _salaries.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: Text('No salary records yet.',
                              style: TextStyle(color: TwColors.slate500)),
                        ),
                      )
                    : TwFullWidthDataTable(
                        columns: const [
                          DataColumn(label: Text('STAFF')),
                          DataColumn(label: Text('MONTH')),
                          DataColumn(label: Text('AMOUNT')),
                          DataColumn(label: Text('PAID DATE')),
                          DataColumn(label: Text('MODE')),
                          DataColumn(label: Text('STATUS')),
                        ],
                        rows: _salaries
                            .map((s) => DataRow(cells: [
                                  DataCell(Text(s['staff_name']?.toString() ?? '',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700))),
                                  DataCell(Text(s['salary_month']?.toString() ?? '')),
                                  DataCell(Text(
                                    currency.format(s['amount'] ?? 0),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700),
                                  )),
                                  DataCell(Text(s['paid_date']
                                          ?.toString()
                                          .split('T')
                                          .first ??
                                      '—')),
                                  DataCell(Text(s['payment_mode']?.toString() ?? '')),
                                  DataCell(TwBadge(
                                    label: s['status']?.toString() ?? 'PENDING',
                                    color: s['status'] == 'PAID'
                                        ? TwColors.emerald700
                                        : TwColors.amber700,
                                    bg: s['status'] == 'PAID'
                                        ? TwColors.emerald50
                                        : TwColors.amber50,
                                    border: s['status'] == 'PAID'
                                        ? TwColors.emerald200
                                        : TwColors.amber200,
                                  )),
                                ]))
                            .toList(),
                      ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _attButton(String label, bool active, Color color, VoidCallback onTap) {
    return active
        ? ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onPressed: onTap,
            child: Text(label, style: const TextStyle(fontSize: 12)),
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onPressed: onTap,
            child: Text(label, style: const TextStyle(fontSize: 12)),
          );
  }
}
