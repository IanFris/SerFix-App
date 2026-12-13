import 'dart:convert';

// Pemeriksaan isian yang dipakai di beberapa layar. Hasilnya pesan untuk
// ditampilkan di bawah kolom, atau null bila isinya sudah benar.

String? checkEmail(String? value) {
  final email = (value ?? '').trim();
  if (email.isEmpty) return 'Email belum diisi';
  return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)
      ? null
      : 'Tulis email lengkap, misalnya nama@email.com';
}

/// Password baru. Batasnya mengikuti server: [minLength] 6 saat mendaftar, 8
/// untuk akun staf dan saat mengganti password; paling panjang 72 byte.
String? checkNewPassword(String? value, {int minLength = 6}) {
  final password = value ?? '';
  if (password.isEmpty) return 'Password belum diisi';
  if (password.length < minLength) {
    return 'Password minimal $minLength karakter';
  }
  if (utf8.encode(password).length > 72) return 'Password maksimal 72 karakter';
  return null;
}
