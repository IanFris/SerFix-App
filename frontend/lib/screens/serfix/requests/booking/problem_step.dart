import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import 'booking_widgets.dart';

/// Langkah 3: perangkat, keluhan, dan foto kerusakan opsional.
class BookingProblemStep extends StatelessWidget {
  const BookingProblemStep({
    super.key,
    required this.deviceController,
    required this.issueController,
    required this.photoBytes,
    required this.enabled,
    required this.onPickPhoto,
    required this.onRemovePhoto,
  });

  final TextEditingController deviceController;
  final TextEditingController issueController;

  /// Pratinjau foto yang dipilih; null bila belum ada.
  final Uint8List? photoBytes;

  /// false selama pesanan sedang dikirim.
  final bool enabled;
  final VoidCallback onPickPhoto;
  final VoidCallback onRemovePhoto;

  @override
  Widget build(BuildContext context) {
    final photoBytes = this.photoBytes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const BookingStepHeading(number: 3, title: 'Ceritakan kendalanya'),
        BookingTextField(
          controller: deviceController,
          label: 'Perangkat',
          hint: 'Contoh: AC Daikin 1 PK',
          maxLength: 160,
        ),
        BookingTextField(
          controller: issueController,
          label: 'Keluhan',
          hint: 'Contoh: AC menyala tapi tidak dingin',
          maxLines: 3,
          maxLength: 5000,
        ),
        const SizedBox(height: AppSpacing.x3),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: enabled ? onPickPhoto : null,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(
              photoBytes == null
                  ? 'Tambah foto kerusakan (opsional)'
                  : 'Ganti foto',
            ),
          ),
        ),
        if (photoBytes != null) ...[
          const SizedBox(height: AppSpacing.x2),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Image.memory(
              photoBytes,
              height: 144,
              width: double.infinity,
              fit: BoxFit.cover,
              semanticLabel: 'Foto kerusakan yang dipilih',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: enabled ? onRemovePhoto : null,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Hapus foto'),
            ),
          ),
        ],
      ],
    );
  }
}
