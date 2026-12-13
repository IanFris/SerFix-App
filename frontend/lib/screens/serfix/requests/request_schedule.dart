import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import '../status_labels.dart';
import '../widgets/text_prompt_dialog.dart';

/// Lembar ubah jadwal: jadwal sekarang, usulan yang masuk, dan tombol untuk
/// mengusulkan waktu lain.
Future<void> openRequestReschedule(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RescheduleSheet(request: request),
    );

class _RescheduleSheet extends StatefulWidget {
  const _RescheduleSheet({required this.request});

  final SerfixRequest request;

  @override
  State<_RescheduleSheet> createState() => _RescheduleSheetState();
}

class _RescheduleSheetState extends State<_RescheduleSheet> {
  late final SerfixProvider _provider = context.read<SerfixProvider>();
  late Future<List<RescheduleProposal>> _proposals = _fetch();

  int get _requestId => widget.request.id;

  Future<List<RescheduleProposal>> _fetch() =>
      _provider.getReschedules(_requestId);

  // Blok, bukan panah: setState menolak closure yang mengembalikan Future.
  void _reload() => setState(() {
        _proposals = _fetch();
      });

  /// Pihak yang harus setuju sebelum jadwal berubah, mengikuti aturan server.
  String get _approver => switch (_provider.role) {
        SerfixRole.customer =>
          widget.request.technicianId == null ? 'admin' : 'teknisi atau admin',
        SerfixRole.technician => 'pelanggan atau admin',
        _ => 'pelanggan',
      };

  bool _canRespond(RescheduleProposal proposal, int? userId) =>
      proposal.isPending &&
      proposal.id > 0 &&
      userId != null &&
      proposal.proposedBy != userId &&
      // Teknisi hanya boleh menjawab usulan pelanggan.
      (_provider.role != SerfixRole.technician ||
          proposal.proposedBy == widget.request.customerId);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final userId = context.read<AuthProvider>().currentUser?.id;
    final current = provider.requests
            .where((request) => request.id == _requestId)
            .firstOrNull ??
        widget.request;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ubah jadwal', style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.x1),
            Text(
              'Sekarang: ${friendlySchedule(current.scheduledAt)}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.x4),
            Flexible(
              child: FutureBuilder<List<RescheduleProposal>>(
                future: _proposals,
                builder: (_, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(AppSpacing.x5),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(friendlyError(snapshot.error!)),
                        TextButton(
                          onPressed: _reload,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    );
                  }
                  final items = snapshot.data ?? [];
                  if (items.isEmpty) {
                    return const Text('Belum ada yang mengusulkan waktu lain.');
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (_, index) => _proposalTile(items[index],
                        _canRespond(items[index], userId), userId),
                  );
                },
              ),
            ),
            // Manajer hanya menjawab usulan; server menolak usulan darinya.
            if (provider.role != SerfixRole.manager) ...[
              const SizedBox(height: AppSpacing.x4),
              // Bukan tombol utama: usulan yang menunggu jawaban di atasnya
              // sudah punya tombol "Setujui".
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => _propose(current),
                  child: const Text('Usulkan waktu lain'),
                ),
              ),
              const SizedBox(height: AppSpacing.x2),
              Text(
                'Jadwal berubah setelah $_approver setuju.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _proposalTile(
    RescheduleProposal proposal,
    bool canRespond,
    int? userId,
  ) {
    final proposer = proposal.proposedBy == userId
        ? 'Usulan Anda'
        : 'Usulan ${proposal.proposerName ?? 'pihak lain'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.schedule_outlined),
          title: Text(_proposedTime(proposal)),
          subtitle: Text(
            [
              joinFacts([proposer, rescheduleStatusLabel(proposal.status)]),
              if (proposal.reason.isNotEmpty) 'Alasan: ${proposal.reason}',
            ].join('\n'),
          ),
        ),
        if (canRespond)
          Wrap(
            spacing: AppSpacing.x2,
            children: [
              FilledButton.tonal(
                onPressed: () => _respond(proposal, approve: true),
                child: const Text('Setujui'),
              ),
              TextButton(
                onPressed: () => _respond(proposal, approve: false),
                child: const Text('Tolak'),
              ),
            ],
          ),
      ],
    );
  }

  String _proposedTime(RescheduleProposal proposal) {
    final at = proposal.proposedAt;
    return at == null ? proposal.rawProposedAt : friendlySchedule(at.toLocal());
  }

  Future<void> _respond(
    RescheduleProposal proposal, {
    required bool approve,
  }) async {
    await runWithFeedback(
      context,
      () async {
        await _provider.respondReschedule(
          requestId: _requestId,
          proposalId: proposal.id,
          decision: approve ? 'approved' : 'rejected',
        );
        if (approve) await _provider.refresh();
      },
      success: approve
          ? 'Jadwal diganti ke ${_proposedTime(proposal)}.'
          : 'Usulan ditolak. Jadwal lama tetap berlaku.',
    );
    if (mounted) _reload();
  }

  Future<void> _propose(SerfixRequest current) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final suggested = current.scheduledAt.isAfter(now)
        ? current.scheduledAt
        : now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(suggested.year, suggested.month, suggested.day),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Tanggal baru',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(suggested),
      helpText: 'Jam baru',
    );
    if (time == null || !mounted) return;
    final proposed =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!proposed.isAfter(DateTime.now())) {
      showSerfixMessage(
          context, 'Waktu itu sudah lewat. Pilih waktu yang akan datang.',
          error: true);
      return;
    }
    final reason = await showTextPrompt(
      context,
      title: 'Usulkan ${friendlySchedule(proposed)}?',
      label: 'Alasan (opsional)',
      hint: 'Contoh: siang itu tidak ada orang di rumah',
      submitLabel: 'Kirim usulan',
      optional: true,
    );
    if (reason == null || !mounted) return;
    await runWithFeedback(
      context,
      () => _provider.proposeReschedule(
        requestId: _requestId,
        scheduledAt: proposed,
        reason: reason,
      ),
      success: 'Usulan terkirim. Jadwal berubah setelah $_approver setuju.',
    );
    if (mounted) _reload();
  }
}
