import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/admin/admin_lists.dart';
import 'package:serfix/screens/serfix/home/dashboard.dart';
import 'package:serfix/screens/serfix/requests/request_filters.dart';
import 'package:serfix/screens/serfix/requests/request_list.dart';
import 'package:serfix/screens/serfix/warranty/warranty_list.dart';
import 'package:serfix/services/api_service.dart';

import 'support/fake_serfix_server.dart';

/// "Belum ada pesanan" hanya boleh muncul setelah server menjawab dan memang
/// kosong. Selama datanya belum didapat, aplikasi bilang "belum termuat".
void main() {
  late FakeSerfixServer server;

  setUp(() => server = FakeSerfixServer());

  testWidgets('a customer opening the app offline is not told it is empty',
      (tester) async {
    server.offline = true;
    await http.runWithClient(() async {
      final provider = await pumpSignedIn(
          tester, signedInAs('customer'), const Scaffold(body: RequestList()));

      expect(find.text('Pesanan belum termuat'), findsOneWidget);
      expect(find.text('Belum ada pesanan'), findsNothing);
      expect(find.byType(RequestFilterBar), findsNothing,
          reason: 'tidak ada yang bisa dicari');

      server.offline = false;
      await provider.refresh();
      await settleRequests(tester);

      expect(find.text('Pesanan belum termuat'), findsNothing);
      expect(find.text('Belum ada pesanan'), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('admin lists stay silent until the server answered',
      (tester) async {
    server.offline = true;
    await http.runWithClient(() async {
      final provider = await pumpSignedIn(
        tester,
        signedInAs('admin'),
        Scaffold(
          body: Consumer<SerfixProvider>(
            builder: (_, provider, __) => ListView(
              children: [
                PaymentList(payments: provider.payments, canVerify: true),
                InventoryList(parts: provider.parts, canEdit: true),
                StaffList(
                    staff: provider.staff, categories: provider.categories),
                TechnicianReportList(report: provider.technicianReport),
              ],
            ),
          ),
        ),
      );
      const claims = [
        'Tidak ada. Semua pembayaran sudah dicek.',
        'Belum ada teknisi.',
      ];

      expect(find.text('Belum termuat'), findsNWidgets(4));
      for (final claim in claims) {
        expect(find.text(claim), findsNothing);
      }
      expect(find.byTooltip('Buat akun staf'), findsNothing);

      server.offline = false;
      await provider.refresh();
      await settleRequests(tester);

      expect(find.text('Belum termuat'), findsNothing);
      for (final claim in claims) {
        expect(find.text(claim), findsOneWidget);
      }
      expect(find.byTooltip('Buat akun staf'), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('staff home hides its counters instead of showing zeros',
      (tester) async {
    server.offline = true;
    await http.runWithClient(() async {
      await pumpSignedIn(
        tester,
        signedInAs('admin'),
        Scaffold(
          body: Dashboard(user: signedInAs('admin'), onNavigate: (_) {}),
        ),
      );

      expect(find.text('Data pekerjaan belum termuat'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      expect(find.text('Tidak ada yang menunggu tindakan saat ini.'),
          findsNothing);
    }, () => server.client);
  });

  testWidgets('a separate page explains the cause and can retry',
      (tester) async {
    server.offline = true;
    await http.runWithClient(() async {
      await pumpSignedIn(tester, signedInAs('customer'),
          const Scaffold(body: WarrantyList(showHeading: false)));

      expect(find.text('Garansi belum termuat'), findsOneWidget);
      expect(find.text(ApiService.offlineMessage), findsOneWidget);

      server.offline = false;
      await tester.tap(find.text('Coba lagi'));
      await settleRequests(tester);

      expect(find.text('Belum ada garansi'), findsOneWidget);
    }, () => server.client);
  });
}
