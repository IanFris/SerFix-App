import 'package:flutter/material.dart';

import '../core/theme/app_spacing.dart';
import '../models/serfix_models.dart';

/// Satu set status pesanan untuk seluruh aplikasi (PRD FR-05).
///
/// Alur utama: Menunggu Konfirmasi → Teknisi Ditugaskan → Dalam Perjalanan
/// → Sedang Dikerjakan → Selesai. Dua keadaan di luar alur utama:
/// "Perlu Persetujuan Biaya" (pelanggan harus bertindak) dan "Dibatalkan".
/// Status selalu tampil sebagai ikon + teks, tidak hanya warna (FR-07).
enum OrderTone { pending, info, active, attention, success, muted }

class OrderStatusInfo {
  const OrderStatusInfo({
    required this.label,
    required this.description,
    required this.icon,
    required this.tone,
    required this.step,
    this.needsAction = false,
  });

  final String label;

  /// Penjelasan singkat + langkah berikutnya, ditulis untuk peran pembaca.
  final String description;
  final IconData icon;
  final OrderTone tone;

  /// Posisi pada [orderTimelineSteps] (0–4); -1 untuk pesanan dibatalkan.
  final int step;

  /// Pembaca perlu melakukan sesuatu (mis. menyetujui biaya).
  final bool needsAction;
}

class OrderTimelineStep {
  const OrderTimelineStep(this.label, this.icon);
  final String label;
  final IconData icon;
}

const orderTimelineSteps = [
  OrderTimelineStep('Menunggu Konfirmasi', Icons.hourglass_top_rounded),
  OrderTimelineStep('Teknisi Ditugaskan', Icons.engineering_outlined),
  OrderTimelineStep('Dalam Perjalanan', Icons.directions_car_outlined),
  OrderTimelineStep('Sedang Dikerjakan', Icons.handyman_outlined),
  OrderTimelineStep('Selesai', Icons.task_alt_rounded),
];

/// Pilihan filter status yang memakai istilah yang sama dengan badge.
const orderStatusFilters = <String, String>{
  'awaiting': 'Menunggu Konfirmasi',
  'approval': 'Perlu Persetujuan Biaya',
  'assigned': 'Teknisi Ditugaskan',
  'onTheWay': 'Dalam Perjalanan',
  'working': 'Sedang Dikerjakan',
  'completed': 'Selesai',
  'cancelled': 'Dibatalkan',
};

String orderStatusFilterKey(SerfixRequest request) {
  final info = orderStatusOf(request);
  if (info.tone == OrderTone.muted) return 'cancelled';
  if (info.tone == OrderTone.attention) return 'approval';
  return const ['awaiting', 'assigned', 'onTheWay', 'working', 'completed']
      [info.step];
}

