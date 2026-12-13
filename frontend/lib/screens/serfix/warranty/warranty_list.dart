import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/serfix_components.dart';
import '../requests/request_actions.dart';
import '../serfix_helpers.dart';
import '../status_labels.dart';
import '../widgets/not_loaded.dart';
import '../widgets/serfix_common.dart';
import '../widgets/text_prompt_dialog.dart';

class WarrantyList extends StatelessWidget {
  const WarrantyList({super.key, this.showHeading = true});

  final bool showHeading;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final isCustomer = provider.role == SerfixRole.customer;
    final warranties = isCustomer
        ? provider.warranties
        // Staf perlu melihat klaim yang belum dijawab lebih dulu.
        : [
            ...provider.warranties.where(_isClaimPending),
            ...provider.warranties.where((item) => !_isClaimPending(item)),
          ];
    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          if (showHeading) ...[
            Text('Garansi', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
          ],
          if (!provider.hasSynced)
            NotLoadedYet(what: 'Garansi', withRetry: !showHeading)
          else if (warranties.isEmpty)
            SerfixEmptyState(
              title: 'Belum ada garansi',
              message: isCustomer
                  ? 'Setelah servis bergaransi selesai, masa berlakunya '
                      'tampil di sini.'
                  : 'Garansi tercatat sendiri saat servis bergaransi ditandai '
                      'selesai.',
            )
          else ...[
            Text(isCustomer
                ? 'Masalah yang sama muncul lagi? Ajukan klaim selama '
                    'garansinya masih berlaku.'
                : 'Klaim yang belum dijawab tampil paling atas.'),
            const SizedBox(height: 14),
            for (final warranty in warranties)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.x3),
                child: _WarrantyCard(warranty: warranty, provider: provider),
              ),
          ],
        ],
      ),
    );
  }
}

bool _isClaimPending(Warranty warranty) =>
    warranty.claimId != null && warranty.claimStatus == 'pending';

class _WarrantyCard extends StatelessWidget {
  const _WarrantyCard({required this.warranty, required this.provider});

  final Warranty warranty;
  final SerfixProvider provider;

  Future<void> _approve(BuildContext context, int claimId) => runWithFeedback(
        context,
        () => provider.decideWarrantyClaim(claimId, 'approved', ''),
        success: 'Klaim disetujui dan pelanggan sudah dikabari. Atur '
            'perbaikannya lewat chat pesanan #${warranty.requestId}.',
      );

  Future<void> _reject(BuildContext context, int claimId) async {
    final reason = await showTextPrompt(
      context,
      title: 'Tolak klaim ini?',
      message: 'Alasan ini ikut dikirim ke pelanggan.',
      label: 'Alasan menolak',
      hint: 'Contoh: kerusakannya di bagian yang tidak kami servis',
      submitLabel: 'Tolak klaim',
    );
    if (reason == null || !context.mounted) return;
    await runWithFeedback(
      context,
      () => provider.decideWarrantyClaim(claimId, 'rejected', reason),
      success: 'Klaim ditolak. Alasannya sudah dikirim ke pelanggan.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final role = provider.role;
    final claimId = warranty.claimId;
    final claimStatus = warranty.claimStatus;
    final claim = warranty.claimDescription;
    final startsAt = warranty.startsAt;
    final endsAt = warranty.endsAt;
    final active = warranty.isActiveOn(DateTime.now());
    final pending = _isClaimPending(warranty);
    // Status di server tetap "active" walau tanggalnya sudah lewat.
    final status = active || warranty.status != 'active'
        ? warrantyStatusLabel(warranty.status)
        : warrantyStatusLabel('expired');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  color: active
                      ? AppColors.successOn(theme.brightness)
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    joinFacts([
                      warranty.serviceName ?? 'Servis',
                      warranty.deviceName,
                    ]),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                MiniTag(
                  icon: active ? Icons.check_circle_outline : Icons.history,
                  text: status,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(switch ((startsAt, endsAt)) {
              (_, null) => 'Masa berlakunya belum tercatat.',
              (null, final end?) => 'Berlaku sampai ${formatDate(end)}.',
              (final start?, final end?) =>
                'Berlaku ${formatDate(start)} sampai ${formatDate(end)}.',
            }),
            if (warranty.terms.isNotEmpty) Text(warranty.terms),
            Text('Pesanan #${warranty.requestId}',
                style: theme.textTheme.bodySmall),
            if (claim != null) ...[
              const SizedBox(height: 8),
              Text('Klaim: $claim'),
              Text('Status klaim: ${warrantyClaimLabel(claimStatus ?? '')}'),
            ],
            if (role == SerfixRole.customer && active && !pending) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () =>
                    showWarrantyClaimDialog(context, provider, warranty.id),
                child: const Text('Klaim garansi'),
              ),
            ],
            if ((role == SerfixRole.admin || role == SerfixRole.manager) &&
                claimId != null &&
                pending) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: () => _approve(context, claimId),
                    child: const Text('Setujui klaim'),
                  ),
                  OutlinedButton(
                    onPressed: () => _reject(context, claimId),
                    child: const Text('Tolak klaim'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
