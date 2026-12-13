import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/account/asset_list.dart';
import 'package:serfix/screens/serfix/admin/admin_actions.dart';
import 'package:serfix/screens/serfix/customer_features_pages.dart';
import 'package:serfix/screens/serfix/requests/request_attachments.dart';
import 'package:serfix/screens/serfix/requests/request_schedule.dart';
import 'package:serfix/screens/serfix/requests/request_timeline.dart';
import 'package:serfix/services/api_service.dart';
import 'package:serfix/widgets/technician_profile.dart';

import 'support/fake_serfix_server.dart';

/// Lembar dan halaman yang mengambil datanya sendiri: kegagalan tidak boleh
/// tampil sebagai "belum ada", dan "Coba lagi" harus benar-benar memuat ulang.
void main() {
  late FakeSerfixServer server;

  setUp(() {
    server = FakeSerfixServer()
      ..requests.add(orderJson(5, 'assigned'))
      ..replies.addAll({
        '/technicians/index.php?action=profile': {
          'id': 9,
          'name': 'Rudi Hartono',
          'service_area': 'Surabaya',
          'skills': 'Servis AC',
        },
        '/enhancements/index.php?action=assets': [
          {'id': 4, 'name': 'AC kamar depan'},
        ],
      });
  });

  Future<void> failThenRetry(
    WidgetTester tester, {
    required String role,
    required Widget page,
    required String opener,
    required String claim,
  }) async {
    await http.runWithClient(() async {
      await pumpSignedIn(tester, signedInAs(role), page);
      server.offline = true;
      await tester.tap(find.text(opener));
      await settleRequests(tester);

      expect(find.text(ApiService.offlineMessage), findsOneWidget);
      expect(find.text(claim), findsNothing);

      server.offline = false;
      await tester.tap(find.text('Coba lagi'));
      await settleRequests(tester);

      expect(tester.takeException(), isNull);
      expect(find.text(ApiService.offlineMessage), findsNothing);
      expect(find.text(claim), findsOneWidget);
    }, () => server.client);
  }

  Widget openerWithOrder(
    Future<void> Function(BuildContext, SerfixProvider, SerfixRequest) open,
  ) =>
      OpenerPage(
        onPressed: (context) {
          final provider = context.read<SerfixProvider>();
          return open(context, provider, provider.requests.single);
        },
      );

  testWidgets(
      'order details',
      (tester) => failThenRetry(
            tester,
            role: 'customer',
            page: openerWithOrder(openRequestTimeline),
            opener: 'Buka',
            claim: 'Belum ada kejadian yang tercatat.',
          ));

  testWidgets(
      'photos of an order',
      (tester) => failThenRetry(
            tester,
            role: 'customer',
            page: openerWithOrder(openRequestAttachments),
            opener: 'Buka',
            claim: 'Belum ada foto untuk pesanan ini.',
          ));

  testWidgets(
      'schedule proposals',
      (tester) => failThenRetry(
            tester,
            role: 'customer',
            page: openerWithOrder(openRequestReschedule),
            opener: 'Buka',
            claim: 'Belum ada yang mengusulkan waktu lain.',
          ));

  testWidgets(
      'service history of a device',
      (tester) => failThenRetry(
            tester,
            role: 'customer',
            page: Scaffold(
              body: Consumer<SerfixProvider>(
                builder: (_, provider, __) =>
                    AssetList(assets: provider.assets, categories: const []),
              ),
            ),
            opener: 'Riwayat servis',
            claim: 'Belum ada servis yang tercatat. Pesan servis dari '
                'perangkat ini, dan hasilnya masuk ke sini setelah selesai.',
          ));

  testWidgets(
      'technician profile',
      (tester) => failThenRetry(
            tester,
            role: 'customer',
            page: OpenerPage(
              onPressed: (context) => showTechnicianProfile(context,
                  technicianId: 9, name: 'Teknisi'),
            ),
            opener: 'Buka',
            claim: 'Rudi Hartono',
          ));

  testWidgets(
      'stock movements',
      (tester) => failThenRetry(
            tester,
            role: 'admin',
            page: const OpenerPage(onPressed: openStockTransactions),
            opener: 'Buka',
            claim: 'Belum ada catatan. Pemakaian sparepart oleh teknisi '
                'tercatat di pesanannya, bukan di sini.',
          ));

  testWidgets(
      'saved addresses page',
      (tester) => failThenRetry(
            tester,
            role: 'customer',
            page: OpenerPage(
              onPressed: (context) => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => const CustomerAddressesPage()),
              ),
            ),
            opener: 'Buka',
            claim: 'Belum ada alamat',
          ));
}
