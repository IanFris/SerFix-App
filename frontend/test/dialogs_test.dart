import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/account/asset_list.dart';
import 'package:serfix/screens/serfix/requests/request_actions.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';
import 'package:serfix/screens/serfix/widgets/form_dialog.dart';

import 'support/fake_serfix_server.dart';

/// Dialog yang pernah gagal tampil. AlertDialog menanyakan lebar isinya, dan
/// daftar bergulir atau QR di dalamnya tidak bisa menjawab.
void main() {
  late FakeSerfixServer server;

  setUp(() => server = FakeSerfixServer());

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.text('Buka'));
    await settleRequests(tester);
    expect(tester.takeException(), isNull, reason: 'dialognya harus tampil');
  }

  FilledButton filledButton(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(FilledButton, label));

  group('assigning a technician', () {
    Future<void> openFor(WidgetTester tester, DateTime requestedAt) async {
      server
        ..requests.add(orderJson(
            5, 'requested', {'requested_at': requestedAt.toIso8601String()}))
        ..replies['/technicians/index.php'] = [
          {
            'id': 9,
            'name': 'Rudi Hartono',
            'service_area': 'Surabaya',
            'skills': 'Servis AC, Servis Kulkas',
          },
          {'id': 10, 'name': 'Dewi Lestari', 'service_area': 'Surabaya'},
        ];
      await pumpSignedIn(
        tester,
        signedInAs('admin'),
        OpenerPage(
          onPressed: (context) {
            final provider = context.read<SerfixProvider>();
            return showAssignmentDialog(
                context, provider, provider.requests.single);
          },
        ),
      );
      await openDialog(tester);
    }

    testWidgets('lists who is free and assigns the chosen one', (tester) async {
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final at = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9);
      await http.runWithClient(() async {
        await openFor(tester, at);

        expect(find.text('Rudi Hartono'), findsOneWidget);
        expect(filledButton(tester, 'Tugaskan').onPressed, isNull,
            reason: 'teknisinya belum dipilih');

        await tester.tap(find.text('Dewi Lestari'));
        await tester.pump();
        await tester.tap(find.text('Tugaskan'));
        await settleRequests(tester);

        expect(server.postsTo('/service_requests/index.php').single, {
          'action': 'assign',
          'request_id': 5,
          'technician_id': 10,
          'scheduled_at': at.toIso8601String(),
        });
        expect(find.text('Tugaskan teknisi'), findsNothing);
        expect(find.text('Dewi Lestari ditugaskan untuk Besok, 09.00.'),
            findsOneWidget);
      }, () => server.client);
    });

    testWidgets('a schedule in the past has to be changed first',
        (tester) async {
      await http.runWithClient(() async {
        await openFor(tester, DateTime(2024, 1, 8, 9));
        await tester.tap(find.text('Rudi Hartono'));
        await tester.pump();

        expect(find.textContaining('Sudah lewat, pilih waktu baru.'),
            findsOneWidget);
        expect(filledButton(tester, 'Tugaskan').onPressed, isNull);
      }, () => server.client);
    });
  });

  testWidgets('the QR code of a device is shown', (tester) async {
    server.replies['/enhancements/index.php?action=assets'] = [
      {'id': 4, 'name': 'AC kamar depan', 'serial_number': 'SN-1'},
    ];
    await http.runWithClient(() async {
      await pumpSignedIn(
        tester,
        signedInAs('customer'),
        Scaffold(
          body: Consumer<SerfixProvider>(
            builder: (_, provider, __) => AssetList(
                assets: provider.assets, categories: provider.categories),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Pilihan untuk AC kamar depan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lihat kode QR'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(tester.getSize(find.byType(QrImageView)), const Size(200, 200));
    }, () => server.client);
  });

  group('online payment', () {
    Future<void> openWith(WidgetTester tester, Map<String, dynamic> json,
        PaymentOption option) async {
      usePhoneView(tester);
      await tester.pumpWidget(MaterialApp(
        home: OpenerPage(
          onPressed: (context) => showDialog<void>(
            context: context,
            builder: (_) => GatewayPaymentDialog(
              option: option,
              transaction: GatewayTransaction.fromJson(json),
            ),
          ),
        ),
      ));
      await openDialog(tester);
    }

    testWidgets('a payment link comes with a QR code', (tester) async {
      await openWith(
        tester,
        {
          'payment_id': 3,
          'amount': '400000',
          'gateway_reference': 'SRF-3',
          'checkout_url': 'https://bayar.contoh.id/3',
        },
        PaymentOption.midtrans,
      );

      expect(find.text('Bayar ${formatRupiah(400000)}'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('https://bayar.contoh.id/3'), findsOneWidget);
      expect(find.text('Salin tautan'), findsOneWidget);
    });

    testWidgets('without a link it shows a code, not a useless QR',
        (tester) async {
      await openWith(
        tester,
        {'payment_id': 3, 'amount': '400000', 'gateway_reference': 'SRF-3'},
        PaymentOption.xendit,
      );

      expect(find.text('Kode pembayaran Anda'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('SRF-3'), findsOneWidget);
      expect(
          find.textContaining('Halaman Xendit belum aktif.'), findsOneWidget);
    });
  });

  testWidgets('cancelling after assignment needs a reason', (tester) async {
    server.requests.add(orderJson(5, 'assigned'));
    await http.runWithClient(() async {
      await pumpSignedIn(
        tester,
        signedInAs('customer'),
        OpenerPage(
          onPressed: (context) {
            final provider = context.read<SerfixProvider>();
            return confirmCancelRequest(
                context, provider, provider.requests.single);
          },
        ),
      );
      await openDialog(tester);
      expect(filledButton(tester, 'Kirim ke admin').onPressed, isNull);

      await tester.enterText(find.byType(TextField), '  Sudah dingin lagi ');
      await tester.pump();
      await tester.tap(find.text('Kirim ke admin'));
      await settleRequests(tester);

      expect(server.postsTo('/enhancements/index.php').single, {
        'action': 'cancellation',
        'request_id': 5,
        'reason': 'Sudah dingin lagi',
      });
    }, () => server.client);
  });

  testWidgets('a form dialog points at the empty field and keeps the rest',
      (tester) async {
    final name = TextEditingController();
    final price = TextEditingController();
    addTearDown(name.dispose);
    addTearDown(price.dispose);
    var submitted = 0;
    usePhoneView(tester);
    await tester.pumpWidget(MaterialApp(
      home: OpenerPage(
        onPressed: (context) => showDialog<void>(
          context: context,
          builder: (_) => FormDialog(
            title: 'Tambah sparepart',
            submitLabel: 'Simpan',
            onSubmit: () => submitted++,
            children: [
              FormTextField(controller: name, label: 'Nama'),
              FormNumberField(controller: price, label: 'Harga', min: 100),
            ],
          ),
        ),
      ),
    ));
    await openDialog(tester);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama'), 'Kapasitor');
    await tester.tap(find.text('Simpan'));
    await tester.pump();
    expect(find.text('Harga belum diisi'), findsOneWidget);
    expect(find.text('Nama belum diisi'), findsNothing);
    expect(find.text('Kapasitor'), findsOneWidget);
    expect(submitted, 0);

    // Titik ribuan dibuang saat mengetik, tidak terbaca sebagai desimal.
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Harga'), '150.000');
    expect(price.text, '150000');
    await tester.tap(find.text('Simpan'));
    expect(submitted, 1);
  });
}
