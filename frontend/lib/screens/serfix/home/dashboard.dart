import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../models/user.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../../../widgets/serfix_components.dart';
import 'hero_card.dart';
import '../main_tab.dart';
import '../requests/request_actions.dart';
import '../requests/request_card.dart';
import '../serfix_helpers.dart';
import '../sub_pages.dart';
import '../widgets/serfix_common.dart';

class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.user, required this.onNavigate});

  final User? user;
  final ValueChanged<MainTab> onNavigate;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final isGuest = user?.isGuest ?? false;
    final role = provider.role;
    final summary = provider.summary;
    final requests = provider.requests;
    final name = user?.name ?? '';
    final personalRequests = role == SerfixRole.customer
        ? requests.where((request) => request.customerId == user?.id).toList()
        : requests;
    final activeRequests = role == SerfixRole.customer
        ? personalRequests
            .where((request) =>
                request.status != ServiceRequestStatus.completed &&
                request.status != ServiceRequestStatus.cancelled)
            .toList()
        : <SerfixRequest>[];
    final activeRequest = activeRequests.isEmpty ? null : activeRequests.first;
    final recentRequests = activeRequest == null
        ? personalRequests
        : personalRequests
            .where((request) => request.id != activeRequest.id)
            .toList();

    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.x4,
          AppSpacing.x3,
          AppSpacing.x4,
          AppSpacing.x12,
        ),
        children: [
          Text(
            role == SerfixRole.customer
                ? (name.isEmpty ? 'Selamat datang' : 'Halo, $name')
                : 'Halo, ${role.label}',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: 25,
                  letterSpacing: -0.8,
                ),
          ),
          const SizedBox(height: AppSpacing.x1),
          Text(
            _subtitle(role),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.neutral600,
                ),
          ),
          const SizedBox(height: AppSpacing.x4),
          if (role == SerfixRole.customer && !isGuest)
            HeroCard(
              title: 'Servis rumah\nlebih praktis.',
              subtitle: 'Teknisi tepercaya untuk AC dan elektronik Anda.',
              buttonLabel: 'Pesan servis sekarang',
              onPressed: () => showRequestForm(context),
            ),
          if (role == SerfixRole.customer && !isGuest)
            const SizedBox(height: AppSpacing.x4),
          if (isGuest)
            const InfoTile(
              icon: Icons.explore_outlined,
              title: 'Jelajahi SerFix sebagai tamu',
              subtitle:
                  'Buat akun atau masuk untuk melihat pengajuan dan menggunakan layanan servis.',
            )
          else if (role != SerfixRole.customer)
            _SummaryGrid(summary: summary, role: role),
          if (role == SerfixRole.customer && !isGuest) ...[
            const SizedBox(height: AppSpacing.x6),
            const SectionHeading(title: 'Akses cepat'),
            const SizedBox(height: AppSpacing.x3),
            Row(
              children: [
                Expanded(
                  child: _QuickActionTile(
                    label: 'Pesanan',
                    icon: Icons.receipt_long_outlined,
                    onTap: () => onNavigate(MainTab.orders),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: _QuickActionTile(
                    label: 'Chat teknisi',
                    icon: Icons.chat_bubble_outline,
                    onTap: () => openConversations(context),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: _QuickActionTile(
                    label: 'Garansi',
                    icon: Icons.verified_user_outlined,
                    onTap: () => openWarranties(context),
                  ),
                ),
              ],
            ),
            if (activeRequest != null) ...[
              const SizedBox(height: AppSpacing.x6),
              const SectionHeading(title: 'Servis aktif'),
              const SizedBox(height: AppSpacing.x3),
              _ActiveServiceCard(
                request: activeRequest,
                onTap: () => onNavigate(MainTab.orders),
              ),
            ],
            const SizedBox(height: AppSpacing.x6),
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Layanan populer')),
                TextButton(
                  onPressed: () => onNavigate(MainTab.orders),
                  child: const Text('Lihat semua'),
                ),
              ],
            ),
            if (provider.categories.isEmpty && provider.isLoading)
              const Row(
                children: [
                  Expanded(
                    child: SerfixSkeleton(
                      height: AppSpacing.serviceCardSkeletonHeight,
                      radius: AppSpacing.radiusLg,
                    ),
                  ),
                  SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: SerfixSkeleton(
                      height: AppSpacing.serviceCardSkeletonHeight,
                      radius: AppSpacing.radiusLg,
                    ),
                  ),
                ],
              )
            else if (provider.categories.isEmpty)
              const SerfixEmptyState(
                title: 'Layanan sedang disiapkan',
                message:
                    'Tarik layar untuk memuat ulang katalog layanan SerFix.',
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: provider.categories.take(4).length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: AppSpacing.x3,
                  crossAxisSpacing: AppSpacing.x3,
                  childAspectRatio: AppSpacing.homeServiceCardAspectRatio,
                ),
                itemBuilder: (context, index) {
                  final category = provider.categories[index];
                  return SerfixServiceCard(
                    title: category.name,
                    description: category.description,
                    priceLabel: 'Mulai ${formatRupiah(category.baseFee)}',
                    icon: categoryIcon(category.name),
                    onTap: () => showRequestForm(
                      context,
                      initialCategoryId: category.id,
                    ),
                  );
                },
              ),
            const SizedBox(height: AppSpacing.x4),
            _PromoBanner(onTap: () => showRequestForm(context)),
          ],
          if (recentRequests.isNotEmpty ||
              (personalRequests.isEmpty && activeRequest == null)) ...[
            const SizedBox(height: AppSpacing.x6),
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Layanan terbaru')),
                TextButton(
                  onPressed: () => onNavigate(MainTab.orders),
                  child: const Text('Lihat semua'),
                ),
              ],
            ),
            if (recentRequests.isEmpty)
              SerfixEmptyState(
                title: 'Belum ada servis',
                message: role == SerfixRole.customer && !isGuest
                    ? 'Belum ada pesanan. Pilih layanan di atas untuk melihat '
                        'estimasi biaya dan jadwal.'
                    : 'Pengajuan servis akan muncul di sini setelah dibuat.',
                actionLabel: role == SerfixRole.customer && !isGuest
                    ? 'Pesan layanan'
                    : null,
                onAction: role == SerfixRole.customer && !isGuest
                    ? () => showRequestForm(context)
                    : null,
              )
            else
              ...recentRequests.take(3).map((request) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: RequestCard(request: request),
                  )),
          ],
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: Container(
            constraints:
                const BoxConstraints(minHeight: AppSpacing.quickActionHeight),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x2,
              vertical: AppSpacing.x3,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.light
                  ? Colors.white
                  : Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              border: Border.all(
                color: Theme.of(context).brightness == Brightness.light
                    ? AppColors.neutral100
                    : AppColors.darkBorder,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: AppSpacing.quickActionIconBox,
                  height: AppSpacing.quickActionIconBox,
                  decoration: BoxDecoration(
                    color: _quickActionColor(label).withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: AppSpacing.iconLarge,
                    color: _quickActionColor(label),
                  ),
                ),
                const SizedBox(height: AppSpacing.x1),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                ),
              ],
            ),
          ),
        ),
      );

  Color _quickActionColor(String label) => switch (label) {
        'Riwayat' => AppColors.primary,
        'Chat teknisi' => const Color(0xFF1689A7),
        'Garansi' => const Color(0xFFE2A51A),
        _ => AppColors.primary,
      };
}

