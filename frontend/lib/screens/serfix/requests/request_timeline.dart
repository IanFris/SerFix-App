import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../serfix_helpers.dart';
import '../widgets/serfix_common.dart';

Future<void> openRequestTimeline(BuildContext context, SerfixProvider provider,
    SerfixRequest request) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (sheetContext, scrollController) => FutureBuilder<SerfixRequest>(
        future: provider.getRequestDetail(request.id),
        builder: (_, snapshot) {
          final detail = snapshot.data ?? request;
          final status = orderStatusOf(detail, viewer: provider.role);
          final events = detail.events;
          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.all(AppSpacing.x4),
            children: [
              Text(
                'Detail & Riwayat #${detail.id}',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(
                '${detail.service} · ${detail.device}',
                style: Theme.of(sheetContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.x4),
              OrderTimeline(status: status),
              const Divider(height: AppSpacing.x6),
              const SectionHeading(title: 'Log aktivitas'),
              const SizedBox(height: AppSpacing.x2),
              if (snapshot.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.x4),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                Text('Gagal memuat log: ${snapshot.error}')
              else if (events.isEmpty)
                const Text('Belum ada catatan aktivitas.')
              else
                ...events.map((event) {
                  final eventType = event['event_type']?.toString() ?? '';
                  final createdAt =
                      DateTime.tryParse(event['created_at']?.toString() ?? '');
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(_eventIcon(eventType),
                        color: AppColors.primary, size: 20),
                    title: Text(event['description']?.toString() ?? ''),
                    subtitle: createdAt == null
                        ? null
                        : Text(formatDateTime(createdAt.toLocal())),
                  );
                }),
              if (detail.parts.isNotEmpty) ...[
                const Divider(height: AppSpacing.x6),
                const SectionHeading(title: 'Rincian sparepart'),
                const SizedBox(height: AppSpacing.x2),
                ...detail.parts.map((part) {
                  final qty = int.tryParse('${part['quantity']}') ?? 1;
                  final price = double.tryParse('${part['unit_price']}') ?? 0;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text('${part['name']} (x$qty)'),
                    trailing: Text(formatRupiah(price * qty)),
                  );
                }),
              ],
              if (detail.payments.isNotEmpty) ...[
                const Divider(height: AppSpacing.x6),
                const SectionHeading(title: 'Riwayat pembayaran'),
                const SizedBox(height: AppSpacing.x2),
                ...detail.payments.map((payment) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.payments_outlined, size: 20),
                      title: Text(
                          '${formatRupiah(num.tryParse('${payment['amount']}') ?? 0)} · ${payment['method']}'),
                      subtitle: Text(
                          'Status: ${payment['status']}${payment['reference'] != null ? ' · Ref: ${payment['reference']}' : ''}'),
                    )),
              ],
            ],
          );
        },
      ),
    ),
  );
}

IconData _eventIcon(String type) => switch (type) {
      'requested' => Icons.add_circle_outline,
      'assigned' => Icons.engineering_outlined,
      'work_started' => Icons.play_circle_outline,
      'estimate_updated' || 'estimate_approved' => Icons.request_quote_outlined,
      'completed' => Icons.task_alt_outlined,
      'cancelled' => Icons.cancel_outlined,
      'payment_pending' ||
      'payment_paid' ||
      'payment_rejected' =>
        Icons.payments_outlined,
      'reschedule_proposed' ||
      'reschedule_approved' =>
        Icons.event_repeat_outlined,
      _ => Icons.history,
    };
