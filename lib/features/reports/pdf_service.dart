import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/database/tables.dart';
import '../../core/utils/money.dart';

class PdfService {
  PdfService._();

  static Future<Uint8List> buildInvoicePdf(
    SaleDetail detail,
    BusinessSetting? biz,
  ) async {
    final doc = pw.Document();
    final o = detail.order;
    final businessName = biz?.businessName ?? 'My Business';

    final statusLabel = switch (o) {
      _ when o.status == SalesStatus.cancelled => 'CANCELLED',
      _ when o.paidMinor >= o.totalMinor => 'PAID',
      _ when o.paidMinor > 0 => 'PART PAID',
      _ => 'UNPAID',
    };

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                      width: 44,
                      height: 44,
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(
                        color: const PdfColor.fromInt(0xFF0E0E10),
                        borderRadius: pw.BorderRadius.circular(10),
                      ),
                      child: pw.Text(
                        businessName.isNotEmpty
                            ? businessName[0].toUpperCase()
                            : 'B',
                        style: pw.TextStyle(
                          color: const PdfColor.fromInt(0xFF8DE63C),
                          fontSize: 20,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 12),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          businessName,
                          style: pw.TextStyle(
                              fontSize: 18, fontWeight: pw.FontWeight.bold),
                        ),
                        if (biz?.address != null && biz!.address!.isNotEmpty)
                          pw.Text(biz.address!,
                              style: const pw.TextStyle(
                                  fontSize: 10, color: PdfColors.grey700)),
                        if (biz?.phone != null && biz!.phone!.isNotEmpty)
                          pw.Text(biz.phone!,
                              style: const pw.TextStyle(
                                  fontSize: 10, color: PdfColors.grey700)),
                        if (biz?.taxId != null && biz!.taxId!.isNotEmpty)
                          pw.Text('Tax ID: ${biz.taxId!}',
                              style: const pw.TextStyle(
                                  fontSize: 10, color: PdfColors.grey700)),
                      ],
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'INVOICE',
                      style: pw.TextStyle(
                          fontSize: 20, fontWeight: pw.FontWeight.bold),
                    ),
                    pw.Text(o.number,
                        style: const pw.TextStyle(fontSize: 12)),
                    pw.Text(
                      DateFormat('MMM d, yyyy').format(o.createdAt),
                      style: const pw.TextStyle(
                          fontSize: 10, color: PdfColors.grey700),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey400),
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Text(statusLabel,
                          style: pw.TextStyle(
                              fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 24),
            pw.Text('Bill to',
                style: const pw.TextStyle(
                    fontSize: 10, color: PdfColors.grey700)),
            pw.SizedBox(height: 2),
            pw.Text(detail.customerName,
                style: pw.TextStyle(
                    fontSize: 13, fontWeight: pw.FontWeight.bold)),
            if (detail.customer?.phone != null)
              pw.Text(detail.customer!.phone!,
                  style: const pw.TextStyle(
                      fontSize: 10, color: PdfColors.grey700)),
            if (detail.customer?.address != null)
              pw.Text(detail.customer!.address!,
                  style: const pw.TextStyle(
                      fontSize: 10, color: PdfColors.grey700)),
            pw.SizedBox(height: 20),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF0E0E10),
              ),
              cellPadding: const pw.EdgeInsets.symmetric(
                  horizontal: 8, vertical: 6),
              headers: const ['Item', 'Qty', 'Unit Price', 'Line Total'],
              data: [
                for (final i in detail.items)
                  [
                    i.product.name,
                    '${i.item.qty}',
                    Money.format(i.item.unitPriceMinor),
                    Money.format(i.item.qty * i.item.unitPriceMinor),
                  ],
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.SizedBox(
                width: 220,
                child: pw.Column(
                  children: [
                    _totalRow('Total', Money.format(o.totalMinor)),
                    _totalRow('Paid', Money.format(o.paidMinor)),
                    pw.Divider(),
                    _totalRow(
                      'Balance due',
                      Money.format(detail.dueMinor),
                      bold: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }

  static pw.Widget _totalRow(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: bold ? 13 : 11,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  static Future<Uint8List> buildReportPdf({
    required String title,
    required List<String> headers,
    required List<List<String>> rows,
    BusinessSetting? biz,
  }) async {
    final doc = pw.Document();
    final businessName = biz?.businessName ?? 'My Business';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (ctx) => [
          pw.Text(businessName,
              style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
          pw.SizedBox(height: 4),
          pw.Text(title,
              style:
                  pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.Text(
            'Generated ${DateFormat('MMM d, yyyy h:mm a').format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF0E0E10),
            ),
            cellPadding:
                const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            headers: headers,
            data: rows,
          ),
        ],
      ),
    );
    return doc.save();
  }

  static String buildReportCsv({
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    String esc(String cell) {
      if (cell.contains(',') || cell.contains('"') || cell.contains('\n')) {
        return '"${cell.replaceAll('"', '""')}"';
      }
      return cell;
    }

    final buf = StringBuffer();
    buf.writeln(headers.map(esc).join(','));
    for (final row in rows) {
      buf.writeln(row.map(esc).join(','));
    }
    return buf.toString();
  }

  static Future<void> sharePdf(Uint8List bytes, String filename) {
    return Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static Future<void> shareCsv(String csv, String filename) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, filename));
    await file.writeAsString(csv);
    await Share.shareXFiles([XFile(file.path, mimeType: 'text/csv')]);
  }
}
