import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/requests/request_card.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';

import 'support/fake_serfix_server.dart';

/// Kartu pesanan hanya menawarkan langkah yang memang diterima server, dan
/// hanya menyebut biaya yang benar-benar perlu dibayar.
void main() {
  late FakeSerfixServer server;

  setUp(() => server = FakeSerfixServer());

  Future<SerfixProvider> pumpCard(
    WidgetTester tester,
    String role,
    Map<String, dynamic> order,
  ) {
    server.requests
      ..clear()
      ..add(order);
    return pumpSignedIn(
      tester,
      signedInAs(role),
      Scaffold(
        body: Consumer<SerfixProvider>(
          builder: (_, provider, __) => ListView(
            children: [RequestCard(request: provider.requests.single)],
          ),
        ),
      ),
    );
  }

  testWidgets('a technician writes down the work before finishing it',
      (tester) async {
    await http.runWithClient(() async {
      final provider =
          await pumpCard(tester, 'technician', orderJson(5, 'in_progress'));
      expect(find.text('Catat pekerjaan'), findsOneWidget);
      expect(find.text('Tandai selesai'), findsNothing,
          reason: 'server menolak servis selesai tanpa catatan');

      server.requests.single.addAll({
        'diagnosis': 'Freon habis',
        'work_description': 'Isi freon',
      });
      await provider.refresh();
      await settleRequests(tester);

      expect(find.text('Tandai selesai'), findsOneWidget);
      expect(find.text('Catat pekerjaan'), findsOneWidget,
          reason: 'catatannya masih bisa diperbaiki');
    }, () => server.client);
  });

  testWidgets('a cancelled order mentions no cost', (tester) async {
    await http.runWithClient(() async {
      await pumpCard(tester, 'customer', orderJson(5, 'cancelled'));

      expect(find.textContaining(formatRupiah(350000)), findsNothing);
      expect(find.textContaining('Perkiraan biaya'), findsNothing);
      expect(find.text('Batalkan'), findsNothing);
    }, () => server.client);
  });

  // Status pembayaran dari server, dan apakah tombol bayar masuk akal.
  const canPay = {
    'unpaid': true,
    'rejected': true,
    'pending': false,
    'paid': false,
    'refunded': false,
  };
  for (final MapEntry(key: status, value: payable) in canPay.entries) {
    testWidgets(
        'a completed order with payment "$status" '
        '${payable ? 'can' : 'cannot'} be paid', (tester) async {
      await http.runWithClient(() async {
        await pumpCard(
          tester,
          'customer',
          orderJson(5, 'completed', {
            'final_amount': '400000',
            'payment_status': status,
          }),
        );

        expect(find.text('Bayar ${formatRupiah(400000)}'),
            payable ? findsOneWidget : findsNothing);
      }, () => server.client);
    });
  }

  testWidgets('a reviewed order offers to change the review', (tester) async {
    await http.runWithClient(() async {
      final provider =
          await pumpCard(tester, 'customer', orderJson(5, 'completed'));
      expect(find.text('Beri ulasan'), findsOneWidget);

      server.requests.single['review_rating'] = 4;
      await provider.refresh();
      await settleRequests(tester);

      expect(find.text('Beri ulasan'), findsNothing);
      expect(find.text('Ubah ulasan'), findsOneWidget);
    }, () => server.client);
  });

  group('review sheet', () {
    Future<void> openReview(WidgetTester tester, String button) async {
      await tester.ensureVisible(find.text(button));
      await tester.tap(find.text(button));
      await settleRequests(tester);
    }

    FilledButton button(WidgetTester tester, String label) =>
        tester.widget(find.widgetWithText(FilledButton, label));

    testWidgets('starts without a rating and needs one', (tester) async {
      await http.runWithClient(() async {
        await pumpCard(tester, 'customer', orderJson(5, 'completed'));
        await openReview(tester, 'Beri ulasan');

        expect(find.byIcon(Icons.star), findsNothing);
        expect(find.text('Ketuk bintangnya dulu.'), findsOneWidget);
        expect(button(tester, 'Kirim ulasan').onPressed, isNull);

        await tester.tap(find.byTooltip('4 bintang: Bagus'));
        await tester.pump();
        expect(find.byIcon(Icons.star), findsNWidgets(4));
        await tester.tap(find.text('Kirim ulasan'));
        await settleRequests(tester);

        expect(server.postsTo('/enhancements/index.php').single,
            {'action': 'review', 'request_id': 5, 'rating': 4, 'review': ''});
        expect(
            find.text('Terima kasih, ulasan Anda tersimpan.'), findsOneWidget);
      }, () => server.client);
    });

    testWidgets('keeps the earlier review so it is not overwritten by accident',
        (tester) async {
      server.replies['/enhancements/index.php?action=review'] = {
        'rating': 3,
        'review': 'Datang terlambat',
        'created_at': '2026-12-01 10:00:00',
      };
      await http.runWithClient(() async {
        await pumpCard(tester, 'customer',
            orderJson(5, 'completed', {'review_rating': 3}));
        await openReview(tester, 'Ubah ulasan');

        expect(find.byIcon(Icons.star), findsNWidgets(3));
        expect(find.text('Datang terlambat'), findsOneWidget);
        expect(find.textContaining('Anda menilai pada 1 Des 2026.'),
            findsOneWidget);

        await tester.tap(find.byTooltip('5 bintang: Sangat bagus'));
        await tester.pump();
        await tester.tap(find.text('Simpan perubahan'));
        await settleRequests(tester);

        expect(server.postsTo('/enhancements/index.php').single, {
          'action': 'review',
          'request_id': 5,
          'rating': 5,
          'review': 'Datang terlambat',
        });
      }, () => server.client);
    });

    testWidgets('a failed send keeps the sheet and what was written',
        (tester) async {
      server.actionErrors['review'] =
          'Server SerFix sedang bermasalah. Coba beberapa menit lagi.';
      await http.runWithClient(() async {
        await pumpCard(tester, 'customer', orderJson(5, 'completed'));
        await openReview(tester, 'Beri ulasan');
        await tester.tap(find.byTooltip('2 bintang: Kurang'));
        await tester.enterText(find.byType(TextField), 'Masih bocor');
        await tester.pump();
        await tester.tap(find.text('Kirim ulasan'));
        await settleRequests(tester);

        expect(find.text(server.actionErrors['review']!).hitTestable(),
            findsOneWidget);
        expect(find.text('Masih bocor'), findsOneWidget);
        expect(button(tester, 'Kirim ulasan').onPressed, isNotNull,
            reason: 'bisa dicoba lagi');
      }, () => server.client);
    });
  });
}
