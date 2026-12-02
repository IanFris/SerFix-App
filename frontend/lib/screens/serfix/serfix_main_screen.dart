import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/serfix_components.dart';
import '../settings/settings_screen.dart';

class SerfixMainScreen extends StatefulWidget {
  const SerfixMainScreen({super.key});

  @override
  State<SerfixMainScreen> createState() => _SerfixMainScreenState();
}

class _SerfixMainScreenState extends State<SerfixMainScreen>
    with WidgetsBindingObserver {
  int _tab = 0;
  StreamSubscription<List<Map<String, dynamic>>>? _incomingSubscription;
  late final SerfixProvider _serfix;

  @override
  void initState() {
    super.initState();
    _serfix = context.read<SerfixProvider>();
    WidgetsBinding.instance.addObserver(this);
    _incomingSubscription =
        _serfix.incomingNotifications.listen(_showIncomingNotifications);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) _serfix.load(user);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Polling hanya berjalan saat aplikasi terlihat, untuk menghemat baterai
    // dan kuota; saat kembali aktif data langsung diperiksa.
    switch (state) {
      case AppLifecycleState.resumed:
        _serfix.resumeRealtime();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _serfix.pauseRealtime();
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _incomingSubscription?.cancel();
    _serfix.stopRealtime();
    super.dispose();
  }

  void _showIncomingNotifications(List<Map<String, dynamic>> items) {
    if (!mounted || items.isEmpty) return;
    final latest = items.first;
    final title = items.length == 1
        ? latest['title']?.toString() ?? 'Notifikasi baru'
        : '${items.length} notifikasi baru';
    final body = items.length == 1
        ? latest['message']?.toString() ?? ''
        : latest['title']?.toString() ?? '';
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        content: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              Icon(_notificationIcon(latest['type']?.toString()),
                  color: Colors.white),
              const SizedBox(width: AppSpacing.x2),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (body.isNotEmpty)
                      Text(body, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
        action: SnackBarAction(
          label: 'Lihat',
          onPressed: () {
            if (items.length == 1) {
              _openNotificationTarget(latest);
            } else {
              _openNotifications(context);
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    final role = provider.role;
    final labels = ['Beranda', 'Layanan', 'Pesan', 'Garansi', 'Akun'];
    return Scaffold(
      appBar: SerfixAppBar(
        title: 'SerFix',
        subtitle: labels[_tab],
        leading: Container(
          width: AppSpacing.appLogoSize,
          height: AppSpacing.appLogoSize,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          child: const Icon(Icons.handyman_rounded,
              color: AppColors.primary, size: AppSpacing.iconLarge),
        ),
        actions: [
          if (!auth.isGuest)
            IconButton(
              tooltip: provider.unreadCount > 0
                  ? 'Notifikasi (${provider.unreadCount} belum dibaca)'
                  : 'Notifikasi',
              constraints: const BoxConstraints(
                minWidth: AppSpacing.tapTarget,
                minHeight: AppSpacing.tapTarget,
              ),
              onPressed: () => _openNotifications(context),
              icon: Semantics(
                label: provider.unreadCount > 0
                    ? '${provider.unreadCount} notifikasi belum dibaca'
                    : 'Tidak ada notifikasi baru',
                excludeSemantics: true,
                child: Badge(
                  isLabelVisible: provider.unreadCount > 0,
                  label: Text(provider.unreadCount > 9
                      ? '9+'
                      : '${provider.unreadCount}'),
                  child: Icon(
                    provider.unreadCount > 0
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_none_outlined,
                    color: AppColors.neutral700,
                  ),
                ),
              ),
            ),
          const SizedBox(width: AppSpacing.x1),
          Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
            decoration: BoxDecoration(
              color: AppColors.neutral100,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  auth.isGuest ? Icons.person_outline : _roleIcon(role),
                  size: AppSpacing.iconSmall,
                  color: AppColors.secondary,
                ),
                const SizedBox(width: AppSpacing.x1),
                Text(
                  auth.isGuest ? 'Tamu' : role.label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: AppColors.secondary,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (auth.isGuest)
            MaterialBanner(
              content: const Text(
                'Mode tamu: masuk atau daftar untuk mengajukan servis dan '
                'mengakses fitur akun.',
              ),
              leading: const Icon(Icons.person_outline),
              actions: [
                TextButton(
                  onPressed: auth.logout,
                  child: const Text('Masuk / Daftar'),
                ),
              ],
            )
          else if (provider.errorMessage != null)
            MaterialBanner(
              content: Text(provider.errorMessage!),
              leading: const Icon(Icons.cloud_off_outlined),
              actions: [
                TextButton(
                  onPressed: provider.isLoading ? null : provider.refresh,
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          if (provider.isLoading)
            const SerfixSkeleton(
              height: AppSpacing.progressThickness,
              radius: AppSpacing.radiusNone,
            ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                _Dashboard(
                    user: user,
                    onNavigate: (tab) => setState(() => _tab = tab)),
                const _RequestList(),
                const _MessageList(),
                const _WarrantyList(),
                _AccountPage(user: user),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton:
          !auth.isGuest && role == SerfixRole.customer && _tab == 1
              ? FloatingActionButton.extended(
                  onPressed: () => _openRequestForm(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Ajukan servis'),
                )
              : null,
      bottomNavigationBar: SerfixBottomNavigation(
        selectedIndex: _tab,
        onSelected: (index) => setState(() => _tab = index),
        items: const [
          SerfixBottomNavItem(
            label: 'Beranda',
            icon: Icons.home_outlined,
            selectedIcon: Icons.home,
          ),
          SerfixBottomNavItem(
            label: 'Layanan',
            icon: Icons.handyman_outlined,
            selectedIcon: Icons.handyman,
          ),
          SerfixBottomNavItem(
            label: 'Pesan',
            icon: Icons.chat_bubble_outline,
            selectedIcon: Icons.chat_bubble,
          ),
          SerfixBottomNavItem(
            label: 'Garansi',
            icon: Icons.verified_user_outlined,
            selectedIcon: Icons.verified_user,
          ),
          SerfixBottomNavItem(
            label: 'Akun',
            icon: Icons.person_outline,
            selectedIcon: Icons.person,
          ),
        ],
      ),
    );
  }

  Future<void> _openRequestForm(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _RequestFormSheet(),
    );
  }

  Future<void> _openNotifications(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.35,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Consumer<SerfixProvider>(
          // Consumer membuat daftar ikut diperbarui saat polling menemukan
          // notifikasi baru selama sheet terbuka.
          builder: (_, provider, __) {
            final items = provider.notifications.take(50).toList();
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.x4, AppSpacing.x2, AppSpacing.x4, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          provider.unreadCount > 0
                              ? 'Notifikasi (${provider.unreadCount} baru)'
                              : 'Notifikasi',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton(
                        onPressed: provider.unreadCount == 0
                            ? null
                            : () async {
                                try {
                                  await provider.readNotifications();
                                } catch (error) {
                                  if (sheetContext.mounted) {
                                    _message(sheetContext, error.toString(),
                                        error: true);
                                  }
                                }
                              },
                        child: const Text('Tandai semua dibaca'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: items.isEmpty
                        ? const Center(child: Text('Belum ada notifikasi.'))
                        : ListView.separated(
                            controller: scrollController,
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (_, index) {
                              final item = items[index];
                              final unread = SerfixProvider.isUnread(item);
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  _notificationIcon(item['type']?.toString()),
                                  color: unread
                                      ? AppColors.primary
                                      : AppColors.neutral500,
                                ),
                                title: Text(
                                  item['title']?.toString() ?? '',
                                  style: TextStyle(
                                    fontWeight: unread
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item['message']?.toString() ?? ''),
                                    const SizedBox(height: 2),
                                    Text(
                                      _relativeTime(
                                          item['created_at']?.toString()),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                    ),
                                  ],
                                ),
                                trailing: unread
                                    ? Semantics(
                                        label: 'Belum dibaca',
                                        child: Container(
                                          width: 10,
                                          height: 10,
                                          decoration: const BoxDecoration(
                                            color: AppColors.primary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                      )
                                    : null,
                                onTap: () {
                                  Navigator.of(sheetContext).pop();
                                  _openNotificationTarget(item);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Tandai notifikasi dibaca lalu buka tab yang relevan.
  void _openNotificationTarget(Map<String, dynamic> item) {
    final id = int.tryParse('${item['id']}');
    if (id != null) {
      _serfix.readNotifications(id: id).catchError((Object _) {});
    }
    final targetTab = switch (item['type']?.toString()) {
      'message' => 2,
      'warranty' => 3,
      'general' => null,
      _ => item['service_request_id'] == null ? null : 1,
    };
    if (targetTab != null && mounted) setState(() => _tab = targetTab);
  }
}

IconData _notificationIcon(String? type) => switch (type) {
      'message' => Icons.chat_bubble_outline,
      'payment' => Icons.payments_outlined,
      'estimate' => Icons.request_quote_outlined,
      'warranty' => Icons.verified_user_outlined,
      'schedule' => Icons.event_outlined,
      'cancellation' => Icons.cancel_outlined,
      'request' => Icons.handyman_outlined,
      _ => Icons.notifications_none,
    };

String _relativeTime(String? value) {
  final time = value == null ? null : DateTime.tryParse(value);
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.day)}/${two(time.month)}/${time.year} '
      '${two(time.hour)}:${two(time.minute)}';
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.user, required this.onNavigate});

  final User? user;
  final ValueChanged<int> onNavigate;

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
            _HeroCard(
              title: 'Rumah nyaman.\nSerFix yang urus.',
              subtitle: 'Teknisi terpilih, biaya transparan, garansi jelas.',
              buttonLabel: 'Pesan servis sekarang',
              onPressed: () => _showRequestForm(context),
            ),
          if (role == SerfixRole.customer && !isGuest)
            const SizedBox(height: AppSpacing.x4),
          if (isGuest)
            const _InfoTile(
              icon: Icons.explore_outlined,
              title: 'Jelajahi SerFix sebagai tamu',
              subtitle:
                  'Buat akun atau masuk untuk melihat pengajuan dan menggunakan layanan servis.',
            )
          else
            _SummaryGrid(summary: summary, role: role),
          if (role == SerfixRole.customer && !isGuest) ...[
            const SizedBox(height: AppSpacing.x6),
            const _SectionHeading(title: 'Akses cepat'),
            const SizedBox(height: AppSpacing.x3),
            Row(
              children: [
                Expanded(
                  child: _QuickActionTile(
                    label: 'Riwayat',
                    icon: Icons.history_rounded,
                    onTap: () => onNavigate(1),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: _QuickActionTile(
                    label: 'Chat teknisi',
                    icon: Icons.chat_bubble_outline,
                    onTap: () => onNavigate(2),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: _QuickActionTile(
                    label: 'Garansi',
                    icon: Icons.verified_user_outlined,
                    onTap: () => onNavigate(3),
                  ),
                ),
              ],
            ),
            if (activeRequest != null) ...[
              const SizedBox(height: AppSpacing.x6),
              const _SectionHeading(title: 'Servis aktif'),
              const SizedBox(height: AppSpacing.x3),
              _ActiveServiceCard(
                request: activeRequest,
                onTap: () => onNavigate(1),
              ),
            ],
            const SizedBox(height: AppSpacing.x6),
            Row(
              children: [
                const Expanded(child: _SectionHeading(title: 'Pilih layanan')),
                TextButton(
                  onPressed: () => onNavigate(1),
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
                    priceLabel: 'Mulai ${_money(category.baseFee)}',
                    icon: _categoryIcon(category.name),
                    onTap: () => _showRequestForm(
                      context,
                      initialCategoryId: category.id,
                    ),
                  );
                },
              ),
            const SizedBox(height: AppSpacing.x4),
            _PromoBanner(onTap: () => _showRequestForm(context)),
          ],
          if (recentRequests.isNotEmpty ||
              (personalRequests.isEmpty && activeRequest == null)) ...[
            const SizedBox(height: AppSpacing.x6),
            Row(
              children: [
                const Expanded(
                    child: _SectionHeading(title: 'Layanan terbaru')),
                TextButton(
                  onPressed: () => onNavigate(1),
                  child: const Text('Lihat semua'),
                ),
              ],
            ),
            if (recentRequests.isEmpty)
              const SerfixEmptyState(
                title: 'Belum ada servis',
                message: 'Pengajuan servis akan muncul di sini setelah dibuat.',
              )
            else
              ...recentRequests.take(3).map((request) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _RequestCard(request: request),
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
    final color = _statusColor(
      request.status,
      isDark: theme.brightness == Brightness.dark,
    );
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
                  SerfixStatusBadge(
                    label: request.status.label,
                    color: color,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.x3),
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
                      _dateTime(request.scheduledAt),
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

class _ServiceTrackingStepper extends StatelessWidget {
  const _ServiceTrackingStepper({required this.activeStep});

  final int activeStep;

  @override
  Widget build(BuildContext context) {
    const labels = ['Diterima', 'Dikerjakan', 'Selesai'];
    const icons = [
      Icons.assignment_turned_in_outlined,
      Icons.handyman_outlined,
      Icons.task_alt_outlined,
    ];
    final theme = Theme.of(context);
    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.brightness == Brightness.light
        ? AppColors.neutral400
        : AppColors.neutral500;

    return Row(
      children: [
        for (var index = 0; index < labels.length; index++) ...[
          Expanded(
            child: Column(
              children: [
                Container(
                  width: AppSpacing.serviceIconBox,
                  height: AppSpacing.serviceIconBox,
                  decoration: BoxDecoration(
                    color: index <= activeStep
                        ? activeColor.withValues(alpha: 0.12)
                        : theme.colorScheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    index < activeStep ? Icons.check_rounded : icons[index],
                    size: AppSpacing.iconMedium,
                    color: index <= activeStep ? activeColor : inactiveColor,
                  ),
                ),
                const SizedBox(height: AppSpacing.x1),
                Text(
                  labels[index],
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: index <= activeStep
                        ? theme.colorScheme.onSurface
                        : inactiveColor,
                  ),
                ),
              ],
            ),
          ),
          if (index < labels.length - 1)
            Expanded(
              child: Column(
                children: [
                  SizedBox(
                    height: AppSpacing.serviceIconBox,
                    child: Center(
                      child: Container(
                        height: AppSpacing.stepperLineThickness,
                        color: index < activeStep ? activeColor : inactiveColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x1),
                  const SizedBox(height: AppSpacing.iconMedium),
                ],
              ),
            ),
        ],
      ],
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
                colors: [AppColors.secondary, AppColors.primary],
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
      ('Menunggu', '${summary['requested'] ?? 0}', Icons.inbox_outlined),
      (
        'Terjadwal',
        '${summary['assigned'] ?? 0}',
        Icons.event_available_outlined
      ),
      ('Dikerjakan', '${summary['in_progress'] ?? 0}', Icons.handyman_outlined),
      ('Selesai', '${summary['completed'] ?? 0}', Icons.task_alt),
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

class _MessageList extends StatelessWidget {
  const _MessageList();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final requests = provider.requests;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        Text('Pesan', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text('Percakapan untuk setiap servis kamu.'),
        const SizedBox(height: 14),
        if (requests.isEmpty)
          const SerfixEmptyState(
            title: 'Belum ada percakapan',
            message: 'Chat tersedia setelah ada pengajuan servis.',
          )
        else
          ...requests.map((request) {
            final contact = _chatContactName(user, request);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.x2),
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                  onTap: () => _openChat(context, request),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.x3,
                      vertical: AppSpacing.x2,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 25,
                          backgroundColor:
                              AppColors.primary.withValues(alpha: 0.12),
                          foregroundColor: AppColors.primary,
                          child: Text(
                            _chatInitial(contact),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.x3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                contact,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: AppSpacing.x1),
                              Text(
                                '${request.service} · ${request.status.label}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.x2),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.45),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  static Future<void> _openChat(
      BuildContext context, SerfixRequest request) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _ChatScreen(request: request),
      ),
    );
  }
}

class _ChatScreen extends StatefulWidget {
  const _ChatScreen({required this.request});
  final SerfixRequest request;

  @override
  State<_ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<_ChatScreen> {
  final _messageController = TextEditingController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  String? _loadError;
  bool _sending = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _load();
    // Pesan baru dari lawan bicara muncul otomatis selama layar chat terbuka.
    _refreshTimer = Timer.periodic(
        const Duration(seconds: 5), (_) => _load(background: true));
  }

  Future<void> _load({bool showLoading = false, bool background = false}) async {
    if (background && (_loading || _sending)) return;
    if (showLoading && mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final messages =
          await context.read<SerfixProvider>().getMessages(widget.request.id);
      if (!mounted) return;
      final unchanged = messages.length == _messages.length &&
          (messages.isEmpty ||
              '${messages.last['id']}' == '${_messages.last['id']}');
      if (!unchanged || _loadError != null) {
        setState(() {
          _messages = messages;
          _loadError = null;
        });
      }
    } catch (_) {
      // Kegagalan refresh latar belakang tidak menimpa percakapan yang tampil.
      if (mounted && !background) {
        setState(() {
          _loadError =
              'Pesan belum dapat dimuat. Periksa koneksi lalu coba lagi.';
        });
      }
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<SerfixProvider>().sendMessage(widget.request.id, text);
      _messageController.clear();
      await _load();
    } catch (error) {
      if (mounted) _message(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final contact = _chatContactName(user, widget.request);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.secondary,
        foregroundColor: Colors.white,
        leading: IconButton(
          tooltip: 'Kembali',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              foregroundColor: Colors.white,
              child: Text(
                _chatInitial(contact),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: AppSpacing.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    contact,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                        ),
                  ),
                  Text(
                    '${widget.request.service} · #${widget.request.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Container(
                color: Theme.of(context).brightness == Brightness.light
                    ? const Color(0xFFF2F0EA)
                    : Theme.of(context).scaffoldBackgroundColor,
                child: _loading
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.x4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SerfixSkeleton(width: 180),
                            SizedBox(height: AppSpacing.x3),
                            SerfixSkeleton(width: 240, height: 44),
                            SizedBox(height: AppSpacing.x2),
                            SerfixSkeleton(width: 200, height: 44),
                          ],
                        ),
                      )
                    : _loadError != null
                        ? SerfixEmptyState(
                            title: 'Chat belum tersambung',
                            message: _loadError!,
                            actionLabel: 'Coba lagi',
                            onAction: () => _load(showLoading: true),
                          )
                        : ListView.builder(
                            reverse: true,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.x3,
                              vertical: AppSpacing.x4,
                            ),
                            itemCount:
                                _messages.length + (_messages.isEmpty ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (_messages.isEmpty) {
                                return Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.x3,
                                      vertical: AppSpacing.x2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface
                                          .withValues(alpha: 0.92),
                                      borderRadius: BorderRadius.circular(
                                        AppSpacing.radiusMd,
                                      ),
                                    ),
                                    child: Text(
                                      'Percakapan servis ${widget.request.service}',
                                      textAlign: TextAlign.center,
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                );
                              }
                              final item =
                                  _messages[_messages.length - index - 1];
                              final isMine = int.tryParse(
                                    '${item['sender_id']}',
                                  ) ==
                                  user?.id;
                              return _ChatMessageBubble(
                                message: item['message']?.toString() ?? '',
                                timestamp: item['created_at']?.toString(),
                                isMine: isMine,
                              );
                            },
                          ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).dividerColor.withValues(
                          alpha: 0.55,
                        ),
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x3,
                AppSpacing.x2,
                AppSpacing.x3,
                AppSpacing.x2,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      enabled: !_sending,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Tulis pesan',
                        filled: true,
                        fillColor:
                            Theme.of(context).brightness == Brightness.light
                                ? const Color(0xFFF4F5F5)
                                : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.x4,
                          vertical: AppSpacing.x3,
                        ),
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusXl),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusXl),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusXl),
                          borderSide: BorderSide(
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  SizedBox(
                    height: AppSpacing.tapTarget,
                    width: AppSpacing.tapTarget,
                    child: IconButton.filled(
                      tooltip: 'Kirim pesan',
                      onPressed: _sending ? null : _send,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                      ),
                      icon: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatMessageBubble extends StatelessWidget {
  const _ChatMessageBubble({
    required this.message,
    required this.timestamp,
    required this.isMine,
  });

  final String message;
  final String? timestamp;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bubbleColor = isMine
        ? (isDark ? const Color(0xFF245C43) : const Color(0xFFD9FDD3))
        : theme.colorScheme.surface;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: AppSpacing.x2),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.x3,
            AppSpacing.x2,
            AppSpacing.x3,
            AppSpacing.x1,
          ),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 4),
              bottomRight: Radius.circular(isMine ? 4 : 16),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.12 : 0.04),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              const SizedBox(height: AppSpacing.x1),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _chatTime(timestamp),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.52),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestList extends StatefulWidget {
  const _RequestList();

  @override
  State<_RequestList> createState() => _RequestListState();
}

class _RequestListState extends State<_RequestList> {
  String _search = '';
  String _status = '';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    var requests = provider.requests.where((request) {
      final query = _search.toLowerCase();
      final matchesSearch = query.isEmpty ||
          request.service.toLowerCase().contains(query) ||
          request.device.toLowerCase().contains(query) ||
          request.customerName.toLowerCase().contains(query) ||
          request.id.toString().contains(query);
      final matchesStatus = _status.isEmpty || (request.status.name == _status);
      return matchesSearch && matchesStatus;
    }).toList();
    return RefreshIndicator(
      onRefresh: provider.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
        children: [
          Text('Pengajuan dan work order',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Jadwal, penugasan teknisi, biaya, dan progres servis.'),
          const SizedBox(height: 14),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Cari layanan atau pelanggan',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => _search = value),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _status.isEmpty ? null : _status,
            decoration: const InputDecoration(labelText: 'Filter status'),
            items: const [
              DropdownMenuItem(value: '', child: Text('Semua status')),
              DropdownMenuItem(value: 'requested', child: Text('Diajukan')),
              DropdownMenuItem(value: 'assigned', child: Text('Ditugaskan')),
              DropdownMenuItem(
                  value: 'inProgress', child: Text('Sedang dikerjakan')),
              DropdownMenuItem(
                  value: 'waitingApproval',
                  child: Text('Menunggu persetujuan')),
              DropdownMenuItem(value: 'completed', child: Text('Selesai')),
              DropdownMenuItem(value: 'cancelled', child: Text('Dibatalkan')),
            ],
            onChanged: (value) => setState(() => _status = value ?? ''),
          ),
          const SizedBox(height: 14),
          if (requests.isEmpty)
            SerfixEmptyState(
              title: provider.requests.isEmpty
                  ? 'Belum ada pengajuan'
                  : 'Tidak ada yang cocok',
              message: provider.requests.isEmpty
                  ? 'Pengajuan servis akan tampil di sini setelah dibuat.'
                  : 'Ubah pencarian atau status untuk melihat pengajuan lain.',
              actionLabel: provider.requests.isEmpty ? null : 'Hapus filter',
              onAction: provider.requests.isEmpty
                  ? null
                  : () => setState(() {
                        _search = '';
                        _status = '';
                      }),
            )
          else
            ...requests.map((request) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _RequestCard(request: request, detailed: true),
                )),
        ],
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, this.detailed = false});

  final SerfixRequest request;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final role = provider.role;
    final schedule = _dateTime(request.scheduledAt);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: AppSpacing.serviceIconBox,
                  height: AppSpacing.serviceIconBox,
                  decoration: BoxDecoration(
                    color: AppColors.neutral100,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  ),
                  child: Icon(
                    _serviceIcon(request.service),
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(request.service,
                          style: Theme.of(context).textTheme.titleSmall),
                      Text(request.device,
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                _StatusBadge(status: request.status),
              ],
            ),
            const Divider(height: AppSpacing.x6),
            _DetailRow(icon: Icons.schedule_outlined, text: schedule),
            const SizedBox(height: AppSpacing.x2),
            _DetailRow(
              icon: Icons.person_outline,
              text: role == SerfixRole.customer
                  ? 'Teknisi: ${request.technicianName ?? 'Menunggu penugasan'}'
                  : 'Pelanggan: ${request.customerName}',
            ),
            const SizedBox(height: AppSpacing.x2),
            _DetailRow(
                icon: Icons.location_on_outlined,
                text: '${request.area} · ${request.address}'),
            const SizedBox(height: AppSpacing.x2),
            Text('Keluhan: ${request.issue}',
                maxLines: detailed ? 4 : 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: AppSpacing.x3),
            Row(
              children: [
                const Icon(
                  Icons.receipt_long_outlined,
                  size: AppSpacing.iconSmall,
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: Text(
                    'Estimasi ${_money(request.estimate)}'
                    '${request.finalAmount == null ? '' : ' · Total ${_money(request.finalAmount!)}'}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                if (request.paymentStatus == 'paid')
                  const _MiniTag(icon: Icons.check_circle, text: 'Lunas'),
              ],
            ),
            if (request.diagnosis?.isNotEmpty == true ||
                request.workDescription?.isNotEmpty == true ||
                request.parts.isNotEmpty ||
                request.warrantyEndsAt != null) ...[
              const Divider(height: AppSpacing.x6),
              if (request.diagnosis?.isNotEmpty == true)
                Text('Diagnosis: ${request.diagnosis}'),
              if (request.workDescription?.isNotEmpty == true)
                Text('Pekerjaan: ${request.workDescription}'),
              if (request.parts.isNotEmpty)
                Text('Sparepart terpakai: ${request.parts.length} item'),
              if (request.warrantyEndsAt != null)
                Text('Garansi sampai ${_date(request.warrantyEndsAt!)}'),
            ],
            if (_hasActions(provider, request)) ...[
              const SizedBox(height: AppSpacing.x3),
              const Divider(height: 1),
              const SizedBox(height: AppSpacing.x2),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _buildActions(context, provider, role),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _hasActions(SerfixProvider provider, SerfixRequest request) {
    return true;
  }

  List<Widget> _buildActions(
    BuildContext context,
    SerfixProvider provider,
    SerfixRole role,
  ) {
    final actions = <Widget>[];
    actions.add(OutlinedButton.icon(
      onPressed: () => _openChat(context, provider, request),
      icon: const Icon(Icons.chat_outlined, size: 17),
      label: const Text('Chat'),
    ));
    actions.add(OutlinedButton.icon(
      onPressed: () => _openAttachments(context, provider, request),
      icon: const Icon(Icons.attach_file, size: 17),
      label: const Text('Lampiran'),
    ));
    if (role == SerfixRole.admin &&
        request.status == ServiceRequestStatus.requested) {
      actions.add(OutlinedButton.icon(
        onPressed: () => _assign(context, provider, request),
        icon: const Icon(Icons.person_add_alt_1, size: 17),
        label: const Text('Tugaskan teknisi'),
      ));
    }
    if (role == SerfixRole.customer) {
      if (request.status == ServiceRequestStatus.requested ||
          request.status == ServiceRequestStatus.assigned) {
        actions.add(OutlinedButton.icon(
          onPressed: () => _reschedule(context, provider, request),
          icon: const Icon(Icons.edit_calendar_outlined, size: 17),
          label: const Text('Ubah jadwal'),
        ));
      }
      if (request.status != ServiceRequestStatus.requested &&
          request.status != ServiceRequestStatus.cancelled) {
        actions.add(OutlinedButton.icon(
          onPressed: () => _showTracking(context, provider, request),
          icon: const Icon(Icons.location_on_outlined, size: 17),
          label: const Text('Tracking'),
        ));
      }
      if ((request.status == ServiceRequestStatus.assigned ||
              request.status == ServiceRequestStatus.waitingApproval) &&
          !request.estimateApproved) {
        actions.add(FilledButton.tonalIcon(
          onPressed: () =>
              _run(context, () => provider.approveEstimate(request.id)),
          icon: const Icon(Icons.price_check, size: 17),
          label: const Text('Setujui estimasi'),
        ));
      }
      if (request.status == ServiceRequestStatus.requested ||
          request.status == ServiceRequestStatus.assigned ||
          request.status == ServiceRequestStatus.waitingApproval) {
        actions.add(TextButton.icon(
          onPressed: () => _confirmCancel(context, provider, request.id),
          icon: const Icon(Icons.cancel_outlined, size: 17),
          label: const Text('Batalkan'),
        ));
      }
      if (request.status == ServiceRequestStatus.completed &&
          request.paymentStatus != 'paid') {
        actions.add(OutlinedButton.icon(
          onPressed: () => _pay(context, provider, request),
          icon: const Icon(Icons.payments_outlined, size: 17),
          label: const Text('Bayar servis'),
        ));
      }
      if (request.status == ServiceRequestStatus.completed) {
        actions.add(OutlinedButton.icon(
          onPressed: () => _openReview(context, provider, request),
          icon: const Icon(Icons.star_outline, size: 17),
          label: const Text('Beri rating'),
        ));
        actions.add(OutlinedButton.icon(
          onPressed: () => _openInvoice(context, provider, request),
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
          label: const Text('Invoice PDF'),
        ));
      }
    }
    if (role == SerfixRole.technician) {
      if (request.status != ServiceRequestStatus.completed &&
          request.status != ServiceRequestStatus.cancelled) {
        actions.add(OutlinedButton.icon(
          onPressed: () => _updateTracking(context, provider, request),
          icon: const Icon(Icons.near_me_outlined, size: 17),
          label: const Text('Update lokasi'),
        ));
      }
      if (request.status == ServiceRequestStatus.assigned &&
          request.estimateApproved) {
        actions.add(FilledButton.tonalIcon(
          onPressed: () => _run(context, () => provider.startWork(request.id)),
          icon: const Icon(Icons.play_arrow, size: 18),
          label: const Text('Mulai servis'),
        ));
      }
      actions.add(OutlinedButton.icon(
        onPressed: () => _editWorkOrder(context, provider, request),
        icon: const Icon(Icons.assignment_outlined, size: 17),
        label: const Text('Work order'),
      ));
      if (request.status == ServiceRequestStatus.inProgress) {
        actions.add(TextButton.icon(
          onPressed: () => _confirmComplete(context, provider, request),
          icon: const Icon(Icons.task_alt, size: 17),
          label: const Text('Selesaikan servis'),
        ));
      }
    }
    return actions;
  }

  Future<void> _openChat(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    await _MessageList._openChat(context, request);
  }

  Future<void> _openInvoice(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    try {
      final invoice = await provider.getInvoice(request.id);
      if (invoice == null || !context.mounted) return;
      await Printing.layoutPdf(
        name: 'SerFix-Invoice-${request.id}.pdf',
        onLayout: (_) async {
          final pdf = pw.Document();
          final parts = (invoice['parts'] as List? ?? [])
              .whereType<Map>()
              .map(Map<String, dynamic>.from)
              .toList();
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (_) => pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('SERFIX - INVOICE',
                      style: const pw.TextStyle(
                          fontSize: 22, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 12),
                  pw.Text('Invoice: SF-${request.id}'),
                  pw.Text('Pelanggan: ${invoice['customer_name']}'),
                  pw.Text('Perangkat: ${invoice['device_name']}'),
                  pw.Text('Layanan: ${invoice['service_name']}'),
                  pw.SizedBox(height: 16),
                  ...parts.map((part) =>
                      pw.Text('- ${part['name']} x${part['quantity']} '
                          '= Rp${part['unit_price']}')),
                  pw.SizedBox(height: 16),
                  pw.Text(
                    'Total: Rp${invoice['final_amount']}',
                    style: const pw.TextStyle(
                        fontSize: 16, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 24),
                  pw.Text(
                      'Garansi dan rincian teknis tercantum pada sistem SerFix.',
                      style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
            ),
          );
          return pdf.save();
        },
      );
    } catch (error) {
      if (context.mounted) _message(context, error.toString(), error: true);
    }
  }

  Future<void> _openAttachments(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final files = Future<List<Map<String, dynamic>>>(
              () => provider.getAttachments(request.id));
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Lampiran bukti servis',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: files,
                    builder: (_, snapshot) {
                      if (!snapshot.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(18),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.data!.isEmpty) {
                        return const Text('Belum ada lampiran.');
                      }
                      return SizedBox(
                        height: 180,
                        child: ListView(
                          children: snapshot.data!
                              .map((item) => ListTile(
                                    leading: const Icon(Icons.image_outlined),
                                    title: Text(
                                        item['file_name']?.toString() ?? ''),
                                    subtitle: Text(
                                        '${item['kind']} · ${item['uploader_name']}'),
                                  ))
                              .toList(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        final picked = await ImagePicker()
                            .pickImage(source: ImageSource.gallery);
                        if (picked == null) return;
                        final bytes = await picked.readAsBytes();
                        await provider.uploadAttachment(
                          requestId: request.id,
                          kind: provider.role == SerfixRole.customer
                              ? 'damage'
                              : 'repair',
                          fileName: picked.name,
                          base64: base64Encode(bytes),
                        );
                        setSheetState(() {});
                        if (sheetContext.mounted) {
                          _message(sheetContext, 'Lampiran berhasil diunggah.');
                        }
                      },
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Tambah foto bukti'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _reschedule(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    final now = DateTime.now();
    final firstAvailableTime = now.add(const Duration(minutes: 5));
    final firstDate = DateTime(now.year, now.month, now.day);
    final initialDate = request.scheduledAt.isAfter(firstAvailableTime)
        ? request.scheduledAt
        : firstAvailableTime;
    final date = await showDatePicker(
      context: context,
      initialDate:
          DateTime(initialDate.year, initialDate.month, initialDate.day),
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 365)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDate),
    );
    if (time == null || !context.mounted) return;
    final scheduled =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!scheduled.isAfter(DateTime.now())) {
      _message(context, 'Pilih waktu setelah waktu saat ini.', error: true);
      return;
    }
    try {
      await provider.proposeReschedule(
          requestId: request.id,
          scheduledAt: scheduled,
          reason: 'Pelanggan mengusulkan jadwal baru.');
      if (context.mounted) {
        _message(context, 'Usulan jadwal dikirim untuk persetujuan.');
      }
    } catch (error) {
      if (context.mounted) _message(context, error.toString(), error: true);
    }
  }

  Future<void> _showTracking(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    try {
      final tracking = await provider.getTracking(request.id);
      if (!context.mounted) return;
      final activeStep = switch (request.status) {
        ServiceRequestStatus.completed => 2,
        ServiceRequestStatus.inProgress ||
        ServiceRequestStatus.waitingApproval =>
          1,
        _ => 0,
      };
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.x4),
            child: Builder(builder: (sheetContext) {
              final latitude = double.tryParse('${tracking?['latitude']}');
              final longitude = double.tryParse('${tracking?['longitude']}');
              final position = latitude != null && longitude != null
                  ? LatLng(latitude, longitude)
                  : null;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Progres servis',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  _ServiceTrackingStepper(activeStep: activeStep),
                  const SizedBox(height: AppSpacing.x4),
                  Row(
                    children: [
                      SerfixStatusBadge(
                        label: request.status.label,
                        color: _statusColor(
                          request.status,
                          isDark: Theme.of(sheetContext).brightness ==
                              Brightness.dark,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.schedule_outlined,
                        size: AppSpacing.iconSmall,
                        color: Theme.of(sheetContext).colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.x1),
                      Text(
                        'ETA ${tracking?['eta_minutes'] ?? '-'} menit',
                        style: Theme.of(sheetContext).textTheme.labelLarge,
                      ),
                    ],
                  ),
                  if (tracking?['note']?.toString().isNotEmpty == true) ...[
                    const SizedBox(height: AppSpacing.x3),
                    Text(
                      tracking!['note'].toString(),
                      style: Theme.of(sheetContext).textTheme.bodyMedium,
                    ),
                  ],
                  if (position != null) ...[
                    const SizedBox(height: AppSpacing.x4),
                    SizedBox(
                      height: AppSpacing.trackingMapHeight,
                      child: ClipRRect(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                        child: FlutterMap(
                          options: MapOptions(
                            initialCenter: position,
                            initialZoom: 15,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.autolog.app.autolog',
                            ),
                            MarkerLayer(markers: [
                              Marker(
                                point: position,
                                width: AppSpacing.markerSize,
                                height: AppSpacing.markerSize,
                                child: const Icon(
                                  Icons.location_pin,
                                  color: AppColors.primary,
                                  size: AppSpacing.iconExtraLarge,
                                ),
                              ),
                            ]),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              );
            }),
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) _message(context, error.toString(), error: true);
    }
  }

  Future<void> _updateTracking(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    String status = 'heading';
    final etaController = TextEditingController(text: '30');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.viewInsetsOf(sheetContext).bottom + 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Update status perjalanan',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              DropdownButtonFormField<String>(
                initialValue: status,
                items: const [
                  DropdownMenuItem(
                      value: 'heading', child: Text('Menuju lokasi')),
                  DropdownMenuItem(value: 'arrived', child: Text('Sudah tiba')),
                  DropdownMenuItem(
                      value: 'working', child: Text('Sedang bekerja')),
                  DropdownMenuItem(value: 'completed', child: Text('Selesai')),
                ],
                onChanged: (value) =>
                    setSheetState(() => status = value ?? 'heading'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: etaController,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Estimasi tiba (menit)'),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    await provider.updateTracking(
                      requestId: request.id,
                      status: status,
                      etaMinutes: int.tryParse(etaController.text),
                      note: status == 'arrived'
                          ? 'Teknisi sudah tiba di lokasi.'
                          : 'Teknisi memperbarui status perjalanan.',
                    );
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                    if (context.mounted) {
                      _message(context, 'Status lokasi diperbarui.');
                    }
                  },
                  child: const Text('Simpan status'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    etaController.dispose();
  }

  Future<void> _openReview(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    int rating = 5;
    final review = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
              18, 18, 18, MediaQuery.viewInsetsOf(sheetContext).bottom + 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Rating teknisi',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Row(
                children: List.generate(
                  5,
                  (index) => IconButton(
                    onPressed: () => setSheetState(() => rating = index + 1),
                    icon: Icon(index < rating ? Icons.star : Icons.star_border),
                    color: Colors.amber,
                  ),
                ),
              ),
              TextField(
                controller: review,
                maxLines: 3,
                decoration:
                    const InputDecoration(labelText: 'Ulasan (opsional)'),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    await provider.saveReview(
                        request.id, rating, review.text.trim());
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                    if (context.mounted) {
                      _message(context, 'Terima kasih atas ulasan Anda.');
                    }
                  },
                  child: const Text('Kirim rating'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    review.dispose();
  }
}

class _RequestFormSheet extends StatefulWidget {
  const _RequestFormSheet({this.initialCategoryId});

  final int? initialCategoryId;

  @override
  State<_RequestFormSheet> createState() => _RequestFormSheetState();
}

class _RequestFormSheetState extends State<_RequestFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _device = TextEditingController();
  final _issue = TextEditingController();
  final _address = TextEditingController();
  final _area = TextEditingController();
  int? _categoryId;
  late DateTime _scheduledAt;
  bool _saving = false;
  XFile? _photo;
  Uint8List? _photoBytes;

  @override
  void initState() {
    super.initState();
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    _scheduledAt = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9);
    final categories = context.read<SerfixProvider>().categories;
    _categoryId = widget.initialCategoryId ??
        (categories.isEmpty ? null : categories.first.id);
  }

  @override
  void dispose() {
    _device.dispose();
    _issue.dispose();
    _address.dispose();
    _area.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = context.watch<SerfixProvider>().categories;
    if (_categoryId == null && categories.isNotEmpty) {
      _categoryId = categories.first.id;
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 8, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: AppSpacing.dragHandleWidth,
                  height: AppSpacing.dragHandleHeight,
                  decoration: BoxDecoration(
                    color: AppColors.neutral300,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x4),
              Text('Ajukan layanan servis',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.x4),
              DropdownButtonFormField<int>(
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'Jenis layanan'),
                items: categories
                    .map((category) => DropdownMenuItem(
                          value: category.id,
                          child: Text(
                              '${category.name} · ${_money(category.baseFee)}'),
                        ))
                    .toList(),
                onChanged: (value) => setState(() => _categoryId = value),
                validator: (value) =>
                    value == null ? 'Pilih jenis layanan' : null,
              ),
              const SizedBox(height: AppSpacing.x2),
              _input(_device, 'Perangkat', 'Contoh: AC Daikin 1 PK'),
              _input(_issue, 'Keluhan', 'Jelaskan kendala yang dialami'),
              const SizedBox(height: AppSpacing.x3),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _pickPhoto,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(
                    _photo == null ? 'Tambah foto perangkat' : 'Ganti foto',
                  ),
                ),
              ),
              if (_photoBytes != null) ...[
                const SizedBox(height: AppSpacing.x2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: Image.memory(
                    _photoBytes!,
                    height: 144,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    semanticLabel: 'Foto perangkat yang dipilih',
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _photo = null;
                              _photoBytes = null;
                            }),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Hapus foto'),
                  ),
                ),
              ],
              _input(_address, 'Alamat servis', 'Alamat lengkap'),
              _input(_area, 'Area layanan', 'Contoh: Bandung'),
              const SizedBox(height: AppSpacing.x2),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: const Text('Jadwal pilihan'),
                subtitle: Text(_dateTime(_scheduledAt)),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickSchedule,
              ),
              const _InfoTile(
                icon: Icons.price_check_outlined,
                title: 'Biaya transparan',
                subtitle:
                    'Estimasi awal terlihat sebelum servis. Perubahan harga menunggu persetujuan Anda.',
              ),
              const SizedBox(height: AppSpacing.x3),
              SerfixPrimaryButton(
                label: 'Kirim pengajuan',
                icon: Icons.send_outlined,
                isLoading: _saving,
                onPressed: _saving || categories.isEmpty ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _input(TextEditingController controller, String label, String hint) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          controller: controller,
          decoration: InputDecoration(labelText: label, hintText: hint),
          validator: (value) =>
              value == null || value.trim().isEmpty ? 'Wajib diisi' : null,
        ),
      );

  Future<void> _pickPhoto() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 84,
      );
      if (photo == null || !mounted) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _photoBytes = bytes;
      });
    } catch (error) {
      if (mounted) {
        _message(context, 'Foto belum dapat dipilih: $error', error: true);
      }
    }
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (!mounted || time == null) return;
    setState(() => _scheduledAt =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final provider = context.read<SerfixProvider>();
      final existingIds =
          provider.requests.map((request) => request.id).toSet();
      final categoryId = _categoryId!;
      final deviceName = _device.text.trim();
      final issue = _issue.text.trim();
      final address = _address.text.trim();
      final area = _area.text.trim();
      await provider.createRequest(
        categoryId: categoryId,
        deviceName: deviceName,
        issue: issue,
        address: address,
        area: area,
        scheduledAt: _scheduledAt,
      );
      if (!mounted) return;
      String? photoMessage;
      final photo = _photo;
      final photoBytes = _photoBytes;
      if (photo != null && photoBytes != null) {
        final createdRequests = provider.requests
            .where(
              (request) =>
                  !existingIds.contains(request.id) &&
                  request.categoryId == categoryId &&
                  request.device == deviceName &&
                  request.issue == issue &&
                  request.address == address &&
                  request.area == area,
            )
            .toList();
        if (createdRequests.isEmpty) {
          photoMessage =
              'Pengajuan berhasil, tetapi foto belum tertaut. Anda dapat '
              'menambahkannya dari detail layanan.';
        } else {
          createdRequests.sort((a, b) => b.id.compareTo(a.id));
          try {
            await provider.uploadAttachment(
              requestId: createdRequests.first.id,
              kind: 'customer_evidence',
              fileName: photo.name,
              base64: base64Encode(photoBytes),
            );
          } catch (error) {
            photoMessage =
                'Pengajuan berhasil, tetapi foto belum terunggah: $error';
          }
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      _message(
        context,
        photoMessage ?? 'Pengajuan servis berhasil dikirim.',
        error: photoMessage != null,
      );
    } catch (error) {
      if (mounted) _message(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _WarrantyList extends StatelessWidget {
  const _WarrantyList();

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
          Text('Garansi dan klaim',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Riwayat masa garansi servis dan status klaim.'),
          const SizedBox(height: 14),
          if (warranties.isEmpty)
            const _InfoTile(
              icon: Icons.verified_user_outlined,
              title: 'Belum ada garansi',
              subtitle: 'Garansi servis akan muncul setelah pekerjaan selesai.',
            )
          else
            ...warranties.map((warranty) {
              final claimId = (warranty['claim_id'] as num?)?.toInt();
              final claimStatus = warranty['claim_status'] as String?;
              final warrantyEnd =
                  DateTime.tryParse(warranty['ends_at']?.toString() ?? '');
              final active = warranty['status'] == 'active' &&
                  warrantyEnd != null &&
                  !DateUtils.dateOnly(warrantyEnd)
                      .isBefore(DateUtils.dateOnly(DateTime.now()));
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified_user,
                              color: Color(0xFF0F8B80)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${warranty['service_name'] ?? 'Layanan servis'} · ${warranty['device_name'] ?? ''}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          _MiniTag(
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
                          'Berlaku ${warranty['starts_at']} sampai ${warranty['ends_at']}'),
                      Text(warranty['terms'] as String? ?? ''),
                      if (warranty['claim_description'] != null) ...[
                        const SizedBox(height: 6),
                        Text('Klaim: ${warranty['claim_description']}'),
                        Text('Status klaim: ${claimStatus ?? '—'}'),
                      ],
                      if (role == SerfixRole.customer &&
                          active &&
                          claimStatus != 'pending') ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => _claimWarranty(
                            context,
                            provider,
                            (warranty['id'] as num).toInt(),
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
                              onPressed: () => _run(
                                context,
                                () => provider.decideWarrantyClaim(
                                    claimId, 'approved', ''),
                              ),
                              child: const Text('Setujui klaim'),
                            ),
                            OutlinedButton(
                              onPressed: () => _run(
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

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.user});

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
                        : _roleIcon(role),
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
          _InventoryList(parts: provider.parts),
        ],
        if (role == SerfixRole.customer && user?.isGuest != true) ...[
          const SizedBox(height: AppSpacing.x4),
          _AssetList(assets: provider.assets, categories: provider.categories),
        ],
        if (user?.isGuest == true) ...[
          const SizedBox(height: AppSpacing.x4),
          const _InfoTile(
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
          _TechnicianReportList(report: provider.technicianReport),
          const SizedBox(height: AppSpacing.x4),
          _PaymentList(payments: provider.payments, canVerify: true),
          const SizedBox(height: AppSpacing.x4),
          _InventoryList(
            parts: provider.parts,
            canEdit: role == SerfixRole.admin,
          ),
          if (role == SerfixRole.admin) ...[
            const SizedBox(height: AppSpacing.x4),
            const _AreaManagementList(),
          ],
          if (role == SerfixRole.admin) ...[
            const SizedBox(height: AppSpacing.x4),
            _StaffList(staff: provider.staff, categories: provider.categories),
          ],
        ],
        const SizedBox(height: AppSpacing.x6),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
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

class _AreaManagementList extends StatefulWidget {
  const _AreaManagementList();

  @override
  State<_AreaManagementList> createState() => _AreaManagementListState();
}

class _AreaManagementListState extends State<_AreaManagementList> {
  List<Map<String, dynamic>> _areas = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final areas = await context.read<SerfixProvider>().getServiceAreas();
      if (mounted) setState(() => _areas = areas);
    } catch (error) {
      if (mounted) _message(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit({Map<String, dynamic>? area}) async {
    final name = TextEditingController(text: area?['name']?.toString() ?? '');
    final radius = TextEditingController(
        text: area?['radius_km']?.toString() ?? '10');
    final fee = TextEditingController(
        text: area?['travel_fee']?.toString() ?? '0');
    final opening =
        TextEditingController(text: area?['opening_time']?.toString() ?? '08:00');
    final closing =
        TextEditingController(text: area?['closing_time']?.toString() ?? '17:00');
    final days = TextEditingController(
        text: area?['operating_days']?.toString() ?? 'Senin-Sabtu');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(area == null ? 'Tambah area' : 'Ubah area'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  decoration:
                      const InputDecoration(labelText: 'Nama kota/area')),
              TextField(
                  controller: radius,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Radius layanan (km)')),
              TextField(
                  controller: fee,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Biaya perjalanan')),
              TextField(
                  controller: opening,
                  decoration:
                      const InputDecoration(labelText: 'Jam buka (HH:mm)')),
              TextField(
                  controller: closing,
                  decoration:
                      const InputDecoration(labelText: 'Jam tutup (HH:mm)')),
              TextField(
                  controller: days,
                  decoration:
                      const InputDecoration(labelText: 'Hari operasional')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (saved == true && mounted) {
      final radiusKm = int.tryParse(radius.text);
      final travelFee = double.tryParse(fee.text);
      if (name.text.trim().isEmpty || radiusKm == null || travelFee == null) {
        _message(context, 'Data area tidak valid.', error: true);
      } else {
        await _run(
          context,
          () => context.read<SerfixProvider>().saveServiceArea(
                id: area == null ? null : (area['id'] as num).toInt(),
                name: name.text.trim(),
                radiusKm: radiusKm,
                travelFee: travelFee,
                openingTime: opening.text.trim(),
                closingTime: closing.text.trim(),
                operatingDays: days.text.trim(),
              ),
        );
        await _load();
      }
    }
    name.dispose();
    radius.dispose();
    fee.dispose();
    opening.dispose();
    closing.dispose();
    days.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                    child: _SectionHeading(title: 'Area layanan')),
                IconButton(
                    tooltip: 'Tambah area',
                    onPressed: () => _edit(),
                    icon: const Icon(Icons.add_location_alt_outlined)),
              ],
            ),
            if (_loading)
              const LinearProgressIndicator()
            else if (_areas.isEmpty)
              const Text('Belum ada area layanan.')
            else
              ..._areas.map((area) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text(area['name']?.toString() ?? ''),
                    subtitle: Text(
                        '${area['radius_km']} km · ${area['opening_time']}–${area['closing_time']} · ${area['operating_days']}'),
                    trailing: Text(_money(
                        double.tryParse('${area['travel_fee']}') ?? 0)),
                    onTap: () => _edit(area: area),
                  )),
          ],
        ),
      ),
    );
  }
}

class _AssetList extends StatelessWidget {
  const _AssetList({required this.assets, required this.categories});

  final List<Map<String, dynamic>> assets;
  final List<ServiceCategory> categories;

  Future<void> _addAsset(BuildContext context) async {
    final provider = context.read<SerfixProvider>();
    final name = TextEditingController();
    final brand = TextEditingController();
    final model = TextEditingController();
    final serial = TextEditingController();
    int? categoryId;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Tambah aset/ perangkat'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nama aset')),
                TextField(
                    controller: brand,
                    decoration: const InputDecoration(labelText: 'Merek')),
                TextField(
                    controller: model,
                    decoration: const InputDecoration(labelText: 'Model')),
                TextField(
                    controller: serial,
                    decoration: const InputDecoration(labelText: 'Nomor seri')),
                DropdownButtonFormField<int>(
                  initialValue: categoryId,
                  decoration:
                      const InputDecoration(labelText: 'Kategori layanan'),
                  items: categories
                      .map((category) => DropdownMenuItem(
                          value: category.id, child: Text(category.name)))
                      .toList(),
                  onChanged: (value) => setState(() => categoryId = value),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (result == true && context.mounted) {
      await _run(
          context,
          () => provider.saveAsset(
                name: name.text.trim(),
                categoryId: categoryId,
                brand: brand.text.trim(),
                model: model.text.trim(),
                serialNumber: serial.text.trim(),
              ));
    }
    name.dispose();
    brand.dispose();
    model.dispose();
    serial.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: _SectionHeading(title: 'Perangkat saya')),
                IconButton(
                  tooltip: 'Tambah aset',
                  onPressed: () => _addAsset(context),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (assets.isEmpty)
              const Text('Belum ada perangkat yang didaftarkan.')
            else
              ...assets.map((asset) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.devices_outlined),
                    title: Text(asset['name']?.toString() ?? ''),
                    subtitle: Text(
                        '${asset['brand'] ?? ''} ${asset['model'] ?? ''} · '
                        'Nomor seri: ${asset['serial_number']?.toString().isNotEmpty == true ? asset['serial_number'] : '-'} · '
                        'Layanan berikutnya: ${asset['next_service_at'] ?? 'belum dijadwalkan'}'),
                    trailing: IconButton(
                      tooltip: 'Tampilkan QR aset',
                      icon: const Icon(Icons.qr_code_2),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: Text(asset['name']?.toString() ?? 'QR aset'),
                          content: SizedBox(
                            width: 220,
                            height: 220,
                            child: QrImageView(
                              data:
                                  'SERFIX-ASSET-${asset['id']}-${asset['serial_number'] ?? ''}',
                              size: 220,
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Tutup'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}

class _TechnicianReportList extends StatelessWidget {
  const _TechnicianReportList({required this.report});

  final List<Map<String, dynamic>> report;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionHeading(title: 'Performa teknisi'),
            if (report.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Belum ada data performa teknisi.'),
              )
            else
              ...report.map((item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.engineering_outlined),
                    title: Text(item['name']?.toString() ?? ''),
                    subtitle: Text('${item['completed_jobs']} servis · '
                        'Rating ${(double.tryParse('${item['average_rating']}') ?? 0).toStringAsFixed(1)}'),
                    trailing: Text(
                      _money(double.tryParse('${item['revenue']}') ?? 0),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}

class _PaymentList extends StatelessWidget {
  const _PaymentList({required this.payments, required this.canVerify});

  final List<Map<String, dynamic>> payments;
  final bool canVerify;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<SerfixProvider>();
    final pending =
        payments.where((payment) => payment['status'] == 'pending').toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionHeading(title: 'Verifikasi pembayaran'),
            if (pending.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Tidak ada pembayaran yang menunggu verifikasi.'),
              )
            else
              ...pending.map((payment) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        '${payment['customer_name']} · ${_money(double.tryParse('${payment['amount']}') ?? 0)}'),
                    subtitle: Text(
                        '${payment['method']} · ${payment['reference'] ?? 'Tanpa referensi'}'),
                    trailing: canVerify
                        ? IconButton(
                            tooltip: 'Tandai sudah diverifikasi',
                            onPressed: () => _run(
                              context,
                              () => provider.verifyPayment(
                                  (payment['id'] as num).toInt(), 'paid'),
                            ),
                            icon: const Icon(Icons.check_circle_outline),
                          )
                        : null,
                  )),
            if (pending.isNotEmpty)
              const Text(
                'Pastikan dana benar-benar diterima sebelum menandai pembayaran lunas.',
                style: TextStyle(fontSize: 11, color: Color(0xFF72808C)),
              ),
          ],
        ),
      ),
    );
  }
}

class _InventoryList extends StatelessWidget {
  const _InventoryList({required this.parts, this.canEdit = false});

  final List<SerfixPart> parts;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: _SectionHeading(title: 'Stok sparepart')),
                if (canEdit)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Riwayat dan transaksi stok',
                        onPressed: () => _openStockTransactions(context),
                        icon: const Icon(Icons.receipt_long_outlined),
                      ),
                      IconButton(
                        tooltip: 'Tambah sparepart',
                        onPressed: () => _editPart(context),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
              ],
            ),
            if (parts.isEmpty)
              const Text('Belum ada data sparepart.')
            else
              ...parts.map((part) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.build_outlined),
                    title: Text(part.name),
                    subtitle: Text('${part.sku} · ${_money(part.unitPrice)}'),
                    trailing: Text(
                      '${part.stock} unit',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: part.stock <= part.minimumStock
                            ? Colors.deepOrange
                            : null,
                      ),
                    ),
                    onTap:
                        canEdit ? () => _editPart(context, part: part) : null,
                  )),
          ],
        ),
      ),
    );
  }
}

class _StaffList extends StatelessWidget {
  const _StaffList({required this.staff, required this.categories});

  final List<Map<String, dynamic>> staff;
  final List<ServiceCategory> categories;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: _SectionHeading(title: 'Akun staf')),
                IconButton(
                  tooltip: 'Tambah akun staf',
                  onPressed: () => _createStaff(context, categories),
                  icon: const Icon(Icons.person_add_alt_1),
                ),
              ],
            ),
            if (staff.isEmpty)
              const Text('Belum ada akun staf.')
            else
              ...staff.map((member) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(_roleIcon(_roleFromString(
                        member['role'] as String? ?? 'manager'))),
                    title: Text(member['name'] as String? ?? ''),
                    subtitle: Text(
                        '${member['role']} · ${member['service_area'] ?? member['email']}'),
                  )),
            const Text(
              'Peran pelanggan dibuat melalui registrasi; akun teknisi/admin/manajer dikelola di sini.',
              style: TextStyle(fontSize: 11, color: Color(0xFF72808C)),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkOrderDialog extends StatefulWidget {
  const _WorkOrderDialog({required this.request});

  final SerfixRequest request;

  @override
  State<_WorkOrderDialog> createState() => _WorkOrderDialogState();
}

class _WorkOrderDialogState extends State<_WorkOrderDialog> {
  late final TextEditingController _diagnosis;
  late final TextEditingController _description;
  late final TextEditingController _notes;
  final Map<int, int> _selected = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _diagnosis = TextEditingController(text: widget.request.diagnosis ?? '');
    _description =
        TextEditingController(text: widget.request.workDescription ?? '');
    _notes = TextEditingController(text: widget.request.technicianNotes ?? '');
    for (final part in widget.request.parts) {
      final id = (part['id'] as num?)?.toInt();
      final quantity = (part['quantity'] as num?)?.toInt();
      if (id != null && quantity != null && quantity > 0) {
        _selected[id] = quantity;
      }
    }
  }

  @override
  void dispose() {
    _diagnosis.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parts = context.watch<SerfixProvider>().parts;
    return AlertDialog(
      title: Text('Work order #${widget.request.id}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogInput(_diagnosis, 'Diagnosis'),
              _dialogInput(_description, 'Pekerjaan yang dilakukan'),
              _dialogInput(_notes, 'Catatan teknisi', maxLines: 2),
              const SizedBox(height: 8),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Sparepart',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (parts.isEmpty)
                const Text('Belum ada stok sparepart untuk dipilih.')
              else
                ...parts.map((part) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _selected.containsKey(part.id),
                      title: Text(part.name),
                      subtitle: Text(
                          '${part.stock} tersedia · ${_money(part.unitPrice)}'),
                      onChanged: part.stock <= 0
                          ? null
                          : (selected) => setState(() {
                                if (selected == true) {
                                  _selected[part.id] = 1;
                                } else {
                                  _selected.remove(part.id);
                                }
                              }),
                    )),
              for (final id in _selected.keys.toList())
                Row(
                  children: [
                    Expanded(
                      child: Text(parts
                              .where((part) => part.id == id)
                              .map((part) => part.name)
                              .firstOrNull ??
                          'Sparepart $id'),
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        final value = _selected[id] ?? 1;
                        if (value > 1) _selected[id] = value - 1;
                      }),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text('${_selected[id]}'),
                    IconButton(
                      onPressed: () => setState(
                          () => _selected[id] = (_selected[id] ?? 0) + 1),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan work order'),
        ),
      ],
    );
  }

  Widget _dialogInput(TextEditingController controller, String label,
          {int maxLines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          maxLines: maxLines,
          decoration: InputDecoration(labelText: label),
        ),
      );

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await context.read<SerfixProvider>().saveWorkOrder(
            requestId: widget.request.id,
            diagnosis: _diagnosis.text.trim(),
            description: _description.text.trim(),
            notes: _notes.text.trim(),
            parts: _selected.entries
                .map((entry) => {
                      'part_id': entry.key,
                      'quantity': entry.value,
                    })
                .toList(),
          );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) _message(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _AssignmentDialog extends StatefulWidget {
  const _AssignmentDialog({required this.request});

  final SerfixRequest request;

  @override
  State<_AssignmentDialog> createState() => _AssignmentDialogState();
}

class _AssignmentDialogState extends State<_AssignmentDialog> {
  late DateTime _scheduledAt;
  late Future<List<SerfixTechnician>> _technicians;
  int? _technicianId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _scheduledAt = widget.request.scheduledAt;
    _loadTechnicians();
  }

  void _loadTechnicians() {
    _technicians = context
        .read<SerfixProvider>()
        .findAvailableTechnicians(widget.request, _scheduledAt);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Tugaskan teknisi'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.request.service} · ${widget.request.area}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Jadwal'),
                subtitle: Text(_dateTime(_scheduledAt)),
                trailing: const Icon(Icons.edit_calendar_outlined),
                onTap: _pickSchedule,
              ),
              FutureBuilder<List<SerfixTechnician>>(
                future: _technicians,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Column(
                      children: [
                        SerfixSkeleton(height: AppSpacing.serviceIconBox),
                        SizedBox(height: AppSpacing.x2),
                        SerfixSkeleton(height: AppSpacing.serviceIconBox),
                      ],
                    );
                  }
                  if (snapshot.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Teknisi belum dapat dimuat. Periksa koneksi lalu '
                          'coba lagi.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        TextButton.icon(
                          onPressed: () => setState(_loadTechnicians),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Coba lagi'),
                        ),
                      ],
                    );
                  }
                  final available = snapshot.data ?? [];
                  if (available.isEmpty) {
                    return const Text(
                      'Tidak ada teknisi sesuai keahlian dan area pada jadwal '
                      'ini. Pilih waktu lain atau hubungi SerFix.',
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: available.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: AppSpacing.x2),
                      itemBuilder: (context, index) {
                        final technician = available[index];
                        return _TechnicianOptionCard(
                          technician: technician,
                          selected: _technicianId == technician.id,
                          onTap: () => setState(
                            () => _technicianId = technician.id,
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: _saving || _technicianId == null ? null : _assign,
            child: Text(_saving ? 'Menyimpan...' : 'Konfirmasi'),
          ),
        ],
      );

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt.isBefore(now) ? now : _scheduledAt,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 1),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (!mounted || time == null) return;
    setState(() {
      _scheduledAt =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _technicianId = null;
      _loadTechnicians();
    });
  }

  Future<void> _assign() async {
    setState(() => _saving = true);
    try {
      await context.read<SerfixProvider>().assignRequest(
            requestId: widget.request.id,
            technicianId: _technicianId!,
            scheduledAt: _scheduledAt,
          );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) _message(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _TechnicianOptionCard extends StatelessWidget {
  const _TechnicianOptionCard({
    required this.technician,
    required this.selected,
    required this.onTap,
  });

  final SerfixTechnician technician;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final border = theme.brightness == Brightness.light
        ? AppColors.neutral200
        : AppColors.darkBorder;

    return Semantics(
      button: true,
      selected: selected,
      label: '${technician.name}, ${technician.area}, ${technician.skills}',
      child: Material(
        color: selected
            ? accent.withValues(alpha: 0.08)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: Container(
            constraints:
                const BoxConstraints(minHeight: AppSpacing.tapTarget + 8),
            padding: const EdgeInsets.all(AppSpacing.x3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(
                color: selected ? accent : border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: AppSpacing.serviceIconBox,
                  height: AppSpacing.serviceIconBox,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.engineering_outlined,
                    color: accent,
                  ),
                ),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        technician.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        technician.area,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                      if (technician.skills.isNotEmpty)
                        Text(
                          technician.skills,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? accent : AppColors.neutral400,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(AppSpacing.x4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.secondary, AppColors.primary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
                child: CustomPaint(painter: _BreezePainter())),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x2,
                        vertical: AppSpacing.x1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Text(
                        'SERFIX CARE',
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: Colors.white,
                                  letterSpacing: 0.7,
                                ),
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.verified_user_outlined,
                      color: AppColors.accent,
                      size: AppSpacing.iconMedium,
                    ),
                    const SizedBox(width: AppSpacing.x1),
                    Text(
                      'TERVERIFIKASI',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Colors.white,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: Colors.white,
                                  height: 1.08,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.x2),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.84),
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x2),
                    Semantics(
                      image: true,
                      label: 'Maskot teknisi SerFix di samping unit AC',
                      child: const _AirConditionerIllustration(),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x3),
                SizedBox(
                  height: AppSpacing.tapTarget,
                  child: FilledButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      onPressed();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.secondary,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                    ),
                    icon: const Icon(
                      Icons.arrow_forward_rounded,
                      size: AppSpacing.iconSmall,
                    ),
                    label: Text(buttonLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
}

class _AirConditionerIllustration extends StatelessWidget {
  const _AirConditionerIllustration();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: AppSpacing.homeHeroArtWidth,
        height: AppSpacing.homeHeroArtHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _AirConditionerPainter()),
            ),
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                width: AppSpacing.quickActionIconBox,
                height: AppSpacing.quickActionIconBox,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.secondary, width: 2),
                ),
                child: const Icon(
                  Icons.ac_unit_rounded,
                  color: AppColors.secondary,
                  size: AppSpacing.iconMedium,
                ),
              ),
            ),
            Positioned(
              left: 0,
              bottom: 1,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.secondary, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.secondary.withValues(alpha: 0.18),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.engineering_rounded,
                  color: AppColors.secondary,
                  size: 30,
                ),
              ),
            ),
          ],
        ),
      );
}

