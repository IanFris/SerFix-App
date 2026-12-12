import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/api_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/order_status.dart';
import '../../widgets/serfix_components.dart';
import '../../widgets/technician_profile.dart';
import '../settings/settings_screen.dart';
import 'customer_features_pages.dart';
import 'staff_operations_pages.dart';

/// Tab navigasi utama. Pelanggan memakai 4 tab (PRD 7.2-A):
/// Beranda · Pesanan · Bantuan · Akun. Chat dan garansi pelanggan ada di
/// dalam Bantuan dan di setiap kartu pesanan. Staf tetap memakai tab kerja.
enum _MainTab { home, orders, messages, warranty, help, account }

List<_MainTab> _tabsFor(SerfixRole role) => role == SerfixRole.customer
    ? const [_MainTab.home, _MainTab.orders, _MainTab.help, _MainTab.account]
    : const [
        _MainTab.home,
        _MainTab.orders,
        _MainTab.messages,
        _MainTab.warranty,
        _MainTab.account,
      ];

SerfixBottomNavItem _navItem(_MainTab tab, SerfixRole role) => switch (tab) {
      _MainTab.home => const SerfixBottomNavItem(
          label: 'Beranda',
          icon: Icons.home_outlined,
          selectedIcon: Icons.home),
      _MainTab.orders => role == SerfixRole.customer
          ? const SerfixBottomNavItem(
              label: 'Pesanan',
              icon: Icons.receipt_long_outlined,
              selectedIcon: Icons.receipt_long)
          : const SerfixBottomNavItem(
              label: 'Layanan',
              icon: Icons.handyman_outlined,
              selectedIcon: Icons.handyman),
      _MainTab.messages => const SerfixBottomNavItem(
          label: 'Pesan',
          icon: Icons.chat_bubble_outline,
          selectedIcon: Icons.chat_bubble),
      _MainTab.warranty => const SerfixBottomNavItem(
          label: 'Garansi',
          icon: Icons.verified_user_outlined,
          selectedIcon: Icons.verified_user),
      _MainTab.help => const SerfixBottomNavItem(
          label: 'Bantuan',
          icon: Icons.support_agent_outlined,
          selectedIcon: Icons.support_agent),
      _MainTab.account => const SerfixBottomNavItem(
          label: 'Akun',
          icon: Icons.person_outline,
          selectedIcon: Icons.person),
    };

/// Halaman sekunder (percakapan, garansi) yang dibuka dari Bantuan/Beranda.
Future<void> _openSubPage(BuildContext context, String title, Widget child) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: child,
      ),
    ));

void _openConversations(BuildContext context) =>
    _openSubPage(context, 'Percakapan', const _MessageList(showHeading: false));

void _openWarranties(BuildContext context) => _openSubPage(
    context, 'Garansi saya', const _WarrantyList(showHeading: false));

class SerfixMainScreen extends StatefulWidget {
  const SerfixMainScreen({super.key});

  @override
  State<SerfixMainScreen> createState() => _SerfixMainScreenState();
}

