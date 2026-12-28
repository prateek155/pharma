import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';

/// Opens a crisp, printable pharmacy bill preview dialog supporting 1 or many
/// medicines on a single receipt. Prints / saves PDF cleanly on Web, Android, iOS & Desktop.
Future<void> showSalesReceiptDialog(
  BuildContext context, {
  required Map<String, dynamic> pharmacy,
  Map<String, dynamic>? bill,
  Map<String, dynamic>? entry,
}) {
  final normalizedBill = bill ??
      (entry != null
          ? <String, dynamic>{
              'bill_no': _fallbackBillNo(entry),
              'customer_name':
                  entry['customer_name']?.toString() ?? 'Walk-in Customer',
              'entry_date': entry['entry_date'],
              'created_at': entry['created_at'],
              'items': [entry],
            }
          : <String, dynamic>{
              'bill_no': 'PH-RECEIPT',
              'customer_name': 'Walk-in Customer',
              'items': const <Map<String, dynamic>>[],
            });
  return showDialog<void>(
    context: context,
    builder: (_) => _SalesReceiptDialog(
      pharmacy: pharmacy,
      bill: normalizedBill,
    ),
  );
}

String _fallbackBillNo(Map<String, dynamic> entry) {
  final raw = entry['bill_no']?.toString();
  if (raw != null && raw.isNotEmpty) return raw;
  final id = (entry['id']?.toString() ?? '000000')
      .replaceAll('-', '')
      .toUpperCase();
  final suffix = id.length > 6 ? id.substring(id.length - 6) : id;
  final date = (entry['entry_date']?.toString() ?? '').replaceAll('-', '');
  return 'PH-$date-$suffix';
}

class _SalesReceiptDialog extends StatefulWidget {
  const _SalesReceiptDialog({
    required this.pharmacy,
    required this.bill,
  });

  final Map<String, dynamic> pharmacy;
  final Map<String, dynamic> bill;

  @override
  State<_SalesReceiptDialog> createState() => _SalesReceiptDialogState();
}

