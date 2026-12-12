import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../models/user.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/serfix_provider.dart';
import '../main_tab.dart';
import '../requests/request_card.dart';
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
    return _StaffHome(role: role, onNavigate: onNavigate);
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
      'Lacak teknisi, chat, dan klaim garansi dari satu tempat.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.x4, AppSpacing.x6, AppSpacing.x4, AppSpacing.x12),
      children: [
        Text('Selamat datang di SerFix', style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.x2),
        Text(
          'Teknisi langganan untuk AC dan elektronik di rumah Anda.',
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

/// Staf: ringkasan angka operasional dan pengajuan terbaru.
class _StaffHome extends StatelessWidget {
  const _StaffHome({required this.role, required this.onNavigate});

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
          Text('Halo, ${role.label}', style: theme.textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.x1),
          Text(
            _subtitle(role),
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.x5),
          _SummaryGrid(summary: provider.summary, role: role),
          const SizedBox(height: AppSpacing.x8),
          Row(
            children: [
              const Expanded(child: SectionHeading(title: 'Pengajuan terbaru')),
              TextButton(
                onPressed: () => onNavigate(MainTab.orders),
                child: const Text('Lihat semua'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.x2),
          if (recent.isEmpty)
            Text('Belum ada pengajuan servis.',
                style: theme.textTheme.bodyMedium)
          else
            for (final request in recent)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.x3),
                child: RequestCard(request: request),
              ),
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
    final items = <(String, String, IconData)>[
      (
        'Menunggu Konfirmasi',
        '${summary.requested}',
        Icons.hourglass_top_rounded
      ),
      (
        'Teknisi Ditugaskan',
        '${summary.assigned}',
        Icons.event_available_outlined
      ),
      ('Sedang Dikerjakan', '${summary.inProgress}', Icons.handyman_outlined),
      ('Selesai', '${summary.completed}', Icons.task_alt_rounded),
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
          'Bayar tertunda',
          '${summary.pendingPayments}',
          Icons.payments_outlined
        ))
        ..add((
          'Klaim garansi',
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
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(title, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

String _subtitle(SerfixRole role) => switch (role) {
      SerfixRole.customer => 'Pantau layanan rumah dalam satu aplikasi.',
      SerfixRole.technician => 'Lihat tugas, jadwal, dan detail work order.',
      SerfixRole.admin => 'Kelola jadwal, teknisi, sparepart, dan pembayaran.',
      SerfixRole.manager => 'Pantau operasional, biaya, dan klaim garansi.',
    };