class _SerfixMainScreenState extends State<SerfixMainScreen>
    with WidgetsBindingObserver {
  _MainTab _tab = _MainTab.home;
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
    final tab = tabs.contains(_tab) ? _tab : _MainTab.home;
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
              index: tabIndex,
              children: [
                for (final item in tabs)
                  switch (item) {
                    _MainTab.home => _Dashboard(
                        user: user,
                        onNavigate: (next) => setState(() => _tab = next)),
                    _MainTab.orders => const _RequestList(),
                    _MainTab.messages => const _MessageList(),
                    _MainTab.warranty => const _WarrantyList(),
                    _MainTab.help => const _HelpPage(),
                    _MainTab.account => _AccountPage(user: user),
                  },
              ],
            ),
          ),
        ],
      ),
      floatingActionButton:
          !auth.isGuest && role == SerfixRole.customer && tab == _MainTab.orders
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
      builder: (_) => const _RequestFormSheet(),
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
                                      _message(sheetContext, error.toString(),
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
            ? _openConversations(context)
            : setState(() => _tab = _MainTab.messages);
      case 'warranty':
        customer
            ? _openWarranties(context)
            : setState(() => _tab = _MainTab.warranty);
      case 'general':
        break;
      default:
        if (item['service_request_id'] != null) {
          setState(() => _tab = _MainTab.orders);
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

/// Tab Bantuan pelanggan: jalan pintas saat ada masalah + FAQ yang
/// menjelaskan aturan aplikasi yang sebenarnya (PRD 2.2: bantuan minim).
class _HelpPage extends StatelessWidget {
  const _HelpPage();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final activeChats = provider.requests
        .where((request) => request.technicianId != null &&
            request.status != ServiceRequestStatus.cancelled)
        .length;
    final activeWarranties = provider.warranties
        .where((item) => item['status']?.toString() == 'active')
        .length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        Text('Bantuan', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text('Hubungi teknisi, klaim garansi, atau temukan jawaban cepat.'),
        const SizedBox(height: AppSpacing.x4),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: const Text('Percakapan dengan teknisi'),
                subtitle: Text(activeChats == 0
                    ? 'Tersedia setelah teknisi ditugaskan'
                    : '$activeChats pesanan dapat dihubungi'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openConversations(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: const Text('Garansi & klaim'),
                subtitle: Text(activeWarranties == 0
                    ? 'Lihat masa garansi servis Anda'
                    : '$activeWarranties garansi aktif'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openWarranties(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        const _SectionHeading(title: 'Pertanyaan umum'),
        const SizedBox(height: AppSpacing.x2),
        const _FaqTile(
          question: 'Bagaimana biaya servis ditentukan?',
          answer: 'Harga "mulai" pada setiap layanan adalah biaya dasar. '
              'Setelah memeriksa, teknisi mengirim estimasi biaya termasuk '
              'sparepart. Pekerjaan baru dimulai setelah Anda menyetujui '
              'estimasi, dan setiap perubahan biaya selalu meminta persetujuan '
              'Anda lagi.',
        ),
        const _FaqTile(
          question: 'Bisakah saya membatalkan atau mengubah jadwal?',
          answer: 'Bisa. Buka tab Pesanan, lalu pilih "Ubah jadwal" atau '
              '"Batalkan" pada kartu pesanan. Pesanan dapat dibatalkan '
              'sebelum pekerjaan dimulai.',
        ),
        _FaqTile(
          question: 'Apa arti status pesanan saya?',
          answer: [
            for (final step in orderTimelineSteps) '• ${step.label}',
            '• Perlu Persetujuan Biaya: teknisi menunggu Anda menyetujui '
                'estimasi.',
          ].join('\n'),
        ),
        const _FaqTile(
          question: 'Kapan dan bagaimana saya membayar?',
          answer: 'Pembayaran dilakukan setelah servis selesai, melalui tombol '
              '"Bayar servis" pada kartu pesanan. Pembayaran tunai atau transfer '
              'diverifikasi admin sebelum berstatus lunas.',
        ),
        const _FaqTile(
          question: 'Bagaimana cara klaim garansi?',
          answer: 'Buka "Garansi & klaim" di halaman ini, pilih servis yang '
              'masih dalam masa garansi, lalu jelaskan kendalanya. Tim kami '
              'akan meninjau dan memberi kabar melalui notifikasi.',
        ),
      ],
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.x2),
        child: ExpansionTile(
          shape: const Border(),
          title: Text(question, style: Theme.of(context).textTheme.titleSmall),
          childrenPadding: const EdgeInsets.fromLTRB(
              AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(answer)],
        ),
      );
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.user, required this.onNavigate});

  final User? user;
  final ValueChanged<_MainTab> onNavigate;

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
              title: 'Servis rumah\nlebih praktis.',
              subtitle: 'Teknisi tepercaya untuk AC dan elektronik Anda.',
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
          else if (role != SerfixRole.customer)
            _SummaryGrid(summary: summary, role: role),
          if (role == SerfixRole.customer && !isGuest) ...[
            const SizedBox(height: AppSpacing.x6),
            const _SectionHeading(title: 'Akses cepat'),
            const SizedBox(height: AppSpacing.x3),
            Row(
              children: [
                Expanded(
                  child: _QuickActionTile(
                    label: 'Pesanan',
                    icon: Icons.receipt_long_outlined,
                    onTap: () => onNavigate(_MainTab.orders),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: _QuickActionTile(
                    label: 'Chat teknisi',
                    icon: Icons.chat_bubble_outline,
                    onTap: () => _openConversations(context),
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: _QuickActionTile(
                    label: 'Garansi',
                    icon: Icons.verified_user_outlined,
                    onTap: () => _openWarranties(context),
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
                onTap: () => onNavigate(_MainTab.orders),
              ),
            ],
            const SizedBox(height: AppSpacing.x6),
            Row(
              children: [
                const Expanded(
                    child: _SectionHeading(title: 'Layanan populer')),
                TextButton(
                  onPressed: () => onNavigate(_MainTab.orders),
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
                  onPressed: () => onNavigate(_MainTab.orders),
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
                    ? () => _showRequestForm(context)
                    : null,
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
      ('Menunggu Konfirmasi', '${summary['requested'] ?? 0}',
          Icons.hourglass_top_rounded),
      (
        'Teknisi Ditugaskan',
        '${summary['assigned'] ?? 0}',
        Icons.event_available_outlined
      ),
      ('Sedang Dikerjakan', '${summary['in_progress'] ?? 0}',
          Icons.handyman_outlined),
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

class _MessageList extends StatelessWidget {
  const _MessageList({this.showHeading = true});

  final bool showHeading;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final requests = provider.requests;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        if (showHeading) ...[
          Text('Pesan', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Percakapan untuk setiap servis.'),
          const SizedBox(height: 14),
        ],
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
                                '${request.service} · ${orderStatusOf(request, viewer: context.read<SerfixProvider>().role).label}',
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
  static const _pageSize = 20;

  String _search = '';
  String _status = '';
  int? _categoryId;
  DateTimeRange? _dateRange;
  int _visibleCount = _pageSize;
  List<SerfixRequest>? _serverResults;
  bool _loadingServer = false;
  bool _hasMoreServer = false;

  Future<void> _fetchFiltered({bool append = false}) async {
    final provider = context.read<SerfixProvider>();
    setState(() => _loadingServer = true);
    try {
      final offset = append ? (_serverResults?.length ?? 0) : 0;
      final fetched = await provider.searchRequests(
        categoryId: _categoryId,
        search: _search.trim().isEmpty ? null : _search.trim(),
        dateFrom: _dateRange?.start,
        dateTo: _dateRange?.end,
        limit: _pageSize,
        offset: offset,
      );
      if (!mounted) return;
      setState(() {
        _serverResults =
            append ? [...?_serverResults, ...fetched] : fetched;
        _hasMoreServer = fetched.length >= _pageSize;
      });
    } catch (error) {
      if (mounted) _message(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loadingServer = false);
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _dateRange,
    );
    if (picked != null && mounted) {
      setState(() => _dateRange = picked);
      await _fetchFiltered();
    }
  }

  void _clearFilters() {
    setState(() {
      _search = '';
      _status = '';
      _categoryId = null;
      _dateRange = null;
      _serverResults = null;
      _visibleCount = _pageSize;
      _hasMoreServer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final source = _serverResults ?? provider.requests;
    var requests = source.where((request) {
      final query = _search.toLowerCase();
      final matchesSearch = query.isEmpty ||
          request.service.toLowerCase().contains(query) ||
          request.device.toLowerCase().contains(query) ||
          request.customerName.toLowerCase().contains(query) ||
          request.id.toString().contains(query);
      final matchesStatus =
          _status.isEmpty || orderStatusFilterKey(request) == _status;
      final matchesCategory =
          _categoryId == null || request.categoryId == _categoryId;
      return matchesSearch && matchesStatus && matchesCategory;
    }).toList();
    final displayed = _serverResults != null
        ? requests
        : requests.take(_visibleCount).toList();
    final canLoadMore = _serverResults != null
        ? _hasMoreServer
        : requests.length > _visibleCount;
    return RefreshIndicator(
      onRefresh: () async {
        if (_serverResults != null) {
          await _fetchFiltered();
        } else {
          await provider.refresh();
        }
      },
      child: ListView(
        // Ruang bawah ekstra agar tombol pada kartu terakhir tidak tertutup
        // tombol "Ajukan servis" (FAB).
        padding: EdgeInsets.fromLTRB(
            18, 16, 18, provider.role == SerfixRole.customer ? 104 : 24),
        children: [
          Text(
              provider.role == SerfixRole.customer
                  ? 'Pesanan Saya'
                  : 'Pengajuan servis',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(provider.role == SerfixRole.customer
              ? 'Pantau status, jadwal, dan biaya servis Anda.'
              : 'Jadwal, penugasan teknisi, biaya, dan progres servis.'),
          const SizedBox(height: 14),
          TextField(
            decoration: InputDecoration(
              labelText: provider.role == SerfixRole.customer
                  ? 'Cari layanan atau nomor pesanan'
                  : 'Cari layanan atau pelanggan',
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => _search = value),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _status.isEmpty ? null : _status,
            decoration: const InputDecoration(labelText: 'Filter status'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Semua status')),
              for (final entry in orderStatusFilters.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) => setState(() => _status = value ?? ''),
          ),
          const SizedBox(height: 10),
          if (provider.categories.isNotEmpty)
            DropdownButtonFormField<int?>(
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Filter kategori'),
              items: [
                const DropdownMenuItem<int?>(
                    value: null, child: Text('Semua kategori')),
                for (final cat in provider.categories)
                  DropdownMenuItem<int?>(value: cat.id, child: Text(cat.name)),
              ],
              onChanged: (value) {
                setState(() => _categoryId = value);
                if (_dateRange != null || value != null) {
                  _fetchFiltered();
                } else {
                  setState(() => _serverResults = null);
                }
              },
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _pickDateRange,
                icon: const Icon(Icons.date_range_outlined, size: 18),
                label: Text(_dateRange == null
                    ? 'Rentang tanggal'
                    : '${_date(_dateRange!.start)} – ${_date(_dateRange!.end)}'),
              ),
              if (_dateRange != null ||
                  _categoryId != null ||
                  _status.isNotEmpty ||
                  _search.isNotEmpty)
                TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.clear, size: 18),
                  label: const Text('Reset filter'),
                ),
            ],
          ),
          if (_loadingServer) const LinearProgressIndicator(),
          const SizedBox(height: 14),
          if (displayed.isEmpty)
            SerfixEmptyState(
              title: source.isEmpty
                  ? 'Belum ada pengajuan'
                  : 'Tidak ada yang cocok',
              message: source.isEmpty
                  ? (provider.role == SerfixRole.customer
                      ? 'Pilih layanan, lihat estimasi biaya, lalu atur jadwal '
                          'kedatangan teknisi.'
                      : 'Pengajuan servis akan tampil di sini setelah dibuat.')
                  : 'Ubah pencarian atau filter untuk melihat pengajuan lain.',
              actionLabel: source.isEmpty
                  ? (provider.role == SerfixRole.customer
                      ? 'Pesan layanan'
                      : null)
                  : 'Hapus filter',
              onAction: source.isEmpty
                  ? (provider.role == SerfixRole.customer
                      ? () => _showRequestForm(context)
                      : null)
                  : _clearFilters,
            )
          else ...[
            ...displayed.map((request) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _RequestCard(request: request, detailed: true),
                )),
            if (canLoadMore)
              Center(
                child: OutlinedButton.icon(
                  onPressed: _loadingServer
                      ? null
                      : () {
                          if (_serverResults != null) {
                            _fetchFiltered(append: true);
                          } else {
                            setState(() => _visibleCount += _pageSize);
                          }
                        },
                  icon: const Icon(Icons.expand_more),
                  label: const Text('Muat lebih banyak'),
                ),
              ),
          ],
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
    final status = orderStatusOf(request, viewer: role);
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
              ],
            ),
            const SizedBox(height: AppSpacing.x3),
            OrderStatusBadge(status: status),
            const SizedBox(height: AppSpacing.x2),
            // Penjelasan status + langkah berikutnya, ditonjolkan bila
            // pembaca perlu bertindak (mis. menyetujui biaya).
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.x3),
              decoration: BoxDecoration(
                color: orderToneColor(status.tone, Theme.of(context).brightness)
                    .withValues(alpha: status.needsAction ? 0.10 : 0.05),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    status.needsAction
                        ? Icons.error_outline_rounded
                        : Icons.info_outline_rounded,
                    size: AppSpacing.iconSmall,
                    color: orderToneColor(
                        status.tone, Theme.of(context).brightness),
                  ),
                  const SizedBox(width: AppSpacing.x2),
                  Expanded(
                    child: Text(
                      status.needsAction
                          ? 'Perlu tindakan Anda: ${status.description}'
                          : status.description,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: AppSpacing.x6),
            _DetailRow(icon: Icons.schedule_outlined, text: schedule),
            const SizedBox(height: AppSpacing.x2),
            if (role == SerfixRole.customer && request.technicianId != null)
              InkWell(
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                onTap: () => showTechnicianProfile(
                  context,
                  technicianId: request.technicianId!,
                  name: request.technicianName ?? 'Teknisi',
                ),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: AppSpacing.tapTarget),
                  child: Row(
                    children: [
                      Expanded(
                        child: _DetailRow(
                          icon: Icons.engineering_outlined,
                          text: 'Teknisi: ${request.technicianName ?? '-'}',
                        ),
                      ),
                      Text(
                        'Lihat profil',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          color: Theme.of(context).colorScheme.primary),
                    ],
                  ),
                ),
              )
            else
              _DetailRow(
                icon: Icons.person_outline,
                text: role == SerfixRole.customer
                    ? 'Teknisi: menunggu konfirmasi'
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
      onPressed: () => _openTimelineDetail(context, provider, request),
      icon: const Icon(Icons.timeline_outlined, size: 17),
      label: const Text('Riwayat'),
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
    if (request.status == ServiceRequestStatus.requested ||
        request.status == ServiceRequestStatus.assigned ||
        request.status == ServiceRequestStatus.waitingApproval) {
      actions.add(OutlinedButton.icon(
        onPressed: () => _reschedule(context, provider, request),
        icon: const Icon(Icons.edit_calendar_outlined, size: 17),
        label: const Text('Jadwal'),
      ));
    }
    if (role == SerfixRole.customer) {
      if (request.status != ServiceRequestStatus.requested &&
          request.status != ServiceRequestStatus.cancelled) {
        actions.add(OutlinedButton.icon(
          onPressed: () => _showTracking(context, provider, request),
          icon: const Icon(Icons.location_on_outlined, size: 17),
          label: const Text('Lacak'),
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
          request.status == ServiceRequestStatus.waitingApproval ||
          request.status == ServiceRequestStatus.inProgress) {
        actions.add(TextButton.icon(
          onPressed: () => _confirmCancel(context, provider, request),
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

  Future<void> _openTimelineDetail(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (sheetContext, scrollController) => FutureBuilder<SerfixRequest>(
          future: provider.getRequestDetail(request.id),
          builder: (_, snapshot) {
            final detail = snapshot.data ?? request;
            final status = orderStatusOf(detail, viewer: provider.role);
            final events = detail.events;
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(AppSpacing.x4),
              children: [
                Text(
                  'Detail & Riwayat #${detail.id}',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.x1),
                Text(
                  '${detail.service} · ${detail.device}',
                  style: Theme.of(sheetContext).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.x4),
                OrderTimeline(status: status),
                const Divider(height: AppSpacing.x6),
                const _SectionHeading(title: 'Log aktivitas'),
                const SizedBox(height: AppSpacing.x2),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.all(AppSpacing.x4),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  Text('Gagal memuat log: ${snapshot.error}')
                else if (events.isEmpty)
                  const Text('Belum ada catatan aktivitas.')
                else
                  ...events.map((event) {
                    final eventType = event['event_type']?.toString() ?? '';
                    final createdAt =
                        DateTime.tryParse(event['created_at']?.toString() ?? '');
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(_eventIcon(eventType),
                          color: AppColors.primary, size: 20),
                      title: Text(event['description']?.toString() ?? ''),
                      subtitle: createdAt == null
                          ? null
                          : Text(_dateTime(createdAt.toLocal())),
                    );
                  }),
                if (detail.parts.isNotEmpty) ...[
                  const Divider(height: AppSpacing.x6),
                  const _SectionHeading(title: 'Rincian sparepart'),
                  const SizedBox(height: AppSpacing.x2),
                  ...detail.parts.map((part) {
                    final qty = int.tryParse('${part['quantity']}') ?? 1;
                    final price = double.tryParse('${part['unit_price']}') ?? 0;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text('${part['name']} (x$qty)'),
                      trailing: Text(_money(price * qty)),
                    );
                  }),
                ],
                if (detail.payments.isNotEmpty) ...[
                  const Divider(height: AppSpacing.x6),
                  const _SectionHeading(title: 'Riwayat pembayaran'),
                  const SizedBox(height: AppSpacing.x2),
                  ...detail.payments.map((payment) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.payments_outlined, size: 20),
                        title: Text(
                            '${_money(num.tryParse('${payment['amount']}') ?? 0)} · ${payment['method']}'),
                        subtitle: Text(
                            'Status: ${payment['status']}${payment['reference'] != null ? ' · Ref: ${payment['reference']}' : ''}'),
                      )),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  IconData _eventIcon(String type) => switch (type) {
        'requested' => Icons.add_circle_outline,
        'assigned' => Icons.engineering_outlined,
        'work_started' => Icons.play_circle_outline,
        'estimate_updated' || 'estimate_approved' => Icons.request_quote_outlined,
        'completed' => Icons.task_alt_outlined,
        'cancelled' => Icons.cancel_outlined,
        'payment_pending' || 'payment_paid' || 'payment_rejected' =>
          Icons.payments_outlined,
        'reschedule_proposed' || 'reschedule_approved' =>
          Icons.event_repeat_outlined,
        _ => Icons.history,
      };

  Future<void> _openAttachments(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    String selectedKind =
        provider.role == SerfixRole.customer ? 'damage' : 'repair';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final files = Future<List<Map<String, dynamic>>>(
              () => provider.getAttachments(request.id));
          Future<void> uploadPickedImage(ImageSource source) async {
            final picked = await ImagePicker()
                .pickImage(source: source, imageQuality: 85, maxWidth: 1600);
            if (picked == null) return;
            final bytes = await picked.readAsBytes();
            await provider.uploadAttachment(
              requestId: request.id,
              kind: selectedKind,
              fileName: picked.name,
              base64: base64Encode(bytes),
            );
            setSheetState(() {});
            if (sheetContext.mounted) {
              _message(sheetContext, 'Lampiran berhasil diunggah.');
            }
          }

          Future<void> uploadSignature() async {
            final bytes = await _openSignaturePad(sheetContext);
            if (bytes == null) return;
            await provider.uploadAttachment(
              requestId: request.id,
              kind: 'signature',
              fileName: 'signature-${request.id}.png',
              base64: base64Encode(bytes),
            );
            setSheetState(() {});
            if (sheetContext.mounted) {
              _message(sheetContext, 'Tanda tangan berhasil disimpan.');
            }
          }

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
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('Belum ada lampiran.'),
                        );
                      }
                      return SizedBox(
                        height: 220,
                        child: ListView(
                          children: snapshot.data!.map((item) {
                            final path = item['file_path']?.toString() ?? '';
                            final imageUrl = path.isEmpty
                                ? ''
                                : '${ApiConstants.baseUrl}/$path';
                            final isImage = RegExp(r'\.(jpg|jpeg|png|webp|gif)$',
                                    caseSensitive: false)
                                .hasMatch(path);
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: isImage && imageUrl.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(
                                        imageUrl,
                                        width: 48,
                                        height: 48,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(Icons.image_outlined),
                                      ),
                                    )
                                  : Icon(item['kind'] == 'signature'
                                      ? Icons.draw_outlined
                                      : Icons.attach_file),
                              title: Text(item['file_name']?.toString() ?? ''),
                              subtitle: Text(
                                  '${_attachmentKindLabel(item['kind']?.toString())} · ${item['uploader_name']}'),
                              trailing: isImage && imageUrl.isNotEmpty
                                  ? const Icon(Icons.zoom_in)
                                  : null,
                              onTap: isImage && imageUrl.isNotEmpty
                                  ? () => _previewImage(
                                        sheetContext,
                                        imageUrl,
                                        item['file_name']?.toString() ??
                                            'Lampiran',
                                      )
                                  : null,
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedKind,
                    decoration: const InputDecoration(labelText: 'Jenis bukti'),
                    items: const [
                      DropdownMenuItem(
                          value: 'damage', child: Text('Foto kerusakan')),
                      DropdownMenuItem(
                          value: 'repair', child: Text('Foto hasil perbaikan')),
                      DropdownMenuItem(
                          value: 'payment', child: Text('Bukti pembayaran')),
                      DropdownMenuItem(value: 'other', child: Text('Lainnya')),
                    ],
                    onChanged: (value) =>
                        setSheetState(() => selectedKind = value ?? 'other'),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () =>
                            _run(sheetContext, () => uploadPickedImage(ImageSource.camera)),
                        icon: const Icon(Icons.camera_alt_outlined),
                        label: const Text('Kamera'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _run(sheetContext, () => uploadPickedImage(ImageSource.gallery)),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Galeri'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _run(sheetContext, uploadSignature),
                        icon: const Icon(Icons.draw_outlined),
                        label: const Text('Tanda tangan'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _attachmentKindLabel(String? kind) => switch (kind) {
        'damage' => 'Kerusakan',
        'repair' => 'Perbaikan',
        'payment' => 'Bukti bayar',
        'signature' => 'Tanda tangan',
        _ => 'Lainnya',
      };

  Future<void> _previewImage(
      BuildContext context, String url, String title) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 460),
              child: InteractiveViewer(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Gambar tidak dapat dimuat.'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<Uint8List?> _openSignaturePad(BuildContext context) async {
    final strokes = <List<Offset>>[];
    return showDialog<Uint8List>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: const Text('Tanda tangan serah-terima'),
          content: SizedBox(
            width: 320,
            height: 220,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.neutral300),
              ),
              child: GestureDetector(
                onPanStart: (details) => setState(() {
                  strokes.add([details.localPosition]);
                }),
                onPanUpdate: (details) => setState(() {
                  if (strokes.isEmpty) strokes.add([]);
                  strokes.last.add(details.localPosition);
                }),
                child: CustomPaint(
                  painter: _SignaturePainter(strokes),
                  size: const Size(320, 220),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => setState(() => strokes.clear()),
              child: const Text('Hapus'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: strokes.isEmpty
                  ? null
                  : () async {
                      final recorder = ui.PictureRecorder();
                      final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 320, 220));
                      canvas.drawRect(
                        const Rect.fromLTWH(0, 0, 320, 220),
                        Paint()..color = Colors.white,
                      );
                      _SignaturePainter(strokes)
                          .paint(canvas, const Size(320, 220));
                      final image = await recorder.endRecording().toImage(320, 220);
                      final data =
                          await image.toByteData(format: ui.ImageByteFormat.png);
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, data?.buffer.asUint8List());
                      }
                    },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reschedule(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    final currentUserId = context.read<AuthProvider>().currentUser?.id;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final future = provider.getReschedules(request.id);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Penjadwalan ulang #${request.id}',
                          style: Theme.of(sheetContext).textTheme.titleLarge,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          await _proposeNewSchedule(
                              sheetContext, provider, request);
                          setSheetState(() {});
                        },
                        icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                        label: const Text('Usulkan baru'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  FutureBuilder<List<Map<String, dynamic>>>(
                    future: future,
                    builder: (_, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final items = snapshot.data ?? [];
                      if (items.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                              'Belum ada usulan perubahan jadwal untuk pesanan ini.'),
                        );
                      }
                      return ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 340),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const Divider(),
                          itemBuilder: (_, index) {
                            final item = items[index];
                            final id = int.tryParse('${item['id']}') ?? 0;
                            final proposedBy =
                                int.tryParse('${item['proposed_by']}') ?? 0;
                            final status =
                                item['status']?.toString() ?? 'pending';
                            final canRespond = status == 'pending' &&
                                currentUserId != null &&
                                proposedBy != currentUserId;
                            final when = DateTime.tryParse(
                                item['proposed_at']?.toString() ?? '');
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.schedule_outlined),
                                  title: Text(when == null
                                      ? '${item['proposed_at']}'
                                      : _dateTime(when.toLocal())),
                                  subtitle: Text(
                                    'Pengusul: ${item['proposer_name'] ?? 'Pengguna'} · Status: $status'
                                    '${(item['reason']?.toString().isNotEmpty ?? false) ? '\nAlasan: ${item['reason']}' : ''}',
                                  ),
                                ),
                                if (canRespond && id > 0)
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      FilledButton.tonalIcon(
                                        onPressed: () async {
                                          await _run(sheetContext, () async {
                                            await provider.respondReschedule(
                                              requestId: request.id,
                                              proposalId: id,
                                              decision: 'approved',
                                            );
                                            await provider.refresh();
                                          });
                                          setSheetState(() {});
                                        },
                                        icon: const Icon(Icons.check, size: 16),
                                        label: const Text('Setujui'),
                                      ),
                                      TextButton.icon(
                                        onPressed: () async {
                                          await _run(sheetContext, () async {
                                            await provider.respondReschedule(
                                              requestId: request.id,
                                              proposalId: id,
                                              decision: 'rejected',
                                            );
                                          });
                                          setSheetState(() {});
                                        },
                                        icon: const Icon(Icons.close, size: 16),
                                        label: const Text('Tolak'),
                                      ),
                                    ],
                                  ),
                              ],
                            );
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _proposeNewSchedule(BuildContext context, SerfixProvider provider,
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
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Alasan perubahan jadwal'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Alasan (opsional)',
            hintText: 'Contoh: Ada keperluan mendadak di jam sebelumnya',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Kirim usulan')),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      try {
        await provider.proposeReschedule(
          requestId: request.id,
          scheduledAt: scheduled,
          reason: reasonCtrl.text.trim(),
        );
        if (context.mounted) {
          _message(context, 'Usulan jadwal dikirim untuk persetujuan.');
        }
      } catch (error) {
        if (context.mounted) _message(context, error.toString(), error: true);
      }
    }
    reasonCtrl.dispose();
  }

  Future<void> _showTracking(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    try {
      final tracking = await provider.getTracking(request.id);
      if (!context.mounted) return;
      final status = orderStatusOf(request, viewer: provider.role);
      final eta = int.tryParse('${tracking?['eta_minutes']}');
      final heading = tracking?['status'] == 'heading';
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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lacak pesanan #${request.id}',
                          style: Theme.of(sheetContext).textTheme.titleLarge,
                        ),
                      ),
                      if (heading && eta != null && eta > 0)
                        Semantics(
                          label: 'Perkiraan tiba $eta menit lagi',
                          excludeSemantics: true,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_outlined,
                                size: AppSpacing.iconSmall,
                                color:
                                    Theme.of(sheetContext).colorScheme.primary,
                              ),
                              const SizedBox(width: AppSpacing.x1),
                              Text(
                                'Tiba ± $eta menit',
                                style: Theme.of(sheetContext)
                                    .textTheme
                                    .labelLarge,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  OrderTimeline(status: status),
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
                              userAgentPackageName: 'id.serfix.app',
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

  Future<Position?> _capturePosition() async {
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) return null;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _updateTracking(BuildContext context, SerfixProvider provider,
      SerfixRequest request) async {
    String status = 'heading';
    bool includeGps = true;
    bool submitting = false;
    final etaController = TextEditingController(text: '30');
    final noteController = TextEditingController();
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
              const SizedBox(height: 10),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(
                    labelText: 'Catatan perjalanan (opsional)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: includeGps,
                onChanged: (value) => setSheetState(() => includeGps = value),
                title: const Text('Sertakan koordinat GPS saat ini'),
                subtitle: const Text(
                    'Menampilkan posisi Anda di peta pelanggan'),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          setSheetState(() => submitting = true);
                          try {
                            final position =
                                includeGps ? await _capturePosition() : null;
                            final customNote = noteController.text.trim();
                            await provider.updateTracking(
                              requestId: request.id,
                              status: status,
                              latitude: position?.latitude,
                              longitude: position?.longitude,
                              etaMinutes: int.tryParse(etaController.text),
                              note: customNote.isNotEmpty
                                  ? customNote
                                  : (status == 'arrived'
                                      ? 'Teknisi sudah tiba di lokasi.'
                                      : 'Teknisi memperbarui status perjalanan.'),
                            );
                            if (sheetContext.mounted) Navigator.pop(sheetContext);
                            if (context.mounted) {
                              _message(
                                context,
                                position != null
                                    ? 'Status & lokasi GPS diperbarui.'
                                    : includeGps
                                        ? 'Status diperbarui (GPS tidak tersedia).'
                                        : 'Status lokasi diperbarui.',
                              );
                            }
                          } catch (error) {
                            if (sheetContext.mounted) {
                              setSheetState(() => submitting = false);
                              _message(sheetContext, error.toString(),
                                  error: true);
                            }
                          }
                        },
                  child: Text(submitting ? 'Mengirim...' : 'Simpan status'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    etaController.dispose();
    noteController.dispose();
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
  const _RequestFormSheet({
    this.initialCategoryId,
    this.initialDeviceName,
    this.initialAssetId,
  });

  final int? initialCategoryId;
  final String? initialDeviceName;
  final int? initialAssetId;

  @override
  State<_RequestFormSheet> createState() => _RequestFormSheetState();
}

class _RequestFormSheetState extends State<_RequestFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _device = TextEditingController();
  final _issue = TextEditingController();
  final _address = TextEditingController();
  final _area = TextEditingController();
  final _voucherController = TextEditingController();
  int? _categoryId;
  int? _assetId;
  late DateTime _selectedDate;
  TimeOfDay? _selectedTime;
  bool _saving = false;
  bool _scheduleMissing = false;
  XFile? _photo;
  Uint8List? _photoBytes;
  List<Map<String, dynamic>> _areas = [];
  List<Map<String, dynamic>> _addresses = [];
  List<Map<String, dynamic>> _vouchers = [];
  double _voucherDiscount = 0;
  String? _appliedVoucherCode;
  String? _voucherStatusMessage;
  bool _checkingVoucher = false;
  // Jumlah teknisi tersedia per slot ("HH:mm"). null = belum/tidak tersedia,
  // sehingga form tetap bisa dipakai tanpa data ketersediaan.
  Map<String, int>? _availability;
  String? _availabilityKey;
  bool _availabilityLoading = false;

  static const _dayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  static const _fullDayNames = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu'
  ];
  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    final categories = context.read<SerfixProvider>().categories;
    _categoryId = widget.initialCategoryId ??
        (categories.isEmpty ? null : categories.first.id);
    _assetId = widget.initialAssetId;
    if (widget.initialDeviceName != null &&
        widget.initialDeviceName!.trim().isNotEmpty) {
      _device.text = widget.initialDeviceName!.trim();
    }
    _loadOptions();
  }

  /// Area layanan dan alamat tersimpan bersifat pelengkap: bila gagal dimuat,
  /// form tetap bisa diisi manual.
  Future<void> _loadOptions() async {
    final provider = context.read<SerfixProvider>();
    try {
      final areas = await provider.getServiceAreas();
      if (mounted) setState(() => _areas = areas);
    } catch (_) {}
    try {
      final addresses = await provider.getAddresses();
      if (!mounted) return;
      setState(() => _addresses = addresses);
      final preferred = addresses.where((a) => '${a['is_default']}' == '1');
      if (preferred.isNotEmpty && _address.text.isEmpty) {
        _useAddress(preferred.first);
      }
    } catch (_) {}
    try {
      final vouchers = await provider.getVouchers();
      if (mounted) setState(() => _vouchers = vouchers);
    } catch (_) {}
  }

  @override
  void dispose() {
    _device.dispose();
    _issue.dispose();
    _address.dispose();
    _area.dispose();
    _voucherController.dispose();
    super.dispose();
  }

  Future<void> _applyVoucher(double baseFee) async {
    final code = _voucherController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _appliedVoucherCode = null;
        _voucherDiscount = 0;
        _voucherStatusMessage = null;
      });
      return;
    }
    setState(() {
      _checkingVoucher = true;
      _voucherStatusMessage = null;
    });
    try {
      final res =
          await context.read<SerfixProvider>().validateVoucher(code, baseFee);
      if (!mounted) return;
      setState(() {
        _appliedVoucherCode = res['code']?.toString() ?? code.toUpperCase();
        _voucherDiscount =
            double.tryParse('${res['discount_amount'] ?? 0}') ?? 0;
        _voucherStatusMessage =
            'Voucher $_appliedVoucherCode diterapkan (-${_money(_voucherDiscount)})';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _appliedVoucherCode = null;
        _voucherDiscount = 0;
        _voucherStatusMessage = error.toString();
      });
    } finally {
      if (mounted) setState(() => _checkingVoucher = false);
    }
  }

  ServiceCategory? _selectedCategory(List<ServiceCategory> categories) {
    for (final category in categories) {
      if (category.id == _categoryId) return category;
    }
    return null;
  }

  Map<String, dynamic>? get _selectedArea {
    final name = _area.text.trim().toLowerCase();
    for (final area in _areas) {
      if ('${area['name']}'.trim().toLowerCase() == name) return area;
    }
    return null;
  }

  bool _isOperatingDay(DateTime date) {
    final days = _selectedArea?['operating_days']?.toString() ?? '';
    if (days.trim().isEmpty) return true;
    return days
        .split(',')
        .map((day) => day.trim().toLowerCase())
        .contains(_fullDayNames[date.weekday - 1].toLowerCase());
  }

  TimeOfDay _parseTime(Object? value, TimeOfDay fallback) {
    final parts = '${value ?? ''}'.split(':');
    final hour = int.tryParse(parts.first);
    final minute = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    return hour == null ? fallback : TimeOfDay(hour: hour, minute: minute ?? 0);
  }

  /// Slot per jam di dalam jam operasional area, menyisakan durasi servis
  /// sebelum jam tutup. Slot yang sudah lewat (atau < 1 jam lagi) dinonaktifkan.
  List<(TimeOfDay, bool)> _slots(int durationMinutes) {
    final open = _parseTime(
        _selectedArea?['opening_time'], const TimeOfDay(hour: 8, minute: 0));
    final close = _parseTime(
        _selectedArea?['closing_time'], const TimeOfDay(hour: 17, minute: 0));
    final latestStart =
        close.hour * 60 + close.minute - durationMinutes.clamp(30, 480);
    final earliest = DateTime.now().add(const Duration(hours: 1));
    final slots = <(TimeOfDay, bool)>[];
    for (var minutes = open.hour * 60 + open.minute;
        minutes <= latestStart;
        minutes += 60) {
      final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
      final at = DateTime(_selectedDate.year, _selectedDate.month,
          _selectedDate.day, time.hour, time.minute);
      slots.add((time, at.isAfter(earliest)));
    }
    return slots;
  }

  String _slotKey(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  /// Muat ulang ketersediaan bila layanan, area, atau tanggal berubah.
  void _syncAvailability() {
    final area = _area.text.trim();
    final categoryId = _categoryId;
    final key = '$area|$categoryId|$_selectedDate';
    if (key == _availabilityKey) return;
    _availabilityKey = key;
    if (area.isEmpty || categoryId == null || _selectedArea == null) {
      _availability = null;
      return;
    }
    _availabilityLoading = true;
    final provider = context.read<SerfixProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      Map<String, int>? result;
      try {
        final slots = await provider.getSlotAvailability(
            area: area, categoryId: categoryId, date: _selectedDate);
        result = {
          for (final slot in slots)
            '${slot['time']}': int.tryParse('${slot['available']}') ?? 0,
        };
      } catch (_) {
        result = null;
      }
      if (!mounted || _availabilityKey != key) return;
      setState(() {
        _availability = result;
        _availabilityLoading = false;
      });
    });
  }

  DateTime? get _scheduledAt => _selectedTime == null
      ? null
      : DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day,
          _selectedTime!.hour, _selectedTime!.minute);

  void _useAddress(Map<String, dynamic> address) {
    _address.text = address['address']?.toString() ?? '';
    final area = address['area']?.toString() ?? '';
    if (area.isNotEmpty) _area.text = area;
    setState(() {});
  }

  String _hhmm(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}.${time.minute.toString().padLeft(2, '0')}';

  String _duration(int minutes) => minutes < 60
      ? '$minutes menit'
      : minutes % 60 == 0
          ? '${minutes ~/ 60} jam'
          : '${minutes ~/ 60} jam ${minutes % 60} menit';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = context.watch<SerfixProvider>().categories;
    if (_categoryId == null && categories.isNotEmpty) {
      _categoryId = categories.first.id;
    }
    final category = _selectedCategory(categories);
    _syncAvailability();
    final availability = _availability;
    // Slot yang sudah lewat atau tanpa teknisi tersedia tidak bisa dipilih.
    final slots = [
      for (final slot in _slots(category?.durationMinutes ?? 120))
        (
          slot.$1,
          slot.$2 &&
              (availability == null || (availability[_slotKey(slot.$1)] ?? 0) > 0),
        ),
    ];
    if (_selectedTime != null &&
        !slots.any((slot) => slot.$1 == _selectedTime && slot.$2)) {
      _selectedTime = null;
    }
    final today = DateTime.now();
    final dates = List.generate(
        14,
        (index) => DateTime(today.year, today.month, today.day)
            .add(Duration(days: index)));

    return FractionallySizedBox(
      heightFactor: 0.94,
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.x2),
            Container(
              width: AppSpacing.dragHandleWidth,
              height: AppSpacing.dragHandleHeight,
              decoration: BoxDecoration(
                color: AppColors.neutral300,
                borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  20, AppSpacing.x3, AppSpacing.x2, AppSpacing.x1),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Pesan layanan',
                        style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 0, 20,
                    MediaQuery.viewInsetsOf(context).bottom + AppSpacing.x4),
                children: [
                  // ---------- 1. Layanan (harga & durasi terlihat lebih dulu)
                  const _BookingStepHeading(
                      number: 1, title: 'Pilih layanan'),
                  if (categories.isEmpty)
                    const SerfixEmptyState(
                      title: 'Layanan belum tersedia',
                      message: 'Tarik layar beranda untuk memuat ulang katalog.',
                    )
                  else
                    for (final item in categories)
                      _BookingServiceOption(
                        category: item,
                        selected: item.id == _categoryId,
                        priceLabel: 'Mulai ${_money(item.baseFee)}',
                        durationLabel: '± ${_duration(item.durationMinutes)}',
                        icon: _categoryIcon(item.name),
                        onTap: () => setState(() => _categoryId = item.id),
                      ),

                  // ---------- 2. Jadwal
                  const SizedBox(height: AppSpacing.x4),
                  const _BookingStepHeading(number: 2, title: 'Pilih jadwal'),
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: dates.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(width: AppSpacing.x2),
                      itemBuilder: (_, index) {
                        final date = dates[index];
                        final open = _isOperatingDay(date);
                        final selected = date == _selectedDate;
                        final title = index == 0
                            ? 'Hari ini'
                            : index == 1
                                ? 'Besok'
                                : _dayNames[date.weekday - 1];
                        return _DateChip(
                          title: title,
                          subtitle:
                              '${date.day} ${_monthNames[date.month - 1]}',
                          selected: selected,
                          enabled: open,
                          semanticLabel:
                              '${_fullDayNames[date.weekday - 1]}, ${date.day} '
                              '${_monthNames[date.month - 1]}'
                              '${open ? '' : ', area tutup'}',
                          onTap: () => setState(() {
                            _selectedDate = date;
                            _scheduleMissing = false;
                          }),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x3),
                  if (!_isOperatingDay(_selectedDate))
                    Text(
                      'Area ${_area.text.trim()} tidak beroperasi pada hari ini. '
                      'Pilih tanggal lain.',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: theme.colorScheme.error),
                    )
                  else if (_availabilityLoading && availability == null)
                    const SerfixSkeleton(height: 44, radius: AppSpacing.radiusMd)
                  else if (slots.every((slot) => !slot.$2))
                    Text(
                      availability != null
                          ? 'Semua teknisi di ${_area.text.trim()} sudah penuh '
                              'pada tanggal ini. Pilih tanggal lain.'
                          : 'Tidak ada slot tersisa pada tanggal ini. Pilih tanggal lain.',
                      style: theme.textTheme.bodySmall,
                    )
                  else
                    Wrap(
                      spacing: AppSpacing.x2,
                      runSpacing: AppSpacing.x2,
                      children: [
                        for (final slot in slots)
                          ChoiceChip(
                            label: availability == null
                                ? Text(_hhmm(slot.$1))
                                : Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(_hhmm(slot.$1)),
                                      Text(
                                        (availability[_slotKey(slot.$1)] ?? 0) > 0
                                            ? '${availability[_slotKey(slot.$1)]} teknisi'
                                            : 'Penuh',
                                        style: theme.textTheme.labelSmall,
                                      ),
                                    ],
                                  ),
                            selected: _selectedTime == slot.$1,
                            onSelected: slot.$2
                                ? (_) => setState(() {
                                      _selectedTime = slot.$1;
                                      _scheduleMissing = false;
                                    })
                                : null,
                            tooltip: slot.$2
                                ? null
                                : (availability != null &&
                                        (availability[_slotKey(slot.$1)] ?? 0) == 0
                                    ? 'Teknisi penuh'
                                    : 'Slot sudah lewat'),
                          ),
                      ],
                    ),
                  if (_scheduleMissing)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.x2),
                      child: Text(
                        'Pilih jam kedatangan teknisi.',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.error),
                      ),
                    ),
                  const SizedBox(height: AppSpacing.x1),
                  Text(
                    _selectedArea == null
                        ? 'Pilih area di langkah 4 untuk melihat ketersediaan teknisi. '
                            'Jam layanan umum 08.00–17.00.'
                        : 'Jam layanan ${_area.text.trim()}: '
                            '${_hhmm(_parseTime(_selectedArea!['opening_time'], const TimeOfDay(hour: 8, minute: 0)))}–'
                            '${_hhmm(_parseTime(_selectedArea!['closing_time'], const TimeOfDay(hour: 17, minute: 0)))}. '
                            'Teknisi dikonfirmasi setelah pesanan dikirim.',
                    style: theme.textTheme.bodySmall,
                  ),

                  // ---------- 3. Kendala
                  const SizedBox(height: AppSpacing.x6),
                  const _BookingStepHeading(
                      number: 3, title: 'Ceritakan kendalanya'),
                  _input(_device, 'Perangkat', 'Contoh: AC Daikin 1 PK'),
                  _input(_issue, 'Keluhan', 'Contoh: AC menyala tapi tidak dingin',
                      maxLines: 3),
                  const SizedBox(height: AppSpacing.x3),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _pickPhoto,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(
                        _photo == null
                            ? 'Tambah foto kerusakan (opsional)'
                            : 'Ganti foto',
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
                        semanticLabel: 'Foto kerusakan yang dipilih',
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

                  // ---------- 4. Alamat
                  const SizedBox(height: AppSpacing.x6),
                  const _BookingStepHeading(number: 4, title: 'Alamat servis'),
                  if (_addresses.isNotEmpty)
                    Wrap(
                      spacing: AppSpacing.x2,
                      runSpacing: AppSpacing.x2,
                      children: [
                        for (final address in _addresses.take(4))
                          ActionChip(
                            avatar: const Icon(Icons.bookmark_outline, size: 18),
                            label: Text(address['label']?.toString() ??
                                'Alamat tersimpan'),
                            onPressed: () => _useAddress(address),
                          ),
                      ],
                    ),
                  _input(_address, 'Alamat lengkap',
                      'Nama jalan, nomor rumah, patokan',
                      maxLines: 2),
                  if (_areas.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.x3),
                    Text('Area layanan', style: theme.textTheme.labelLarge),
                    const SizedBox(height: AppSpacing.x2),
                    FormField<String>(
                      validator: (_) => _area.text.trim().isEmpty
                          ? 'Pilih area layanan'
                          : null,
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: AppSpacing.x2,
                            runSpacing: AppSpacing.x2,
                            children: [
                              for (final area in _areas)
                                ChoiceChip(
                                  label: Text('${area['name']}'),
                                  selected: _selectedArea == area,
                                  onSelected: (_) {
                                    setState(() =>
                                        _area.text = '${area['name']}');
                                    field.didChange(_area.text);
                                  },
                                ),
                            ],
                          ),
                          if (field.hasError)
                            Padding(
                              padding:
                                  const EdgeInsets.only(top: AppSpacing.x2),
                              child: Text(
                                field.errorText!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.error),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ] else
                    _input(_area, 'Area layanan', 'Contoh: Surabaya'),

                  const SizedBox(height: AppSpacing.x6),
                  const _BookingStepHeading(
                      number: 5, title: 'Voucher promo (opsional)'),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _voucherController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Kode voucher',
                            hintText: 'Masukkan kode voucher',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.x2),
                      FilledButton.tonal(
                        onPressed: _checkingVoucher || category == null
                            ? null
                            : () => _applyVoucher(category.baseFee),
                        child: Text(_checkingVoucher ? '...' : 'Cek'),
                      ),
                    ],
                  ),
                  if (_vouchers.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.x2),
                    Wrap(
                      spacing: AppSpacing.x2,
                      runSpacing: AppSpacing.x2,
                      children: [
                        for (final v in _vouchers.take(4))
                          ActionChip(
                            avatar: const Icon(Icons.local_offer_outlined,
                                size: 16),
                            label: Text('${v['code']}'),
                            onPressed: category == null
                                ? null
                                : () {
                                    _voucherController.text =
                                        '${v['code'] ?? ''}';
                                    _applyVoucher(category.baseFee);
                                  },
                          ),
                      ],
                    ),
                  ],
                  if (_voucherStatusMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.x2),
                      child: Text(
                        _voucherStatusMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: _appliedVoucherCode != null
                              ? AppColors.success
                              : theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ---------- Ringkasan sticky + satu CTA
            Material(
              elevation: 8,
              color: theme.colorScheme.surface,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      20, AppSpacing.x3, 20, AppSpacing.x3),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        container: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Estimasi biaya mulai',
                                      style: theme.textTheme.bodySmall),
                                  Text(
                                    category == null
                                        ? '-'
                                        : _money((category.baseFee - _voucherDiscount)
                                            .clamp(0, double.infinity)),
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  if (_voucherDiscount > 0)
                                    Text(
                                      'Hemat ${_money(_voucherDiscount)} ($_appliedVoucherCode)',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                          color: AppColors.success),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.x3),
                            Flexible(
                              child: Text(
                                _scheduledAt == null
                                    ? 'Jadwal belum dipilih'
                                    : '${_fullDayNames[_scheduledAt!.weekday - 1]}, '
                                        '${_dateTime(_scheduledAt!)}',
                                textAlign: TextAlign.end,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: _scheduledAt == null
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.x3),
                      SerfixPrimaryButton(
                        label: 'Kirim pesanan',
                        icon: Icons.send_outlined,
                        isLoading: _saving,
                        onPressed:
                            _saving || categories.isEmpty ? null : _submit,
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        'Harga akhir mengikuti diagnosis teknisi. Setiap '
                        'perubahan biaya menunggu persetujuan Anda, dan pesanan '
                        'dapat dibatalkan sebelum pekerjaan dimulai.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _input(TextEditingController controller, String label, String hint,
          {int maxLines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          controller: controller,
          maxLines: maxLines,
          minLines: 1,
          textInputAction:
              maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
          decoration: InputDecoration(labelText: label, hintText: hint),
          validator: (value) =>
              value == null || value.trim().isEmpty ? '$label wajib diisi' : null,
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

  Future<void> _submit() async {
    final formValid = _formKey.currentState!.validate();
    final scheduledAt = _scheduledAt;
    setState(() => _scheduleMissing = scheduledAt == null);
    if (!formValid || scheduledAt == null || _categoryId == null) {
      _message(context, 'Lengkapi data yang ditandai sebelum mengirim.',
          error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final provider = context.read<SerfixProvider>();
      final requestId = await provider.createRequest(
        categoryId: _categoryId!,
        deviceName: _device.text.trim(),
        issue: _issue.text.trim(),
        address: _address.text.trim(),
        area: _area.text.trim(),
        scheduledAt: scheduledAt,
        assetId: _assetId,
        voucherCode: _appliedVoucherCode,
      );
      if (!mounted) return;
      String? photoMessage;
      final photo = _photo;
      final photoBytes = _photoBytes;
      if (photo != null && photoBytes != null) {
        if (requestId == null) {
          photoMessage = 'Pesanan terkirim, tetapi foto belum tertaut. Anda '
              'dapat menambahkannya dari menu Lampiran.';
        } else {
          try {
            await provider.uploadAttachment(
              requestId: requestId,
              kind: 'damage',
              fileName: photo.name,
              base64: base64Encode(photoBytes),
            );
          } catch (error) {
            photoMessage = 'Pesanan terkirim, tetapi foto belum terunggah: '
                '$error. Anda dapat mengunggahnya lagi dari menu Lampiran.';
          }
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      _message(
        context,
        photoMessage ??
            'Pesanan terkirim. Kami akan memberi tahu Anda saat teknisi '
                'dikonfirmasi.',
        error: photoMessage != null,
      );
    } catch (error) {
      if (mounted) _message(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _BookingStepHeading extends StatelessWidget {
  const _BookingStepHeading({required this.number, required this.title});

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: 'Langkah $number dari 5: $title',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.x3),
        child: Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: theme.colorScheme.onPrimary,
              child: Text('$number',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: AppSpacing.x2),
            Text(title, style: theme.textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}

class _BookingServiceOption extends StatelessWidget {
  const _BookingServiceOption({
    required this.category,
    required this.selected,
    required this.priceLabel,
    required this.durationLabel,
    required this.icon,
    required this.onTap,
  });

  final ServiceCategory category;
  final bool selected;
  final String priceLabel;
  final String durationLabel;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final facts = [
      priceLabel,
      durationLabel,
      if (category.warrantyMonths > 0) 'Garansi ${category.warrantyMonths} bulan',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x2),
      child: Semantics(
        selected: selected,
        button: true,
        inMutuallyExclusiveGroup: true,
        label: '${category.name}. ${facts.join(', ')}',
        excludeSemantics: true,
        child: Material(
          color: selected
              ? primary.withValues(alpha: 0.08)
              : theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            side: BorderSide(
              color: selected ? primary : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x3),
              child: Row(
                children: [
                  Icon(icon, color: primary),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.name, style: theme.textTheme.titleSmall),
                        if (category.description.isNotEmpty)
                          Text(
                            category.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          facts.join(' · '),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: selected
                        ? primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.semanticLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final foreground = !enabled
        ? theme.colorScheme.onSurfaceVariant
        : selected
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: selected ? primary : theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          side: BorderSide(
            color: selected ? primary : theme.colorScheme.outlineVariant,
          ),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: SizedBox(
            width: 72,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title,
                    style: theme.textTheme.labelMedium?.copyWith(
                        color: foreground, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(enabled ? subtitle : 'Tutup',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: foreground)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WarrantyList extends StatelessWidget {
  const _WarrantyList({this.showHeading = true});

  final bool showHeading;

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
          if (showHeading) ...[
            Text('Garansi dan klaim',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
          ],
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
          Card(
            child: ListTile(
              leading: const Icon(Icons.work_history_outlined,
                  color: AppColors.primary),
              title: const Text('Absensi, shift & rute harian'),
              subtitle: const Text('Check-in/out GPS, jadwal shift, dan urutan kunjungan'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const TechnicianOperationsPage()),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.x3),
          _InventoryList(parts: provider.parts),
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
                  subtitle: const Text('Kelola alamat rumah/kantor & titik GPS'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const CustomerAddressesPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.loyalty_outlined,
                      color: AppColors.primary),
                  title: const Text('Voucher, poin loyalty & referral'),
                  subtitle: const Text('Tukar poin, lihat promo, dan kode referral'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const CustomerRewardsPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.event_repeat_outlined,
                      color: AppColors.primary),
                  title: const Text('Langganan perawatan berkala'),
                  subtitle: const Text('Jadwal cuci & perawatan rutin otomatis'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const CustomerSubscriptionsPage()),
                  ),
                ),
              ],
            ),
          ),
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
          const SizedBox(height: AppSpacing.x4),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.confirmation_number_outlined,
                      color: AppColors.primary),
                  title: const Text('Kelola voucher promo'),
                  subtitle: const Text('Buat kode diskon nominal atau persentase'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const AdminVouchersPage()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.cancel_schedule_send_outlined,
                      color: AppColors.primary),
                  title: const Text('Pembatalan & refund'),
                  subtitle:
                      const Text('Tinjau pengajuan pembatalan dan proses refund'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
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
                    MaterialPageRoute(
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
                    MaterialPageRoute(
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
                      MaterialPageRoute(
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

  Future<void> _saveAsset(BuildContext context,
      {Map<String, dynamic>? existing}) async {
    final provider = context.read<SerfixProvider>();
    final assetId = int.tryParse('${existing?['id']}');
    final name =
        TextEditingController(text: existing?['name']?.toString() ?? '');
    final brand =
        TextEditingController(text: existing?['brand']?.toString() ?? '');
    final model =
        TextEditingController(text: existing?['model']?.toString() ?? '');
    final serial = TextEditingController(
        text: existing?['serial_number']?.toString() ?? '');
    final nextService = TextEditingController(
        text: existing?['next_service_at']?.toString() ?? '');
    int? categoryId = int.tryParse('${existing?['category_id']}');
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(existing == null
              ? 'Tambah aset/ perangkat'
              : 'Ubah aset/ perangkat'),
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
                TextField(
                  controller: nextService,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Jadwal servis berikutnya (opsional)',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate:
                          DateTime.tryParse(nextService.text) ?? now,
                      firstDate: now.subtract(const Duration(days: 30)),
                      lastDate: now.add(const Duration(days: 730)),
                    );
                    if (picked != null) {
                      nextService.text =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                    }
                  },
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
                assetId: assetId,
                name: name.text.trim(),
                categoryId: categoryId,
                brand: brand.text.trim(),
                model: model.text.trim(),
                serialNumber: serial.text.trim(),
                nextServiceAt: nextService.text.trim(),
              ));
    }
    name.dispose();
    brand.dispose();
    model.dispose();
    serial.dispose();
    nextService.dispose();
  }

  Future<void> _showAssetHistory(
      BuildContext context, Map<String, dynamic> asset) async {
    final assetId = int.tryParse('${asset['id']}') ?? 0;
    if (assetId < 1) return;
    final provider = context.read<SerfixProvider>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Riwayat servis · ${asset['name']}',
                  style: Theme.of(sheetContext).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.x3),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: provider.getAssetHistory(assetId),
                builder: (_, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final rows = snapshot.data ?? [];
                  if (rows.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('Belum ada riwayat servis untuk perangkat ini.'),
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: ListView(
                      shrinkWrap: true,
                      children: rows
                          .map((item) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.build_circle_outlined),
                                title: Text(item['description']?.toString() ?? ''),
                                subtitle:
                                    Text(item['performed_at']?.toString() ?? ''),
                                trailing: Text(_money(
                                    num.tryParse('${item['cost']}') ?? 0)),
                              ))
                          .toList(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _isServiceDueSoon(Object? rawDate) {
    final date = DateTime.tryParse(rawDate?.toString() ?? '');
    if (date == null) return false;
    return date.difference(DateTime.now()).inDays <= 7;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<SerfixProvider>();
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
                  onPressed: () => _saveAsset(context),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (assets.isEmpty)
              const Text('Belum ada perangkat yang didaftarkan.')
            else
              ...assets.map((asset) {
                final id = int.tryParse('${asset['id']}') ?? 0;
                final dueSoon = _isServiceDueSoon(asset['next_service_at']);
                final label = [
                  asset['name']?.toString() ?? '',
                  asset['brand']?.toString() ?? '',
                  asset['model']?.toString() ?? '',
                ].where((e) => e.trim().isNotEmpty).join(' ');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.devices_outlined),
                      title: Row(
                        children: [
                          Expanded(child: Text(asset['name']?.toString() ?? '')),
                          if (dueSoon)
                            const Chip(
                              label: Text('Perlu servis'),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                      subtitle: Text(
                          '${asset['brand'] ?? ''} ${asset['model'] ?? ''} · '
                          'SN: ${asset['serial_number']?.toString().isNotEmpty == true ? asset['serial_number'] : '-'} · '
                          'Jadwal: ${asset['next_service_at'] ?? 'belum diatur'}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'qr') {
                            showDialog<void>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title:
                                    Text(asset['name']?.toString() ?? 'QR aset'),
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
                            );
                          } else if (value == 'edit') {
                            _saveAsset(context, existing: asset);
                          } else if (value == 'delete' && id > 0) {
                            _run(context, () => provider.deleteAsset(id));
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'qr', child: Text('QR aset')),
                          PopupMenuItem(value: 'edit', child: Text('Ubah aset')),
                          PopupMenuItem(
                              value: 'delete', child: Text('Hapus aset')),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _showRequestForm(
                            context,
                            initialCategoryId:
                                int.tryParse('${asset['category_id']}'),
                            initialDeviceName: label,
                            initialAssetId: id > 0 ? id : null,
                          ),
                          icon: const Icon(Icons.handyman_outlined, size: 16),
                          label: const Text('Pesan servis'),
                        ),
                        TextButton.icon(
                          onPressed: () => _showAssetHistory(context, asset),
                          icon: const Icon(Icons.history, size: 16),
                          label: const Text('Riwayat servis'),
                        ),
                      ],
                    ),
                    const Divider(),
                  ],
                );
              }),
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
              ...staff.map((member) {
                final isTech = member['role'] == 'technician';
                final available = '${member['is_available']}' != '0';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(_roleIcon(_roleFromString(
                      member['role'] as String? ?? 'manager'))),
                  title: Text(member['name'] as String? ?? ''),
                  subtitle: Text(
                    '${member['role']} · ${member['service_area'] ?? member['email']}'
                    '${isTech ? ' · ${available ? 'Aktif' : 'Nonaktif'}' : ''}',
                  ),
                  trailing: isTech
                      ? IconButton(
                          tooltip: 'Ubah teknisi',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () =>
                              _editTechnician(context, member, categories),
                        )
                      : null,
                );
              }),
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
                  color: selected ? accent : AppColors.neutral500,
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
            colors: [Color(0xFFEAF4FF), Color(0xFFE5F9F5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: AppColors.neutral200),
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
                        color: Colors.white,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                        border: Border.all(
                          color: AppColors.neutral200,
                        ),
                      ),
                      child: Text(
                        'SERFIX CARE',
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: AppColors.primary,
                                  letterSpacing: 0.7,
                                ),
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.verified_user_outlined,
                      color: AppColors.brandTeal,
                      size: AppSpacing.iconMedium,
                    ),
                    const SizedBox(width: AppSpacing.x1),
                    Text(
                      'TERVERIFIKASI',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: AppColors.secondary,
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
                                  color: AppColors.neutral900,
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
                                  color: AppColors.neutral600,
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
                ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: AppSpacing.tapTarget),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onPressed();
                      },
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusMd),
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, AppColors.brandTeal],
                          ),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.x4,
                            vertical: AppSpacing.x3,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                buttonLabel,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(color: Colors.white),
                              ),
                              const SizedBox(width: AppSpacing.x2),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: AppSpacing.iconSmall,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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
  String? initialDeviceName,
  int? initialAssetId,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RequestFormSheet(
        initialCategoryId: initialCategoryId,
        initialDeviceName: initialDeviceName,
        initialAssetId: initialAssetId,
      ),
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
  SerfixRequest request,
) async {
  final directCancel = request.status == ServiceRequestStatus.requested;
  final reasonCtrl = TextEditingController();
  final confirm = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(directCancel
          ? 'Batalkan pengajuan?'
          : 'Ajukan pembatalan servis?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(directCancel
              ? 'Pengajuan servis ini akan langsung dibatalkan.'
              : 'Karena teknisi sudah ditugaskan/berjalan, pengajuan pembatalan akan ditinjau admin beserta perhitungan refund bila ada.'),
          if (!directCancel) ...[
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan pembatalan',
                hintText: 'Jelaskan alasan pembatalan',
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(directCancel ? 'Batalkan' : 'Kirim pengajuan'),
        ),
      ],
    ),
  );
  if (confirm == true && context.mounted) {
    if (directCancel) {
      await _run(context, () => provider.cancelRequest(request.id));
    } else {
      final reason = reasonCtrl.text.trim();
      if (reason.isEmpty) {
        _message(context, 'Alasan pembatalan wajib diisi.', error: true);
      } else {
        await _run(
            context, () => provider.requestCancellation(request.id, reason));
      }
    }
  }
  reasonCtrl.dispose();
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
  String gatewayProvider = 'qris';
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
                DropdownMenuItem(value: 'qr', child: Text('QRIS / Payment Gateway')),
                DropdownMenuItem(value: 'cash', child: Text('Tunai')),
              ],
              onChanged: (value) => setState(() => method = value!),
            ),
            if (method == 'qr') ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: gatewayProvider,
                decoration: const InputDecoration(labelText: 'Provider Gateway'),
                items: const [
                  DropdownMenuItem(value: 'qris', child: Text('QRIS Statis / Referensi')),
                  DropdownMenuItem(value: 'midtrans', child: Text('Midtrans Snap')),
                  DropdownMenuItem(value: 'xendit', child: Text('Xendit Invoice')),
                ],
                onChanged: (value) => setState(() => gatewayProvider = value!),
              ),
            ] else ...[
              const SizedBox(height: 10),
              TextField(
                controller: reference,
                decoration: const InputDecoration(
                  labelText: 'Nomor referensi (opsional)',
                ),
              ),
            ],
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
            await provider.createGatewayPayment(request.id, gatewayProvider);
        if (context.mounted) {
          final gatewayRef = transaction['gateway_reference']?.toString() ?? '';
          final checkoutUrl = transaction['checkout_url']?.toString() ?? '';
          final qrPayload = checkoutUrl.isNotEmpty ? checkoutUrl : gatewayRef;
          await showDialog<void>(
            context: context,
            builder: (qrContext) => AlertDialog(
              title: Text('Pembayaran ${gatewayProvider.toUpperCase()}'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (qrPayload.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: QrImageView(data: qrPayload, size: 180),
                      ),
                    const SizedBox(height: 12),
                    Text('Referensi: $gatewayRef',
                        textAlign: TextAlign.center),
                    Text(
                        'Jumlah: ${_money((transaction['amount'] as num?)?.toDouble() ?? 0)}'),
                    if (checkoutUrl.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SelectableText(
                        checkoutUrl,
                        style: const TextStyle(fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: checkoutUrl));
                              _message(qrContext, 'Link checkout disalin.');
                            },
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('Salin link'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => SharePlus.instance
                                .share(ShareParams(text: checkoutUrl)),
                            icon: const Icon(Icons.share, size: 16),
                            label: const Text('Bagikan'),
                          ),
                        ],
                      ),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Scan QR atau gunakan kode referensi di atas. Status akan diperbarui otomatis setelah pembayaran terverifikasi.',
                          style: TextStyle(fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(qrContext),
                  child: const Text('Tutup'),
                ),
              ],
            ),
          );
          await provider.refresh();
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

