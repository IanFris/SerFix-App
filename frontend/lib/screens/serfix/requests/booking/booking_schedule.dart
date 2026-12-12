import 'package:flutter/material.dart';

import '../../../../models/service_area.dart';

/// Logika jadwal form pemesanan, terpisah dari widget agar mudah diuji.

const bookingDayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
const bookingFullDayNames = [
  'Senin',
  'Selasa',
  'Rabu',
  'Kamis',
  'Jumat',
  'Sabtu',
  'Minggu',
];
const bookingMonthNames = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

/// Jam buka/tutup default bila area belum dipilih atau datanya kosong.
const bookingDefaultOpening = TimeOfDay(hour: 8, minute: 0);
const bookingDefaultClosing = TimeOfDay(hour: 17, minute: 0);

/// Satu slot kedatangan teknisi dan apakah slot itu bisa dipilih.
typedef BookingSlot = (TimeOfDay time, bool enabled);

/// Parse jam dari server ("08:00:00" atau "8:30"); [fallback] bila kosong.
TimeOfDay parseAreaTime(Object? value, TimeOfDay fallback) {
  final parts = '${value ?? ''}'.split(':');
  final hour = int.tryParse(parts.first);
  final minute = parts.length > 1 ? int.tryParse(parts[1]) : 0;
  return hour == null ? fallback : TimeOfDay(hour: hour, minute: minute ?? 0);
}

/// Apakah [area] beroperasi pada [date]. Area tanpa daftar hari dianggap buka
/// setiap hari.
bool isAreaOperatingDay(ServiceArea? area, DateTime date) {
  final days = area?.operatingDays ?? '';
  if (days.trim().isEmpty) return true;
  return days
      .split(',')
      .map((day) => day.trim().toLowerCase())
      .contains(bookingFullDayNames[date.weekday - 1].toLowerCase());
}

/// Slot per jam di dalam jam operasional [area], menyisakan durasi servis
/// sebelum jam tutup. Slot yang sudah lewat (atau < 1 jam dari [now])
/// dinonaktifkan.
List<BookingSlot> bookingSlots({
  required ServiceArea? area,
  required DateTime date,
  required int durationMinutes,
  DateTime? now,
}) {
  final open = parseAreaTime(area?.openingTime, bookingDefaultOpening);
  final close = parseAreaTime(area?.closingTime, bookingDefaultClosing);
  final latestStart =
      close.hour * 60 + close.minute - durationMinutes.clamp(30, 480);
  final earliest = (now ?? DateTime.now()).add(const Duration(hours: 1));
  final slots = <BookingSlot>[];
  for (var minutes = open.hour * 60 + open.minute;
      minutes <= latestStart;
      minutes += 60) {
    final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    final at =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    slots.add((time, at.isAfter(earliest)));
  }
  return slots;
}

/// Nonaktifkan slot tanpa teknisi tersedia. [availability] null berarti data
/// ketersediaan belum/tidak ada, sehingga slot tidak dibatasi.
List<BookingSlot> applyAvailability(
  List<BookingSlot> slots,
  Map<String, int>? availability,
) =>
    [
      for (final slot in slots)
        (
          slot.$1,
          slot.$2 &&
              (availability == null ||
                  (availability[bookingSlotKey(slot.$1)] ?? 0) > 0),
        ),
    ];

/// Kunci slot seperti dikirim server: "HH:mm".
String bookingSlotKey(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

/// Jam untuk ditampilkan: "HH.mm".
String formatSlotTime(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}.'
    '${time.minute.toString().padLeft(2, '0')}';

/// Durasi ramah baca: "45 menit", "2 jam", "1 jam 30 menit".
String formatServiceDuration(int minutes) => minutes < 60
    ? '$minutes menit'
    : minutes % 60 == 0
        ? '${minutes ~/ 60} jam'
        : '${minutes ~/ 60} jam ${minutes % 60} menit';
