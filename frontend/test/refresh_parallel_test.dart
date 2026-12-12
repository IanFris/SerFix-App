import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu yang mencatat berapa request berjalan bersamaan.
class _CountingServer {
  int inFlight = 0;
  int maxInFlight = 0;
  final List<String> requested = [];
  bool failParts = false;

  late final MockClient client = MockClient((request) async {
    final action = request.url.queryParameters['action'];
    final path = request.url.path;
    requested.add(action ?? path.split('/').reversed.elementAt(1));
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    // Jeda agar request yang dimulai berurutan tidak sempat tumpang tindih.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    inFlight--;
    if (failParts && path.endsWith('/parts/index.php')) {
      return http.Response(
          jsonEncode({'status': 'error', 'message': 'Gagal', 'data': null}),
          500);
    }
    final Object data = switch (action) {
      'sync' => {
          'unread_count': 0,
          'latest_notification_id': 0,
          'version': 'v1'
        },
      _ when path.endsWith('/dashboard/index.php') => {'requested': 2},
      _ => [],
    };
    return http.Response(
      jsonEncode({'status': 'success', 'message': 'ok', 'data': data}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
}

void main() {
  late _CountingServer server;
  late SerfixProvider provider;

  setUp(() {
    SessionService.resetCache();
    server = _CountingServer();
    provider = SerfixProvider(pollInterval: const Duration(hours: 1));
  });

  tearDown(() => provider.dispose());

  Future<void> refreshAs(String role) async {
    final user = User(
        id: 1, name: 'Uji', email: 'u@contoh.id', role: role, token: 'a' * 64);
    FlutterSecureStorage.setMockInitialValues(
        {'serfix_auth_token': user.token!});
    SharedPreferences.setMockInitialValues({
      'serfix_current_user': jsonEncode(user.toJson()..remove('token')),
    });
    await http.runWithClient(() => provider.load(user), () => server.client);
    provider.stopRealtime();
    server.requested.clear();
    server.maxInFlight = 0;
    await http.runWithClient(provider.refresh, () => server.client);
  }

  test('admin refresh fires every request at once', () async {
    await refreshAs('admin');
    // katalog, pengajuan, ringkasan, notifikasi, sync, teknisi, sparepart,
    // garansi, pembayaran, staf, laporan teknisi.
    expect(server.requested, hasLength(11));
    expect(server.maxInFlight, 11);
    expect(provider.summary.requested, 2);
    expect(provider.errorMessage, isNull);
  });

  test('customer refresh skips staff-only data', () async {
    await refreshAs('customer');
    expect(server.requested, isNot(contains('technician_report')));
    expect(server.requested, contains('assets'));
    expect(server.maxInFlight, server.requested.length);
  });

  test('one failing request reports the error without stray failures',
      () async {
    await refreshAs('technician');
    server.failParts = true;
    await http.runWithClient(provider.refresh, () => server.client);
    expect(provider.errorMessage, isNotNull);
  });
}
