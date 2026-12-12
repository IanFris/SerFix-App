import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../../../widgets/technician_profile.dart';
import '../chat/message_list.dart';
import '../serfix_helpers.dart';
import '../widgets/serfix_common.dart';
import 'request_actions.dart';
import 'request_attachments.dart';
import 'request_invoice.dart';
import 'request_review.dart';
import 'request_schedule.dart';
import 'request_timeline.dart';
import 'request_tracking.dart';

class RequestCard extends StatelessWidget {
  const RequestCard({super.key, required this.request, this.detailed = false});

  final SerfixRequest request;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final role = provider.role;
    final schedule = formatDateTime(request.scheduledAt);
    final status = orderStatusOf(request, viewer: role);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: AppSpacing.serviceIconBox,
                  height: AppSpacing.serviceIconBox,
                  decoration: BoxDecoration(
                    color: AppColors.neutral100,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Icon(
                    serviceIcon(request.service),
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(request.service,
                          style: Theme.of(context).textTheme.titleSmall),
                      Text(request.device,
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.x3),
            OrderStatusBadge(status: status),
            const SizedBox(height: AppSpacing.x2),
            // Penjelasan status + langkah berikutnya, ditonjolkan bila
            // pembaca perlu bertindak (mis. menyetujui biaya).
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.x3),
              decoration: BoxDecoration(
                color: orderToneColor(status.tone, Theme.of(context).brightness)
                    .withValues(alpha: status.needsAction ? 0.10 : 0.05),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    status.needsAction
                        ? Icons.error_outline_rounded
                        : Icons.info_outline_rounded,
                    size: AppSpacing.iconSmall,
                    color: orderToneColor(
                        status.tone, Theme.of(context).brightness),
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  Expanded(
                    child: Text(
                      status.needsAction
                          ? 'Perlu tindakan Anda: ${status.description}'
                          : status.description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: AppSpacing.x6),
            DetailRow(icon: Icons.schedule_outlined, text: schedule),
            const SizedBox(height: AppSpacing.x2),
            if (role == SerfixRole.customer && request.technicianId != null)
              InkWell(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                onTap: () => showTechnicianProfile(
                  context,
                  technicianId: request.technicianId!,
                  name: request.technicianName ?? 'Teknisi',
                ),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: AppSpacing.tapTarget),
                  child: Row(
                    children: [
                      Expanded(
                        child: DetailRow(
                          icon: Icons.engineering_outlined,
                          text: 'Teknisi: ${request.technicianName ?? '-'}',
                        ),
                      ),
                      Text(
                        'Lihat profil',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          color: Theme.of(context).colorScheme.primary),
                    ],
                  ),
                ),
              )
            else
              DetailRow(
                icon: Icons.person_outline,
                text: role == SerfixRole.customer
                    ? 'Teknisi: menunggu konfirmasi'
                    : 'Pelanggan: ${request.customerName}',
              ),
            const SizedBox(height: AppSpacing.x2),
            DetailRow(
                icon: Icons.location_on_outlined,
                text: '${request.area} · ${request.address}'),
            const SizedBox(height: AppSpacing.x2),
            Text('Keluhan: ${request.issue}',
                maxLines: detailed ? 4 : 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpacing.x3),
            Row(
              children: [
                const Icon(
                  Icons.receipt_long_outlined,
                  size: AppSpacing.iconSmall,
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: Text(
                    'Estimasi ${formatRupiah(request.estimate)}'
                    '${request.finalAmount == null ? '' : ' · Total ${formatRupiah(request.finalAmount!)}'}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                if (request.paymentStatus == 'paid')
                  const MiniTag(icon: Icons.check_circle, text: 'Lunas'),
              ],
            ),
            if (request.diagnosis?.isNotEmpty == true ||
                request.workDescription?.isNotEmpty == true ||
                request.parts.isNotEmpty ||
                request.warrantyEndsAt != null) ...[
              const Divider(height: AppSpacing.x6),
              if (request.diagnosis?.isNotEmpty == true)
                Text('Diagnosis: ${request.diagnosis}'),
              if (request.workDescription?.isNotEmpty == true)
                Text('Pekerjaan: ${request.workDescription}'),
              if (request.parts.isNotEmpty)
                Text('Sparepart terpakai: ${request.parts.length} item'),
              if (request.warrantyEndsAt != null)
                Text('Garansi sampai ${formatDate(request.warrantyEndsAt!)}'),
            ],
            if (_hasActions(provider, request)) ...[
              const SizedBox(height: AppSpacing.x3),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.x2),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _buildActions(context, provider, role),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _hasActions(SerfixProvider provider, SerfixRequest request) {
    return true;
  }

  List<Widget> _buildActions(
    BuildContext context,
    SerfixProvider provider,
    SerfixRole role,
  ) {
    final actions = <Widget>[];
    actions.add(OutlinedButton.icon(
      onPressed: () => _openChat(context, provider, request),
      icon: const Icon(Icons.chat_outlined, size: 17),
      label: const Text('Chat'),
    ));
    actions.add(OutlinedButton.icon(
      onPressed: () => openRequestTimeline(context, provider, request),
      icon: const Icon(Icons.timeline_outlined, size: 17),
      label: const Text('Riwayat'),
    ));
    actions.add(OutlinedButton.icon(
      onPressed: () => openRequestAttachments(context, provider, request),
      icon: const Icon(Icons.attach_file, size: 17),
      label: const Text('Lampiran'),
    ));
    if (role == SerfixRole.admin &&
        request.status == ServiceRequestStatus.requested) {
      actions.add(OutlinedButton.icon(
        onPressed: () => showAssignmentDialog(context, provider, request),
        icon: const Icon(Icons.person_add_alt_1, size: 17),
        label: const Text('Tugaskan teknisi'),
      ));
    }
    if (request.status == ServiceRequestStatus.requested ||
        request.status == ServiceRequestStatus.assigned ||
        request.status == ServiceRequestStatus.waitingApproval) {
      actions.add(OutlinedButton.icon(
        onPressed: () => openRequestReschedule(context, provider, request),
        icon: const Icon(Icons.edit_calendar_outlined, size: 17),
        label: const Text('Jadwal'),
      ));
    }
    if (role == SerfixRole.customer) {
      if (request.status != ServiceRequestStatus.requested &&
          request.status != ServiceRequestStatus.cancelled) {
        actions.add(OutlinedButton.icon(
          onPressed: () => showRequestTracking(context, provider, request),
          icon: const Icon(Icons.location_on_outlined, size: 17),
          label: const Text('Lacak'),
        ));
      }
      if ((request.status == ServiceRequestStatus.assigned ||
              request.status == ServiceRequestStatus.waitingApproval) &&
          !request.estimateApproved) {
        actions.add(FilledButton.tonalIcon(
          onPressed: () => runWithFeedback(
              context, () => provider.approveEstimate(request.id)),
          icon: const Icon(Icons.price_check, size: 17),
          label: const Text('Setujui estimasi'),
        ));
      }
      if (request.status == ServiceRequestStatus.requested ||
          request.status == ServiceRequestStatus.assigned ||
          request.status == ServiceRequestStatus.waitingApproval ||
          request.status == ServiceRequestStatus.inProgress) {
        actions.add(TextButton.icon(
          onPressed: () => confirmCancelRequest(context, provider, request),
          icon: const Icon(Icons.cancel_outlined, size: 17),
          label: const Text('Batalkan'),
        ));
      }
      if (request.status == ServiceRequestStatus.completed &&
          request.paymentStatus != 'paid') {
        actions.add(OutlinedButton.icon(
          onPressed: () => startPayment(context, provider, request),
          icon: const Icon(Icons.payments_outlined, size: 17),
          label: const Text('Bayar servis'),
        ));
      }
      if (request.status == ServiceRequestStatus.completed) {
        actions.add(OutlinedButton.icon(
          onPressed: () => openRequestReview(context, provider, request),
          icon: const Icon(Icons.star_outline, size: 17),
          label: const Text('Beri rating'),
        ));
        actions.add(OutlinedButton.icon(
          onPressed: () => openRequestInvoice(context, provider, request),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
          label: const Text('Invoice PDF'),
        ));
      }
    }
    if (role == SerfixRole.technician) {
      if (request.status != ServiceRequestStatus.completed &&
          request.status != ServiceRequestStatus.cancelled) {
        actions.add(OutlinedButton.icon(
          onPressed: () => updateRequestTracking(context, provider, request),
          icon: const Icon(Icons.near_me_outlined, size: 17),
          label: const Text('Update lokasi'),
        ));
      }
      if (request.status == ServiceRequestStatus.assigned &&
          request.estimateApproved) {
        actions.add(FilledButton.tonalIcon(
          onPressed: () =>
              runWithFeedback(context, () => provider.startWork(request.id)),
          icon: const Icon(Icons.play_arrow, size: 18),
          label: const Text('Mulai servis'),
        ));
      }
      actions.add(OutlinedButton.icon(
        onPressed: () => showWorkOrderDialog(context, provider, request),
        icon: const Icon(Icons.assignment_outlined, size: 17),
        label: const Text('Work order'),
      ));
      if (request.status == ServiceRequestStatus.inProgress) {
        actions.add(TextButton.icon(
          onPressed: () => confirmCompleteRequest(context, provider, request),
          icon: const Icon(Icons.task_alt, size: 17),
          label: const Text('Selesaikan servis'),
        ));
      }
    }
    return actions;
  }

  Future<void> _openChat(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    await MessageList.openChat(context, request);
  }
}
