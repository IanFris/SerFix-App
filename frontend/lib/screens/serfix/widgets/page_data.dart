import 'dart:async';

import 'package:flutter/material.dart';

import '../../../widgets/serfix_components.dart';
import '../serfix_helpers.dart';

/// Untuk halaman yang mengambil datanya sendiri.
///
/// Gagal dimuat tidak pernah tampil sebagai "belum ada data". Pada
/// pengambilan pertama, alasannya mengisi halaman bersama tombol coba lagi.
/// Saat memuat ulang, data lama tetap di layar dan alasannya menjadi pesan
/// singkat.
mixin PageData<T extends Object, W extends StatefulWidget> on State<W> {
  T? _data;
  Object? _error;

  Future<T> fetch();

  /// null sampai pengambilan pertama berhasil.
  T? get data => _data;

  @override
  void initState() {
    super.initState();
    unawaited(reload());
  }

  Future<void> reload() async {
    if (_error != null) setState(() => _error = null);
    try {
      final data = await fetch();
      if (mounted) setState(() => _data = data);
    } catch (error) {
      if (!mounted) return;
      if (_data == null) {
        setState(() => _error = error);
      } else {
        showSerfixError(context, error);
      }
    }
  }

  /// [builder] hanya dipanggil setelah datanya ada.
  Widget pageBody({
    required String failedTitle,
    required Widget Function(T data) builder,
  }) {
    final data = _data;
    final error = _error;
    if (data != null) {
      return RefreshIndicator(onRefresh: reload, child: builder(data));
    }
    if (error != null) {
      return SerfixEmptyState(
        title: failedTitle,
        message: friendlyError(error),
        actionLabel: 'Coba lagi',
        onAction: reload,
      );
    }
    return const Center(child: CircularProgressIndicator());
  }
}