OrderStatusInfo orderStatusOf(
  SerfixRequest request, {
  SerfixRole viewer = SerfixRole.customer,
}) {
  final isCustomer = viewer == SerfixRole.customer;
  final technician = request.technicianName ?? 'Teknisi';
  switch (request.status) {
    case ServiceRequestStatus.cancelled:
      return const OrderStatusInfo(
        label: 'Dibatalkan',
        description: 'Pesanan ini tidak dilanjutkan.',
        icon: Icons.cancel_outlined,
        tone: OrderTone.muted,
        step: -1,
      );
    case ServiceRequestStatus.requested:
      return OrderStatusInfo(
        label: 'Menunggu Konfirmasi',
        description: isCustomer
            ? 'Kami sedang mencarikan teknisi yang sesuai dengan jadwal Anda.'
            : 'Tugaskan teknisi yang sesuai area, keahlian, dan jadwal.',
        icon: Icons.hourglass_top_rounded,
        tone: OrderTone.pending,
        step: 0,
        needsAction: viewer == SerfixRole.admin,
      );
    case ServiceRequestStatus.assigned ||
          ServiceRequestStatus.waitingApproval
        when !request.estimateApproved:
      return OrderStatusInfo(
        label: 'Perlu Persetujuan Biaya',
        description: isCustomer
            ? 'Tinjau estimasi biaya, lalu setujui agar pekerjaan dapat '
                '${request.status == ServiceRequestStatus.waitingApproval ? 'dilanjutkan' : 'dimulai'}.'
            : 'Menunggu pelanggan menyetujui estimasi biaya.',
        icon: Icons.request_quote_outlined,
        tone: OrderTone.attention,
        step: request.status == ServiceRequestStatus.waitingApproval ? 3 : 1,
        needsAction: isCustomer,
      );
    case ServiceRequestStatus.assigned || ServiceRequestStatus.waitingApproval:
      final tracking = request.trackingStatus;
      if (tracking == 'heading' || tracking == 'arrived') {
        final eta = request.trackingEtaMinutes;
        return OrderStatusInfo(
          label: 'Dalam Perjalanan',
          description: tracking == 'arrived'
              ? '$technician sudah tiba di lokasi.'
              : '$technician sedang menuju lokasi'
                  '${eta != null && eta > 0 ? ', perkiraan tiba $eta menit lagi.' : '.'}',
          icon: Icons.directions_car_outlined,
          tone: OrderTone.active,
          step: 2,
        );
      }
      return OrderStatusInfo(
        label: 'Teknisi Ditugaskan',
        description: isCustomer
            ? '$technician akan datang sesuai jadwal.'
            : 'Biaya sudah disetujui. Pekerjaan dapat dimulai sesuai jadwal.',
        icon: Icons.engineering_outlined,
        tone: OrderTone.info,
        step: 1,
      );
    case ServiceRequestStatus.inProgress:
      return OrderStatusInfo(
        label: 'Sedang Dikerjakan',
        description: isCustomer
            ? '$technician sedang mengerjakan servis Anda.'
            : 'Lengkapi diagnosis dan pekerjaan sebelum menandai selesai.',
        icon: Icons.handyman_outlined,
        tone: OrderTone.active,
        step: 3,
      );
    case ServiceRequestStatus.completed:
      final paid = request.paymentStatus == 'paid';
      final pending = request.paymentStatus == 'pending';
      return OrderStatusInfo(
        label: 'Selesai',
        description: paid
            ? 'Servis selesai dan sudah dibayar.'
            : pending
                ? 'Servis selesai. Pembayaran sedang diverifikasi.'
                : isCustomer
                    ? 'Servis selesai. Silakan lakukan pembayaran.'
                    : 'Servis selesai. Menunggu pembayaran pelanggan.',
        icon: Icons.task_alt_rounded,
        tone: OrderTone.success,
        step: 4,
        needsAction: isCustomer && !paid && !pending,
      );
  }
}

/// Warna teks/ikon status, satu warna berbeda per keadaan agar mudah
/// dibedakan (selalu didampingi ikon + teks, tidak hanya warna):
/// menunggu = kuning tanah, perlu persetujuan = bata, ditugaskan = biru
/// batu, berjalan = hijau toska, selesai = hijau daun, batal = abu hangat.
///
/// Kontras sudah diuji: nilai terang ≥ 5,2:1 terhadap latar tint 10%
/// miliknya sendiri; nilai gelap ≥ 6,5:1 di atas permukaan gelap maupun
/// tint 10%-nya.
Color orderToneColor(OrderTone tone, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return switch (tone) {
    OrderTone.pending =>
      dark ? const Color(0xFFFFBE6B) : const Color(0xFF8A4B00),
    OrderTone.attention =>
      dark ? const Color(0xFFF4A27C) : const Color(0xFFA13F17),
    OrderTone.info => dark ? const Color(0xFF9CC7E8) : const Color(0xFF2E5A77),
    OrderTone.active => dark ? const Color(0xFF7DD3C8) : const Color(0xFF1C6B65),
    OrderTone.success =>
      dark ? const Color(0xFF7BC99A) : const Color(0xFF27704A),
    OrderTone.muted => dark ? const Color(0xFFC4B6A6) : const Color(0xFF6F6152),
  };
}

