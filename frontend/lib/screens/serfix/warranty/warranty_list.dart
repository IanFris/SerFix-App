import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../providers/serfix_provider.dart';
import '../requests/request_actions.dart';
import '../serfix_helpers.dart';
import '../widgets/serfix_common.dart';

class WarrantyList extends StatelessWidget {
  const WarrantyList({super.key, this.showHeading = true});

  final bool showHeading;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final role = provider.role;
    final warranties = provider.warranties;
    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          if (showHeading) ...[
            Text('Garansi dan klaim',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
          ],
          const Text('Riwayat masa garansi servis dan status klaim.'),
          const SizedBox(height: 14),
          if (warranties.isEmpty)
            const InfoTile(
              icon: Icons.verified_user_outlined,
              title: 'Belum ada garansi',
              subtitle: 'Garansi servis akan muncul setelah pekerjaan selesai.',
            )
          else
            ...warranties.map((warranty) {
              final claimId = warranty.claimId;
              final claimStatus = warranty.claimStatus;
              final active = warranty.isActiveOn(DateTime.now());
              String day(DateTime? date) =>
                  date == null ? '-' : formatDate(date);
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_user,
                              color: AppColors.success),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${warranty.serviceName ?? 'Layanan servis'} · ${warranty.deviceName ?? ''}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          MiniTag(
                            icon: active
                                ? Icons.check_circle_outline
                                : Icons.history,
                            text:
                                active ? 'Aktif' : (claimStatus ?? 'Berakhir'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                          'Berlaku ${day(warranty.startsAt)} sampai ${day(warranty.endsAt)}'),
                      Text(warranty.terms),
                      if (warranty.claimDescription != null) ...[
                        const SizedBox(height: 6),
                        Text('Klaim: ${warranty.claimDescription}'),
                        Text('Status klaim: ${claimStatus ?? '—'}'),
                      ],
                      if (role == SerfixRole.customer &&
                          active &&
                          claimStatus != 'pending') ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => showWarrantyClaimDialog(
                            context,
                            provider,
                            warranty.id,
                          ),
                          icon: const Icon(Icons.report_problem_outlined),
                          label: const Text('Ajukan klaim garansi'),
                        ),
                      ],
                      if ((role == SerfixRole.admin ||
                              role == SerfixRole.manager) &&
                          claimId != null &&
                          claimStatus == 'pending') ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonal(
                              onPressed: () => runWithFeedback(
                                context,
                                () => provider.decideWarrantyClaim(
                                    claimId, 'approved', ''),
                              ),
                              child: const Text('Setujui klaim'),
                            ),
                            OutlinedButton(
                              onPressed: () => runWithFeedback(
                                context,
                                () => provider.decideWarrantyClaim(claimId,
                                    'rejected', 'Klaim ditolak admin.'),
                              ),
                              child: const Text('Tolak klaim'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
