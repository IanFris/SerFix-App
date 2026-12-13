import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../providers/serfix_provider.dart';
import '../../../../widgets/serfix_components.dart';
import '../../serfix_helpers.dart';

/// Ringkasan yang selalu terlihat di bawah form: perkiraan biaya, jadwal, dan
/// satu tombol kirim.
class BookingSummaryBar extends StatelessWidget {
  const BookingSummaryBar({
    super.key,
    required this.category,
    required this.discount,
    required this.voucherCode,
    required this.scheduledAt,
    required this.scheduleMissing,
    required this.saving,
    required this.onSubmit,
  });

  final ServiceCategory? category;
  final double discount;
  final String? voucherCode;
  final DateTime? scheduledAt;

  /// Jam belum dipilih saat mengirim; sebelum itu, belum dianggap salah.
  final bool scheduleMissing;
  final bool saving;

  /// null menonaktifkan tombol (misalnya katalog kosong).
  final VoidCallback? onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = this.category;
    final scheduledAt = this.scheduledAt;
    return Material(
      elevation: 8,
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding:
              const EdgeInsets.fromLTRB(20, AppSpacing.x3, 20, AppSpacing.x3),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                container: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Perkiraan biaya',
                              style: theme.textTheme.bodySmall),
                          Text(
                            category == null
                                ? '-'
                                : formatRupiah((category.baseFee - discount)
                                    .clamp(0, double.infinity)),
                            style: theme.textTheme.titleLarge,
                          ),
                          if (discount > 0)
                            Text(
                              'Hemat ${formatRupiah(discount)} ($voucherCode)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.successOn(theme.brightness)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x3),
                    Flexible(
                      child: Text(
                        scheduledAt == null
                            ? 'Jadwal belum dipilih'
                            : friendlySchedule(scheduledAt),
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheduleMissing
                              ? theme.colorScheme.error
                              : scheduledAt == null
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.x3),
              SerfixPrimaryButton(
                label: 'Kirim pesanan',
                isLoading: saving,
                onPressed: saving ? null : onSubmit,
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                'Biaya bisa berubah setelah diperiksa, tetapi selalu menunggu '
                'persetujuan Anda dulu. Selama teknisi belum ditugaskan, '
                'pesanan bisa langsung dibatalkan.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
