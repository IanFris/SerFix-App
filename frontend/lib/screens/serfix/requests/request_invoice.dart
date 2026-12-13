import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';

Future<void> openRequestInvoice(BuildContext context, SerfixProvider provider,
    SerfixRequest request) async {
  try {
    final invoice = await provider.getInvoice(request.id);
    if (!context.mounted) return;
    if (invoice == null) {
      showSerfixMessage(context, 'Nota untuk pesanan ini belum tersedia.',
          error: true);
      return;
    }
    await Printing.layoutPdf(
      name: 'Nota-SerFix-${request.id}.pdf',
      onLayout: (_) => buildInvoicePdf(request, invoice),
    );
  } catch (error) {
    if (context.mounted) showSerfixError(context, error);
  }
}

/// Teks yang bisa dicetak font bawaan PDF, yang hanya punya huruf Latin dasar.
/// Keyboard HP sering mengetik tanda kutip miring atau emoji; tanpa ini
/// yang tercetak adalah kotak silang.
String _printable(String text) {
  const plain = {
    '“': '"',
    '”': '"',
    '‘': "'",
    '’': "'",
    '–': '-',
    '—': '-',
    '…': '...',
    '•': '-',
  };
  return text
      .replaceAllMapped(
          RegExp('[${plain.keys.join()}]'), (match) => plain[match[0]]!)
      .replaceAll(RegExp(r'[^\x00-\xFF]'), '')
      .trim();
}

/// Isi PDF nota.
///
/// Total akhir = jasa servis + sparepart - potongan voucher, sama seperti
/// hitungan server, sehingga jasa servisnya bisa dihitung dari yang lain.
Future<Uint8List> buildInvoicePdf(SerfixRequest request, Invoice invoice) {
  final total = invoice.finalAmount ?? 0;
  final discount = request.discountAmount;
  final partsTotal =
      invoice.lines.fold<double>(0, (sum, line) => sum + line.total);
  final service = total - partsTotal + discount;
  pw.Widget row(String label, String value, {bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(child: pw.Text(_printable(label))),
            pw.SizedBox(width: 12),
            // Nama perangkat bisa sampai 160 huruf; pindah baris, tidak
            // keluar dari halaman.
            pw.Expanded(
              child: pw.Text(
                _printable(value),
                textAlign: pw.TextAlign.right,
                style: bold
                    ? const pw.TextStyle(fontWeight: pw.FontWeight.bold)
                    : null,
              ),
            ),
          ],
        ),
      );

  final pdf = pw.Document(title: 'Nota SerFix ${request.id}')
    ..addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'Nota servis SerFix',
              style: const pw.TextStyle(
                  fontSize: 22, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 12),
            row('Pesanan', '#${request.id}'),
            row('Tanggal servis', formatDate(request.scheduledAt)),
            row('Pelanggan', invoice.customerName),
            row('Layanan', invoice.serviceName),
            row('Perangkat', invoice.deviceName),
            pw.Divider(height: 24),
            if (service > 0) row('Jasa servis', formatRupiah(service)),
            for (final line in invoice.lines)
              row('${line.name} (${line.quantity} buah)',
                  formatRupiah(line.total)),
            if (discount > 0)
              row('Potongan voucher ${request.voucherCode ?? ''}'.trimRight(),
                  '- ${formatRupiah(discount)}'),
            pw.Divider(height: 24),
            row('Total', formatRupiah(total), bold: true),
            pw.SizedBox(height: 24),
            pw.Text(
              'Masa garansi dan catatan teknisi bisa dilihat di aplikasi '
              'SerFix.',
              style: const pw.TextStyle(fontSize: 10),
            ),
          ],
        ),
      ),
    );
  return pdf.save();
}
