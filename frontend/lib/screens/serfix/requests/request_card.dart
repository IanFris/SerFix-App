import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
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
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final role = provider.role;
    final status = orderStatusOf(request, viewer: role);
    final toneColor = orderToneColor(status.tone, theme.brightness);
    final findings = _findings(request);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Ikon polos (tanpa kotak berwarna) agar tetap tenang di
                // mode terang maupun gelap.
                Icon(
                  categoryIcon(request.service),
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(request.service, style: theme.textTheme.titleSmall),
                      Text(request.device, style: theme.textTheme.bodySmall),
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
                color: toneColor.withValues(
                    alpha: status.needsAction ? 0.10 : 0.05),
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
                    color: toneColor,
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  Expanded(
                    child: Text(
                      status.description,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.onSurface),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: AppSpacing.x6),
            DetailRow(
              icon: Icons.schedule_outlined,
              text: friendlySchedule(request.scheduledAt),
            ),
            const SizedBox(height: AppSpacing.x2),
            _PersonRow(request: request, role: role),
            DetailRow(
              icon: Icons.location_on_outlined,
              text: joinFacts([request.area, request.address]),
            ),
            const SizedBox(height: AppSpacing.x2),
            Text(
              'Keluhan: ${request.issue}',
              maxLines: detailed ? 4 : 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            // Pesanan batal tidak ditagih; menampilkan perkiraan biayanya
            // hanya membuat orang mengira masih harus membayar.
            if (request.status != ServiceRequestStatus.cancelled) ...[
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
                      _costText(request),
                      style: AppTypography.figures(theme.textTheme.labelLarge),
                    ),
                  ),
                  if (request.paymentStatus == 'paid')
                    const MiniTag(icon: Icons.check_circle, text: 'Lunas'),
                ],
              ),
            ],
            if (findings.isNotEmpty) ...[
              const Divider(height: AppSpacing.x6),
              for (final finding in findings)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.x1),
                  child: Text(finding, style: theme.textTheme.bodyMedium),
                ),
            ],
            const SizedBox(height: AppSpacing.x3),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.x2),
            Wrap(
              spacing: AppSpacing.x2,
              runSpacing: AppSpacing.x2,
              children: _actions(context, provider, role),
            ),
          ],
        ),
      ),
    );
  }

  /// Langkah berikutnya lebih dulu, baru aksi pendukung. Yang tampil hanya
  /// aksi yang memang diterima server untuk status dan peran ini.
  List<Widget> _actions(
    BuildContext context,
    SerfixProvider provider,
    SerfixRole role,
  ) {
    final customer = role == SerfixRole.customer;
    final technician = role == SerfixRole.technician;
    final status = request.status;
    final beforeWork = status == ServiceRequestStatus.requested ||
        status == ServiceRequestStatus.assigned ||
        status == ServiceRequestStatus.waitingApproval;
    final working = status == ServiceRequestStatus.inProgress;
    final completed = status == ServiceRequestStatus.completed;
    final open = beforeWork || working;
    final amount = request.finalAmount ?? request.estimate;
    final rupiah = amount > 0 ? ' ${formatRupiah(amount)}' : '';

    Widget primary(IconData icon, String label, VoidCallback onPressed) =>
        FilledButton.tonalIcon(
          onPressed: onPressed,
          icon: Icon(icon, size: 17),
          label: Text(label),
        );
    Widget secondary(IconData icon, String label, VoidCallback onPressed) =>
        OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 17),
          label: Text(label),
        );

    return [
      if (customer && request.awaitsApproval)
        primary(Icons.price_check, 'Setujui$rupiah',
            () => approveEstimate(context, provider, request)),
      if (customer && request.awaitsPayment)
        primary(Icons.payments_outlined, 'Bayar$rupiah',
            () => startPayment(context, provider, request)),
      if (role == SerfixRole.admin && status == ServiceRequestStatus.requested)
        primary(Icons.person_add_alt_1, 'Tugaskan teknisi',
            () => showAssignmentDialog(context, provider, request)),
      if (technician &&
          status == ServiceRequestStatus.assigned &&
          request.estimateApproved)
        primary(Icons.play_arrow, 'Mulai servis',
            () => startWork(context, provider, request)),
      if (technician && working && request.hasWorkNotes)
        primary(Icons.task_alt, 'Tandai selesai',
            () => confirmCompleteRequest(context, provider, request)),
      if (technician && working && !request.hasWorkNotes)
        primary(Icons.assignment_outlined, 'Catat pekerjaan',
            () => showWorkOrderDialog(context, provider, request)),
      if (technician && beforeWork)
        secondary(Icons.near_me_outlined, 'Kabari pelanggan',
            () => updateRequestTracking(context, provider, request)),
      if (technician && open && (!working || request.hasWorkNotes))
        secondary(Icons.assignment_outlined, 'Catat pekerjaan',
            () => showWorkOrderDialog(context, provider, request)),
      if (customer && open && request.technicianId != null)
        secondary(Icons.location_on_outlined, 'Lacak teknisi',
            () => showRequestTracking(context, provider, request)),
      if (customer && completed) ...[
        secondary(
            Icons.star_outline,
            request.reviewRating == null ? 'Beri ulasan' : 'Ubah ulasan',
            () => openRequestReview(context, provider, request)),
        secondary(Icons.picture_as_pdf_outlined, 'Nota PDF',
            () => openRequestInvoice(context, provider, request)),
      ],
      secondary(Icons.chat_outlined, 'Chat',
          () => MessageList.openChat(context, request)),
      secondary(Icons.timeline_outlined, 'Rincian',
          () => openRequestTimeline(context, provider, request)),
      secondary(Icons.photo_camera_outlined, 'Foto & bukti',
          () => openRequestAttachments(context, provider, request)),
      if (beforeWork)
        secondary(Icons.edit_calendar_outlined, 'Ubah jadwal',
            () => openRequestReschedule(context, provider, request)),
      if (customer && open)
        TextButton.icon(
          onPressed: () => confirmCancelRequest(context, provider, request),
          icon: const Icon(Icons.cancel_outlined, size: 17),
          label: const Text('Batalkan'),
        ),
    ];
  }
}

