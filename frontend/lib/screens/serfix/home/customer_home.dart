import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../models/user.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../../../widgets/serfix_components.dart';
import '../main_tab.dart';
import '../requests/booking/booking_schedule.dart';
import '../requests/request_actions.dart';
import '../serfix_helpers.dart';
import '../sub_pages.dart';
import '../widgets/serfix_common.dart';
import 'home_order_card.dart';

/// Sapaan sesuai jam, seperti tukang langganan menyapa.
String timeGreeting(DateTime now) => switch (now.hour) {
      < 11 => 'Selamat pagi',
      < 15 => 'Selamat siang',
      < 18 => 'Selamat sore',
      _ => 'Selamat malam',
    };

/// "Selamat pagi, Rina", atau tanpa nama bila namanya belum diketahui.
String greetingFor(User? user, {DateTime? now}) {
  final greeting = timeGreeting(now ?? DateTime.now());
  final firstName = (user?.name ?? '').trim().split(RegExp(r'\s+')).first;
  return firstName.isEmpty ? greeting : '$greeting, $firstName';
}

/// Beranda pelanggan: isinya mengikuti keadaan pelanggan, bukan promosi.
///
/// 1. Pesanan yang perlu diperhatikan (setujui biaya, bayar, teknisi datang).
/// 2. Menu layanan dengan harga dan durasi, langsung bisa dipesan.
/// 3. Perangkat di rumah yang tercatat, untuk servis ulang.
/// 4. Riwayat singkat dan tautan lain.
class CustomerHome extends StatelessWidget {
  const CustomerHome({
    super.key,
    required this.user,
    required this.onNavigate,
  });

  final User? user;
  final ValueChanged<MainTab> onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final mine = [
      for (final request in provider.requests)
        if (request.customerId == user?.id) request,
    ];
    final urgent = mostUrgentRequest(mine);
    final running = mine
        .where((r) =>
            r.status != ServiceRequestStatus.completed &&
            r.status != ServiceRequestStatus.cancelled)
        .length;
    final otherRunning = running -
        (urgent != null && urgent.status != ServiceRequestStatus.completed
            ? 1
            : 0);
    final history = [
      for (final request in mine)
        if (request.id != urgent?.id &&
            (request.status == ServiceRequestStatus.completed ||
                request.status == ServiceRequestStatus.cancelled))
          request,
    ];
    void openOrders() => onNavigate(MainTab.orders);

    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.x4, AppSpacing.x4, AppSpacing.x4, AppSpacing.x12),
        children: [
          Text(greetingFor(user), style: theme.textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.x1),
          Text(
            urgent != null && urgent.awaitsApproval
                ? 'Ada biaya yang perlu Anda setujui.'
                : urgent != null && urgent.awaitsPayment
                    ? 'Ada servis yang tinggal dibayar.'
                    : running > 0
                        ? '$running pesanan sedang berjalan.'
                        : 'Ada yang perlu dibetulkan di rumah hari ini?',
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (urgent != null) ...[
            const SizedBox(height: AppSpacing.x5),
            HomeOrderCard(request: urgent, onOpenOrders: openOrders),
            if (otherRunning > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  // Sejajar dengan tepi kartu, tidak menjorok.
                  style: TextButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: openOrders,
                  child: Text('$otherRunning pesanan lain sedang berjalan'),
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.x8),
          const SectionHeading(title: 'Mau servis apa?'),
          const SizedBox(height: AppSpacing.x1),
          Text(
            'Harga bisa berubah setelah teknisi memeriksa, tapi setiap '
            'tambahan biaya menunggu persetujuan Anda dulu.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.x3),
          _ServiceMenu(
            categories: provider.categories,
            loading: provider.isLoading,
          ),
          if (provider.assets.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.x8),
            _SectionHeader(
              title: 'Perangkat di rumah',
              actionLabel: 'Kelola',
              onAction: () => onNavigate(MainTab.account),
            ),
            const SizedBox(height: AppSpacing.x3),
            _DeviceList(assets: provider.assets.take(3).toList()),
          ],
          if (history.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.x8),
            _SectionHeader(
              title: 'Riwayat servis',
              actionLabel: 'Lihat semua',
              onAction: openOrders,
            ),
            const SizedBox(height: AppSpacing.x3),
            _HistoryList(requests: history.take(3).toList(), onTap: openOrders),
          ],
          const SizedBox(height: AppSpacing.x8),
          const SectionHeading(title: 'Lainnya'),
          const SizedBox(height: AppSpacing.x3),
          _GroupedList(children: [
            _RowTile(
              icon: Icons.chat_bubble_outline,
              title: 'Chat dengan teknisi',
              onTap: () => openConversations(context),
            ),
            _RowTile(
              icon: Icons.verified_user_outlined,
              title: 'Garansi servis',
              onTap: () => openWarranties(context),
            ),
          ]),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: SectionHeading(title: title)),
          TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      );
}