Future<void> _editTechnician(
  BuildContext context,
  Map<String, dynamic> member,
  List<ServiceCategory> categories,
) async {
  final id = int.tryParse('${member['id']}') ?? 0;
  if (id < 1) return;
  final provider = context.read<SerfixProvider>();
  final area = TextEditingController(
      text: member['service_area']?.toString() ?? '');
  final phone = TextEditingController(text: member['phone']?.toString() ?? '');
  bool available = '${member['is_available']}' != '0';
  final skills = <int>{
    for (final raw in (member['skill_ids']?.toString() ?? '').split(','))
      if (int.tryParse(raw.trim()) != null) int.parse(raw.trim()),
  };
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Ubah teknisi · ${member['name']}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: area,
                    decoration:
                        const InputDecoration(labelText: 'Area layanan')),
                TextField(
                    controller: phone,
                    decoration:
                        const InputDecoration(labelText: 'Nomor telepon')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: available,
                  title: const Text('Tersedia untuk penugasan'),
                  onChanged: (v) => setState(() => available = v),
                ),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(top: 8),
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
            ),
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
  if (ok == true && context.mounted) {
    await _run(
      context,
      () => provider.updateTechnician(
        id: id,
        area: area.text.trim(),
        phone: phone.text.trim(),
        isAvailable: available,
        skills: skills.toList(),
      ),
    );
  }
  area.dispose();
  phone.dispose();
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

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.3, paint);
        continue;
      }
      final path = ui.Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
