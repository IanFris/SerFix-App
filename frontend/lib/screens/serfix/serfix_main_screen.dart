import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/serfix_components.dart';
import 'account/account_page.dart';
import 'chat/message_list.dart';
import 'help/help_page.dart';
import 'home/dashboard.dart';
import 'main_tab.dart';
import 'requests/request_form_sheet.dart';
import 'requests/request_list.dart';
import 'serfix_helpers.dart';
import 'sub_pages.dart';
import 'warranty/warranty_list.dart';

List<MainTab> _tabsFor(SerfixRole role) => role == SerfixRole.customer
    ? const [MainTab.home, MainTab.orders, MainTab.help, MainTab.account]
    : const [
        MainTab.home,
        MainTab.orders,
        MainTab.messages,
        MainTab.warranty,
        MainTab.account,
      ];

SerfixBottomNavItem _navItem(MainTab tab, SerfixRole role) => switch (tab) {
      MainTab.home => const SerfixBottomNavItem(
          label: 'Beranda',
          icon: Icons.home_outlined,
          selectedIcon: Icons.home),
      MainTab.orders => role == SerfixRole.customer
          ? const SerfixBottomNavItem(
              label: 'Pesanan',
              icon: Icons.receipt_long_outlined,
              selectedIcon: Icons.receipt_long)
          : const SerfixBottomNavItem(
              label: 'Layanan',
              icon: Icons.handyman_outlined,
              selectedIcon: Icons.handyman),
      MainTab.messages => const SerfixBottomNavItem(
          label: 'Pesan',
          icon: Icons.chat_bubble_outline,
          selectedIcon: Icons.chat_bubble),
      MainTab.warranty => const SerfixBottomNavItem(
          label: 'Garansi',
          icon: Icons.verified_user_outlined,
          selectedIcon: Icons.verified_user),
      MainTab.help => const SerfixBottomNavItem(
          label: 'Bantuan',
          icon: Icons.support_agent_outlined,
          selectedIcon: Icons.support_agent),
      MainTab.account => const SerfixBottomNavItem(
          label: 'Akun',
          icon: Icons.person_outline,
          selectedIcon: Icons.person),
    };

class SerfixMainScreen extends StatefulWidget {
  const SerfixMainScreen({super.key});

  @override
  State<SerfixMainScreen> createState() => _SerfixMainScreenState();
}

class _SerfixMainScreenState extends State<SerfixMainScreen>
    with WidgetsBindingObserver {
  MainTab _tab = MainTab.home;
  StreamSubscription<List<Map<String, dynamic>>>? _incomingSubscription;
  StreamSubscription<Map<String, dynamic>>? _openedPushSubscription;
  late final SerfixProvider _serfix;

  @override
  void initState() {
    super.initState();
    _serfix = context.read<SerfixProvider>();
    WidgetsBinding.instance.addObserver(this);
    _incomingSubscription =
        _serfix.incomingNotifications.listen(_showIncomingNotifications);
    // Notifikasi push diketuk saat aplikasi di latar belakang.
    _openedPushSubscription =
        _serfix.openedPushNotifications.listen(_openNotificationTarget);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final user = context.read<AuthProvider>().currentUser;
      if (user == null) return;
      await _serfix.load(user);
      // Aplikasi dibuka dari kondisi tertutup lewat notifikasi push.
      final initial = await _serfix.takeInitialPushNotification();
      if (initial != null && mounted) _openNotificationTarget(initial);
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
    _openedPushSubscription?.cancel();
    _serfix.stopRealtime();
    super.dispose();
  }

  void _showIncomingNotifications(List<Map<String, dynamic>> items) {
    if (!mounted || items.isEmpty) return;
    HapticFeedback.mediumImpact();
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
    final tabs = _tabsFor(role);
    // Peran bisa berubah setelah data dimuat; pastikan tab aktif tetap valid.
    final tab = tabs.contains(_tab) ? _tab : MainTab.home;
    final tabIndex = tabs.indexOf(tab);
    return Scaffold(
      appBar: SerfixAppBar(
        title: 'SerFix',
        subtitle: _navItem(tab, role).label,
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
                  auth.isGuest ? Icons.person_outline : roleIcon(role),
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
              index: tabIndex,
              children: [
                for (final item in tabs)
                  switch (item) {
                    MainTab.home => Dashboard(
                        user: user,
                        onNavigate: (next) => setState(() => _tab = next)),
                    MainTab.orders => const RequestList(),
                    MainTab.messages => const MessageList(),
                    MainTab.warranty => const WarrantyList(),
                    MainTab.help => const HelpPage(),
                    MainTab.account => AccountPage(user: user),
                  },
              ],
            ),
          ),
        ],
      ),
      floatingActionButton:
          !auth.isGuest && role == SerfixRole.customer && tab == MainTab.orders
              ? FloatingActionButton.extended(
                  onPressed: () => _openRequestForm(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Pesan layanan'),
                )
              : null,
      bottomNavigationBar: SerfixBottomNavigation(
        selectedIndex: tabIndex,
        onSelected: (index) => setState(() => _tab = tabs[index]),
        items: [for (final item in tabs) _navItem(item, role)],
      ),
    );
  }

  Future<void> _openRequestForm(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const RequestFormSheet(),
    );
  }

  Future<void> _openNotifications(BuildContext context) async {
    bool unreadOnly = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          minChildSize: 0.35,
          maxChildSize: 0.95,
          builder: (_, scrollController) => Consumer<SerfixProvider>(
            // Consumer membuat daftar ikut diperbarui saat polling menemukan
            // notifikasi baru selama sheet terbuka.
            builder: (_, provider, __) {
              final allItems = provider.notifications.take(50).toList();
              final items = unreadOnly
                  ? allItems.where(SerfixProvider.isUnread).toList()
                  : allItems;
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
                                      showSerfixMessage(
                                          sheetContext, error.toString(),
                                          error: true);
                                    }
                                  }
                                },
                          child: const Text('Tandai semua dibaca'),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          label: Text('Semua (${allItems.length})'),
                          selected: !unreadOnly,
                          onSelected: (_) =>
                              setSheetState(() => unreadOnly = false),
                        ),
                        ChoiceChip(
                          label: Text('Belum dibaca (${provider.unreadCount})'),
                          selected: unreadOnly,
                          onSelected: (_) =>
                              setSheetState(() => unreadOnly = true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: items.isEmpty
                          ? Center(
                              child: Text(unreadOnly
                                  ? 'Tidak ada notifikasi yang belum dibaca.'
                                  : 'Belum ada notifikasi.'))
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
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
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
      ),
    );
  }

  /// Tandai notifikasi dibaca lalu buka tab yang relevan.
  void _openNotificationTarget(Map<String, dynamic> item) {
    final id = int.tryParse('${item['id']}');
    if (id != null) {
      _serfix.readNotifications(id: id).catchError((Object _) {});
    }
    if (!mounted) return;
    final customer = _serfix.role == SerfixRole.customer;
    switch (item['type']?.toString()) {
      case 'message':
        customer
            ? openConversations(context)
            : setState(() => _tab = MainTab.messages);
      case 'warranty':
        customer
            ? openWarranties(context)
            : setState(() => _tab = MainTab.warranty);
      case 'general':
        break;
      default:
        if (item['service_request_id'] != null) {
          setState(() => _tab = MainTab.orders);
        }
    }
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
