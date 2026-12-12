import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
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
import '../widgets/serfix_common.dart';
import 'asset_list.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.user});

  final User? user;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final role = provider.role;
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.x4),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.x4),
            child: Row(
              children: [
                Container(
                  width: AppSpacing.appLogoSize,
                  height: AppSpacing.appLogoSize,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Icon(
                    user?.isGuest == true
                        ? Icons.person_outline
                        : roleIcon(role),
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user?.name ?? 'Pengguna SerFix',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: AppSpacing.x1),
                      Text(
                        user?.email ?? 'Akun SerFix',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                SerfixStatusBadge(
                  label: user?.isGuest == true ? 'Tamu' : role.label,
                  color: AppColors.primary,
                  icon: Icons.verified_user_outlined,
                ),
              ],
            ),
          ),
        ),
        if (role == SerfixRole.technician) ...[
          const SizedBox(height: AppSpacing.x3),
          Card(
            child: ListTile(
              leading: const Icon(Icons.work_history_outlined,
                  color: AppColors.primary),
              title: const Text('Absensi, shift & rute harian'),
              subtitle: const Text(
                  'Check-in/out GPS, jadwal shift, dan urutan kunjungan'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => const TechnicianOperationsPage()),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.x3),
          InventoryList(parts: provider.parts),
        ],
        if (role == SerfixRole.customer && user?.isGuest != true) ...[
          const SizedBox(height: AppSpacing.x4),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.location_on_outlined,
                      color: AppColors.primary),
                  title: const Text('Buku alamat tersimpan'),
                  subtitle:
                      const Text('Kelola alamat rumah/kantor & titik GPS'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const CustomerAddressesPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.loyalty_outlined,
                      color: AppColors.primary),
                  title: const Text('Voucher, poin loyalty & referral'),
                  subtitle:
                      const Text('Tukar poin, lihat promo, dan kode referral'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const CustomerRewardsPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.event_repeat_outlined,
                      color: AppColors.primary),
                  title: const Text('Langganan perawatan berkala'),
                  subtitle:
                      const Text('Jadwal cuci & perawatan rutin otomatis'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const CustomerSubscriptionsPage()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.x4),
          AssetList(assets: provider.assets, categories: provider.categories),
        ],
        if (user?.isGuest == true) ...[
          const SizedBox(height: AppSpacing.x4),
          const InfoTile(
            icon: Icons.lock_outline,
            title: 'Fitur akun belum tersedia',
            subtitle:
                'Masuk atau daftar untuk mengajukan servis, menyimpan perangkat, dan melihat garansi.',
          ),
          const SizedBox(height: AppSpacing.x2),
          SerfixPrimaryButton(
            label: 'Masuk atau daftar',
            icon: Icons.login,
            onPressed: context.read<AuthProvider>().logout,
          ),
        ],
        if (role == SerfixRole.admin || role == SerfixRole.manager) ...[
          const SizedBox(height: AppSpacing.x4),
          TechnicianReportList(report: provider.technicianReport),
          const SizedBox(height: AppSpacing.x4),
          PaymentList(payments: provider.payments, canVerify: true),
          const SizedBox(height: AppSpacing.x4),
          InventoryList(
            parts: provider.parts,
            canEdit: role == SerfixRole.admin,
          ),
          if (role == SerfixRole.admin) ...[
            const SizedBox(height: AppSpacing.x4),
            const AreaManagementList(),
          ],
          if (role == SerfixRole.admin) ...[
            const SizedBox(height: AppSpacing.x4),
            StaffList(staff: provider.staff, categories: provider.categories),
          ],
          const SizedBox(height: AppSpacing.x4),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.confirmation_number_outlined,
                      color: AppColors.primary),
                  title: const Text('Kelola voucher promo'),
                  subtitle:
                      const Text('Buat kode diskon nominal atau persentase'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const AdminVouchersPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cancel_schedule_send_outlined,
                      color: AppColors.primary),
                  title: const Text('Pembatalan & refund'),
                  subtitle: const Text(
                      'Tinjau pengajuan pembatalan dan proses refund'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const AdminCancellationsRefundsPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.groups_outlined,
                      color: AppColors.primary),
                  title: const Text('Tenaga kerja, shift & rute'),
                  subtitle: const Text(
                      'Pantau absensi teknisi, atur shift dan rute harian'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const AdminWorkforcePage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.assessment_outlined,
                      color: AppColors.primary),
                  title: const Text('Laporan CSV, audit & backup'),
                  subtitle: const Text(
                      'Export laporan bulanan, log aktivitas, dan cadangan database'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const AdminAuditReportsPage()),
                  ),
                ),
                if (role == SerfixRole.admin) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.category_outlined,
                        color: AppColors.primary),
                    title: const Text('Kelola katalog layanan'),
                    subtitle: const Text(
                        'Tambah/ubah kategori servis, tarif dasar, durasi & garansi'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const AdminCatalogPage()),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.x6),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
          ),
          icon: const Icon(Icons.settings_outlined),
          label: const Text('Pengaturan & privasi'),
        ),
        TextButton.icon(
          onPressed: () => context.read<AuthProvider>().logout(),
          style: TextButton.styleFrom(foregroundColor: AppColors.error),
          icon: const Icon(Icons.logout),
          label: const Text('Keluar'),
        ),
      ],
    );
  }
}
