import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_spacing.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/serfix_components.dart';
import 'account/account_page.dart';
import 'chat/message_list.dart';
import 'help/help_page.dart';
import 'home/dashboard.dart';
import 'main_tab.dart';
import 'requests/request_actions.dart';
import 'requests/request_list.dart';
import 'serfix_helpers.dart';
import 'sub_pages.dart';
import 'warranty/warranty_list.dart';
import 'widgets/not_loaded.dart';

List<MainTab> _tabsFor(SerfixRole role) => switch (role) {
      SerfixRole.customer => const [
          MainTab.home,
          MainTab.orders,
          MainTab.help,
          MainTab.account,
        ],
      // Daftar garansi dan klaimnya hanya dibuka server untuk admin dan
      // manajer. Teknisi melihat masa garansi di kartu pesanannya.
      SerfixRole.technician => const [
          MainTab.home,
          MainTab.orders,
          MainTab.messages,
          MainTab.account,
        ],
      _ => const [
          MainTab.home,
          MainTab.orders,
          MainTab.messages,
          MainTab.warranty,
          MainTab.account,
        ],
    };

SerfixBottomNavItem _navItem(MainTab tab) => switch (tab) {
      MainTab.home => const SerfixBottomNavItem(
          label: 'Beranda',
          icon: Icons.home_outlined,
          selectedIcon: Icons.home),
      MainTab.orders => const SerfixBottomNavItem(
          label: 'Pesanan',
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long),
      MainTab.messages => const SerfixBottomNavItem(
          label: 'Chat',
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
  StreamSubscription<List<SerfixNotification>>? _incomingSubscription;
  StreamSubscription<SerfixNotification>? _openedPushSubscription;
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
    unawaited(_incomingSubscription?.cancel());
    unawaited(_openedPushSubscription?.cancel());
    _serfix.stopRealtime();
    super.dispose();
  }

  void _showIncomingNotifications(List<SerfixNotification> items) {
    if (!mounted || items.isEmpty) return;
    unawaited(HapticFeedback.mediumImpact());
    final latest = items.first;
    final title = items.length == 1
        ? (latest.title.isEmpty ? 'Notifikasi baru' : latest.title)
        : '${items.length} notifikasi baru';
    final body = items.length == 1 ? latest.message : latest.title;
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
              Icon(_notificationIcon(latest.type), color: Colors.white),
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
              unawaited(_openNotifications(context));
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
        subtitle: _navItem(tab).label,
        leading: const SerfixBrandMark(),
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          // Chip peran hanya untuk staf (yang bisa berganti konteks kerja);
          // pelanggan dan tamu tidak perlu diberi tahu perannya.
          if (!auth.isGuest && role != SerfixRole.customer) ...[
            const SizedBox(width: AppSpacing.x1),
            Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    roleIcon(role),
                    size: AppSpacing.iconSmall,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  const SizedBox(width: AppSpacing.x1),
                  Text(
                    role.label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          // Tab lain untuk tamu sudah berisi ajakan masuknya sendiri.
          if (auth.isGuest && tab == MainTab.help)
            MaterialBanner(
              content: const Text(
                'Anda belum masuk. Masuk atau daftar dulu untuk memesan '
                'servis.',
              ),
              leading: const Icon(Icons.person_outline),
              actions: [
                TextButton(
                  onPressed: auth.logout,
                  child: const Text('Masuk atau daftar'),
                ),
              ],
            )
          else if (!auth.isGuest && provider.errorMessage != null)
            MaterialBanner(
              content: Text(provider.errorMessage!),
              leading: Icon(provider.sessionExpired
                  ? Icons.lock_outline
                  : Icons.cloud_off_outlined),
              actions: [
                // Sesi habis tidak bisa diperbaiki dengan mencoba lagi.
                if (provider.sessionExpired)
                  TextButton(
                    onPressed: auth.logout,
                    child: const Text('Masuk lagi'),
                  )
                else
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
                    MainTab.orders when auth.isGuest => SerfixEmptyState(
                        title: 'Pesanan Anda tampil di sini',
                        message: 'Masuk atau daftar dulu untuk memesan servis '
                            'dan memantau teknisinya.',
                        actionLabel: 'Masuk atau daftar',
                        onAction: auth.logout,
                      ),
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
      // Selama belum ada pesanan, tombolnya ada di keterangan kosong itu.
      floatingActionButton: role == SerfixRole.customer &&
              tab == MainTab.orders &&
              provider.requests.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => showRequestForm(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Pesan servis'),
            )
          : null,
      bottomNavigationBar: SerfixBottomNavigation(
        selectedIndex: tabIndex,
        onSelected: (index) => setState(() => _tab = tabs[index]),
        items: [for (final item in tabs) _navItem(item)],
      ),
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
                  ? allItems.where((item) => !item.isRead).toList()
                  : allItems;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Notifikasi',
                            style: Theme.of(context).textTheme.titleLarge,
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
                                      showSerfixError(sheetContext, error);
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
                              child: Text(
                              !provider.hasLoaded
                                  ? notLoadedText(provider)
                                  : unreadOnly
                                      ? 'Semua notifikasi sudah dibaca.'
                                      : 'Belum ada notifikasi. Kabar tentang '
                                          'pesanan akan muncul di sini.',
                              textAlign: TextAlign.center,
                            ))
                          : ListView.separated(
                              controller: scrollController,
                              itemCount: items.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, index) {
                                final item = items[index];
                                final unread = !item.isRead;
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                    _notificationIcon(item.type),
                                    color: unread
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                  ),
                                  title: Text(
                                    item.title,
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
                                      Text(item.message),
                                      const SizedBox(height: 2),
                                      Text(
                                        _relativeTime(item.createdAt),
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
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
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
  void _openNotificationTarget(SerfixNotification item) {
    // id 0: push tanpa notification_id, tidak ada yang ditandai dibaca.
    if (item.id > 0) {
      unawaited(
          _serfix.readNotifications(id: item.id).catchError((Object _) {}));
    }
    if (!mounted) return;
    final customer = _serfix.role == SerfixRole.customer;
    switch (item.type) {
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
        if (item.requestId != null) {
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

String _relativeTime(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
  if (diff.inHours < 24) return '${diff.inHours} jam lalu';
  if (diff.inDays < 7) return '${diff.inDays} hari lalu';
  return formatDateTime(time);
}
