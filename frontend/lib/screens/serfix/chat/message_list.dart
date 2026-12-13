import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../models/user.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../../../widgets/serfix_components.dart';
import '../requests/booking/booking_schedule.dart' show formatSlotTime;
import '../serfix_helpers.dart';
import '../widgets/not_loaded.dart';
import '../widgets/popup_notice.dart';

class MessageList extends StatelessWidget {
  const MessageList({super.key, this.showHeading = true});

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
          Text('Chat', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Setiap pesanan punya chat sendiri.'),
          const SizedBox(height: 14),
        ],
        if (!provider.hasLoaded)
          NotLoadedYet(what: 'Chat', withRetry: !showHeading)
        else if (requests.isEmpty)
          SerfixEmptyState(
            title: 'Belum ada chat',
            message: switch (provider.role) {
              SerfixRole.customer =>
                'Setelah Anda memesan servis, chat dengan teknisinya muncul '
                    'di sini.',
              SerfixRole.technician =>
                'Setelah Anda ditugaskan ke sebuah pesanan, chat dengan '
                    'pelanggannya muncul di sini.',
              _ => 'Chat muncul di sini setelah ada pesanan masuk.',
            },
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
                  onTap: () => openChat(context, request),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.x3,
                      vertical: AppSpacing.x2,
                    ),
                    child: Row(
                      children: [
                        SerfixAvatar(name: contact ?? '', radius: 24),
                        const SizedBox(width: AppSpacing.x3),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                contact ?? _noTechnician,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: AppSpacing.x1),
                              Text(
                                joinFacts([
                                  _chatSubject(request),
                                  orderStatusOf(request, viewer: provider.role)
                                      .label,
                                ]),
                                maxLines: 2,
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
        if (provider.hasMoreRequests)
          Center(
            child: TextButton.icon(
              onPressed: provider.isLoadingMoreRequests
                  ? null
                  : () => provider.loadMoreRequests().catchError(
                        (Object error) {
                          if (context.mounted) showSerfixError(context, error);
                        },
                      ),
              icon: const Icon(Icons.expand_more),
              label: const Text('Muat chat yang lebih lama'),
            ),
          ),
      ],
    );
  }

  static Future<void> openChat(
      BuildContext context, SerfixRequest request) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => _ChatScreen(request: request),
      ),
    );
  }
}

/// Nama perangkatnya, bukan layanannya: teknisi yang sama sering menangani
/// beberapa "Servis AC", dan hanya perangkatnya yang membedakan.
String _chatSubject(SerfixRequest request) =>
    request.device.isEmpty ? request.service : request.device;

class _ChatScreen extends StatefulWidget {
  const _ChatScreen({required this.request});
  final SerfixRequest request;

  @override
  State<_ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<_ChatScreen> {
  /// Batas panjang pesan di server.
  static const _maxMessageLength = 5000;

  final _messageController = TextEditingController();
  List<ChatMessage> _messages = [];
  bool _loading = true;
  String? _loadError;
  bool _sending = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // Pesan baru dari lawan bicara muncul otomatis selama layar chat terbuka.
    _refreshTimer = Timer.periodic(
        const Duration(seconds: 5), (_) => _load(background: true));
  }

