import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

/// Akses notifikasi push. Dipisah sebagai antarmuka agar [SerfixProvider]
/// dapat diuji tanpa Firebase.
abstract class PushMessaging {
  /// Platform ini mendukung push (Android/iOS).
  bool get isSupportedPlatform;

  /// Firebase terkonfigurasi dan berhasil diinisialisasi.
  bool get isAvailable;

  /// Nama platform yang dikirim ke server saat mendaftarkan perangkat.
  String get platformName;

  /// Meminta izin notifikasi lalu mengambil token perangkat.
  /// Mengembalikan null bila izin ditolak.
  Future<String?> requestPermissionAndGetToken();

  Stream<String> get onTokenRefresh;

  /// Data pesan yang masuk saat aplikasi sedang terbuka.
  Stream<Map<String, dynamic>> get onForegroundMessage;

  /// Data pesan yang notifikasinya diketuk saat aplikasi di latar belakang.
  Stream<Map<String, dynamic>> get onMessageOpened;

  /// Data pesan yang membuka aplikasi dari kondisi tertutup (sekali pakai).
  Future<Map<String, dynamic>?> takeInitialMessage();
}

/// Mengubah `data` pesan FCM dari backend (lihat api/helpers/notifications.php)
/// menjadi bentuk item notifikasi yang dipakai aplikasi.
Map<String, dynamic> pushDataToNotification(Map<String, dynamic> data) {
  String? nonEmpty(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  return {
    'id': nonEmpty(data['notification_id']),
    'type': nonEmpty(data['type']) ?? 'general',
    'service_request_id': nonEmpty(data['service_request_id']),
  };
}

class FirebasePushMessaging implements PushMessaging {
  FirebasePushMessaging._();

  static final FirebasePushMessaging instance = FirebasePushMessaging._();
  static bool _available = false;

  /// Dipanggil sekali di `main()`. Tidak pernah melempar error: bila Firebase
  /// belum dikonfigurasi atau gagal, push dinonaktifkan dan aplikasi tetap
  /// berjalan dengan notifikasi in-app.
  static Future<void> initialize() async {
    if (!instance.isSupportedPlatform) return;
    try {
      final options = DefaultFirebaseOptions.currentPlatform;
      await Firebase.initializeApp(options: options)
          .timeout(const Duration(seconds: 10));
      _available = true;
    } on UnsupportedError catch (error) {
      debugPrint('Push nonaktif: ${error.message}');
    } catch (error) {
      debugPrint('Push nonaktif: Firebase gagal diinisialisasi: $error');
    }
  }

  @override
  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  bool get isAvailable => _available;

  @override
  String get platformName =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  @override
  Future<String?> requestPermissionAndGetToken() async {
    if (!_available) return null;
    final messaging = FirebaseMessaging.instance;
    final settings = await messaging.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      return null;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Di iOS token FCM baru tersedia setelah APNs memberi token perangkat;
      // getToken() melempar error bila dipanggil terlalu cepat.
      for (var attempt = 0; attempt < 10; attempt++) {
        if (await messaging.getAPNSToken() != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
    // Backend mengirim lewat FCM HTTP v1 `message.token`, yang memerlukan
    // registration token. API pengganti (register/onRegistered) menghasilkan
    // Firebase Installation ID untuk direct-send; pindah ke sana perlu
    // perubahan di api/helpers/notifications.php juga.
    // ignore: deprecated_member_use
    return messaging.getToken();
  }

  @override
  Stream<String> get onTokenRefresh => _available
      // Lihat catatan di requestPermissionAndGetToken.
      // ignore: deprecated_member_use
      ? FirebaseMessaging.instance.onTokenRefresh
      : const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get onForegroundMessage => _available
      ? FirebaseMessaging.onMessage.map((message) => message.data)
      : const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get onMessageOpened => _available
      ? FirebaseMessaging.onMessageOpenedApp.map((message) => message.data)
      : const Stream.empty();

  @override
  Future<Map<String, dynamic>?> takeInitialMessage() async {
    if (!_available) return null;
    return (await FirebaseMessaging.instance.getInitialMessage())?.data;
  }
}
