import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../providers/serfix_provider.dart';
import '../../../../widgets/serfix_components.dart';
import '../../serfix_helpers.dart';
import 'booking_schedule.dart';

/// Ringkasan sticky di bawah form: estimasi biaya, jadwal, dan satu tombol
/// kirim.
class BookingSummaryBar extends StatelessWidget {
  const BookingSummaryBar({
    super.key,
    required this.category,
    required this.discount,
    required this.voucherCode,
    required this.scheduledAt,
    required this.saving,
    required this.onSubmit,
  });

  final ServiceCategory? category;
  final double discount;
  final String? voucherCode;
  final DateTime? scheduledAt;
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
                          Text('Estimasi biaya mulai',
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
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(color: AppColors.success),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x3),
                    Flexible(
                      child: Text(
                        scheduledAt == null
                            ? 'Jadwal belum dipilih'
                            : '${bookingFullDayNames[scheduledAt.weekday - 1]}, '
                                '${formatDateTime(scheduledAt)}',
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheduledAt == null
                              ? theme.colorScheme.error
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
                icon: Icons.send_outlined,
                isLoading: saving,
                onPressed: saving ? null : onSubmit,
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                'Harga akhir mengikuti diagnosis teknisi. Setiap '
                'perubahan biaya menunggu persetujuan Anda, dan pesanan '
                'dapat dibatalkan sebelum pekerjaan dimulai.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
