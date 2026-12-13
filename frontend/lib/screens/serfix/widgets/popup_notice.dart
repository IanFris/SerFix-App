import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';

OverlayEntry? _shown;

/// Pesan singkat di atas lembar bawah atau dialog yang sedang terbuka.
///
/// SnackBar menempel di halaman, jadi tertutup oleh keduanya. Pesan ini
/// muncul di bagian atas layar supaya tidak menutupi tombol lembar maupun
/// keyboard, lalu hilang sendiri atau saat diketuk.
void showPopupNotice(
  BuildContext context,
  String message, {
  bool error = false,
}) {
  _remove(_shown);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _PopupNotice(
      message: message,
      error: error,
      onDone: () => _remove(entry),
    ),
  );
  _shown = entry;
  Overlay.of(context, rootOverlay: true).insert(entry);
}

/// Aman dipanggil dua kali: pesan yang sudah diganti tidak dihapus lagi.
void _remove(OverlayEntry? entry) {
  if (entry == null || entry != _shown) return;
  _shown = null;
  entry
    ..remove()
    ..dispose();
}

class _PopupNotice extends StatefulWidget {
  const _PopupNotice({
    required this.message,
    required this.error,
    required this.onDone,
  });

  final String message;
  final bool error;
  final VoidCallback onDone;

  @override
  State<_PopupNotice> createState() => _PopupNoticeState();
}

class _PopupNoticeState extends State<_PopupNotice> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    // Selama SnackBar bawaan.
    _timer = Timer(const Duration(seconds: 4), widget.onDone);
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).snackBarTheme;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.x3),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 180),
              builder: (_, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Material(
                  color: widget.error ? AppColors.error : style.backgroundColor,
                  elevation: 6,
                  shape: style.shape,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.onDone,
                    child: Semantics(
                      liveRegion: true,
                      container: true,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.x4),
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(widget.message,
                              style: style.contentTextStyle),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