class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({required this.status, super.key});

  final OrderStatusInfo status;

  @override
  Widget build(BuildContext context) {
    final color = orderToneColor(status.tone, Theme.of(context).brightness);
    return Semantics(
      label: 'Status: ${status.label}',
      excludeSemantics: true,
      child: Container(
        constraints:
            const BoxConstraints(minHeight: AppSpacing.statusBadgeHeight),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3,
          vertical: AppSpacing.x1,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          border: status.needsAction
              ? Border.all(color: color.withValues(alpha: 0.6))
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(status.icon, size: 14, color: color),
            const SizedBox(width: AppSpacing.x1),
            Flexible(
              child: Text(
                status.label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Timeline vertikal status pesanan (PRD 7.2-D), dengan penjelasan langkah
/// saat ini agar pengguna tahu apa yang sedang terjadi dan apa berikutnya.
class OrderTimeline extends StatelessWidget {
  const OrderTimeline({required this.status, super.key});

  final OrderStatusInfo status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    if (status.step < 0) {
      return Row(
        children: [
          Icon(status.icon,
              color: orderToneColor(status.tone, brightness)),
          const SizedBox(width: AppSpacing.x2),
          Expanded(child: Text(status.description)),
        ],
      );
    }
    final doneColor = orderToneColor(OrderTone.active, brightness);
    final currentColor = orderToneColor(status.tone, brightness);
    // Teks langkah yang belum tercapai tetap ≥ 4,5:1 (tidak memakai abu muda).
    final upcomingColor = theme.colorScheme.onSurfaceVariant;
    return Column(
      children: [
        for (var index = 0; index < orderTimelineSteps.length; index++)
          _TimelineRow(
            step: orderTimelineSteps[index],
            index: index,
            isLast: index == orderTimelineSteps.length - 1,
            state: index < status.step
                ? _StepState.done
                : index == status.step
                    ? _StepState.current
                    : _StepState.upcoming,
            color: index < status.step
                ? doneColor
                : index == status.step
                    ? currentColor
                    : upcomingColor,
            lineColor: index < status.step
                ? doneColor
                : theme.colorScheme.outlineVariant,
            currentLabel: status.label,
            currentDescription: status.description,
          ),
      ],
    );
  }
}

enum _StepState { done, current, upcoming }

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.step,
    required this.index,
    required this.isLast,
    required this.state,
    required this.color,
    required this.lineColor,
    required this.currentLabel,
    required this.currentDescription,
  });

  final OrderTimelineStep step;
  final int index;
  final bool isLast;
  final _StepState state;
  final Color color;
  final Color lineColor;
  final String currentLabel;
  final String currentDescription;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCurrent = state == _StepState.current;
    // Bila langkah saat ini punya label khusus (mis. Perlu Persetujuan Biaya),
    // tampilkan label itu agar sama dengan badge.
    final label = isCurrent ? currentLabel : step.label;
    final stateText = switch (state) {
      _StepState.done => 'selesai',
      _StepState.current => 'saat ini',
      _StepState.upcoming => 'belum',
    };
    return Semantics(
      label: 'Langkah ${index + 1} dari ${orderTimelineSteps.length}: '
          '$label, $stateText.${isCurrent ? ' $currentDescription' : ''}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 32,
              child: Column(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: state == _StepState.upcoming
                          ? theme.colorScheme.surfaceContainerHighest
                          : color.withValues(alpha: 0.14),
                      border: isCurrent
                          ? Border.all(color: color, width: 2)
                          : null,
                    ),
                    child: Icon(
                      state == _StepState.done
                          ? Icons.check_rounded
                          : (isCurrent ? _currentIcon(label) : step.icon),
                      size: 18,
                      color: color,
                    ),
                  ),
                  if (!isLast)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        color: lineColor,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.x3),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                    top: 5, bottom: isLast ? 0 : AppSpacing.x4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: state == _StepState.upcoming
                            ? color
                            : theme.colorScheme.onSurface,
                        fontWeight:
                            isCurrent ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    if (isCurrent) ...[
                      const SizedBox(height: 2),
                      Text(currentDescription,
                          style: theme.textTheme.bodySmall),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _currentIcon(String label) => label == 'Perlu Persetujuan Biaya'
      ? Icons.request_quote_outlined
      : step.icon;
}
