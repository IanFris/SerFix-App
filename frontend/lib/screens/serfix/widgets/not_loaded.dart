import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/serfix_components.dart';

/// Dipasang di tempat keadaan kosong selama datanya belum diketahui. Tanpa
/// ini, "belum termuat" terbaca sebagai "tidak ada".
class NotLoadedYet extends StatelessWidget {
  const NotLoadedYet({super.key, required this.what, this.withRetry = false});

  /// Awal judulnya: 'Pesanan' menjadi 'Pesanan belum termuat'.
  final String what;

  /// Untuk halaman tanpa spanduk galat di atasnya: sebabnya dan tombol untuk
  /// mencoba lagi ikut ditampilkan di sini.
  final bool withRetry;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    if (provider.isLoading) {
      return const Column(
        children: [
          SerfixSkeleton(height: 96, radius: AppSpacing.radiusMd),
          SizedBox(height: AppSpacing.x2),
          SerfixSkeleton(height: 96, radius: AppSpacing.radiusMd),
        ],
      );
    }
    final cause = withRetry ? provider.errorMessage : null;
    return SerfixEmptyState(
      title: '$what belum termuat',
      message: cause ?? 'Muncul di sini setelah berhasil dimuat.',
      actionLabel: withRetry ? 'Coba lagi' : null,
      onAction: withRetry ? provider.refresh : null,
    );
  }
}

/// Versi satu baris untuk isi kartu dan subjudul.
String notLoadedText(SerfixProvider provider) =>
    provider.isLoading ? 'Memuat...' : 'Belum termuat';
