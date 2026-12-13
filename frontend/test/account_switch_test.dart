import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/services/api_service.dart';
import 'package:serfix/services/session_service.dart';

import 'support/fake_serfix_server.dart';

/// Satu HP bisa dipakai beberapa akun. Pesanan, alamat, dan perangkat milik
/// akun sebelumnya tidak boleh tampil untuk akun berikutnya, juga saat HP
/// sedang offline.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final budi =
      User(id: 7, name: 'Budi', email: 'budi@contoh.id', token: 'a' * 64);
  final ani = User(id: 8, name: 'Ani', email: 'ani@contoh.id', token: 'b' * 64);
  late FakeSerfixServer server;

  setUp(() {
    server = FakeSerfixServer()
      ..requests.add(orderJson(1, 'requested', {'device_name': 'AC Budi'}));
    seedSession(budi);
  });

  /// Provider baru, seperti setelah aplikasi ditutup lalu dibuka lagi.
  SerfixProvider newProvider() {
    final provider = SerfixProvider(pollInterval: const Duration(hours: 1));
    addTearDown(provider.dispose);
    return provider;
  }

  test('the same account sees its saved data while offline', () async {
    await http.runWithClient(() async {
      await newProvider().load(budi);
      server.offline = true;

      final reopened = newProvider();
      await reopened.load(budi);

      expect(reopened.requests.single.device, 'AC Budi');
      expect(reopened.hasLoaded, isTrue);
      expect(reopened.hasSynced, isFalse,
          reason: 'garansi dan pembayaran tidak ikut disimpan di HP');
      expect(reopened.errorMessage, startsWith('Anda sedang offline.'));
    }, () => server.client);
  });

  test('another account never sees the saved data', () async {
    await http.runWithClient(() async {
      await newProvider().load(budi);
      server.offline = true;

      final reopened = newProvider();
      await reopened.load(ani);

      expect(reopened.requests, isEmpty);
      expect(reopened.hasLoaded, isFalse,
          reason: 'kosongnya belum tentu berarti tidak ada pesanan');
      expect(reopened.errorMessage, ApiService.offlineMessage,
          reason: 'tidak mengaku menampilkan data tersimpan');
    }, () => server.client);
  });

  test('switching accounts clears what is still in memory', () async {
    await http.runWithClient(() async {
      final provider = newProvider();
      await provider.load(budi);
      expect(provider.requests, hasLength(1));

      server.offline = true;
      await provider.load(ani);

      expect(provider.requests, isEmpty);
    }, () => server.client);
  });

  test('an answer for the previous account that arrives late is dropped',
      () async {
    final budiAnswers = Completer<void>();
    server.beforeReply = (_) => budiAnswers.future;
    await http.runWithClient(() async {
      final provider = newProvider();
      final budiLoad = provider.load(budi);
      // Beri waktu supaya permintaan Budi benar-benar terkirim.
      await Future<void>.delayed(const Duration(milliseconds: 10));

      server.beforeReply = null;
      server.requests
        ..clear()
        ..add(orderJson(2, 'requested', {'device_name': 'Kulkas Ani'}));
      await provider.load(ani);
      expect(provider.requests.single.device, 'Kulkas Ani');

      server.requests
        ..clear()
        ..add(orderJson(1, 'requested', {'device_name': 'AC Budi'}));
      budiAnswers.complete();
      await budiLoad;

      expect(provider.requests.single.device, 'Kulkas Ani');
    }, () => server.client);
  });

  test('logging out removes the data saved for offline use', () async {
    await http.runWithClient(() async {
      await newProvider().load(budi);
      expect(await SessionService.getSerfixCache(), isNotNull);

      await SessionService.clearUser();

      expect(await SessionService.getSerfixCache(), isNull);
    }, () => server.client);
  });
}
