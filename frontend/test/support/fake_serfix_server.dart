import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/auth_provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/providers/settings_provider.dart';
import 'package:serfix/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server SerFix palsu untuk widget test alur utama.
///
/// Menyimpan pengajuan di memori, mencatat setiap POST, dan meniru bentuk
/// respons `{status, message, data}` dari backend PHP.
class FakeSerfixServer {
  final List<Map<String, dynamic>> categories = [];
  final List<Map<String, dynamic>> requests = [];
  final List<Map<String, dynamic>> areas = [];

  /// Jumlah teknisi tersedia per slot "HH:mm" untuk semua area dan tanggal.
  final Map<String, int> availability = {};

  /// Query setiap permintaan ketersediaan slot.
  final List<Map<String, String>> availabilityQueries = [];

  /// Setiap POST yang diterima: path dan body JSON-nya.
  final List<(String path, Map<String, dynamic> body)> posts = [];

  /// Bila diisi, login ditolak dengan pesan ini (HTTP 401).
  String? loginError;

  /// Aksi POST yang ditolak server, beserta pesannya.
  final Map<String, String> actionErrors = {};

  /// Isi `data` untuk aksi POST tertentu; aksi lain dijawab tanpa isi.
  final Map<String, Object?> actionReplies = {};

  /// Jawaban GET selain data pokok di atas. Kuncinya akhir path, ditambah
  /// `?action=` untuk endpoint yang melayani banyak aksi, misalnya
  /// `/enhancements/index.php?action=messages`.
  final Map<String, Object?> replies = {};

  /// HP tanpa koneksi: permintaan tidak pernah sampai ke server.
  bool offline = false;

  /// Bila diisi, setiap GET ditolak dengan kode dan pesan ini.
  (int status, String message)? getError;

  /// Dipanggil sebelum GET dijawab. Jawabannya tertahan sampai future-nya
  /// selesai, untuk meniru jaringan yang lambat.
  Future<void> Function(Uri url)? beforeReply;
  int _nextId = 500;

  late final MockClient client = MockClient(_handle);

  /// Body POST terakhir ke endpoint yang path-nya berakhiran [suffix].
  List<Map<String, dynamic>> postsTo(String suffix) => [
        for (final post in posts)
          if (post.$1.endsWith(suffix)) post.$2,
      ];

  Future<http.Response> _handle(http.Request request) async {
    if (offline) throw http.ClientException('Connection refused');
    final path = request.url.path;
    final query = request.url.queryParameters;

    if (request.method == 'POST') {
      final body = request.body.isEmpty
          ? <String, dynamic>{}
          : jsonDecode(request.body) as Map<String, dynamic>;
      posts.add((path, body));
      if (path.endsWith('/auth/login.php')) return _login(body);
      final error = actionErrors[body['action']];
      if (error != null) return _rejected(error, 422);
      return _ok(path.endsWith('/service_requests/index.php')
          ? _mutateRequest(body)
          : actionReplies[body['action']]);
    }

    await beforeReply?.call(request.url);
    if (getError case (final status, final message)) {
      return _rejected(message, status);
    }
    final action = query['action'];
    for (final reply in replies.entries) {
      if ('$path${action == null ? '' : '?action=$action'}'
          .endsWith(reply.key)) {
        return _ok(reply.value);
      }
    }
    if (query['action'] == 'availability') {
      availabilityQueries.add(query);
      return _ok([
        for (final slot in availability.entries)
          {'time': slot.key, 'available': slot.value},
      ]);
    }

    final Object data = switch (path) {
      _ when path.endsWith('/catalog/index.php') => categories,
      // Rincian satu pesanan.
      _
          when path.endsWith('/service_requests/index.php') &&
              query.containsKey('id') =>
        requests.firstWhere((item) => '${item['id']}' == query['id']),
      _ when path.endsWith('/service_requests/index.php') => requests,
      _ when path.endsWith('/areas/index.php') => areas,
      _ when path.endsWith('/dashboard/index.php') => <String, dynamic>{},
      _ when query['action'] == 'sync' => {
          'unread_count': 0,
          'latest_notification_id': 0,
          'version': 'v${posts.length}',
        },
      _ => <Object>[],
    };
    return _ok(data);
  }

  http.Response _login(Map<String, dynamic> body) {
    final error = loginError;
    if (error != null) return _rejected(error, 401);
    return _ok({
      'user': {
        'id': 7,
        'name': 'Rina',
        'email': body['email'],
        'role': 'customer',
      },
      'token': 'b' * 64,
    });
  }

