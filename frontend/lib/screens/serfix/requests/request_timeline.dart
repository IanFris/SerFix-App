import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../serfix_helpers.dart';
import '../status_labels.dart';
import '../widgets/serfix_common.dart';

Future<void> openRequestTimeline(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RequestDetailSheet(provider: provider, request: request),
    );

/// Rincian satu pesanan: tahapnya sekarang, yang sudah terjadi, sparepart,
/// dan pembayarannya.
class _RequestDetailSheet extends StatefulWidget {
  const _RequestDetailSheet({required this.provider, required this.request});

  final SerfixProvider provider;
  final SerfixRequest request;

  @override
  State<_RequestDetailSheet> createState() => _RequestDetailSheetState();
}

class _RequestDetailSheetState extends State<_RequestDetailSheet> {
  late Future<SerfixRequest> _detail = _fetch();

  Future<SerfixRequest> _fetch() =>
      widget.provider.getRequestDetail(widget.request.id);

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (context, scrollController) => FutureBuilder<SerfixRequest>(
          future: _detail,
          builder: (context, snapshot) {
            final theme = Theme.of(context);
            final detail = snapshot.data ?? widget.request;
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
              children: [
                Text('Pesanan #${detail.id}',
                    style: theme.textTheme.titleLarge),
                const SizedBox(height: AppSpacing.x1),
                Text(joinFacts([detail.service, detail.device]),
                    style: theme.textTheme.bodyMedium),
                const SizedBox(height: AppSpacing.x4),
                OrderTimeline(
                  status: orderStatusOf(detail, viewer: widget.provider.role),
                ),
                const Divider(height: AppSpacing.x6),
                const SectionHeading(title: 'Yang sudah terjadi'),
                const SizedBox(height: AppSpacing.x2),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.x4),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError) ...[
                  Text(friendlyError(snapshot.error!)),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      // Blok, bukan panah: setState menolak closure yang
                      // mengembalikan Future.
                      onPressed: () => setState(() {
                        _detail = _fetch();
                      }),
                      child: const Text('Coba lagi'),
                    ),
                  ),
                ] else if (detail.events.isEmpty)
                  const Text('Belum ada kejadian yang tercatat.')
                else
                  for (final event in detail.events) _EventTile(event: event),
                if (detail.parts.isNotEmpty) ...[
                  const Divider(height: AppSpacing.x6),
                  const SectionHeading(title: 'Sparepart yang dipakai'),
                  const SizedBox(height: AppSpacing.x2),
                  for (final part in detail.parts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text('${part.name} ×${part.quantity}'),
                      trailing:
                          Text(formatRupiah(part.unitPrice * part.quantity)),
                    ),
                ],
                if (detail.payments.isNotEmpty) ...[
                  const Divider(height: AppSpacing.x6),
                  const SectionHeading(title: 'Pembayaran'),
                  const SizedBox(height: AppSpacing.x2),
                  for (final payment in detail.payments)
                    _PaymentTile(payment: payment),
                ],
              ],
            );
          },
        ),
      );
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event});

  final RequestEvent event;

  @override
  Widget build(BuildContext context) {
    final at = event.createdAt;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(_eventIcon(event.type), size: 20),
      title: Text(event.description),
      subtitle: at == null ? null : Text(formatDateTime(at.toLocal())),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: const Icon(Icons.payments_outlined, size: 20),
        title: Text(joinFacts([
          formatRupiah(payment.amount),
          paymentMethodLabel(payment.method),
        ])),
        subtitle: Text(joinFacts([
          paymentStatusLabel(payment.status),
          if (payment.reference != null) 'Ref. ${payment.reference}',
        ])),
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
      'reschedule_approved' ||
      'reschedule_rejected' =>
        Icons.event_repeat_outlined,
      _ => Icons.history,
    };