class _AirConditionerPainter extends CustomPainter {
  const _AirConditionerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.08,
        size.height * 0.22,
        size.width * 0.78,
        size.height * 0.42,
      ),
      Radius.circular(size.height * 0.1),
    );
    canvas.drawRRect(
      unit.shift(Offset(0, size.height * 0.04)),
      Paint()
        ..color = AppColors.neutral900.withValues(alpha: 0.20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      unit,
      Paint()..color = const Color(0xFFF6FAFB),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.16,
          size.height * 0.3,
          size.width * 0.62,
          size.height * 0.06,
        ),
        Radius.circular(size.height * 0.03),
      ),
      Paint()..color = AppColors.neutral200,
    );
    final ventPaint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = size.height * 0.025
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 3; index++) {
      final y = size.height * (0.72 + index * 0.11);
      final breeze = ui.Path()
        ..moveTo(size.width * 0.24, y)
        ..cubicTo(
          size.width * 0.40,
          y + size.height * 0.04,
          size.width * 0.62,
          y - size.height * 0.05,
          size.width * 0.88,
          y,
        );
      canvas.drawPath(
        breeze,
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.9 - index * 0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.height * 0.035
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(
      Offset(size.width * 0.76, size.height * 0.29),
      size.height * 0.018,
      ventPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _AirConditionerPainter oldDelegate) => false;
}

class _BreezePainter extends CustomPainter {
  const _BreezePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSpacing.x1;
    for (var index = 0; index < 3; index++) {
      final path = ui.Path()
        ..moveTo(size.width * 0.38, size.height * (0.30 + index * 0.1))
        ..cubicTo(
          size.width * 0.58,
          size.height * (0.12 + index * 0.1),
          size.width * 0.78,
          size.height * (0.48 + index * 0.1),
          size.width,
          size.height * (0.22 + index * 0.1),
        );
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BreezePainter oldDelegate) => false;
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

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: AppSpacing.x1,
            height: AppSpacing.iconMedium,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            ),
          ),
          const SizedBox(width: AppSpacing.x2),
          Flexible(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ],
      );
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          minVerticalPadding: AppSpacing.x3,
          leading: Icon(icon, color: AppColors.primary),
          title: Text(title, style: Theme.of(context).textTheme.titleSmall),
          subtitle: Text(subtitle),
        ),
      );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: const Color(0xFF72808C)),
          const SizedBox(width: 7),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
        ],
      );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ServiceRequestStatus status;

  @override
  Widget build(BuildContext context) {
    return SerfixStatusBadge(
      label: status.label,
      color: _statusColor(
        status,
        isDark: Theme.of(context).brightness == Brightness.dark,
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppColors.primary),
            const SizedBox(width: AppSpacing.x1),
            Text(text,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.primary,
                    )),
          ],
        ),
      );
}

