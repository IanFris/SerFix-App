import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/text_prompt_dialog.dart';
import 'assignment_dialog.dart';
import 'request_form_sheet.dart';
import 'work_order_dialog.dart';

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

/// Menyetujui biaya servis. Dipakai kartu di Beranda dan di halaman Pesanan
/// supaya kabarnya sama.
Future<void> approveEstimate(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    runWithFeedback(
      context,
      () => provider.approveEstimate(request.id),
      success: request.status == ServiceRequestStatus.waitingApproval
          ? 'Biaya disetujui. Teknisi melanjutkan pekerjaannya.'
          : 'Biaya disetujui. Teknisi datang sesuai jadwal.',
    );

Future<void> startWork(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    runWithFeedback(
      context,
      () => provider.startWork(request.id),
      success: 'Servis dimulai. Pelanggan sudah dikabari.',
    );

Future<void> confirmCancelRequest(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  // Setelah ada teknisi, pembatalan diputuskan admin.
  if (request.status != ServiceRequestStatus.requested) {
    final reason = await showTextPrompt(
      context,
      title: 'Ajukan pembatalan?',
      message: 'Teknisi sudah ditugaskan, jadi admin meninjau permintaan '
          'Anda dulu. Pesanan tetap berjalan sampai disetujui.',
      label: 'Alasan membatalkan',
      hint: 'Contoh: AC-nya sudah dingin lagi',
      submitLabel: 'Kirim ke admin',
    );
    if (reason == null || !context.mounted) return;
    await runWithFeedback(
      context,
      () => provider.requestCancellation(request.id, reason),
      success: 'Permintaan batal terkirim. Kami kabari setelah admin '
          'meninjaunya.',
    );
    return;
  }

  final confirmed = await confirmAction(
    context,
    title: 'Batalkan pesanan ini?',
    message: 'Teknisi belum ditugaskan, jadi pesanan langsung dibatalkan.',
    confirmLabel: 'Batalkan pesanan',
  );
  if (!confirmed || !context.mounted) return;
  await runWithFeedback(
    context,
    () => provider.cancelRequest(request.id),
    success: 'Pesanan #${request.id} dibatalkan.',
  );
}

Future<void> confirmCompleteRequest(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  final warranty = request.warrantyMonths;
  final confirmed = await confirmAction(
    context,
    title: 'Tandai servis selesai?',
    message: 'Biayanya dikunci di ${formatRupiah(request.estimate)} dan '
        'pelanggan diminta membayar.'
        '${warranty > 0 ? ' Garansi $warranty bulan mulai berlaku hari ini.' : ''}'
        ' Setelah ini catatan pekerjaan tidak bisa diubah.',
    confirmLabel: 'Tandai selesai',
  );
  if (!confirmed || !context.mounted) return;
  await runWithFeedback(
    context,
    () => provider.completeWork(request.id),
    success: 'Servis #${request.id} selesai. Pelanggan sudah diminta membayar.',
  );
}

/// Cara bayar yang diterima server. [gateway] diisi bila pembayarannya lewat
/// halaman atau kode dari penyedia pembayaran.
///
/// [note] hanya menjanjikan yang memang ada: nomor rekening dan gambar QRIS
/// belum tersimpan di aplikasi, jadi pelanggan diarahkan ke chat.
enum PaymentOption {
  transfer(
    label: 'Transfer bank',
    note: 'Nomor rekening belum tercantum di aplikasi. Tanyakan dulu lewat '
        'chat pesanan ini, lalu tekan tombol di bawah setelah transfer.',
    submitLabel: 'Saya sudah transfer',
    method: 'bank_transfer',
  ),
  cash(
    label: 'Tunai ke teknisi',
    note: 'Statusnya menjadi lunas setelah admin mengeceknya.',
    submitLabel: 'Saya sudah bayar',
    method: 'cash',
  ),
  qris(
    label: 'QRIS',
    note: 'Anda dapat kode pembayaran. Minta gambar QR-nya lewat chat pesanan '
        'ini.',
    submitLabel: 'Buat kode',
    gateway: 'qris',
  ),
  midtrans(
    label: 'Midtrans',
    note: 'Pembayarannya di halaman Midtrans, lewat browser.',
    submitLabel: 'Lanjut',
    gateway: 'midtrans',
  ),
  xendit(
    label: 'Xendit',
    note: 'Pembayarannya di halaman Xendit, lewat browser.',
    submitLabel: 'Lanjut',
    gateway: 'xendit',
  );

  const PaymentOption({
    required this.label,
    required this.note,
    required this.submitLabel,
    this.method = 'qr',
    this.gateway,
  });

  final String label;
  final String note;
  final String submitLabel;
  final String method;
  final String? gateway;
}

Future<void> startPayment(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  final choice = await showDialog<(PaymentOption, String)>(
    context: context,
    builder: (_) => _PaymentDialog(
      amount: request.finalAmount ?? request.estimate,
    ),
  );
  if (choice == null || !context.mounted) return;
  final (option, reference) = choice;
  final gateway = option.gateway;
  if (gateway == null) {
    await runWithFeedback(
      context,
      () => provider.createPayment(request.id, option.method, reference),
      success: option == PaymentOption.transfer
          ? 'Pembayaran tercatat. Kirim foto bukti transfernya lewat '
              '"Foto & bukti" supaya admin bisa mencocokkannya.'
          : 'Pembayaran tunai tercatat. Admin akan mengeceknya.',
    );
    return;
  }
  try {
    final transaction =
        await provider.createGatewayPayment(request.id, gateway);
    if (context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => GatewayPaymentDialog(
          option: option,
          transaction: transaction,
        ),
      );
    }
    await provider.refresh();
  } catch (error) {
    if (context.mounted) showSerfixError(context, error);
  }
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({required this.amount});

  final double amount;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  final _reference = TextEditingController();
  PaymentOption _option = PaymentOption.transfer;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTransfer = _option == PaymentOption.transfer;
    return AlertDialog(
      scrollable: true,
      title: Text('Bayar ${formatRupiah(widget.amount)}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<PaymentOption>(
            isExpanded: true,
            initialValue: _option,
            decoration: const InputDecoration(labelText: 'Cara bayar'),
            items: [
              for (final option in PaymentOption.values)
                DropdownMenuItem(value: option, child: Text(option.label)),
            ],
            onChanged: (value) => setState(() => _option = value ?? _option),
          ),
          const SizedBox(height: AppSpacing.x3),
          Text(_option.note, style: Theme.of(context).textTheme.bodyMedium),
          if (isTransfer) ...[
            const SizedBox(height: AppSpacing.x4),
            TextField(
              controller: _reference,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Nomor referensi (opsional)',
                helperText: 'Ada di bukti transfer dari bank Anda.',
                counterText: '',
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            (_option, isTransfer ? _reference.text.trim() : ''),
          ),
          child: Text(_option.submitLabel),
        ),
      ],
    );
  }
}