  Object? _mutateRequest(Map<String, dynamic> body) {
    switch (body['action']) {
      case 'create':
        final id = _nextId++;
        requests.insert(0, {
          'id': id,
          'customer_id': 7,
          'customer_name': 'Rina',
          'category_id': body['category_id'],
          'service_name': 'Servis AC',
          'device_name': body['device_name'],
          'issue_description': body['issue_description'],
          'service_address': body['service_address'],
          'service_area': body['service_area'],
          'requested_at': body['requested_at'],
          'status': 'requested',
        });
        return {'id': id};
      case 'approve_estimate':
        for (final item in requests) {
          if (item['id'] == body['request_id']) {
            item['estimate_approved_at'] = '2026-12-13 10:00:00';
          }
        }
        return null;
    }
    return null;
  }

  static http.Response _ok(Object? data) =>
      _json({'status': 'success', 'message': 'ok', 'data': data}, 200);

  static http.Response _rejected(String message, int status) =>
      _json({'status': 'error', 'message': message, 'data': null}, status);

  static http.Response _json(Map<String, dynamic> body, int status) =>
      http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
}

/// Pesanan AC milik akun pelanggan di [signedInAs], seperti dikirim server.
/// [extra] menambah atau menimpa kolomnya.
Map<String, dynamic> orderJson(
  int id,
  String status, [
  Map<String, dynamic> extra = const {},
]) =>
    {
      'id': id,
      'customer_id': 7,
      'customer_name': 'Budi Santoso',
      'category_id': 1,
      'service_name': 'Servis AC',
      'device_name': 'AC kamar depan',
      'issue_description': 'Tidak dingin',
      'service_address': 'Jl. Darmo 12',
      'service_area': 'Surabaya',
      'requested_at': '2026-12-20T09:00:00',
      'status': status,
      'estimate_amount': '350000',
      'payment_status': 'unpaid',
      if (status != 'requested' && status != 'cancelled') ...{
        'technician_id': 9,
        'technician_name': 'Rudi Hartono',
      },
      ...extra,
    };

/// Akun contoh untuk tiap peran.
User signedInAs(String role) => User(
      id: switch (role) { 'customer' => 7, 'technician' => 9, _ => 1 },
      name: switch (role) {
        'customer' => 'Budi Santoso',
        'technician' => 'Rudi Hartono',
        _ => 'Sari Admin',
      },
      email: '$role@contoh.id',
      role: role,
      token: 'a' * 64,
    );

/// Memasang [home] untuk [user] yang sudah masuk, setelah datanya diambil
/// sekali dari server palsu.
Future<SerfixProvider> pumpSignedIn(
  WidgetTester tester,
  User user,
  Widget home,
) async {
  usePhoneView(tester);
  seedSession(user);
  final auth = AuthProvider();
  final serfix = SerfixProvider(pollInterval: const Duration(hours: 1));
  addTearDown(serfix.dispose);
  await tester.runAsync(() async {
    while (auth.isInitializing) {
      await Future<void>.delayed(Duration.zero);
    }
    await serfix.load(user);
    serfix.stopRealtime();
  });
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<SerfixProvider>.value(value: serfix),
      ChangeNotifierProvider<SettingsProvider>(
          create: (_) => SettingsProvider()),
    ],
    child: MaterialApp(home: home),
  ));
  await tester.pump();
  return serfix;
}

/// Halaman dengan satu tombol "Buka" yang menjalankan [onPressed], untuk
/// menguji dialog dan lembar bawah.
class OpenerPage extends StatelessWidget {
  const OpenerPage({super.key, required this.onPressed});

  final FutureOr<void> Function(BuildContext context) onPressed;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => onPressed(context),
              child: const Text('Buka'),
            ),
          ),
        ),
      );
}

/// Sesi tersimpan kosong (belum login).
void resetSession() {
  SessionService.resetCache();
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
}

/// Sesi tersimpan milik [user], seperti setelah login sebelumnya.
void seedSession(User user) {
  SessionService.resetCache();
  FlutterSecureStorage.setMockInitialValues({'serfix_auth_token': user.token!});
  SharedPreferences.setMockInitialValues({
    'serfix_current_user': jsonEncode(user.toJson()..remove('token')),
  });
}

/// Layar ponsel tinggi agar seluruh form muat tanpa banyak scroll.
void usePhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
}

/// Pump beberapa frame singkat sampai request palsu dan setState selesai.
Future<void> settleRequests(WidgetTester tester, {int frames = 10}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