Future<void> _showRequestForm(
  BuildContext context, {
  int? initialCategoryId,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RequestFormSheet(initialCategoryId: initialCategoryId),
    );

Future<void> _assign(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _AssignmentDialog(request: request),
    );

Future<void> _editWorkOrder(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) =>
    showDialog<void>(
      context: context,
      builder: (_) => _WorkOrderDialog(request: request),
    );

Future<void> _run(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    if (context.mounted) _message(context, 'Perubahan berhasil disimpan.');
  } catch (error) {
    if (context.mounted) _message(context, error.toString(), error: true);
  }
}

Future<void> _confirmCancel(
  BuildContext context,
  SerfixProvider provider,
  int requestId,
) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Batalkan pengajuan?'),
      content: const Text('Pengajuan servis ini akan dibatalkan.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Batalkan'),
        ),
      ],
    ),
  );
  if (confirm == true && context.mounted) {
    await _run(context, () => provider.cancelRequest(requestId));
  }
}

Future<void> _confirmComplete(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Selesaikan servis?'),
      content: const Text(
          'Work order akan ditutup, nilai akhir dikunci, dan garansi diterbitkan bila tersedia.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Selesaikan'),
        ),
      ],
    ),
  );
  if (confirm == true && context.mounted) {
    await _run(context, () => provider.completeWork(request.id));
  }
}

