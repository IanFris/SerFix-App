import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/user.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../main_tab.dart';
import '../requests/request_card.dart';
import '../widgets/not_loaded.dart';
import '../widgets/serfix_common.dart';
import 'customer_home.dart';

/// Tab Beranda: pelanggan, tamu, dan staf melihat isi yang berbeda.
class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.user, required this.onNavigate});

  final User? user;
  final ValueChanged<MainTab> onNavigate;

  @override
  Widget build(BuildContext context) {
    final role = context.watch<SerfixProvider>().role;
    if (user?.isGuest ?? false) return const _GuestHome();
    if (role == SerfixRole.customer) {
      return CustomerHome(user: user, onNavigate: onNavigate);
    }
    return _StaffHome(user: user, role: role, onNavigate: onNavigate);
  }
}

/// Tamu: penjelasan jujur tentang cara kerja SerFix, lalu ajakan masuk.
class _GuestHome extends StatelessWidget {
  const _GuestHome();

  static const _facts = [
    (
      Icons.sell_outlined,
      'Harga awal dan jadwal kosong terlihat sebelum Anda memesan.'
    ),
    (
      Icons.handshake_outlined,
      'Biaya tambahan selalu menunggu persetujuan Anda dulu.'
    ),
    (
      Icons.chat_bubble_outline,
      'Chat dengan teknisi, lihat posisinya, dan klaim garansi lewat aplikasi '
          'ini.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.x4, AppSpacing.x6, AppSpacing.x4, AppSpacing.x12),
      children: [
        Text('Servis AC dan elektronik di rumah',
            style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.x2),
        Text(
          'Lihat harganya dulu, pilih jadwal, lalu teknisi datang ke alamat '
          'Anda.',
          style: theme.textTheme.bodyLarge
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: AppSpacing.x6),
        for (final fact in _facts)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.x4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(fact.$1, color: theme.colorScheme.primary),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                    child: Text(fact.$2, style: theme.textTheme.bodyLarge)),
              ],
            ),
          ),
        const SizedBox(height: AppSpacing.x4),
        FilledButton(
          onPressed: context.read<AuthProvider>().logout,
          child: const Text('Masuk atau daftar'),
        ),
      ],
    );
  }
}

/// Satu kalimat tentang hal yang paling perlu ditangani staf sekarang.
String staffSummary(SerfixRole role, DashboardSummary summary) {
  if (role == SerfixRole.technician) {
    if (summary.inProgress > 0) {
      return '${summary.inProgress} servis sedang Anda kerjakan.';
    }
    if (summary.assigned > 0) {
      return '${summary.assigned} tugas belum dimulai.';
    }
    return summary.waitingApproval > 0
        ? '${summary.waitingApproval} tugas menunggu persetujuan biaya.'
        : 'Belum ada tugas untuk Anda.';
  }
  if (summary.requested > 0) {
    return '${summary.requested} pesanan belum punya teknisi.';
  }
  if (summary.pendingPayments > 0) {
    return '${summary.pendingPayments} pembayaran menunggu dicek.';
  }
  if (summary.pendingWarrantyClaims > 0) {
    return '${summary.pendingWarrantyClaims} klaim garansi menunggu jawaban.';
  }
  return summary.lowStockParts > 0
      ? 'Stok ${summary.lowStockParts} sparepart menipis.'
      : 'Tidak ada yang menunggu tindakan saat ini.';
}

/// Staf: yang perlu ditangani, ringkasan angka, dan pesanan terbaru.
class _StaffHome extends StatelessWidget {
  const _StaffHome({
    required this.user,
    required this.role,
    required this.onNavigate,
  });

  final User? user;
  final SerfixRole role;
  final ValueChanged<MainTab> onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final recent = provider.requests.take(3).toList();
    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4, AppSpacing.x4, AppSpacing.x4, AppSpacing.x12),
        children: [
          Text(greetingFor(user), style: theme.textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.x1),
          // Sebelum data pertama datang, angka nol belum berarti apa-apa.
          if (!provider.hasLoaded) ...[
            const SizedBox(height: AppSpacing.x5),
            const NotLoadedYet(what: 'Data pekerjaan'),
          ] else ...[
            Text(
              staffSummary(role, provider.summary),
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.x5),
            _SummaryGrid(summary: provider.summary, role: role),
            const SizedBox(height: AppSpacing.x8),
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Pesanan terbaru')),
                TextButton(
                  onPressed: () => onNavigate(MainTab.orders),
                  child: const Text('Lihat semua'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.x2),
            if (recent.isEmpty)
              Text(
                role == SerfixRole.technician
                    ? 'Tugas dari admin akan muncul di sini.'
                    : 'Pesanan dari pelanggan akan muncul di sini.',
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final request in recent)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.x3),
                  child: RequestCard(request: request),
                ),
          ],
        ],
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary, required this.role});

  final DashboardSummary summary;
  final SerfixRole role;

  @override
  Widget build(BuildContext context) {
    // Teknisi hanya menerima pesanan yang sudah ditugaskan kepadanya, jadi
    // angka "menunggu konfirmasi" baginya selalu nol dan tidak ditampilkan.
    // "Belum dimulai" mencakup semua pesanan yang sudah punya teknisi:
    // menunggu persetujuan biaya, menunggu jadwal, maupun dalam perjalanan.
    final technician = role == SerfixRole.technician;
    final notStarted = (
      'Belum dimulai',
      '${summary.assigned}',
      Icons.event_available_outlined
    );
    final items = <(String, String, IconData)>[
      if (!technician)
        (
          OrderStatusLabels.awaiting,
          '${summary.requested}',
          Icons.hourglass_top_rounded
        ),
      notStarted,
      if (technician)
        (
          'Menunggu persetujuan biaya',
          '${summary.waitingApproval}',
          Icons.request_quote_outlined
        ),
      (
        OrderStatusLabels.working,
        '${summary.inProgress}',
        Icons.handyman_outlined
      ),
      (
        OrderStatusLabels.completed,
        '${summary.completed}',
        Icons.task_alt_rounded
      ),
    ];
    if (role == SerfixRole.admin || role == SerfixRole.manager) {
      items
        ..add((
          'Teknisi aktif',
          '${summary.technicians}',
          Icons.engineering_outlined
        ))
        ..add((
          'Stok menipis',
          '${summary.lowStockParts}',
          Icons.inventory_2_outlined
        ))
        ..add((
          'Pembayaran perlu dicek',
          '${summary.pendingPayments}',
          Icons.payments_outlined
        ))
        ..add((
          'Klaim perlu dijawab',
          '${summary.pendingWarrantyClaims}',
          Icons.verified_user_outlined
        ));
    }
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.x2,
      crossAxisSpacing: AppSpacing.x2,
      childAspectRatio: 2.1,
      children: items
          .map((item) => _SummaryCard(
                title: item.$1,
                value: item.$2,
                icon: item.$3,
              ))
          .toList(),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x3,
            vertical: AppSpacing.x2,
          ),
          child: Row(
            children: [
              Icon(icon,
                  size: 20, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: AppSpacing.x2),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(value,
                        style: AppTypography.figures(
                            Theme.of(context).textTheme.titleMedium)),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