class _SalesReceiptDialogState extends State<_SalesReceiptDialog> {
  late final TextEditingController _customerCtrl;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.bill['customer_name']?.toString().trim() ?? '';
    _customerCtrl = TextEditingController(
      text: initial.isEmpty ? 'Walk-in Customer' : initial,
    );
  }

  @override
  void dispose() {
    _customerCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _items =>
      ((widget.bill['items'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList());

  double _lineTotal(Map<String, dynamic> item) {
    final stored = (item['total_price'] as num?)?.toDouble();
    final qty = (item['sold_qty'] as num?)?.toInt() ?? 0;
    final rate = (item['unit_price_snapshot'] as num?)?.toDouble() ?? 0;
    if (stored != null && stored > 0) return stored;
    return qty * rate;
  }

  double get _grandTotal =>
      _items.fold<double>(0, (sum, item) => sum + _lineTotal(item));

  String _fullAddress() {
    final p = widget.pharmacy;
    final parts = [
      p['address']?.toString().trim() ?? '',
      p['city']?.toString().trim() ?? '',
      p['state']?.toString().trim() ?? '',
    ].where((s) => s.isNotEmpty).toList();
    final pin = p['pincode']?.toString().trim() ?? '';
    final joined = parts.join(', ');
    return pin.isNotEmpty ? '$joined - $pin' : joined;
  }

  String _billNo() =>
      widget.bill['bill_no']?.toString() ?? 'PH-RECEIPT';

  String _dateTimeLabel() {
    final iso = widget.bill['created_at']?.toString();
    final dt = iso != null ? DateTime.tryParse(iso)?.toLocal() : null;
    if (dt == null) return widget.bill['entry_date']?.toString() ?? '—';
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt);
  }

  Future<Uint8List> _buildPdfBytes(PdfPageFormat format) async {
    final doc = pw.Document();
    final p = widget.pharmacy;
    final items = _items;
    final pharmacyName = (p['name']?.toString().trim().isNotEmpty == true)
        ? p['name'].toString()
        : 'PharmaHub Pharmacy';
    final address = _fullAddress();
    final licenseNo = p['license_no']?.toString().trim() ?? '—';
    final regNo = p['shop_registration_no']?.toString().trim() ?? '';
    final contact = p['contact_no']?.toString().trim() ?? '';
    final customerName = _customerCtrl.text.trim().isEmpty
        ? 'Walk-in Customer'
        : _customerCtrl.text.trim();
    final fmt = NumberFormat('#,##0.00');

    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: const pw.EdgeInsets.all(24),
        build: (_) => pw.Container(
          padding: const pw.EdgeInsets.all(18),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 1),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(
                pharmacyName.toUpperCase(),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.blueGrey900,
                ),
              ),
              if (address.isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text(
                  address,
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                ),
              ],
              if (contact.isNotEmpty) ...[
                pw.SizedBox(height: 2),
                pw.Text(
                  'Contact: $contact',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                ),
              ],
              pw.SizedBox(height: 4),
              pw.Text(
                'Drug Licence No.: $licenseNo${regNo.isNotEmpty ? '   |   Reg No.: $regNo' : ''}',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey800,
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Divider(color: PdfColors.grey400),
              pw.SizedBox(height: 6),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Bill No: ${_billNo()}',
                      style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Date: ${_dateTimeLabel()}',
                      style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Customer: $customerName',
                      style: const pw.TextStyle(fontSize: 10)),
                  pw.Text('Items: ${items.length}',
                      style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                ],
              ),
              pw.SizedBox(height: 14),

              // Multi-Item Table
              pw.Table(
                border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.8),
                columnWidths: {
                  0: const pw.FlexColumnWidth(0.6),
                  1: const pw.FlexColumnWidth(3.2),
                  2: const pw.FlexColumnWidth(1.4),
                  3: const pw.FlexColumnWidth(1.4),
                  4: const pw.FlexColumnWidth(1.4),
                  5: const pw.FlexColumnWidth(1.7),
                },
                children: [
                  pw.TableRow(
                    decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                    children: [
                      _pdfCell('#', bold: true, align: pw.TextAlign.center),
                      _pdfCell('Medicine Name', bold: true),
                      _pdfCell('Type', bold: true),
                      _pdfCell('Qty', bold: true, align: pw.TextAlign.right),
                      _pdfCell('Rate (Rs.)', bold: true, align: pw.TextAlign.right),
                      _pdfCell('Amount (Rs.)', bold: true, align: pw.TextAlign.right),
                    ],
                  ),
                  ...items.asMap().entries.map((entry) {
                    final idx = entry.key + 1;
                    final it = entry.value;
                    final qty = (it['sold_qty'] as num?)?.toInt() ?? 0;
                    final rate =
                        (it['unit_price_snapshot'] as num?)?.toDouble() ?? 0;
                    final unit = it['unit_snapshot']?.toString() ?? '';
                    return pw.TableRow(
                      children: [
                        _pdfCell('$idx', align: pw.TextAlign.center),
                        _pdfCell(it['medicine_name_snapshot']?.toString() ?? ''),
                        _pdfCell(it['medicine_type_snapshot']?.toString() ?? ''),
                        _pdfCell('$qty $unit', align: pw.TextAlign.right),
                        _pdfCell(fmt.format(rate), align: pw.TextAlign.right),
                        _pdfCell(fmt.format(_lineTotal(it)),
                            bold: true, align: pw.TextAlign.right),
                      ],
                    );
                  }),
                ],
              ),

              pw.SizedBox(height: 14),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.blueGrey50,
                      border: pw.Border.all(color: PdfColors.blueGrey200),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      'GRAND TOTAL: Rs. ${fmt.format(_grandTotal)}',
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blueGrey900,
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 22),
              pw.Divider(color: PdfColors.grey300),
              pw.SizedBox(height: 6),
              pw.Text(
                'Thank you! Get well soon.',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey700,
                ),
              ),
              if ((p['slug']?.toString() ?? '').isNotEmpty) ...[
                pw.SizedBox(height: 3),
                pw.Text(
                  'Verify stock online: ${p['slug']}.pharmahub.in',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey500),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return doc.save();
  }

  pw.Widget _pdfCell(String text, {bool bold = false, pw.TextAlign align = pw.TextAlign.left}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 6.5),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 9.2,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  Future<void> _printNow() async {
    setState(() => _printing = true);
    try {
      await Printing.layoutPdf(
        name: '${_billNo()}.pdf',
        onLayout: _buildPdfBytes,
      );
    } catch (e) {
      if (mounted) {
        TwToast.error(context, 'Print error: $e');
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pharmacy;
    final items = _items;
    final fmt = NumberFormat.currency(symbol: '₹', decimalDigits: 2);
    final address = _fullAddress();
    final licenseNo = p['license_no']?.toString().trim().isNotEmpty == true
        ? p['license_no'].toString()
        : 'Pending Verification';

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.receipt_long_rounded,
              color: TwColors.indigo700, size: 22),
          const SizedBox(width: 8),
          Text('Bill Preview (${items.length} ${items.length == 1 ? 'item' : 'items'})'),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _customerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Customer Name (shown on bill)',
                  isDense: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),

              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: TwColors.slate300),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      (p['name']?.toString() ?? 'Pharmacy').toUpperCase(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: TwColors.slate900,
                      ),
                    ),
                    if (address.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        address,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11.5, color: TwColors.slate600),
                      ),
                    ],
                    if ((p['contact_no']?.toString() ?? '').isNotEmpty)
                      Text(
                        'Ph: ${p['contact_no']}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11.5, color: TwColors.slate600),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Drug Licence No.: $licenseNo',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: TwColors.indigo800,
                      ),
                    ),
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Bill: ${_billNo()}',
                            style: const TextStyle(
                                fontSize: 11.5, fontWeight: FontWeight.w700)),
                        Text(_dateTimeLabel(),
                            style: const TextStyle(
                                fontSize: 11, color: TwColors.slate500)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Customer: ${_customerCtrl.text.trim().isEmpty ? 'Walk-in Customer' : _customerCtrl.text.trim()}',
                      style: const TextStyle(fontSize: 12, color: TwColors.slate700),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: TwColors.slate50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: TwColors.slate200),
                      ),
                      child: Column(
                        children: [
                          const Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text('MEDICINE',
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: TwColors.slate500)),
                              ),
                              Expanded(
                                child: Text('QTY',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: TwColors.slate500)),
                              ),
                              Expanded(
                                child: Text('RATE',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: TwColors.slate500)),
                              ),
                              Expanded(
                                child: Text('TOTAL',
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: TwColors.slate500)),
                              ),
                            ],
                          ),
                          const Divider(height: 14),
                          ...items.asMap().entries.map((mapEntry) {
                            final idx = mapEntry.key;
                            final it = mapEntry.value;
                            final qty = (it['sold_qty'] as num?)?.toInt() ?? 0;
                            final rate =
                                (it['unit_price_snapshot'] as num?)?.toDouble() ?? 0;
                            final unit = it['unit_snapshot']?.toString() ?? '';
                            return Column(
                              children: [
                                if (idx > 0) const Divider(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            it['medicine_name_snapshot']?.toString() ?? '',
                                            style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700),
                                          ),
                                          Text(
                                            it['medicine_type_snapshot']?.toString() ?? '',
                                            style: const TextStyle(
                                                fontSize: 10.5,
                                                color: TwColors.slate500),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        '$qty $unit',
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        fmt.format(rate),
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        fmt.format(_lineTotal(it)),
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Items: ${items.length}',
                          style: const TextStyle(
                              fontSize: 11.5, color: TwColors.slate500),
                        ),
                        Text(
                          'Grand Total: ${fmt.format(_grandTotal)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: TwColors.indigo800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        ElevatedButton.icon(
          onPressed: _printing ? null : _printNow,
          icon: _printing
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.print_rounded, size: 18),
          label: Text(_printing ? 'Opening Printer...' : 'Print / Save PDF'),
        ),
      ],
    );
  }
}
