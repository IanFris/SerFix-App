import 'package:flutter/material.dart';

/// Palet SerFix: hangat dan ramah, seperti tukang langganan.
///
/// Warna utama terakota (bata), latar krem, dan abu-abu kecokelatan, bukan
/// biru-teal bawaan aplikasi pada umumnya. Warna utama dipakai hemat: untuk
/// satu aksi utama per layar dan tautan. Warna status (sukses, peringatan,
/// galat) hanya untuk status.
///
/// Kontras teks sudah diuji (WCAG):
/// - ink di atas canvas 14,8:1; muted di atas canvas 5,6:1
/// - teks putih di atas primary 5,0:1; primary sebagai tautan di canvas 4,7:1
/// - mode gelap: accent (primary gelap) di atas darkSurface 7,9:1
abstract final class AppColors {
  /// Terakota: tombol utama dan tautan di mode terang.
  static const primary = Color(0xFFB4532A);

  /// Bata tua: teks di atas latar tint primary (kontras lebih tinggi).
  static const secondary = Color(0xFF8A3D1F);

  /// Peach: warna utama di mode gelap, dan tint lembut di mode terang.
  static const accent = Color(0xFFF0A47C);

  // Sama dengan warna status pesanan, supaya hijaunya hanya satu.
  static const success = Color(0xFF27704A);
  static const warning = Color(0xFF9A5B00);
  static const error = Color(0xFFB3261E);

  // Abu-abu hangat (sedikit cokelat), dari krem sampai hampir hitam.
  static const neutral50 = Color(0xFFFBF7F2);
  static const neutral100 = Color(0xFFF3ECE3);
  static const neutral200 = Color(0xFFE6DCCF);
  static const neutral300 = Color(0xFFCFC2B2);
  static const neutral400 = Color(0xFFAD9E8C);
  static const neutral500 = Color(0xFF8C7D6C);
  static const neutral600 = Color(0xFF6F6152);
  static const neutral700 = Color(0xFF53473B);
  static const neutral800 = Color(0xFF3A3029);
  static const neutral900 = Color(0xFF2A211B);

  // Mode gelap: cokelat arang, bukan navy.
  static const darkCanvas = Color(0xFF1B1714);
  static const darkSurface = Color(0xFF25201C);
  static const darkSurfaceHigh = Color(0xFF302A25);
  static const darkBorder = Color(0xFF3A332D);
  static const darkInk = Color(0xFFF6EFE7);
  static const darkMuted = Color(0xFFC4B6A6);
  static const darkError = Color(0xFFF2938A);
  static const darkSuccess = Color(0xFF7BC99A);
  static const darkWarning = Color(0xFFFFBE6B);

  /// Hijau yang tetap terbaca sebagai teks di mode terang maupun gelap.
  static Color successOn(Brightness brightness) =>
      brightness == Brightness.dark ? darkSuccess : success;

  /// Kuning tua di mode terang, kuning muda di mode gelap.
  static Color warningOn(Brightness brightness) =>
      brightness == Brightness.dark ? darkWarning : warning;
}