/// Biaya sesuai tahapnya: perkiraan, sudah disetujui, atau total akhir.
String _costText(SerfixRequest request) {
  final total = request.finalAmount;
  if (total != null) return 'Total ${formatRupiah(total)}';
  final estimate = formatRupiah(request.estimate);
  return request.estimateApproved
      ? 'Biaya disetujui $estimate'
      : 'Perkiraan biaya $estimate';
}

/// Catatan teknisi yang berguna bagi pelanggan, satu hal per baris.
List<String> _findings(SerfixRequest request) {
  final diagnosis = request.diagnosis?.trim() ?? '';
  final work = request.workDescription?.trim() ?? '';
  final warrantyEnds = request.warrantyEndsAt;
  final parts =
      request.parts.map((part) => '${part.name} ×${part.quantity}').join(', ');
  return [
    if (diagnosis.isNotEmpty) 'Hasil pemeriksaan: $diagnosis',
    if (work.isNotEmpty) 'Yang dikerjakan: $work',
    if (parts.isNotEmpty) 'Sparepart: $parts',
    if (warrantyEnds != null) 'Garansi sampai ${formatDate(warrantyEnds)}',
  ];
}

/// Lawan bicara pembaca: teknisi untuk pelanggan, pelanggan untuk staf.
class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.request, required this.role});

  final SerfixRequest request;
  final SerfixRole role;

  @override
  Widget build(BuildContext context) {
    final technicianId = request.technicianId;
    final technicianName = request.technicianName;
    // Pesanan batal tanpa teknisi tidak perlu keterangan teknisi.
    if (role == SerfixRole.customer &&
        technicianId == null &&
        request.status == ServiceRequestStatus.cancelled) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x2),
      child: role != SerfixRole.customer
          ? DetailRow(
              icon: Icons.person_outline,
              text: joinFacts([
                'Pelanggan: ${request.customerName}',
                if (role != SerfixRole.technician && technicianName != null)
                  'Teknisi: $technicianName',
              ]),
            )
          : technicianId == null
              ? const DetailRow(
                  icon: Icons.engineering_outlined,
                  text: 'Teknisi belum ditentukan',
                )
              : _technicianLink(context, technicianId, technicianName),
    );
  }

  Widget _technicianLink(BuildContext context, int id, String? name) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      onTap: () => showTechnicianProfile(
        context,
        technicianId: id,
        name: name ?? 'Teknisi',
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.tapTarget),
        child: Row(
          children: [
            Expanded(
              child: DetailRow(
                icon: Icons.engineering_outlined,
                text: name == null ? 'Teknisi' : 'Teknisi: $name',
              ),
            ),
            Text(
              'Lihat profil',
              style: theme.textTheme.labelLarge
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
            Icon(Icons.chevron_right_rounded, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }
}
