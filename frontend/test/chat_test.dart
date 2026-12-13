import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:serfix/screens/serfix/chat/message_list.dart';

import 'support/fake_serfix_server.dart';

void main() {
  late FakeSerfixServer server;

  setUp(() {
    server = FakeSerfixServer()
      ..requests.addAll([
        orderJson(5, 'assigned', {'device_name': 'AC kamar depan'}),
        orderJson(6, 'in_progress', {'device_name': 'AC ruang keluarga'}),
      ]);
  });

  Future<void> openChat(WidgetTester tester, String device) async {
    await tester.tap(find.textContaining(device));
    await settleRequests(tester);
  }

  testWidgets('orders with the same technician are told apart by device',
      (tester) async {
    await http.runWithClient(() async {
      await pumpSignedIn(
          tester, signedInAs('customer'), const Scaffold(body: MessageList()));

      expect(find.text('Rudi Hartono'), findsNWidgets(2));
      expect(find.textContaining('AC kamar depan'), findsOneWidget);
      expect(find.textContaining('AC ruang keluarga'), findsOneWidget);

      await openChat(tester, 'AC ruang keluarga');
      expect(find.text('AC ruang keluarga · Pesanan #6'), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('a message that failed to send is not lost', (tester) async {
    server.actionErrors['message'] =
        'Server SerFix sedang bermasalah. Coba beberapa menit lagi.';
    await http.runWithClient(() async {
      await pumpSignedIn(
          tester, signedInAs('customer'), const Scaffold(body: MessageList()));
      await openChat(tester, 'AC kamar depan');

      await tester.enterText(find.byType(TextField), 'Pagarnya warna hijau');
      await tester.tap(find.byTooltip('Kirim'));
      await settleRequests(tester);

      expect(
        find
            .text('Pesan belum terkirim. Server SerFix sedang bermasalah. Coba '
                'beberapa menit lagi.')
            .hitTestable(),
        findsOneWidget,
      );
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller?.text,
          'Pagarnya warna hijau');
      expect(field.hitTestable(), findsOneWidget,
          reason: 'kolomnya tidak tertutup pesan');

      server.actionErrors.clear();
      await tester.tap(find.byTooltip('Kirim'));
      await settleRequests(tester);

      expect(server.postsTo('/enhancements/index.php').last, {
        'action': 'message',
        'request_id': 5,
        'message': 'Pagarnya warna hijau',
      });
      expect(tester.widget<TextField>(field).controller?.text, isEmpty);
      // Pesan galatnya hilang sendiri setelah empat detik.
      await tester.pump(const Duration(seconds: 4));
    }, () => server.client);
  });

  testWidgets('a reply from the admin is not mistaken for the technician',
      (tester) async {
    server.replies['/enhancements/index.php?action=messages'] = [
      {
        'id': 1,
        'sender_id': 9,
        'sender_name': 'Rudi Hartono',
        'message': 'Saya sampai jam 9.',
        'created_at': '2026-12-13 08:00:00',
      },
      {
        'id': 2,
        'sender_id': 1,
        'sender_name': 'Sari Admin',
        'message': 'Pembayarannya sudah kami cek.',
        'created_at': '2026-12-13 08:05:00',
      },
    ];
    await http.runWithClient(() async {
      await pumpSignedIn(
          tester, signedInAs('customer'), const Scaffold(body: MessageList()));
      await openChat(tester, 'AC kamar depan');

      expect(find.text('Saya sampai jam 9.'), findsOneWidget);
      expect(find.text('Sari Admin (SerFix)'), findsOneWidget);
      expect(find.text('Rudi Hartono (SerFix)'), findsNothing);
    }, () => server.client);
  });

  testWidgets('a chat that cannot be loaded offers to try again',
      (tester) async {
    await http.runWithClient(() async {
      await pumpSignedIn(
          tester, signedInAs('customer'), const Scaffold(body: MessageList()));
      server.offline = true;
      await openChat(tester, 'AC kamar depan');

      expect(find.text('Chat belum bisa dibuka'), findsOneWidget);
      expect(find.text('Belum ada pesan'), findsNothing);

      server.offline = false;
      await tester.tap(find.text('Coba lagi'));
      await settleRequests(tester);
      expect(find.text('Belum ada pesan'), findsOneWidget);
    }, () => server.client);
  });
}
