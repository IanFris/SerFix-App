import 'package:flutter/material.dart';

import '../../../../providers/serfix_provider.dart';
import '../../../../widgets/serfix_components.dart';
import '../../serfix_helpers.dart';
import 'booking_schedule.dart';
import 'booking_widgets.dart';

/// Langkah 1: pilih layanan. Harga dan durasi terlihat sebelum memilih.
class BookingServiceStep extends StatelessWidget {
  const BookingServiceStep({
    super.key,
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<ServiceCategory> categories;
  final int? selectedId;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const BookingStepHeading(number: 1, title: 'Pilih layanan'),
        if (categories.isEmpty)
          const SerfixEmptyState(
            title: 'Daftar layanan belum termuat',
            message: 'Tutup formulir ini, lalu tarik layar Beranda ke bawah.',
          )
        else
          for (final item in categories)
            BookingServiceOption(
              category: item,
              selected: item.id == selectedId,
              priceLabel: 'Mulai ${formatRupiah(item.baseFee)}',
              durationLabel: '± ${formatServiceDuration(item.durationMinutes)}',
              icon: categoryIcon(item.name),
              onTap: () => onSelected(item.id),
            ),
      ],
    );
  }
}
