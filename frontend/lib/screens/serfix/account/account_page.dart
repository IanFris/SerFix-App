import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../models/user.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/serfix_components.dart';
import '../../settings/settings_screen.dart';
import '../admin/admin_lists.dart';
import '../admin/area_management_list.dart';
import '../customer_features_pages.dart';
import '../serfix_helpers.dart';
import '../staff_operations_pages.dart';
import 'asset_list.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.user});

  final User? user;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final role = provider.role;
    final isGuest = user?.isGuest == true;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.x4),
      children: [
        if (isGuest)
          const _GuestCard()
        else
          _ProfileCard(
            name: user?.name ?? '',
            email: user?.email ?? '',
            role: role,
          ),
        if (role == SerfixRole.technician) ...[
          const SizedBox(height: AppSpacing.x3),
          const _MenuCard(items: [
            _MenuItem(
              icon: Icons.work_history_outlined,
              title: 'Absen, shift, dan rute',
              subtitle: 'Absen masuk dan pulang, lihat shift, dan urutan '
                  'kunjungan',
              page: TechnicianOperationsPage.new,
            ),
          ]),
          const SizedBox(height: AppSpacing.x3),
          InventoryList(parts: provider.parts),
        ],
        if (role == SerfixRole.customer && !isGuest) ...[
          const SizedBox(height: AppSpacing.x4),
          const _MenuCard(items: [
            _MenuItem(
              icon: Icons.location_on_outlined,
              title: 'Alamat tersimpan',
              subtitle: 'Tinggal pilih saat memesan servis',
              page: CustomerAddressesPage.new,
            ),
            _MenuItem(
              icon: Icons.confirmation_number_outlined,
              title: 'Voucher dan poin',
              subtitle: 'Tukar poin jadi potongan harga, atau ajak teman',
              page: CustomerRewardsPage.new,
            ),
            _MenuItem(
              icon: Icons.event_repeat_outlined,
              title: 'Jadwal perawatan rutin',
              subtitle: 'Catat kapan perangkat perlu dirawat lagi',
              page: CustomerSubscriptionsPage.new,
            ),
          ]),
          const SizedBox(height: AppSpacing.x4),
          AssetList(assets: provider.assets, categories: provider.categories),
        ],
        if (role == SerfixRole.admin || role == SerfixRole.manager) ...[
          const SizedBox(height: AppSpacing.x4),
          PaymentList(payments: provider.payments, canVerify: true),
          const SizedBox(height: AppSpacing.x4),
          _MenuCard(items: [
            const _MenuItem(
              icon: Icons.event_busy_outlined,
              title: 'Pembatalan pesanan',
              subtitle: 'Jawab permintaan batal dan catat dana yang '
                  'dikembalikan',
              page: AdminCancellationsRefundsPage.new,
            ),
            const _MenuItem(
              icon: Icons.groups_outlined,
              title: 'Absen, shift, dan rute teknisi',
              subtitle: 'Lihat siapa yang sudah masuk dan atur jadwalnya',
              page: AdminWorkforcePage.new,
            ),
            const _MenuItem(
              icon: Icons.confirmation_number_outlined,
              title: 'Voucher',
              subtitle: 'Buat kode potongan harga untuk pelanggan',
              page: AdminVouchersPage.new,
            ),
            if (role == SerfixRole.admin)
              const _MenuItem(
                icon: Icons.handyman_outlined,
                title: 'Daftar layanan',
                subtitle: 'Harga dasar, lama pengerjaan, dan garansinya',
                page: AdminCatalogPage.new,
              ),
            if (role == SerfixRole.admin)
              const _MenuItem(
                icon: Icons.assessment_outlined,
                title: 'Laporan dan cadangan',
                subtitle: 'Unduh pesanan bulan ini, cadangkan susunan tabel',
                page: AdminAuditReportsPage.new,
              )
            else
              const _MenuItem(
                icon: Icons.assessment_outlined,
                title: 'Laporan pesanan',
                subtitle: 'Unduh pesanan bulan ini sebagai file CSV',
                page: AdminAuditReportsPage.new,
              ),
          ]),
          const SizedBox(height: AppSpacing.x4),
          TechnicianReportList(report: provider.technicianReport),
          const SizedBox(height: AppSpacing.x4),
          InventoryList(
            parts: provider.parts,
            canEdit: role == SerfixRole.admin,
          ),
          if (role == SerfixRole.admin) ...[
            const SizedBox(height: AppSpacing.x4),
            const AreaManagementList(),
            const SizedBox(height: AppSpacing.x4),
            StaffList(staff: provider.staff, categories: provider.categories),
          ],
        ],
        const SizedBox(height: AppSpacing.x6),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
          ),
          icon: const Icon(Icons.settings_outlined),
          label: const Text('Pengaturan'),
        ),
        // Tamu tidak punya sesi untuk dikeluarkan.
        if (!isGuest)
          TextButton.icon(
            onPressed: () => confirmLogout(context),
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error),
            icon: const Icon(Icons.logout),
            label: const Text('Keluar'),
          ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.email,
    required this.role,
  });

  final String name;
  final String email;
  final SerfixRole role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Row(
          children: [
            SerfixAvatar(name: name),
            const SizedBox(width: AppSpacing.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.x1),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            // Peran hanya relevan untuk staf; pelanggan tidak perlu label.
            if (role != SerfixRole.customer)
              SerfixStatusBadge(
                label: role.label,
                color: theme.colorScheme.primary,
                icon: roleIcon(role),
              ),
          ],
        ),
      ),
    );
  }
}

class _GuestCard extends StatelessWidget {
  const _GuestCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Anda belum masuk', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.x1),
            Text(
              'Dengan akun, Anda bisa memesan servis, menyimpan perangkat, dan '
              'melihat garansinya.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.x4),
            SerfixPrimaryButton(
              label: 'Masuk atau daftar',
              onPressed: context.read<AuthProvider>().logout,
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuItem {
  const _MenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.page,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() page;
}

/// Tautan ke halaman lain, dikelompokkan dalam satu kartu.
class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.items});

  final List<_MenuItem> items;

  @override
  Widget build(BuildContext context) => Card(
        child: Column(
          children: [
            for (final (index, item) in items.indexed) ...[
              if (index > 0) const Divider(height: 1),
              ListTile(
                leading: Icon(item.icon),
                title: Text(item.title),
                subtitle: Text(item.subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => item.page()),
                ),
              ),
            ],
          ],
        ),
      );
}
