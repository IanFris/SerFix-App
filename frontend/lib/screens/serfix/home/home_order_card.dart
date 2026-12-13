import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../chat/message_list.dart';
import '../requests/request_actions.dart';
import '../requests/request_tracking.dart';
import '../serfix_helpers.dart';

/// Pesanan pelanggan yang paling perlu diperhatikan sekarang.
///
/// Urutan: yang menunggu tindakan pelanggan (setujui biaya, bayar), lalu
/// pesanan berjalan dengan jadwal terdekat. Selesai yang sudah dibayar dan
/// pesanan batal tidak termasuk.
SerfixRequest? mostUrgentRequest(List<SerfixRequest> requests) {
  final open = [
    for (final request in requests)
      if (request.status != ServiceRequestStatus.cancelled &&
          (request.status != ServiceRequestStatus.completed ||
              orderStatusOf(request).needsAction))
        request,
  ];
  if (open.isEmpty) return null;
  open.sort((a, b) {
    final action = (orderStatusOf(b).needsAction ? 1 : 0) -
        (orderStatusOf(a).needsAction ? 1 : 0);
    return action != 0 ? action : a.scheduledAt.compareTo(b.scheduledAt);
  });
  return open.first;
}

/// Kartu pesanan di Beranda. Isi dan tombolnya mengikuti status: satu aksi
/// utama yang memang bisa dilakukan pelanggan saat itu.
class HomeOrderCard extends StatelessWidget {
  const HomeOrderCard({
    super.key,
    required this.request,
    required this.onOpenOrders,
  });

  final SerfixRequest request;
  final VoidCallback onOpenOrders;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.read<SerfixProvider>();
    final status = orderStatusOf(request);
    final toneColor = orderToneColor(status.tone, theme.brightness);
    final technician = request.technicianName;
    final amount = request.finalAmount ?? request.estimate;
    final rupiah = amount > 0 ? ' ${formatRupiah(amount)}' : '';
    final approval = request.awaitsApproval;
    final unpaid = request.awaitsPayment;
    final traveling = request.trackingStatus == 'heading' ||
        request.trackingStatus == 'arrived';

    final primaryAction = approval
        ? FilledButton(
            onPressed: () => approveEstimate(context, provider, request),
            child: Text('Setujui$rupiah'),
          )
        : unpaid
            ? FilledButton(
                onPressed: () => startPayment(context, provider, request),
                child: Text('Bayar$rupiah'),
              )
            : traveling
                ? FilledButton(
                    onPressed: () =>
                        showRequestTracking(context, provider, request),
                    child: const Text('Lacak teknisi'),
                  )
                : null;
    final canChat =
        technician != null && request.status != ServiceRequestStatus.completed;

    return Card(
      color: status.needsAction
          ? theme.colorScheme.primary.withValues(alpha: 0.06)
          : null,
      shape: status.needsAction
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              side: BorderSide(
                  color: theme.colorScheme.primary.withValues(alpha: 0.35)),
            )
          : null,
      child: InkWell(
        onTap: onOpenOrders,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Status sebagai teks + titik warna (tidak hanya warna).
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration:
                        BoxDecoration(color: toneColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  Expanded(
                    child: Text(
                      status.label,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: toneColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                joinFacts([request.service, request.device]),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(status.description, style: theme.textTheme.bodyMedium),
              const SizedBox(height: AppSpacing.x3),
              _Fact(
                icon: Icons.event_outlined,
                text: friendlySchedule(request.scheduledAt),
              ),
              if (technician != null)
                _Fact(icon: Icons.person_outline, text: technician),
              if ((approval || unpaid) && amount > 0)
                _Fact(
                  icon: Icons.payments_outlined,
                  text: '${approval ? 'Perkiraan biaya' : 'Total'}$rupiah',
                  figures: true,
                ),
              const SizedBox(height: AppSpacing.x3),
              Wrap(
                spacing: AppSpacing.x2,
                runSpacing: AppSpacing.x2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (primaryAction != null) primaryAction,
                  if (canChat)
                    OutlinedButton(
                      onPressed: () => MessageList.openChat(context, request),
                      child: const Text('Chat teknisi'),
                    ),
                  TextButton(
                    style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.x1)),
                    onPressed: onOpenOrders,
                    child: const Text('Lihat di Pesanan'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, this.figures = false});

  final IconData icon;
  final String text;
  final bool figures;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.x1),
      child: Row(
        children: [
          Icon(icon,
              size: AppSpacing.iconSmall,
              color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.x2),
          Expanded(
            child: Text(text,
                style: figures ? AppTypography.figures(style) : style),
          ),
        ],
      ),
    );
  }
}
