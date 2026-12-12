import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../models/service_area.dart';
import '../../../../widgets/serfix_components.dart';
import 'booking_schedule.dart';
import 'booking_widgets.dart';

/// Langkah 2: pilih tanggal (14 hari ke depan) dan jam kedatangan teknisi.
///
/// [slots] sudah memperhitungkan jam operasional area dan ketersediaan
/// teknisi; slot yang tidak bisa dipilih tampil nonaktif.
class BookingScheduleStep extends StatelessWidget {
  const BookingScheduleStep({
    super.key,
    required this.area,
    required this.areaName,
    required this.selectedDate,
    required this.selectedTime,
    required this.slots,
    required this.availability,
    required this.availabilityLoading,
    required this.scheduleMissing,
    required this.onDateSelected,
    required this.onTimeSelected,
  });

  /// Area yang cocok dengan isian langkah 4; null bila belum dipilih.
  final ServiceArea? area;

  /// Nama area seperti diisi pengguna, untuk pesan.
  final String areaName;
  final DateTime selectedDate;
  final TimeOfDay? selectedTime;
  final List<BookingSlot> slots;

  /// Jumlah teknisi tersedia per slot "HH:mm"; null bila tidak ada data.
  final Map<String, int>? availability;
  final bool availabilityLoading;

  /// Tampilkan pesan galat karena jam belum dipilih saat mengirim.
  final bool scheduleMissing;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<TimeOfDay> onTimeSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final availability = this.availability;
    final area = this.area;
    final today = DateTime.now();
    final dates = List.generate(
        14,
        (index) => DateTime(today.year, today.month, today.day)
            .add(Duration(days: index)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const BookingStepHeading(number: 2, title: 'Pilih jadwal'),
        SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: dates.length,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.x2),
            itemBuilder: (_, index) {
              final date = dates[index];
              final open = isAreaOperatingDay(area, date);
              final title = index == 0
                  ? 'Hari ini'
                  : index == 1
                      ? 'Besok'
                      : bookingDayNames[date.weekday - 1];
              return BookingDateChip(
                title: title,
                subtitle: '${date.day} ${bookingMonthNames[date.month - 1]}',
                selected: date == selectedDate,
                enabled: open,
                semanticLabel:
                    '${bookingFullDayNames[date.weekday - 1]}, ${date.day} '
                    '${bookingMonthNames[date.month - 1]}'
                    '${open ? '' : ', area tutup'}',
                onTap: () => onDateSelected(date),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.x3),
        if (!isAreaOperatingDay(area, selectedDate))
          Text(
            'Area $areaName tidak beroperasi pada hari ini. '
            'Pilih tanggal lain.',
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.error),
          )
        else if (availabilityLoading && availability == null)
          const SerfixSkeleton(height: 44, radius: AppSpacing.radiusMd)
        else if (slots.every((slot) => !slot.$2))
          Text(
            availability != null
                ? 'Semua teknisi di $areaName sudah penuh '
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
                _slotChip(theme, slot.$1, slot.$2, availability),
            ],
          ),
        if (scheduleMissing)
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
          area == null
              ? 'Pilih area di langkah 4 untuk melihat ketersediaan teknisi. '
                  'Jam layanan umum 08.00–17.00.'
              : 'Jam layanan $areaName: '
                  '${formatSlotTime(parseAreaTime(area.openingTime, bookingDefaultOpening))}–'
                  '${formatSlotTime(parseAreaTime(area.closingTime, bookingDefaultClosing))}. '
                  'Teknisi dikonfirmasi setelah pesanan dikirim.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _slotChip(ThemeData theme, TimeOfDay time, bool enabled,
      Map<String, int>? availability) {
    final available = availability?[bookingSlotKey(time)] ?? 0;
    return ChoiceChip(
      label: availability == null
          ? Text(formatSlotTime(time))
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(formatSlotTime(time)),
                Text(
                  available > 0 ? '$available teknisi' : 'Penuh',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
      selected: selectedTime == time,
      onSelected: enabled ? (_) => onTimeSelected(time) : null,
      tooltip: enabled
          ? null
          : (availability != null && available == 0
              ? 'Teknisi penuh'
              : 'Slot sudah lewat'),
    );
  }
}
