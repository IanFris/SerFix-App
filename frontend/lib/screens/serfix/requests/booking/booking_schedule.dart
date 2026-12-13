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

/// Hari buka sebagai angka hari seperti [DateTime.weekday] (Senin = 1).
///
/// Menerima daftar "Senin,Selasa" maupun rentang "Senin-Sabtu". Kosong, atau
/// tulisan yang tidak dikenali, dianggap buka setiap hari.
Set<int> operatingWeekdays(String days) {
  int? weekdayOf(String name) {
    final index = bookingFullDayNames
        .indexWhere((day) => day.toLowerCase() == name.trim().toLowerCase());
    return index < 0 ? null : index + 1;
  }

  final result = <int>{};
  for (final part in days.split(',')) {
    final ends = part.split('-');
    final first = weekdayOf(ends.first);
    final last = weekdayOf(ends.last);
    if (first == null || last == null) continue;
    var day = first;
    result.add(day);
    while (day != last) {
      day = day % DateTime.daysPerWeek + 1;
      result.add(day);
    }
  }
  return result.isEmpty
      ? {for (var day = 1; day <= DateTime.daysPerWeek; day++) day}
      : result;
}

/// Hari buka untuk dibaca: "Setiap hari", "Senin–Sabtu", atau "Sen, Rab".
String operatingDaysLabel(String days) {
  final open = operatingWeekdays(days).toList()..sort();
  if (open.length == DateTime.daysPerWeek) return 'Setiap hari';
  final consecutive = open.last - open.first == open.length - 1;
  return consecutive && open.length > 2
      ? '${bookingFullDayNames[open.first - 1]}–'
          '${bookingFullDayNames[open.last - 1]}'
      : open.map((day) => bookingDayNames[day - 1]).join(', ');
}

/// Apakah [area] beroperasi pada [date]. Area tanpa daftar hari dianggap buka
/// setiap hari.
bool isAreaOperatingDay(ServiceArea? area, DateTime date) =>
    operatingWeekdays(area?.operatingDays ?? '').contains(date.weekday);

/// Jam [time] pada [date] sudah lewat, atau kurang dari satu jam lagi.
bool isSlotPast(DateTime date, TimeOfDay time, {DateTime? now}) {
  final earliest = (now ?? DateTime.now()).add(const Duration(hours: 1));
  return !DateTime(date.year, date.month, date.day, time.hour, time.minute)
      .isAfter(earliest);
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
  final slots = <BookingSlot>[];
  for (var minutes = open.hour * 60 + open.minute;
      minutes <= latestStart;
      minutes += 60) {
    final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    slots.add((time, !isSlotPast(date, time, now: now)));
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