Future<void> _pay(
  BuildContext context,
  SerfixProvider provider,
  SerfixRequest request,
) async {
  String method = 'bank_transfer';
  final reference = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(
            'Pembayaran ${_money(request.finalAmount ?? request.estimate)}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: method,
              decoration: const InputDecoration(labelText: 'Metode'),
              items: const [
                DropdownMenuItem(
                    value: 'bank_transfer', child: Text('Transfer bank')),
                DropdownMenuItem(value: 'qr', child: Text('QR')),
                DropdownMenuItem(value: 'cash', child: Text('Tunai')),
              ],
              onChanged: (value) => setState(() => method = value!),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reference,
              decoration: const InputDecoration(
                labelText: 'Nomor referensi (opsional)',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'QR adalah integrasi gateway/QRIS. Referensi dibuat otomatis jika dikosongkan.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Kirim pembayaran'),
          ),
        ],
      ),
    ),
  );
  if (result == true && context.mounted) {
    if (method == 'qr') {
      await _run(context, () async {
        final transaction =
            await provider.createGatewayPayment(request.id, 'qris');
        if (context.mounted) {
          showDialog<void>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Pembayaran QRIS'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Referensi: ${transaction['gateway_reference']}'),
                  Text(
                      'Jumlah: ${_money((transaction['amount'] as num?)?.toDouble() ?? 0)}'),
                  const SizedBox(height: 8),
                  const Text(
                    'Gateway siap menerima webhook pembayaran. Sambungkan provider QRIS nyata pada konfigurasi backend sebelum produksi.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Tutup'),
                ),
              ],
            ),
          );
        }
      });
    } else {
      await _run(
        context,
        () => provider.createPayment(request.id, method, reference.text.trim()),
      );
    }
  }
  reference.dispose();
}

