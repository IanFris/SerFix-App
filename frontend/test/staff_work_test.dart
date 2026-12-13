import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/admin/admin_lists.dart';
import 'package:serfix/screens/serfix/requests/request_actions.dart';
import 'package:serfix/screens/serfix/staff_operations_pages.dart';
import 'package:serfix/screens/serfix/warranty/warranty_list.dart';

import 'support/fake_serfix_server.dart';

/// Pekerjaan sehari-hari teknisi dan admin.
void main() {
  late FakeSerfixServer server;

  setUp(() => server = FakeSerfixServer());

  testWidgets('rejecting a warranty claim sends the customer a reason',
      (tester) async {
    server.replies['/warranties/index.php'] = [
      {
        'id': 2,
        'service_request_id': 5,
        'service_name': 'Servis AC',
        'device_name': 'AC kamar depan',
        'starts_at': '2026-12-01',
        'ends_at': '2027-03-01',
        'status': 'active',
        'claim_id': 8,
        'claim_description': 'Menetes lagi',
        'claim_status': 'pending',
      },
    ];
    await http.runWithClient(() async {
      await pumpSignedIn(
          tester, signedInAs('admin'), const Scaffold(body: WarrantyList()));
      await tester.tap(find.text('Tolak klaim'));
      await tester.pumpAndSettle();

      final reject = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.widgetWithText(FilledButton, 'Tolak klaim'));
      expect(tester.widget<FilledButton>(reject).onPressed, isNull,
          reason: 'alasannya belum ditulis');

      await tester.enterText(find.byType(TextField), 'Pipa di luar servis');
      await tester.pump();
      await tester.tap(reject);
      await settleRequests(tester);

      expect(server.postsTo('/warranties/index.php').single, {
        'action': 'decide',
        'claim_id': 8,
        'decision': 'rejected',
        'decision_notes': 'Pipa di luar servis',
      });
    }, () => server.client);
  });

  testWidgets('a payment is only rejected after a second look', (tester) async {
    server.replies['/payments/index.php'] = [
      {
        'id': 6,
        'service_request_id': 5,
        'customer_name': 'Budi Santoso',
        'amount': '400000',
        'method': 'bank_transfer',
        'status': 'pending',
        'reference': 'TRX-1',
      },
    ];
    await http.runWithClient(() async {
      await pumpSignedIn(
        tester,
        signedInAs('admin'),
        Scaffold(
          body: Consumer<SerfixProvider>(
            builder: (_, provider, __) =>
                PaymentList(payments: provider.payments, canVerify: true),
          ),
        ),
      );
      expect(
          find.text('Transfer bank · Pesanan #5 · Ref. TRX-1'), findsOneWidget);

      await tester.tap(find.text('Tolak'));
      await tester.pumpAndSettle();
      expect(find.text('Uangnya tidak masuk?'), findsOneWidget);
      expect(server.posts, isEmpty);

      await tester.tap(find.text('Tolak pembayaran'));
      await settleRequests(tester);
      expect(server.postsTo('/payments/index.php').single,
          {'action': 'verify', 'payment_id': 6, 'decision': 'rejected'});
    }, () => server.client);
  });

  testWidgets('work notes need a finding and what was done', (tester) async {
    server
      ..requests.add(orderJson(5, 'in_progress'))
      ..replies['/parts/index.php'] = [
        {
          'id': 3,
          'name': 'Kapasitor',
          'sku': 'KPS-35',
          'stock_quantity': 4,
          'minimum_stock': 1,
          'unit_price': '50000',
        },
      ];
    await http.runWithClient(() async {
      await pumpSignedIn(
        tester,
        signedInAs('technician'),
        OpenerPage(
          onPressed: (context) {
            final provider = context.read<SerfixProvider>();
            return showWorkOrderDialog(
                context, provider, provider.requests.single);
          },
        ),
      );
      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.widgetWithText(TextField, 'Hasil pemeriksaan'),
          'Kapasitor lemah');
      await tester.tap(find.text('Simpan catatan'));
      await tester.pump();
      expect(find.text('Yang dikerjakan belum diisi'), findsOneWidget);
      expect(find.text('Hasil pemeriksaan belum diisi'), findsNothing);
      expect(server.posts, isEmpty);

      await tester.enterText(
          find.widgetWithText(TextField, 'Yang dikerjakan'), 'Ganti kapasitor');
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Kapasitor'));
      await tester.pump();
      await tester.tap(find.byTooltip('Tambah Kapasitor'));
      await tester.pump();
      await tester.tap(find.text('Simpan catatan'));
      await settleRequests(tester);

      final body = server.postsTo('/work_orders/index.php').single;
      expect(body['diagnosis'], 'Kapasitor lemah');
      expect(body['parts'], [
        {'part_id': 3, 'quantity': 2},
      ]);
      expect(find.text('Catatan pekerjaan #5 tersimpan.'), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('attendance offers check-in, then check-out', (tester) async {
    await http.runWithClient(() async {
      await pumpSignedIn(
          tester, signedInAs('technician'), const TechnicianOperationsPage());
      await settleRequests(tester);
      expect(find.text('Belum absen masuk'), findsOneWidget);
      expect(find.text('Absen pulang'), findsNothing);

      server.replies['/enhancements/index.php?action=attendance'] = [
        {'id': 1, 'technician_id': 9, 'checkin_at': '2026-12-13 08:00:00'},
      ];
      await tester.tap(find.text('Absen masuk'));
      // Posisi GPS ditanyakan dulu ke HP; di tes jawabannya selalu gagal dan
      // absennya tetap tercatat.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await settleRequests(tester);

      expect(server.postsTo('/enhancements/index.php').single['action'],
          'attendance_checkin');
      expect(find.text('Anda sedang bekerja'), findsOneWidget);
      expect(find.text('Absen pulang'), findsOneWidget);
    }, () => server.client);
  });
}
