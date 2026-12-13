import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/serfix_provider.dart';
import '../../services/friendly_error.dart';
import 'requests/booking/booking_schedule.dart'
    show bookingFullDayNames, bookingMonthNames, formatSlotTime;
import 'widgets/popup_notice.dart';

export '../../services/friendly_error.dart' show friendlyError;

/// Menjalankan [action] lalu memberi tahu hasilnya. [success] menyebut apa
/// yang baru saja terjadi ("Biaya disetujui."), bukan sekadar "berhasil
/// disimpan". Bila gagal, alasannya yang tampil.
Future<void> runWithFeedback(
  BuildContext context,
  Future<void> Function() action, {
  required String success,
}) async {
  try {
    await action();
    if (context.mounted) showSerfixMessage(context, success);
  } catch (error) {
    if (context.mounted) showSerfixError(context, error);
  }
}

IconData roleIcon(SerfixRole role) => switch (role) {
      SerfixRole.customer => Icons.person_outline,
      SerfixRole.technician => Icons.engineering_outlined,
      SerfixRole.admin => Icons.manage_accounts_outlined,
      SerfixRole.manager => Icons.analytics_outlined,
    };

IconData categoryIcon(String name) {
  final value = name.toLowerCase();
  if (RegExp(r'\bac\b').hasMatch(value) || value.contains('pendingin')) {
    return Icons.ac_unit_outlined;
  }
  if (value.contains('cuci') || value.contains('washing')) {
    return Icons.local_laundry_service_outlined;
  }
  if (value.contains('kulkas') || value.contains('refriger')) {
    return Icons.kitchen_outlined;
  }
  return Icons.handyman_outlined;
}

/// Menggabungkan keterangan dengan " · " dan melewati yang kosong, supaya
/// tidak muncul pemisah menggantung seperti " · Jl. Darmo 12".
String joinFacts(Iterable<String?> parts) => parts
    .whereType<String>()
    .map((part) => part.trim())
    .where((part) => part.isNotEmpty)
    .join(' · ');

/// "Rp 150.000". Spasinya tidak bisa dipatah, supaya "Rp" tidak tertinggal di
/// ujung baris sendirian.
String formatRupiah(num amount) {
  final value = amount.round().toString();
  final grouped = StringBuffer();
  for (var index = 0; index < value.length; index++) {
    if (index > 0 && (value.length - index) % 3 == 0) grouped.write('.');
    grouped.write(value[index]);
  }
  return 'Rp $grouped';
}

/// Rata-rata bintang dengan koma desimal: "4,8".
String formatRating(double rating) =>
    rating.toStringAsFixed(1).replaceAll('.', ',');

/// "14 Des 2026": nama bulan supaya tidak tertukar dengan tanggal.
String formatDate(DateTime date) =>
    '${date.day} ${bookingMonthNames[date.month - 1]} ${date.year}';

/// "14 Des 2026, 08.00"
String formatDateTime(DateTime date) =>
    '${formatDate(date)}, ${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}';

/// Jadwal ramah baca: "Hari ini, 09.00", "Besok, 14.00", atau
/// "Senin, 14 Des, 09.00". Tahun hanya disebut bila bukan tahun ini.
String friendlySchedule(DateTime at, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final days = DateTime(at.year, at.month, at.day)
      .difference(DateTime(today.year, today.month, today.day))
      .inDays;
  final time = formatSlotTime(TimeOfDay.fromDateTime(at));
  final day = switch (days) {
    0 => 'Hari ini',
    1 => 'Besok',
    -1 => 'Kemarin',
    _ => '${bookingFullDayNames[at.weekday - 1]}, ${at.day} '
        '${bookingMonthNames[at.month - 1]}'
        '${at.year == today.year ? '' : ' ${at.year}'}',
  };
  return '$day, $time';
}

/// Rentang tanggal sependek mungkin: "14 Des", "1–14 Des", "28 Nov – 3 Des".
/// Tahun hanya disebut bila bukan tahun ini.
String formatDateRange(DateTimeRange range, {DateTime? now}) {
  final start = range.start;
  final end = range.end;
  if (start.year != end.year) {
    return '${formatDate(start)} – ${formatDate(end)}';
  }
  final year = start.year == (now ?? DateTime.now()).year ? '' : ' ${end.year}';
  final endMonth = bookingMonthNames[end.month - 1];
  if (start.month != end.month) {
    return '${start.day} ${bookingMonthNames[start.month - 1]} – '
        '${end.day} $endMonth$year';
  }
  return start.day == end.day
      ? '${start.day} $endMonth$year'
      : '${start.day}–${end.day} $endMonth$year';
}

/// Menampilkan [error] sebagai kalimat yang bisa dimengerti pengguna.
void showSerfixError(BuildContext context, Object error) =>
    showSerfixMessage(context, friendlyError(error), error: true);

/// Pesan singkat tentang yang baru saja terjadi. Dari dalam lembar bawah atau
/// dialog yang masih terbuka, pesannya tampil di atasnya supaya tetap
/// terbaca. Bila lembarnya ditutup setelah berhasil, tutup dulu baru panggil
/// ini, supaya pesannya tampil di halaman seperti biasa.
void showSerfixMessage(BuildContext context, String message,
    {bool error = false}) {
  final route = ModalRoute.of(context);
  if (route is PopupRoute && route.isActive) {
    showPopupNotice(context, message, error: error);
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.error : null,
    ),
  );
}
