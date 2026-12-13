import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../providers/serfix_provider.dart';
import 'booking_widgets.dart';

/// Langkah 5: kode voucher opsional, diketik atau dipilih dari daftar.
class BookingVoucherStep extends StatelessWidget {
  const BookingVoucherStep({
    super.key,
    required this.controller,
    required this.vouchers,
    required this.checking,
    required this.statusMessage,
    required this.applied,
    required this.onApply,
  });

  final TextEditingController controller;
  final List<Voucher> vouchers;
  final bool checking;

  /// Hasil pengecekan terakhir: konfirmasi diskon atau alasan penolakan.
  final String? statusMessage;

  /// true bila voucher berlaku (pesan tampil hijau, bukan merah).
  final bool applied;

  /// Cek kode di [controller]; null bila belum ada layanan dipilih.
  final VoidCallback? onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onApply = this.onApply;
    final statusMessage = this.statusMessage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const BookingStepHeading(number: 5, title: 'Voucher (opsional)'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Kode voucher',
                  hintText:
                      vouchers.isEmpty ? null : 'Ketik, atau pilih di bawah',
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.x2),
            FilledButton.tonal(
              onPressed: checking ? null : onApply,
              child: Text(checking ? 'Mengecek' : 'Pakai'),
            ),
          ],
        ),
        if (vouchers.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.x2),
          Wrap(
            spacing: AppSpacing.x2,
            runSpacing: AppSpacing.x2,
            children: [
              for (final voucher in vouchers.take(4))
                ActionChip(
                  avatar: const Icon(Icons.local_offer_outlined, size: 16),
                  label: Text(voucher.code),
                  onPressed: onApply == null
                      ? null
                      : () {
                          controller.text = voucher.code;
                          onApply();
                        },
                ),
            ],
          ),
        ],
        if (statusMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.x2),
            child: Text(
              statusMessage,
              style: theme.textTheme.bodySmall?.copyWith(
                color: applied
                    ? AppColors.successOn(theme.brightness)
                    : theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}