Future<void> _claimWarranty(
  BuildContext context,
  SerfixProvider provider,
  int warrantyId,
) async {
  final description = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Ajukan klaim garansi'),
      content: TextField(
        controller: description,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Jelaskan kendala',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Kirim klaim'),
        ),
      ],
    ),
  );
  if (result == true && context.mounted && description.text.trim().isNotEmpty) {
    await _run(
      context,
      () => provider.claimWarranty(warrantyId, description.text.trim()),
    );
  }
  description.dispose();
}

Future<void> _openStockTransactions(BuildContext context) async {
  final provider = context.read<SerfixProvider>();
  final transactions = await provider.getStockTransactions();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 620),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                        child: _SectionHeading(
                            title: 'Transaksi dan riwayat stok')),
                    IconButton(
                      tooltip: 'Catat transaksi',
                      onPressed: () async {
                        await _recordStockTransaction(sheetContext, provider);
                        final updated =
                            await provider.getStockTransactions();
                        setSheetState(() => transactions
                          ..clear()
                          ..addAll(updated));
                      },
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (transactions.isEmpty)
                  const Text('Belum ada transaksi stok.')
                else
                  Expanded(
                    child: ListView(
                      shrinkWrap: true,
                      children: transactions
                          .map((item) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.swap_horiz),
                                title: Text(
                                    item['part_name']?.toString() ?? 'Sparepart'),
                                subtitle: Text(
                                    '${item['type']} · ${item['quantity']} unit · ${item['notes'] ?? ''}'),
                                trailing: Text(
                                    item['created_at']?.toString() ?? ''),
                              ))
                          .toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _recordStockTransaction(
    BuildContext context, SerfixProvider provider) async {
  int? partId;
  String type = 'in';
  final quantity = TextEditingController(text: '1');
  final cost = TextEditingController(text: '0');
  final reference = TextEditingController();
  final notes = TextEditingController();
  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: const Text('Catat transaksi stok'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: partId,
                decoration:
                    const InputDecoration(labelText: 'Sparepart'),
                items: provider.parts
                    .map((part) => DropdownMenuItem(
                        value: part.id, child: Text(part.name)))
                    .toList(),
                onChanged: (value) => setState(() => partId = value),
              ),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Jenis'),
                items: const [
                  DropdownMenuItem(value: 'in', child: Text('Masuk')),
                  DropdownMenuItem(value: 'out', child: Text('Keluar')),
                  DropdownMenuItem(value: 'adjustment', child: Text('Penyesuaian')),
                  DropdownMenuItem(value: 'return', child: Text('Retur')),
                ],
                onChanged: (value) => setState(() => type = value!),
              ),
              TextField(
                  controller: quantity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Jumlah / stok baru')),
              TextField(
                  controller: cost,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Nilai satuan')),
              TextField(
                  controller: reference,
                  decoration: const InputDecoration(labelText: 'Referensi')),
              TextField(
                  controller: notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Catatan')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan')),
        ],
      ),
    ),
  );
  if (saved == true && context.mounted) {
    final amount = int.tryParse(quantity.text);
    final unitCost = double.tryParse(cost.text);
    if (partId == null || amount == null || unitCost == null) {
      _message(context, 'Data transaksi stok tidak valid.', error: true);
    } else {
      await _run(
        context,
        () => provider.adjustStock(
          partId: partId!,
          type: type,
          quantity: amount,
          unitCost: unitCost,
          reference: reference.text.trim(),
          notes: notes.text.trim(),
        ),
      );
    }
  }
  quantity.dispose();
  cost.dispose();
  reference.dispose();
  notes.dispose();
}

