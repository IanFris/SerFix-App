import 'dart:async';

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
    if (invoice == null || !context.mounted) return;
    await Printing.layoutPdf(
      name: 'SerFix-Invoice-${request.id}.pdf',
      onLayout: (_) async {
        final pdf = pw.Document();
        final parts = (invoice['parts'] as List? ?? [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList();
        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a4,
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('SERFIX - INVOICE',
                    style: const pw.TextStyle(
                        fontSize: 22, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 12),
                pw.Text('Invoice: SF-${request.id}'),
                pw.Text('Pelanggan: ${invoice['customer_name']}'),
                pw.Text('Perangkat: ${invoice['device_name']}'),
                pw.Text('Layanan: ${invoice['service_name']}'),
                pw.SizedBox(height: 16),
                ...parts.map(
                    (part) => pw.Text('- ${part['name']} x${part['quantity']} '
                        '= Rp${part['unit_price']}')),
                pw.SizedBox(height: 16),
                pw.Text(
                  'Total: Rp${invoice['final_amount']}',
                  style: const pw.TextStyle(
                      fontSize: 16, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 24),
                pw.Text(
                    'Garansi dan rincian teknis tercantum pada sistem SerFix.',
                    style: const pw.TextStyle(fontSize: 10)),
              ],
            ),
          ),
        );
        return pdf.save();
      },
    );
  } catch (error) {
    if (context.mounted) {
      showSerfixMessage(context, error.toString(), error: true);
    }
  }
}