/// Daftar layanan: nama, harga awal, durasi, garansi. Satu ketukan membuka
/// form pemesanan dengan layanan itu sudah terpilih.
class _ServiceMenu extends StatelessWidget {
  const _ServiceMenu({required this.categories, required this.loading});

  static const _limit = 6;

  final List<ServiceCategory> categories;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty && loading) {
      return const Column(
        children: [
          SerfixSkeleton(height: 64, radius: AppSpacing.radiusMd),
          SizedBox(height: AppSpacing.x2),
          SerfixSkeleton(height: 64, radius: AppSpacing.radiusMd),
          SizedBox(height: AppSpacing.x2),
          SerfixSkeleton(height: 64, radius: AppSpacing.radiusMd),
        ],
      );
    }
    if (categories.isEmpty) {
      return const SerfixEmptyState(
        title: 'Daftar layanan belum termuat',
        message: 'Tarik layar ke bawah untuk memuat ulang.',
      );
    }
    final theme = Theme.of(context);
    return _GroupedList(children: [
      for (final category in categories.take(_limit))
        _RowTile(
          icon: categoryIcon(category.name),
          title: category.name,
          subtitle: [
            'Mulai ${formatRupiah(category.baseFee)}',
            '± ${formatServiceDuration(category.durationMinutes)}',
            if (category.warrantyMonths > 0)
              'garansi\u00A0${category.warrantyMonths}\u00A0bln',
          ].join(' · '),
          subtitleStyle: AppTypography.figures(theme.textTheme.bodySmall),
          onTap: () => showRequestForm(context, initialCategoryId: category.id),
        ),
      if (categories.length > _limit)
        _RowTile(
          icon: Icons.more_horiz,
          title: 'Layanan lainnya (${categories.length - _limit})',
          onTap: () => showRequestForm(context),
        ),
    ]);
  }
}

/// Perangkat tercatat milik pelanggan, dengan jadwal servis berikutnya.
class _DeviceList extends StatelessWidget {
  const _DeviceList({required this.assets});

  final List<CustomerAsset> assets;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    return _GroupedList(children: [
      for (final asset in assets)
        _RowTile(
          icon: categoryIcon(asset.categoryName ?? asset.name),
          title: asset.name,
          subtitle: switch (asset.nextServiceAt) {
            null => [asset.brand, asset.model]
                .where((part) => part.trim().isNotEmpty)
                .join(' '),
            final next when !next.isAfter(today) => 'Sudah waktunya servis',
            final next => 'Servis berikutnya ${formatDate(next)}',
          },
          trailing: TextButton(
            onPressed: () => showRequestForm(
              context,
              initialCategoryId: asset.categoryId,
              initialDeviceName: asset.name,
              initialAssetId: asset.id,
            ),
            child: const Text('Servis lagi'),
          ),
        ),
    ]);
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.requests, required this.onTap});

  final List<SerfixRequest> requests;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _GroupedList(children: [
      for (final request in requests)
        _RowTile(
          icon: categoryIcon(request.service),
          title: request.device.isEmpty ? request.service : request.device,
          subtitle: '${formatDate(request.scheduledAt)} · '
              '${orderStatusOf(request).label}',
          trailing: (request.finalAmount ?? request.estimate) > 0 &&
                  request.status == ServiceRequestStatus.completed
              ? Text(
                  formatRupiah(request.finalAmount ?? request.estimate),
                  style: AppTypography.figures(theme.textTheme.labelLarge),
                )
              : null,
          onTap: onTap,
        ),
    ]);
  }
}

/// Beberapa baris dalam satu permukaan, dipisah garis tipis: lebih tenang
/// daripada setiap item punya kartu sendiri.
class _GroupedList extends StatelessWidget {
  const _GroupedList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(indent: 52),
              children[i],
            ],
          ],
        ),
      );
}

class _RowTile extends StatelessWidget {
  const _RowTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleStyle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final TextStyle? subtitleStyle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = this.subtitle;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.x4, vertical: AppSpacing.x3),
          child: Row(
            children: [
              Icon(icon,
                  size: AppSpacing.iconLarge,
                  color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (subtitle != null && subtitle.isNotEmpty)
                      Text(subtitle,
                          style: subtitleStyle ?? theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.x2),
                trailing!,
              ] else if (onTap != null)
                Icon(Icons.chevron_right,
                    color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
