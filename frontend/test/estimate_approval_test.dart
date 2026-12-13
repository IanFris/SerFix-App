import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/requests/request_card.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';

import 'support/fake_serfix_server.dart';

/// Alur persetujuan estimasi: pelanggan menyetujui biaya, teknisi baru bisa
/// mulai bekerja setelahnya.
void main() {
  late FakeSerfixServer server;
  late SerfixProvider provider;

  setUp(() {
    server = FakeSerfixServer()
      ..requests.add({
        'id': 41,
        'customer_id': 7,
        'customer_name': 'Rina',
        'category_id': 1,
        'service_name': 'Servis AC',
        'device_name': 'AC Daikin 1 PK',
        'issue_description': 'Tidak dingin',
        'service_address': 'Jl. Darmo 12',
        'service_area': 'Surabaya',
        'requested_at': '2026-12-14T09:00:00',
        'status': 'assigned',
        'estimate_amount': '350000',
        'technician_id': 9,
        'technician_name': 'Budi',
      });
  });

  Future<void> pumpRequests(WidgetTester tester, String role) async {
    usePhoneView(tester);
    final user = User(
        id: role == 'customer' ? 7 : 9,
        name: role == 'customer' ? 'Rina' : 'Budi',
        email: '$role@contoh.id',
        role: role,
        token: 'a' * 64);
    seedSession(user);
    provider = SerfixProvider(pollInterval: const Duration(hours: 1));
    addTearDown(provider.dispose);
    await tester.runAsync(() async {
      await provider.load(user);
      provider.stopRealtime();
    });
    expect(provider.requests, hasLength(1));

    await tester.pumpWidget(ChangeNotifierProvider<SerfixProvider>.value(
      value: provider,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer<SerfixProvider>(
            builder: (_, serfix, __) => ListView(
              children: [
                for (final request in serfix.requests)
                  RequestCard(request: request),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
  }

  Finder approveButton() => find.text('Setujui ${formatRupiah(350000)}');

  testWidgets('customer approves the estimate', (tester) async {
    await http.runWithClient(() async {
      await pumpRequests(tester, 'customer');
      expect(provider.requests.single.estimateApproved, isFalse);

      await tester.ensureVisible(approveButton());
      await tester.tap(approveButton());
      await settleRequests(tester);

      final body = server.postsTo('/service_requests/index.php').single;
      expect(body, {'action': 'approve_estimate', 'request_id': 41});
      // Data dimuat ulang: tombol hilang karena estimasi sudah disetujui.
      expect(provider.requests.single.estimateApproved, isTrue);
      expect(approveButton(), findsNothing);
      expect(find.text('Biaya disetujui. Teknisi datang sesuai jadwal.'),
          findsOneWidget);
    }, () => server.client);
  });

  testWidgets('a rejected approval keeps the button and shows the reason',
      (tester) async {
    server.actionErrors['approve_estimate'] =
        'Tidak ada biaya yang menunggu persetujuan Anda. Muat ulang '
        'pesanannya.';
    await http.runWithClient(() async {
      await pumpRequests(tester, 'customer');

      await tester.ensureVisible(approveButton());
      await tester.tap(approveButton());
      await settleRequests(tester);

      expect(
          find.text(server.actionErrors['approve_estimate']!), findsOneWidget);
      expect(provider.requests.single.estimateApproved, isFalse);
      expect(approveButton(), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('technician can only start after the estimate is approved',
      (tester) async {
    await http.runWithClient(() async {
      await pumpRequests(tester, 'technician');
      expect(approveButton(), findsNothing, reason: 'hanya untuk pelanggan');
      expect(find.text('Mulai servis'), findsNothing);

      // Pelanggan menyetujui dari perangkatnya; teknisi memuat ulang data.
      server.requests.single['estimate_approved_at'] = '2026-12-13 10:00:00';
      await provider.refresh();
      await settleRequests(tester);

      expect(find.text('Mulai servis'), findsOneWidget);
    }, () => server.client);
  });
}
