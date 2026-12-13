import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api_service.dart';

/// Kalimat untuk pengguna dari [error] apa pun: apa yang terjadi, lalu apa
/// yang bisa dilakukan. Nama kelas exception, kode HTTP, dan URL tidak pernah
/// ikut tampil.
///
/// Pesan [ApiException] sudah ditulis untuk dibaca pengguna, baik di server
/// maupun di [ApiService], jadi dipakai apa adanya.
String friendlyError(Object error) {
  if (error is ApiException) return error.message;
  // Detail teknis hanya untuk pengembang.
  if (kDebugMode) debugPrint('friendlyError: ${error.runtimeType}: $error');
  return switch (error) {
    TimeoutException() => ApiService.slowServerMessage,
    http.ClientException() => ApiService.offlineMessage,
    FormatException() || TypeError() => ApiService.unreadableMessage,
    PlatformException(code: 'camera_access_denied') =>
      'SerFix belum diizinkan memakai kamera. Izinkan kamera lewat '
          'pengaturan aplikasi di HP Anda.',
    PlatformException(code: 'photo_access_denied') =>
      'SerFix belum diizinkan membuka galeri. Izinkan akses foto lewat '
          'pengaturan aplikasi di HP Anda.',
    PlatformException(code: 'no_available_camera') =>
      'Kamera tidak ditemukan. Pilih foto dari galeri saja.',
    _ => 'Ada yang tidak beres di aplikasi. Coba sekali lagi.',
  };
}
