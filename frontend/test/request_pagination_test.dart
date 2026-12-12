import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _request(int id) => {
      'id': id,
      'customer_id': 1,
      'customer_name': 'Rina',
      'category_id': 1,
      'service_name': 'Servis AC',
      'device_name': 'AC #$id',
      'issue_description': 'Tidak dingin',
      'service_address': 'Jl. Uji',
      'requested_at': '2026-12-05T09:00:00',
      'status': 'requested',
    };

/// Server palsu yang menerapkan limit/offset seperti api/service_requests.
class _PagedServer {
  _PagedServer(int total) : ids = [for (var id = total; id >= 1; id--) id];

  /// Urutan terbaru dulu, seperti ORDER BY requested_at DESC.
  final List<int> ids;
  final List<(int limit, int offset)> listCalls = [];

  late final MockClient client = MockClient((request) async {
    final query = request.url.queryParameters;
    Object? data = [];
    if (request.url.path.endsWith('/service_requests/index.php')) {
      final limit = int.parse(query['limit'] ?? '${ids.length}');
      final offset = int.parse(query['offset'] ?? '0');
      listCalls.add((limit, offset));
      data = ids.skip(offset).take(limit.clamp(1, 100)).map(_request).toList();
    } else if (query['action'] == 'sync') {
      data = {'unread_count': 0, 'latest_notification_id': 0, 'version': 'v1'};
    } else if (request.url.path.endsWith('/dashboard/index.php')) {
      data = {};
    }
    return http.Response(
      jsonEncode({'status': 'success', 'message': 'ok', 'data': data}),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
}

void main() {
  const pageSize = SerfixProvider.requestPageSize;
  final user = User(id: 1, name: 'Rina', email: 'r@contoh.id', token: 'a' * 64);
  late SerfixProvider provider;

  setUp(() {
    SessionService.resetCache();
    FlutterSecureStorage.setMockInitialValues(
        {'serfix_auth_token': user.token!});
    SharedPreferences.setMockInitialValues({
      'serfix_current_user': jsonEncode(user.toJson()..remove('token')),
    });
    provider = SerfixProvider(pollInterval: const Duration(hours: 1));
  });

  tearDown(() => provider.dispose());

  Future<void> run(_PagedServer server, Future<void> Function() body) =>
      http.runWithClient(body, () => server.client);

  Future<void> load(_PagedServer server) => run(server, () async {
        await provider.load(user);
        provider.stopRealtime();
      });

  test('refresh loads only the first page', () async {
    final server = _PagedServer(75);
    await load(server);
    expect(provider.requests, hasLength(pageSize));
    expect(provider.requests.first.id, 75);
    expect(provider.hasMoreRequests, isTrue);
    expect(server.listCalls.single, (pageSize, 0));
  });

  test('loadMoreRequests appends pages until the server runs out', () async {
    final server = _PagedServer(75);
    await load(server);
    await run(server, provider.loadMoreRequests);
    expect(provider.requests, hasLength(pageSize * 2));
    expect(provider.hasMoreRequests, isTrue);

    await run(server, provider.loadMoreRequests);
    expect(provider.requests, hasLength(75));
    expect(provider.requests.last.id, 1);
    expect(provider.hasMoreRequests, isFalse);

    final calls = server.listCalls.length;
    await run(server, provider.loadMoreRequests);
    expect(server.listCalls, hasLength(calls), reason: 'tidak ada lagi');
  });

  test('a refresh keeps every page already opened', () async {
    final server = _PagedServer(75);
    await load(server);
    await run(server, provider.loadMoreRequests);
    server.listCalls.clear();

    await run(server, provider.refresh);
    expect(provider.requests, hasLength(pageSize * 2));
    expect(server.listCalls.single, (pageSize * 2, 0));
  });

  test('windows above the server limit are fetched in chunks', () async {
    final server = _PagedServer(250);
    await load(server);
    for (var i = 0; i < 3; i++) {
      await run(server, provider.loadMoreRequests);
    }
    server.listCalls.clear();

    await run(server, provider.refresh);
    expect(
        server.listCalls, containsAll([(100, 0), (pageSize * 4 - 100, 100)]));
    expect(provider.requests, hasLength(pageSize * 4));
    expect(provider.requests.map((r) => r.id).toSet(), hasLength(pageSize * 4));
  });

  test('a new request between pages is not shown twice', () async {
    final server = _PagedServer(75);
    await load(server);
    server.ids.insert(0, 76); // pengajuan baru menggeser offset
    await run(server, provider.loadMoreRequests);
    final ids = provider.requests.map((r) => r.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, hasLength(pageSize * 2 - 1));
  });
}
