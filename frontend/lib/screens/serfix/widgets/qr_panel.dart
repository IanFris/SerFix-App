import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_spacing.dart';

/// Kode QR di atas latar putih, supaya tetap bisa dipindai di mode gelap.
class QrPanel extends StatelessWidget {
  const QrPanel({super.key, required this.data, this.size = 200});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(AppSpacing.x3),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        // Ukurannya dikunci di sini. AlertDialog menanyakan lebar isinya, dan
        // QrImageView sendiri tidak bisa menjawabnya: dialognya gagal tampil.
        child: SizedBox.square(
          dimension: size,
          child: QrImageView(data: data, size: size),
        ),
      );
}