Future<void> _editPart(BuildContext context, {SerfixPart? part}) async {
  final provider = context.read<SerfixProvider>();
  final sku = TextEditingController(text: part?.sku ?? '');
  final name = TextEditingController(text: part?.name ?? '');
  final stock = TextEditingController(text: part?.stock.toString() ?? '0');
  final minimumStock =
      TextEditingController(text: part?.minimumStock.toString() ?? '3');
  final price =
      TextEditingController(text: part?.unitPrice.toStringAsFixed(0) ?? '0');
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(part == null ? 'Tambah sparepart' : 'Ubah sparepart'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
              controller: sku,
              decoration: const InputDecoration(labelText: 'SKU')),
          TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama')),
          TextField(
              controller: stock,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Stok')),
          TextField(
              controller: minimumStock,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Stok minimum')),
          TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Harga satuan')),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
  if (result == true && context.mounted) {
    final count = int.tryParse(stock.text);
    final minimum = int.tryParse(minimumStock.text);
    final unitPrice = double.tryParse(price.text);
    if (count == null ||
        minimum == null ||
        unitPrice == null ||
        sku.text.trim().isEmpty ||
        name.text.trim().isEmpty) {
      _message(context, 'SKU, nama, stok, dan harga harus valid.', error: true);
    } else {
      await _run(
        context,
        () => provider.savePart(
          id: part?.id,
          sku: sku.text.trim(),
          name: name.text.trim(),
          stock: count,
          unitPrice: unitPrice,
          minimumStock: minimum,
        ),
      );
    }
  }
  sku.dispose();
  name.dispose();
  stock.dispose();
  minimumStock.dispose();
  price.dispose();
}

Future<void> _createStaff(
  BuildContext context,
  List<ServiceCategory> categories,
) async {
  final provider = context.read<SerfixProvider>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final area = TextEditingController();
  final phone = TextEditingController();
  String role = 'technician';
  final skills = <int>{};
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Buat akun staf'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nama')),
                TextField(
                    controller: email,
                    decoration: const InputDecoration(labelText: 'Email')),
                TextField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Password (min. 8 karakter)')),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Peran'),
                  items: const [
                    DropdownMenuItem(
                        value: 'technician', child: Text('Teknisi')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'manager', child: Text('Manajer')),
                  ],
                  onChanged: (value) => setState(() => role = value!),
                ),
                if (role == 'technician') ...[
                  TextField(
                      controller: area,
                      decoration:
                          const InputDecoration(labelText: 'Area layanan')),
                  TextField(
                      controller: phone,
                      decoration:
                          const InputDecoration(labelText: 'Nomor telepon')),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('Keahlian teknisi'),
                    ),
                  ),
                  ...categories.map((category) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: skills.contains(category.id),
                        title: Text(category.name),
                        onChanged: (selected) => setState(() {
                          if (selected == true) {
                            skills.add(category.id);
                          } else {
                            skills.remove(category.id);
                          }
                        }),
                      )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Buat akun'),
          ),
        ],
      ),
    ),
  );
  if (result == true && context.mounted) {
    await _run(
      context,
      () => provider.createStaff(
        name: name.text.trim(),
        email: email.text.trim(),
        password: password.text,
        role: role,
        area: area.text.trim(),
        phone: phone.text.trim(),
        skills: skills.toList(),
      ),
    );
  }
  name.dispose();
  email.dispose();
  password.dispose();
  area.dispose();
  phone.dispose();
}

