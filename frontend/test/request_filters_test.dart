import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:serfix/screens/serfix/requests/request_card.dart';
import 'package:serfix/screens/serfix/requests/request_list.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';

import 'support/fake_serfix_server.dart';

/// Saringan di halaman Pesanan: chip menyebut nilai yang sedang dipakai dan
/// bisa dihapus satu per satu.
void main() {
  late FakeSerfixServer server;

  setUp(() {
    server = FakeSerfixServer()
      ..categories.addAll([
        {'id': 1, 'name': 'Servis AC', 'base_fee': '150000'},
        {'id': 2, 'name': 'Servis Kulkas', 'base_fee': '200000'},
      ])
      ..requests.addAll([
        orderJson(1, 'requested', {'device_name': 'AC kamar'}),
        orderJson(2, 'completed', {'device_name': 'AC dapur'}),
      ]);
  });

  Future<void> pumpList(WidgetTester tester) => pumpSignedIn(
      tester, signedInAs('customer'), const Scaffold(body: RequestList()));

  Future<void> choose(WidgetTester tester, String chip, String option) async {
    await tester.tap(find.widgetWithText(InputChip, chip));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, option));
    await settleRequests(tester);
  }

  List<String> shownDevices(WidgetTester tester) => [
        for (final card
            in tester.widgetList<RequestCard>(find.byType(RequestCard)))
          card.request.device,
      ];

  testWidgets('the status chip shows its value and clears on its own',
      (tester) async {
    await http.runWithClient(() async {
      await pumpList(tester);
      expect(shownDevices(tester), hasLength(2));

      await choose(tester, 'Status', 'Selesai');
      expect(shownDevices(tester), ['AC dapur']);
      expect(find.widgetWithText(InputChip, 'Selesai'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Status'), findsNothing);
      expect(find.text('Hapus filter'), findsNothing,
          reason: 'satu saringan cukup dihapus lewat tanda silangnya');

      await tester.tap(find.byTooltip('Hapus filter status'));
      await tester.pumpAndSettle();
      expect(shownDevices(tester), hasLength(2));
      expect(find.widgetWithText(InputChip, 'Status'), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('closing the sheet without choosing changes nothing',
      (tester) async {
    await http.runWithClient(() async {
      await pumpList(tester);
      await choose(tester, 'Status', 'Selesai');

      await tester.tap(find.widgetWithText(InputChip, 'Selesai'));
      await tester.pumpAndSettle();
      // Ketuk di luar lembar.
      await tester.tapAt(const Offset(200, 20));
      await tester.pumpAndSettle();

      expect(shownDevices(tester), ['AC dapur']);
    }, () => server.client);
  });

  testWidgets('the empty result names the filters in use', (tester) async {
    await http.runWithClient(() async {
      await pumpList(tester);
      await choose(tester, 'Layanan', 'Servis Kulkas');
      await choose(tester, 'Status', 'Dibatalkan');

      expect(find.text('Tidak ada yang cocok'), findsOneWidget);
      expect(find.text('Tidak ada pesanan Servis Kulkas berstatus dibatalkan.'),
          findsOneWidget);

      await tester.tap(find.text('Hapus filter'));
      await settleRequests(tester);
      expect(shownDevices(tester), hasLength(2));
    }, () => server.client);
  });

  testWidgets('a late answer does not bring back a cleared filter',
      (tester) async {
    final slowAnswer = Completer<void>();
    await http.runWithClient(() async {
      await pumpList(tester);
      server.beforeReply = (url) => url.queryParameters['category_id'] == '2'
          ? slowAnswer.future
          : Future.value();
      await choose(tester, 'Layanan', 'Servis Kulkas');
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Tidak ada yang cocok'), findsNothing,
          reason: 'hasilnya belum pasti kosong');

      await tester.tap(find.byTooltip('Hapus filter layanan'));
      await settleRequests(tester);
      expect(shownDevices(tester), hasLength(2));

      server.requests.clear();
      slowAnswer.complete();
      await settleRequests(tester);
      expect(shownDevices(tester), hasLength(2));
    }, () => server.client);
  });

  testWidgets('a failed search keeps filtering what is on the phone',
      (tester) async {
    await http.runWithClient(() async {
      await pumpList(tester);
      server.offline = true;
      await choose(tester, 'Layanan', 'Servis AC');

      expect(find.byType(SnackBar), findsOneWidget);
      expect(shownDevices(tester), hasLength(2));
      expect(find.byType(LinearProgressIndicator), findsNothing);
    }, () => server.client);
  });

  test('date ranges are written as short as possible', () {
    final now = DateTime(2026, 12, 13);
    String range(DateTime start, DateTime end) =>
        formatDateRange(DateTimeRange(start: start, end: end), now: now);

    expect(range(DateTime(2026, 12, 14), DateTime(2026, 12, 14)), '14 Des');
    expect(range(DateTime(2026, 12), DateTime(2026, 12, 14)), '1–14 Des');
    expect(
        range(DateTime(2026, 11, 28), DateTime(2026, 12, 3)), '28 Nov – 3 Des');
    expect(range(DateTime(2025, 12), DateTime(2025, 12, 14)), '1–14 Des 2025');
    expect(range(DateTime(2025, 12, 30), DateTime(2026, 1, 2)),
        '30 Des 2025 – 2 Jan 2026');
  });
}
