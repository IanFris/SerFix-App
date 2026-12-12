import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../providers/serfix_provider.dart';
import 'assignment_dialog.dart';
import 'request_form_sheet.dart';
import 'work_order_dialog.dart';
import '../serfix_helpers.dart';

Future<void> showRequestForm(
  BuildContext context, {
  int? initialCategoryId,
  String? initialDeviceName,
  int? initialAssetId,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => RequestFormSheet(
        initialCategoryId: initialCategoryId,
        initialDeviceName: initialDeviceName,
        initialAssetId: initialAssetId,
      ),
    );

Future<void> showAssignmentDialog(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => AssignmentDialog(request: request),
    );

Future<void> showWorkOrderDialog(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => WorkOrderDialog(request: request),
    );

Future<void> confirmCancelRequest(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  final directCancel = request.status == ServiceRequestStatus.requested;
  final reasonCtrl = TextEditingController();
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
          directCancel ? 'Batalkan pengajuan?' : 'Ajukan pembatalan servis?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(directCancel
              ? 'Pengajuan servis ini akan langsung dibatalkan.'
              : 'Karena teknisi sudah ditugaskan/berjalan, pengajuan pembatalan akan ditinjau admin beserta perhitungan refund bila ada.'),
          if (!directCancel) ...[
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan pembatalan',
                hintText: 'Jelaskan alasan pembatalan',
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(directCancel ? 'Batalkan' : 'Kirim pengajuan'),
        ),
      ],
    ),
  );
  if (confirm == true && context.mounted) {
    if (directCancel) {
      await runWithFeedback(context, () => provider.cancelRequest(request.id));
    } else {
      final reason = reasonCtrl.text.trim();
      if (reason.isEmpty) {
        showSerfixMessage(context, 'Alasan pembatalan wajib diisi.',
            error: true);
      } else {
        await runWithFeedback(
            context, () => provider.requestCancellation(request.id, reason));
      }
    }
  }
  reasonCtrl.dispose();
}

Future<void> confirmCompleteRequest(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Selesaikan servis?'),
      content: const Text(
          'Work order akan ditutup, nilai akhir dikunci, dan garansi diterbitkan bila tersedia.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Selesaikan'),
        ),
      ],
    ),
  );
  if (confirm == true && context.mounted) {
    await runWithFeedback(context, () => provider.completeWork(request.id));
  }
}

Future<void> startPayment(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  String method = 'bank_transfer';
  String gatewayProvider = 'qris';
  final reference = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(
            'Pembayaran ${formatRupiah(request.finalAmount ?? request.estimate)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: method,
              decoration: const InputDecoration(labelText: 'Metode'),
              items: const [
                DropdownMenuItem(
                    value: 'bank_transfer', child: Text('Transfer bank')),
                DropdownMenuItem(
                    value: 'qr', child: Text('QRIS / Payment Gateway')),
                DropdownMenuItem(value: 'cash', child: Text('Tunai')),
              ],
              onChanged: (value) => setState(() => method = value!),
            ),
            if (method == 'qr') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: gatewayProvider,
                decoration:
                    const InputDecoration(labelText: 'Provider Gateway'),
                items: const [
                  DropdownMenuItem(
                      value: 'qris', child: Text('QRIS Statis / Referensi')),
                  DropdownMenuItem(
                      value: 'midtrans', child: Text('Midtrans Snap')),
                  DropdownMenuItem(
                      value: 'xendit', child: Text('Xendit Invoice')),
                ],
                onChanged: (value) => setState(() => gatewayProvider = value!),
              ),
            ] else ...[
              const SizedBox(height: 10),
              TextField(
                controller: reference,
                decoration: const InputDecoration(
                  labelText: 'Nomor referensi (opsional)',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Kirim pembayaran'),
          ),
        ],
      ),
    ),
  );
  if (result == true && context.mounted) {
    if (method == 'qr') {
      await runWithFeedback(context, () async {
        final transaction =
            await provider.createGatewayPayment(request.id, gatewayProvider);
        if (context.mounted) {
          final gatewayRef = transaction['gateway_reference']?.toString() ?? '';
          final checkoutUrl = transaction['checkout_url']?.toString() ?? '';
          final qrPayload = checkoutUrl.isNotEmpty ? checkoutUrl : gatewayRef;
          await showDialog<void>(
            context: context,
            builder: (qrContext) => AlertDialog(
              title: Text('Pembayaran ${gatewayProvider.toUpperCase()}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (qrPayload.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: QrImageView(data: qrPayload, size: 180),
                      ),
                    const SizedBox(height: 12),
                    Text('Referensi: $gatewayRef', textAlign: TextAlign.center),
                    Text(
                        'Jumlah: ${formatRupiah((transaction['amount'] as num?)?.toDouble() ?? 0)}'),
                    if (checkoutUrl.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SelectableText(
                        checkoutUrl,
                        style: const TextStyle(fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(
                                  ClipboardData(text: checkoutUrl));
                              showSerfixMessage(
                                  qrContext, 'Link checkout disalin.');
                            },
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('Salin link'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => SharePlus.instance
                                .share(ShareParams(text: checkoutUrl)),
                            icon: const Icon(Icons.share, size: 16),
                            label: const Text('Bagikan'),
                          ),
                        ],
                      ),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Scan QR atau gunakan kode referensi di atas. Status akan diperbarui otomatis setelah pembayaran terverifikasi.',
                          style: TextStyle(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(qrContext),
                  child: const Text('Tutup'),
                ),
              ],
            ),
          );
          await provider.refresh();
        }
      });
    } else {
      await runWithFeedback(
        context,
        () => provider.createPayment(request.id, method, reference.text.trim()),
      );
    }
  }
  reference.dispose();
}

Future<void> showWarrantyClaimDialog(
  BuildContext context,
  SerfixProvider provider,
  int warrantyId,
) async {
  final description = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Ajukan klaim garansi'),
      content: TextField(
        controller: description,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Jelaskan kendala',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Kirim klaim'),
        ),
      ],
    ),
  );
  if (result == true && context.mounted && description.text.trim().isNotEmpty) {
    await runWithFeedback(
      context,
      () => provider.claimWarranty(warrantyId, description.text.trim()),
    );
  }
  description.dispose();
}