  Future<void> _load(
      {bool showLoading = false, bool background = false}) async {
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
          (messages.isEmpty || messages.last.id == _messages.last.id);
      if (!unchanged || _loadError != null) {
        setState(() {
          _messages = messages;
          _loadError = null;
        });
      }
    } catch (error) {
      // Kegagalan refresh latar belakang tidak menimpa percakapan yang tampil.
      if (mounted && !background) {
        setState(() => _loadError = friendlyError(error));
      }
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    var sent = false;
    try {
      await context.read<SerfixProvider>().sendMessage(widget.request.id, text);
      sent = true;
      _messageController.clear();
    } catch (error) {
      // Tulisannya tetap ada di kolom, jadi bisa langsung dikirim ulang.
      // Pesannya tampil di atas supaya kolom itu tidak tertutup.
      if (mounted) {
        showPopupNotice(
          context,
          'Pesan belum terkirim. ${friendlyError(error)}',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    // Pesannya sudah terkirim. Bila memuat ulang gagal, percakapan yang
    // tampil tidak diganti pesan error.
    if (sent) await _load(background: true);
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _messageController.dispose();
    super.dispose();
  }

  /// Nama pengirim untuk pesan yang bukan dari lawan bicara utama, supaya
  /// balasan admin tidak terbaca seolah-olah dari teknisi.
  String? _otherSender(
      ChatMessage message, SerfixRequest request, String? contact) {
    final name = message.senderName.trim();
    if (name.isEmpty || name == contact) return null;
    final isParty = message.senderId == request.customerId ||
        message.senderId == request.technicianId;
    return isParty ? name : '$name (SerFix)';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = context.watch<AuthProvider>().currentUser;
    // Teknisi bisa baru ditugaskan selagi layar ini terbuka.
    final request = context
            .watch<SerfixProvider>()
            .requests
            .where((item) => item.id == widget.request.id)
            .firstOrNull ??
        widget.request;
    final contact = _chatContactName(user, request);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            SerfixAvatar(name: contact ?? '', radius: 18),
            const SizedBox(width: AppSpacing.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    contact ?? _noTechnician,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    joinFacts(
                        [_chatSubject(request), 'Pesanan #${request.id}']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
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
            if (contact == null &&
                request.status == ServiceRequestStatus.requested)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.x4, AppSpacing.x2, AppSpacing.x4, 0),
                child: Text(
                  'Teknisi belum ditugaskan. Pesan Anda tersimpan, dan bisa '
                  'dibaca teknisinya begitu ia ditugaskan.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            Expanded(
              child: Container(
                color: theme.scaffoldBackgroundColor,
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
                            title: 'Chat belum bisa dibuka',
                            message: _loadError!,
                            actionLabel: 'Coba lagi',
                            onAction: () => _load(showLoading: true),
                          )
                        : _messages.isEmpty
                            ? SerfixEmptyState(
                                title: 'Belum ada pesan',
                                message: user?.role == 'customer'
                                    ? 'Tanyakan apa saja tentang servis ini, '
                                        'atau beri patokan supaya alamat Anda '
                                        'mudah ditemukan.'
                                    : 'Tulis pesan pertama untuk pelanggan di '
                                        'bawah.',
                              )
                            : ListView.builder(
                                reverse: true,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.x3,
                                  vertical: AppSpacing.x4,
                                ),
                                itemCount: _messages.length,
                                itemBuilder: (context, index) {
                                  final item =
                                      _messages[_messages.length - index - 1];
                                  final isMine = item.senderId == user?.id;
                                  return _ChatMessageBubble(
                                    message: item.message,
                                    sender: isMine
                                        ? null
                                        : _otherSender(item, request, contact),
                                    timestamp: item.createdAt,
                                    isMine: isMine,
                                  );
                                },
                              ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: theme.dividerColor.withValues(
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
                      maxLength: _maxMessageLength,
                      textInputAction: TextInputAction.send,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Tulis pesan',
                        counterText: '',
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerHighest,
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
                            color: theme.colorScheme.primary,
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
                      tooltip: 'Kirim',
                      onPressed: _sending ? null : _send,
                      style: IconButton.styleFrom(
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                      ),
                      icon: _sending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.colorScheme.onPrimary,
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
    required this.sender,
    required this.timestamp,
    required this.isMine,
  });

  final String message;

  /// Diisi bila pengirimnya bukan lawan bicara yang tertulis di atas layar.
  final String? sender;
  final DateTime? timestamp;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final sender = this.sender;
    // Pesan sendiri: tint warna utama di atas permukaan (bukan hijau ala
    // aplikasi chat lain). Kontras teks diuji: 13:1 terang, 8,9:1 gelap.
    final bubbleColor = isMine
        ? Color.alphaBlend(
            theme.colorScheme.primary.withValues(alpha: isDark ? 0.22 : 0.14),
            theme.colorScheme.surface,
          )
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
            border: isMine
                ? null
                : Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sender != null)
                Text(sender, style: theme.textTheme.labelMedium),
              Text(message),
              const SizedBox(height: AppSpacing.x1),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _chatTime(timestamp),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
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

const _noTechnician = 'Belum ada teknisi';

/// Lawan bicara utama; null bila pelanggan memesan tetapi teknisinya belum
/// ditugaskan.
String? _chatContactName(User? user, SerfixRequest request) {
  if (user?.role == 'customer') {
    final technician = request.technicianName?.trim() ?? '';
    return technician.isEmpty ? null : technician;
  }
  return request.customerName.isEmpty ? 'Pelanggan' : request.customerName;
}

/// Hari ini cukup jamnya; pesan yang lebih lama disertai harinya.
String _chatTime(DateTime? timestamp) {
  if (timestamp == null) return '';
  final time = timestamp.toLocal();
  return DateUtils.isSameDay(time, DateTime.now())
      ? formatSlotTime(TimeOfDay.fromDateTime(time))
      : friendlySchedule(time);
}
