import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server palsu untuk menguji sinkronisasi real-time tanpa backend PHP.
class _FakeServer {
  List<Map<String, dynamic>> notifications = [];
  String version = 'v1';
  int requestListCalls = 0;
  int syncStatusCode = 200;
  final List<Map<String, dynamic>> posts = [];

  int get unread => notifications.where((n) => n['is_read'] == 0).length;
  int get latestId => notifications.fold<int>(
      0, (max, n) => (n['id'] as int) > max ? n['id'] as int : max);

  http.Response _ok(Object? data) => http.Response(
        jsonEncode({'status': 'success', 'message': 'ok', 'data': data}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  late final MockClient client = MockClient((request) async {
    final path = request.url.path;
    final action = request.url.queryParameters['action'];
    if (request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      posts.add(body);
      if (body['action'] == 'read_notifications') {
        for (final n in notifications) {
          if (body['id'] == null || n['id'] == body['id']) n['is_read'] = 1;
        }
      }
      return _ok(null);
    }
    if (path.endsWith('/service_requests/index.php')) {
      requestListCalls++;
      return _ok([]);
    }
    if (path.endsWith('/dashboard/index.php')) return _ok({});
    if (action == 'sync') {
      if (syncStatusCode != 200) {
        return http.Response(
            jsonEncode({
              'status': 'error',
              'message': 'Sesi tidak valid',
              'data': null
            }),
            syncStatusCode);
      }
      return _ok({
        'unread_count': unread,
        'latest_notification_id': latestId,
        'version': version,
      });
    }
    if (action == 'notifications') {
      return _ok(notifications.reversed.map(Map.of).toList());
    }
    return _ok([]); // katalog, garansi, aset, dll.
  });

  void addNotification(int id, String title, {String type = 'request'}) {
    notifications.add({
      'id': id,
      'service_request_id': 7,
      'type': type,
      'title': title,
      'message': 'Pesan $title',
      'is_read': 0,
      'created_at': '2026-12-02 10:00:00',
    });
  }
}

void main() {
  late _FakeServer server;
  late SerfixProvider provider;
  final user = User(
      id: 3, name: 'Pelanggan', email: 'p@contoh.id', token: 'a' * 64);

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'autolog_current_user': jsonEncode(user.toJson()),
    });
    server = _FakeServer();
    provider = SerfixProvider(pollInterval: const Duration(hours: 1));
  });

  tearDown(() => provider.dispose());

  Future<T> withServer<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => server.client);

  test('polling announces only notifications that arrive after load', () async {
    await withServer(() async {
      server.addNotification(1, 'Lama');
      await provider.load(user);
      expect(provider.unreadCount, 1);

      final incoming = <List<Map<String, dynamic>>>[];
      final sub = provider.incomingNotifications.listen(incoming.add);
      addTearDown(sub.cancel);

      await provider.checkForUpdates();
      await Future<void>.delayed(Duration.zero);
      expect(incoming, isEmpty, reason: 'tidak ada notifikasi baru');

      server.addNotification(2, 'Teknisi ditugaskan');
      await provider.checkForUpdates();
      await Future<void>.delayed(Duration.zero);

      expect(incoming, hasLength(1));
      expect(incoming.single.single['title'], 'Teknisi ditugaskan');
      expect(provider.unreadCount, 2);
    });
  });

  test('data is reloaded only when the server version changes', () async {
    await withServer(() async {
      await provider.load(user);
      final callsAfterLoad = server.requestListCalls;

      await provider.checkForUpdates();
      expect(server.requestListCalls, callsAfterLoad,
          reason: 'versi sama: tidak perlu memuat ulang');

      server.version = 'v2';
      await provider.checkForUpdates();
      expect(server.requestListCalls, callsAfterLoad + 1);
    });
  });

  test('reading one notification updates the badge immediately', () async {
    await withServer(() async {
      server
        ..addNotification(1, 'A')
        ..addNotification(2, 'B');
      await provider.load(user);
      expect(provider.unreadCount, 2);

      await provider.readNotifications(id: 2);

      expect(provider.unreadCount, 1);
      expect(server.posts.last, {'action': 'read_notifications', 'id': 2});
      final read = provider.notifications.firstWhere((n) => n['id'] == 2);
      expect(SerfixProvider.isUnread(read), isFalse);
    });
  });

  test('an expired session stops polling instead of retrying', () async {
    await withServer(() async {
      await provider.load(user);
      server.syncStatusCode = 401;
      await provider.checkForUpdates();

      server.syncStatusCode = 200;
      server.addNotification(5, 'Tidak terdeteksi');
      // Polling terjadwal sudah berhenti; resume tidak menjalankannya lagi.
      provider.resumeRealtime();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(provider.unreadCount, 0);
    });
  });
}