/// Langkah berikutnya setelah transaksi dibuat.
///
/// Bila server memberi tautan, QR-nya berisi tautan itu dan bisa dipindai.
/// Tanpa tautan (gateway belum diatur di server) yang tampil hanya kode untuk
/// dicocokkan admin, bukan QR yang tidak bisa dipakai membayar.
class GatewayPaymentDialog extends StatelessWidget {
  const GatewayPaymentDialog({
    super.key,
    required this.option,
    required this.transaction,
  });

  final PaymentOption option;
  final GatewayTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = transaction.checkoutUrl;
    final hasUrl = url.isNotEmpty;
    final copyable = hasUrl ? url : transaction.reference;
    return AlertDialog(
      scrollable: true,
      title: Text(hasUrl
          ? 'Bayar ${formatRupiah(transaction.amount)}'
          : 'Kode pembayaran Anda'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasUrl) ...[
            Center(
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.x3),
                decoration: BoxDecoration(
                  // Latar putih supaya QR tetap terbaca di mode gelap.
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: QrImageView(data: url, size: 180),
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            Text(
              'Pindai QR ini dari HP lain, atau buka tautannya di browser. '
              'Statusnya berubah jadi lunas setelah pembayarannya masuk.',
              style: theme.textTheme.bodyMedium,
            ),
          ] else
            Text(
              option == PaymentOption.qris
                  ? 'Minta gambar QR-nya lewat chat pesanan ini, lalu '
                      'sebutkan kode ini supaya admin bisa mencocokkan '
                      'pembayarannya.'
                  : 'Halaman ${option.label} belum aktif. Tanyakan cara '
                      'bayarnya lewat chat pesanan ini dan sebutkan kode ini.',
              style: theme.textTheme.bodyMedium,
            ),
          const SizedBox(height: AppSpacing.x3),
          SelectableText(
            copyable,
            style: hasUrl
                ? theme.textTheme.bodySmall
                : theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.x3),
          Wrap(
            spacing: AppSpacing.x2,
            runSpacing: AppSpacing.x2,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  unawaited(Clipboard.setData(ClipboardData(text: copyable)));
                  showSerfixMessage(
                      context, hasUrl ? 'Tautan disalin.' : 'Kode disalin.');
                },
                icon: const Icon(Icons.copy, size: 16),
                label: Text(hasUrl ? 'Salin tautan' : 'Salin kode'),
              ),
              if (hasUrl)
                OutlinedButton.icon(
                  onPressed: () =>
                      SharePlus.instance.share(ShareParams(text: url)),
                  icon: const Icon(Icons.share, size: 16),
                  label: const Text('Bagikan'),
                ),
            ],
          ),
          if (hasUrl) ...[
            const SizedBox(height: AppSpacing.x3),
            Text(
              'Simpan tautannya sebelum menutup. Tautan ini tidak bisa dibuka '
              'lagi dari aplikasi.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
      ],
    );
  }
}

Future<void> showWarrantyClaimDialog(
  BuildContext context,
  SerfixProvider provider,
  int warrantyId,
) async {
  final description = await showTextPrompt(
    context,
    title: 'Klaim garansi',
    label: 'Apa yang bermasalah lagi?',
    hint: 'Contoh: AC menetes lagi dari sisi kiri',
    submitLabel: 'Kirim klaim',
    maxLines: 5,
    maxLength: 2000,
  );
  if (description == null || !context.mounted) return;
  await runWithFeedback(
    context,
    () => provider.claimWarranty(warrantyId, description),
    success: 'Klaim terkirim. Kami kabari setelah admin meninjaunya.',
  );
}