class _ActiveServiceCard extends StatelessWidget {
  const _ActiveServiceCard({required this.request, required this.onTap});

  final SerfixRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status =
        orderStatusOf(request, viewer: context.watch<SerfixProvider>().role);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.x4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(
              color: theme.brightness == Brightness.light
                  ? AppColors.neutral200
                  : AppColors.darkBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: AppSpacing.serviceIconBox,
                    height: AppSpacing.serviceIconBox,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: Icon(
                      Icons.handyman_outlined,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.service,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          request.device,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Flexible(child: OrderStatusBadge(status: status)),
                ],
              ),
              const SizedBox(height: AppSpacing.x3),
              Text(status.description, style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.x2),
              Row(
                children: [
                  Icon(
                    Icons.event_outlined,
                    size: AppSpacing.iconSmall,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  Expanded(
                    child: Text(
                      formatDateTime(request.scheduledAt),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                    ),
                  ),
                  Text(
                    'Detail servis',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                  ),
                  const SizedBox(width: AppSpacing.x1),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: AppSpacing.iconSmall,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PromoBanner extends StatelessWidget {
  const _PromoBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Ink(
            padding: const EdgeInsets.all(AppSpacing.x4),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.secondary, AppColors.brandTeal],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.x2,
                          vertical: AppSpacing.x1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusPill),
                        ),
                        child: Text(
                          'LAYANAN TEPERCAYA',
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: Colors.white,
                                    letterSpacing: 0.5,
                                  ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.x3),
                      Text(
                        'Teknisi siap bantu rumah.',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                ),
                      ),
                      const SizedBox(height: AppSpacing.x1),
                      Text(
                        'Servis transparan, dilengkapi garansi.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                      ),
                      const SizedBox(height: AppSpacing.x3),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Lihat layanan',
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: Colors.white,
                                ),
                          ),
                          const SizedBox(width: AppSpacing.x1),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: AppSpacing.iconSmall,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                const Icon(
                  Icons.ac_unit_outlined,
                  size: AppSpacing.iconExtraLarge,
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
        ),
      );
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary, required this.role});

  final Map<String, dynamic> summary;
  final SerfixRole role;

  @override
  Widget build(BuildContext context) {
    final items = <(String, String, IconData)>[
      (
        'Menunggu Konfirmasi',
        '${summary['requested'] ?? 0}',
        Icons.hourglass_top_rounded
      ),
      (
        'Teknisi Ditugaskan',
        '${summary['assigned'] ?? 0}',
        Icons.event_available_outlined
      ),
      (
        'Sedang Dikerjakan',
        '${summary['in_progress'] ?? 0}',
        Icons.handyman_outlined
      ),
      ('Selesai', '${summary['completed'] ?? 0}', Icons.task_alt_rounded),
    ];
    if (role == SerfixRole.admin || role == SerfixRole.manager) {
      items
        ..add((
          'Teknisi aktif',
          '${summary['technicians'] ?? 0}',
          Icons.engineering_outlined
        ))
        ..add((
          'Stok menipis',
          '${summary['low_stock_parts'] ?? 0}',
          Icons.inventory_2_outlined
        ))
        ..add((
          'Bayar tertunda',
          '${summary['pending_payments'] ?? 0}',
          Icons.payments_outlined
        ))
        ..add((
          'Klaim garansi',
          '${summary['pending_warranty_claims'] ?? 0}',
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
              Icon(icon, size: 20, color: AppColors.primary),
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