IconData _roleIcon(SerfixRole role) => switch (role) {
      SerfixRole.customer => Icons.person_outline,
      SerfixRole.technician => Icons.engineering_outlined,
      SerfixRole.admin => Icons.manage_accounts_outlined,
      SerfixRole.manager => Icons.analytics_outlined,
    };

Color _statusColor(ServiceRequestStatus status, {bool isDark = false}) =>
    switch (status) {
      ServiceRequestStatus.requested ||
      ServiceRequestStatus.waitingApproval =>
        isDark ? const Color(0xFFFFBE6B) : AppColors.warning,
      ServiceRequestStatus.assigned =>
        isDark ? const Color(0xFF8CC8FF) : AppColors.secondary,
      ServiceRequestStatus.inProgress =>
        isDark ? AppColors.accent : AppColors.primary,
      ServiceRequestStatus.completed =>
        isDark ? const Color(0xFF55D6A4) : AppColors.success,
      ServiceRequestStatus.cancelled =>
        isDark ? AppColors.neutral300 : AppColors.neutral500,
    };

IconData _categoryIcon(String name) {
  final value = name.toLowerCase();
  if (RegExp(r'\bac\b').hasMatch(value) || value.contains('pendingin')) {
    return Icons.ac_unit_outlined;
  }
  if (value.contains('cuci') || value.contains('washing')) {
    return Icons.local_laundry_service_outlined;
  }
  if (value.contains('kulkas') || value.contains('refriger')) {
    return Icons.kitchen_outlined;
  }
  return Icons.handyman_outlined;
}

