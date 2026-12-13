import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import '../status_labels.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/not_loaded.dart';
import '../widgets/serfix_common.dart';
import 'admin_actions.dart';

class TechnicianReportList extends StatelessWidget {
  const TechnicianReportList({super.key, required this.report});

  final List<TechnicianPerformance> report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(title: 'Hasil kerja teknisi'),
            const SizedBox(height: AppSpacing.x1),
            if (!provider.hasLoaded)
              Text(notLoadedText(provider))
            else if (report.isEmpty)
              const Text('Belum ada teknisi.')
            else ...[
              Text(
                'Rupiahnya adalah total biaya servis yang mereka selesaikan.',
                style: theme.textTheme.bodySmall,
              ),
              for (final item in report)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.engineering_outlined),
                  title: Text(item.name),
                  subtitle: Text(item.completedJobs == 0
                      ? 'Belum ada servis selesai'
                      : joinFacts([
                          '${item.completedJobs} servis selesai',
                          item.averageRating > 0
                              ? 'bintang ${formatRating(item.averageRating)}'
                              : 'belum ada ulasan',
                        ])),
                  trailing: Text(
                    formatRupiah(item.revenue),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class PaymentList extends StatelessWidget {
  const PaymentList(
      {super.key, required this.payments, required this.canVerify});

  final List<Payment> payments;
  final bool canVerify;

  Future<void> _accept(BuildContext context, Payment payment) =>
      runWithFeedback(
        context,
        () => context.read<SerfixProvider>().verifyPayment(payment.id, 'paid'),
        success: 'Pembayaran ${payment.customerName} ditandai lunas.',
      );

  Future<void> _reject(BuildContext context, Payment payment) async {
    final provider = context.read<SerfixProvider>();
    final confirmed = await confirmAction(
      context,
      title: 'Uangnya tidak masuk?',
      message: 'Pembayaran ${payment.customerName} sebesar '
          '${formatRupiah(payment.amount)} ditolak. Pelanggan dikabari dan '
          'bisa membayar lagi.',
      confirmLabel: 'Tolak pembayaran',
    );
    if (!confirmed || !context.mounted) return;
    await runWithFeedback(
      context,
      () => provider.verifyPayment(payment.id, 'rejected'),
      success: 'Pembayaran ditolak. ${payment.customerName} sudah dikabari.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final pending = payments.where((payment) => payment.isPending).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(title: 'Pembayaran yang perlu dicek'),
            const SizedBox(height: AppSpacing.x1),
            if (!provider.hasSynced)
              Text(notLoadedText(provider))
            else if (pending.isEmpty)
              const Text('Tidak ada. Semua pembayaran sudah dicek.')
            else ...[
              Text(
                'Tandai lunas hanya kalau uangnya benar-benar sudah masuk.',
                style: theme.textTheme.bodySmall,
              ),
              for (final payment in pending) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${payment.customerName}, '
                      '${formatRupiah(payment.amount)}'),
                  subtitle: Text(joinFacts([
                    paymentMethodLabel(payment.method),
                    if (payment.requestId != null)
                      'Pesanan #${payment.requestId}',
                    if (payment.reference?.isNotEmpty == true)
                      'Ref. ${payment.reference}',
                  ])),
                ),
                if (canVerify)
                  Wrap(
                    spacing: AppSpacing.x2,
                    children: [
                      FilledButton(
                        onPressed: () => _accept(context, payment),
                        child: const Text('Tandai lunas'),
                      ),
                      OutlinedButton(
                        onPressed: () => _reject(context, payment),
                        child: const Text('Tolak'),
                      ),
                    ],
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class InventoryList extends StatelessWidget {
  const InventoryList({super.key, required this.parts, this.canEdit = false});

  final List<SerfixPart> parts;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Stok sparepart')),
                if (canEdit && provider.hasSynced) ...[
                  IconButton(
                    tooltip: 'Catatan keluar masuk stok',
                    onPressed: () => openStockTransactions(context),
                    icon: const Icon(Icons.receipt_long_outlined),
                  ),
                  IconButton(
                    tooltip: 'Tambah sparepart',
                    onPressed: () => showPartEditor(context),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ],
            ),
            if (!provider.hasSynced)
              Text(notLoadedText(provider))
            else if (parts.isEmpty)
              Text(canEdit
                  ? 'Belum ada sparepart. Tambahkan lewat tombol + di atas '
                      'supaya teknisi bisa mencatat pemakaiannya.'
                  : 'Belum ada sparepart. Admin yang menambahkannya.')
            else
              for (final part in parts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.build_outlined),
                  title: Text(part.name),
                  subtitle:
                      Text(joinFacts([part.sku, formatRupiah(part.unitPrice)])),
                  trailing: Text(
                    _stockText(part),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: part.stock <= part.minimumStock
                          ? AppColors.warningOn(theme.brightness)
                          : null,
                    ),
                  ),
                  onTap: canEdit
                      ? () => showPartEditor(context, part: part)
                      : null,
                ),
          ],
        ),
      ),
    );
  }

  /// Stok menipis dibedakan lewat kata juga, tidak hanya warna.
  static String _stockText(SerfixPart part) {
    if (part.stock <= 0) return 'Habis';
    return part.stock <= part.minimumStock
        ? 'Tinggal ${part.stock}'
        : '${part.stock} unit';
  }
}

class StaffList extends StatelessWidget {
  const StaffList({super.key, required this.staff, required this.categories});

  final List<StaffMember> staff;
  final List<ServiceCategory> categories;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Akun staf')),
                if (provider.hasSynced)
                  IconButton(
                    tooltip: 'Buat akun staf',
                    onPressed: () => showCreateStaffDialog(context, categories),
                    icon: const Icon(Icons.person_add_alt_1),
                  ),
              ],
            ),
            if (!provider.hasSynced) Text(notLoadedText(provider)),
            for (final member in staff) _tile(context, member),
            const SizedBox(height: AppSpacing.x1),
            Text(
              'Akun teknisi, admin, dan manajer dibuat di sini. Pelanggan '
              'mendaftar sendiri dari aplikasi.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, StaffMember member) {
    final role = _roleOf(member.role);
    final isTechnician = member.isTechnician;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(roleIcon(role)),
      title: Text(member.name),
      subtitle: Text(joinFacts([
        role.label,
        isTechnician ? member.serviceArea ?? member.email : member.email,
        if (isTechnician && !member.isAvailable) 'Sedang tidak menerima tugas',
      ])),
      trailing: isTechnician
          ? IconButton(
              tooltip: 'Ubah data ${member.name}',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () =>
                  showTechnicianEditor(context, member, categories),
            )
          : null,
    );
  }
}

SerfixRole _roleOf(String role) => switch (role) {
      'technician' => SerfixRole.technician,
      'admin' => SerfixRole.admin,
      _ => SerfixRole.manager,
    };
