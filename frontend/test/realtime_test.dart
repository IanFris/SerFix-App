import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/services/push_service.dart';
import 'package:serfix/services/session_service.dart';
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
  final user =
      User(id: 3, name: 'Pelanggan', email: 'p@contoh.id', token: 'a' * 64);

  setUp(() {
    SessionService.resetCache();
    FlutterSecureStorage.setMockInitialValues(
        {'serfix_auth_token': user.token!});
    SharedPreferences.setMockInitialValues({
      'serfix_current_user': jsonEncode(user.toJson()..remove('token')),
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

      final incoming = <List<SerfixNotification>>[];
      final sub = provider.incomingNotifications.listen(incoming.add);
      addTearDown(sub.cancel);

      await provider.checkForUpdates();
      await Future<void>.delayed(Duration.zero);
      expect(incoming, isEmpty, reason: 'tidak ada notifikasi baru');

      server.addNotification(2, 'Teknisi ditugaskan');
      await provider.checkForUpdates();
      await Future<void>.delayed(Duration.zero);

      expect(incoming, hasLength(1));
      expect(incoming.single.single.title, 'Teknisi ditugaskan');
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
      final read = provider.notifications.firstWhere((n) => n.id == 2);
      expect(read.isRead, isTrue);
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

  group('push notification', () {
    late _FakePush push;
    late SerfixProvider pushProvider;

    setUp(() {
      push = _FakePush();
      pushProvider = SerfixProvider(
        pollInterval: const Duration(hours: 1),
        push: push,
      );
    });

    tearDown(() {
      pushProvider.dispose();
      push.close();
    });

    // Pendaftaran push berjalan di latar belakang setelah load().
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 20));

    List<Map<String, dynamic>> pushPosts(String action) =>
        server.posts.where((p) => p['action'] == action).toList();

    test('login registers the device token with the server', () async {
      await withServer(() async {
        await pushProvider.load(user);
        await settle();

        expect(pushPosts('register_push'), [
          {'action': 'register_push', 'token': 'fcm-1', 'platform': 'android'},
        ]);
        expect(pushProvider.pushStatus, PushStatus.active);
        expect(await SessionService.getPushToken(), 'fcm-1');
      });
    });

    test('a refreshed token replaces the previous one on the server', () async {
      await withServer(() async {
        await pushProvider.load(user);
        await settle();

        push.refresh.add('fcm-2');
        await settle();

        expect(pushPosts('register_push').last, {
          'action': 'register_push',
          'token': 'fcm-2',
          'platform': 'android',
          'previous_token': 'fcm-1',
        });
      });
    });

    test('a push received in the foreground syncs and shows it in-app',
        () async {
      await withServer(() async {
        await pushProvider.load(user);
        await settle();
        final incoming = <List<SerfixNotification>>[];
        final sub = pushProvider.incomingNotifications.listen(incoming.add);
        addTearDown(sub.cancel);

        server.addNotification(9, 'Estimasi siap', type: 'estimate');
        push.foreground.add({'notification_id': '9', 'type': 'estimate'});
        await settle();

        expect(incoming.single.single.title, 'Estimasi siap');
      });
    });

    test('a tapped push is forwarded for navigation', () async {
      await withServer(() async {
        await pushProvider.load(user);
        await settle();
        final opened = <SerfixNotification>[];
        final sub = pushProvider.openedPushNotifications.listen(opened.add);
        addTearDown(sub.cancel);

        push.opened.add({
          'notification_id': '5',
          'type': 'message',
          'service_request_id': '',
        });
        await settle();

        expect(opened, hasLength(1));
        expect(opened.single.id, 5);
        expect(opened.single.type, 'message');
        expect(opened.single.requestId, isNull);
      });
    });

    test('the push that launched the app is returned once', () async {
      push.initial = {
        'notification_id': '3',
        'type': 'payment',
        'service_request_id': '7',
      };
      await withServer(() async {
        await pushProvider.load(user);
        final initial = await pushProvider.takeInitialPushNotification();
        expect(initial?.id, 3);
        expect(initial?.type, 'payment');
        expect(initial?.requestId, 7);
        expect(await pushProvider.takeInitialPushNotification(), isNull);
      });
    });

    test('denied permission registers nothing', () async {
      push.token = null;
      await withServer(() async {
        await pushProvider.load(user);
        await settle();

        expect(pushPosts('register_push'), isEmpty);
        expect(pushProvider.pushStatus, PushStatus.permissionDenied);
      });
    });

    test('turning push off unregisters and is remembered at next login',
        () async {
      await withServer(() async {
        await pushProvider.load(user);
        await settle();

        await pushProvider.setPushEnabled(false);
        expect(pushPosts('unregister_push'), [
          {'action': 'unregister_push', 'token': 'fcm-1'},
        ]);
        expect(pushProvider.pushStatus, PushStatus.disabled);

        server.posts.clear();
        await pushProvider.load(user);
        await settle();
        push.refresh.add('fcm-2');
        await settle();
        expect(pushPosts('register_push'), isEmpty);
        expect(pushProvider.pushStatus, PushStatus.disabled);
      });
    });

    test('without Firebase configured the app runs with push unavailable',
        () async {
      push.available = false;
      await withServer(() async {
        await pushProvider.load(user);
        await settle();

        expect(push.permissionRequests, 0);
        expect(pushPosts('register_push'), isEmpty);
        expect(pushProvider.pushStatus, PushStatus.notConfigured);
      });
    });
  });
}

/// Pengganti Firebase Messaging untuk pengujian.
class _FakePush implements PushMessaging {
  bool available = true;
  String? token = 'fcm-1';
  int permissionRequests = 0;
  Map<String, dynamic>? initial;
  final refresh = StreamController<String>.broadcast();
  final foreground = StreamController<Map<String, dynamic>>.broadcast();
  final opened = StreamController<Map<String, dynamic>>.broadcast();

  void close() {
    unawaited(refresh.close());
    unawaited(foreground.close());
    unawaited(opened.close());
  }

  @override
  bool get isSupportedPlatform => true;

  @override
  bool get isAvailable => available;

  @override
  String get platformName => 'android';

  @override
  Future<String?> requestPermissionAndGetToken() async {
    permissionRequests++;
    return token;
  }

  @override
  Stream<String> get onTokenRefresh => refresh.stream;

  @override
  Stream<Map<String, dynamic>> get onForegroundMessage => foreground.stream;

  @override
  Stream<Map<String, dynamic>> get onMessageOpened => opened.stream;

  @override
  Future<Map<String, dynamic>?> takeInitialMessage() async {
    final message = initial;
    initial = null;
    return message;
  }
}