SerfixRole _roleFromString(String role) => switch (role) {
      'technician' => SerfixRole.technician,
      'admin' => SerfixRole.admin,
      'manager' => SerfixRole.manager,
      _ => SerfixRole.customer,
    };

String _subtitle(SerfixRole role) => switch (role) {
      SerfixRole.customer => 'Pantau layanan rumah dalam satu aplikasi.',
      SerfixRole.technician => 'Lihat tugas, jadwal, dan detail work order.',
      SerfixRole.admin => 'Kelola jadwal, teknisi, sparepart, dan pembayaran.',
      SerfixRole.manager => 'Pantau operasional, biaya, dan klaim garansi.',
    };

IconData _serviceIcon(String service) => service.toLowerCase().contains('ac')
    ? Icons.ac_unit_outlined
    : Icons.handyman_outlined;

String _money(num amount) {
  final value = amount.round().toString();
  final grouped = StringBuffer();
  for (var index = 0; index < value.length; index++) {
    if (index > 0 && (value.length - index) % 3 == 0) grouped.write('.');
    grouped.write(value[index]);
  }
  return 'Rp $grouped';
}

String _date(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

String _dateTime(DateTime date) =>
    '${_date(date)} · ${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}';

String _chatContactName(User? user, SerfixRequest request) {
  if (user?.role == 'customer') {
    final technician = request.technicianName?.trim();
    return technician == null || technician.isEmpty
        ? 'Teknisi SerFix'
        : technician;
  }
  return request.customerName.isEmpty ? 'Pelanggan' : request.customerName;
}

String _chatInitial(String name) =>
    name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();

String _chatTime(String? rawTimestamp) {
  final timestamp = DateTime.tryParse(rawTimestamp ?? '');
  if (timestamp == null) return '';
  final time = timestamp.toLocal();
  return '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}

void _message(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? const Color(0xFFB4232D) : null,
    ),
  );
}
