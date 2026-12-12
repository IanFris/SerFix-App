import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:serfix/models/user.dart';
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

  /// Aksi POST service_requests yang ditolak server, beserta pesannya.
  final Map<String, String> actionErrors = {};
  int _nextId = 500;

  late final MockClient client = MockClient(_handle);

  /// Body POST terakhir ke endpoint yang path-nya berakhiran [suffix].
  List<Map<String, dynamic>> postsTo(String suffix) => [
        for (final post in posts)
          if (post.$1.endsWith(suffix)) post.$2,
      ];

  Future<http.Response> _handle(http.Request request) async {
    final path = request.url.path;
    final query = request.url.queryParameters;

    if (request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      posts.add((path, body));
      if (path.endsWith('/auth/login.php')) return _login(body);
      if (path.endsWith('/service_requests/index.php')) {
        final error = actionErrors[body['action']];
        if (error != null) {
          return _json(
              {'status': 'error', 'message': error, 'data': null}, 422);
        }
        return _ok(_mutateRequest(body));
      }
      return _ok(null);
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
    if (error != null) {
      return _json({'status': 'error', 'message': error, 'data': null}, 401);
    }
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

  static http.Response _json(Map<String, dynamic> body, int status) =>
      http.Response(jsonEncode(body), status,
          headers: {'content-type': 'application/json; charset=utf-8'});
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
