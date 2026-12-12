import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../models/user.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../../../widgets/serfix_components.dart';
import '../serfix_helpers.dart';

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
                  onTap: () => openChat(context, request),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.x3,
                      vertical: AppSpacing.x2,
                    ),
                    child: Row(
                      children: [
                        SerfixAvatar(name: contact, radius: 24),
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
        if (provider.hasMoreRequests)
          Center(
            child: TextButton.icon(
              onPressed: provider.isLoadingMoreRequests
                  ? null
                  : () => provider.loadMoreRequests().catchError(
                        (Object error) {
                          if (context.mounted) {
                            showSerfixMessage(context, error.toString(),
                                error: true);
                          }
                        },
                      ),
              icon: const Icon(Icons.expand_more),
              label: const Text('Muat percakapan lama'),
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

class _ChatScreen extends StatefulWidget {
  const _ChatScreen({required this.request});
  final SerfixRequest request;

  @override
  State<_ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<_ChatScreen> {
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
      if (mounted) showSerfixMessage(context, error.toString(), error: true);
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
        leading: IconButton(
          tooltip: 'Kembali',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            SerfixAvatar(name: contact, radius: 18),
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
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  Text(
                    '${widget.request.service} · #${widget.request.id}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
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
                color: Theme.of(context).scaffoldBackgroundColor,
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
                              final isMine = item.senderId == user?.id;
                              return _ChatMessageBubble(
                                message: item.message,
                                timestamp: item.createdAt,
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
                        fillColor: Theme.of(context)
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
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor:
                            Theme.of(context).colorScheme.onPrimary,
                      ),
                      icon: _sending
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.onPrimary,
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
  final DateTime? timestamp;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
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

String _chatContactName(User? user, SerfixRequest request) {
  if (user?.role == 'customer') {
    final technician = request.technicianName?.trim();
    return technician == null || technician.isEmpty
        ? 'Teknisi SerFix'
        : technician;
  }
  return request.customerName.isEmpty ? 'Pelanggan' : request.customerName;
}

String _chatTime(DateTime? timestamp) {
  if (timestamp == null) return '';
  final time = timestamp.toLocal();
  return '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';
}
