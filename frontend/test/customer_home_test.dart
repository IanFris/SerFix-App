import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/home/customer_home.dart';
import 'package:serfix/screens/serfix/home/home_order_card.dart';
import 'package:serfix/screens/serfix/main_tab.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';

import 'support/fake_serfix_server.dart';

Map<String, dynamic> _order(int id, String status,
        {String? approvedAt,
        String payment = 'unpaid',
        String at = '2026-12-14T09:00:00'}) =>
    {
      'id': id,
      'customer_id': 7,
      'customer_name': 'Budi Santoso',
      'category_id': 1,
      'service_name': 'Servis AC',
      'device_name': 'AC Kamar',
      'issue_description': 'Tidak dingin',
      'service_address': 'Jl. Darmo 12',
      'requested_at': at,
      'status': status,
      'estimate_amount': '350000',
      'technician_id': 9,
      'technician_name': 'Pak Joko',
      'payment_status': payment,
      if (approvedAt != null) 'estimate_approved_at': approvedAt,
    };

void main() {
  final user =
      User(id: 7, name: 'Budi Santoso', email: 'b@contoh.id', token: 'a' * 64);
  late FakeSerfixServer server;
  late SerfixProvider provider;
  final navigated = <MainTab>[];

  setUp(() {
    navigated.clear();
    server = FakeSerfixServer()
      ..categories.add({
        'id': 1,
        'name': 'Servis AC',
        'base_fee': '150000',
        'default_duration_minutes': 90,
        'warranty_months': 3,
      });
  });

  Future<void> pumpHome(WidgetTester tester) async {
    usePhoneView(tester);
    seedSession(user);
    provider = SerfixProvider(pollInterval: const Duration(hours: 1));
    addTearDown(provider.dispose);
    await tester.runAsync(() async {
      await provider.load(user);
      provider.stopRealtime();
    });
    await tester.pumpWidget(ChangeNotifierProvider<SerfixProvider>.value(
      value: provider,
      child: MaterialApp(
        home: Scaffold(
          body: CustomerHome(user: user, onNavigate: navigated.add),
        ),
      ),
    ));
    await tester.pump();
  }

  testWidgets('new customer sees services with prices, no marketing hero',
      (tester) async {
    await http.runWithClient(() async {
      await pumpHome(tester);

      expect(find.textContaining(', Budi'), findsOneWidget,
          reason: 'menyapa dengan nama depan');
      expect(find.text('Ada yang perlu dibetulkan di rumah hari ini?'),
          findsOneWidget);
      expect(find.byType(HomeOrderCard), findsNothing);
      expect(
          find.text(
              'Mulai Rp\u00A0150.000 · ± 1 jam 30 menit · garansi\u00A03\u00A0bln'),
          findsOneWidget);

      await tester.tap(find.text('Servis AC'));
      await settleRequests(tester);
      expect(find.text('Pesan servis'), findsOneWidget,
          reason: 'form pemesanan terbuka');
    }, () => server.client);
  });

  testWidgets('estimate waiting for approval comes first and can be approved',
      (tester) async {
    server.requests.addAll([
      _order(1, 'requested', at: '2026-12-13T08:00:00'),
      _order(2, 'assigned', at: '2026-12-20T10:00:00'),
    ]);
    await http.runWithClient(() async {
      await pumpHome(tester);

      expect(find.text('Ada biaya yang perlu Anda setujui.'), findsOneWidget);
      final card = tester.widget<HomeOrderCard>(find.byType(HomeOrderCard));
      expect(card.request.id, 2, reason: 'perlu tindakan > jadwal terdekat');
      expect(find.text('Perlu persetujuan biaya'), findsOneWidget);
      expect(find.text('1 pesanan lain sedang berjalan'), findsOneWidget);

      await tester.tap(find.text('Setujui ${formatRupiah(350000)}'));
      await settleRequests(tester);

      expect(server.postsTo('/service_requests/index.php').single,
          {'action': 'approve_estimate', 'request_id': 2});
      expect(find.text('Setujui ${formatRupiah(350000)}'), findsNothing);
      expect(find.text('2 pesanan sedang berjalan.'), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('history links to the orders tab', (tester) async {
    server.requests.add(_order(3, 'completed',
        approvedAt: '2026-12-01 10:00:00', payment: 'paid'));
    await http.runWithClient(() async {
      await pumpHome(tester);

      expect(find.byType(HomeOrderCard), findsNothing,
          reason: 'selesai & lunas bukan urusan mendesak');
      await tester.scrollUntilVisible(find.text('Riwayat servis'), 200);
      await tester.tap(find.text('Lihat semua'));
      expect(navigated, [MainTab.orders]);
    }, () => server.client);
  });

  group('mostUrgentRequest', () {
    SerfixRequest parse(Map<String, dynamic> json) =>
        SerfixRequest.fromJson(json);

    test('unpaid completed work outranks a scheduled visit', () {
      final urgent = mostUrgentRequest([
        parse(_order(1, 'assigned', approvedAt: '2026-12-01 10:00:00')),
        parse(_order(2, 'completed', approvedAt: '2026-12-01 10:00:00')),
      ]);
      expect(urgent?.id, 2);
    });

    test('paid and cancelled orders are not urgent', () {
      expect(
          mostUrgentRequest([
            parse(_order(1, 'cancelled')),
            parse(_order(2, 'completed',
                approvedAt: '2026-12-01 10:00:00', payment: 'paid')),
          ]),
          isNull);
    });
  });

  test('friendlySchedule uses today/tomorrow, then the date', () {
    final now = DateTime(2026, 12, 13, 8);
    expect(friendlySchedule(DateTime(2026, 12, 13, 9), now: now),
        'Hari ini, 09.00');
    expect(friendlySchedule(DateTime(2026, 12, 14, 14, 30), now: now),
        'Besok, 14.30');
    expect(friendlySchedule(DateTime(2026, 12, 12, 9), now: now),
        'Kemarin, 09.00');
    expect(friendlySchedule(DateTime(2026, 12, 17, 9), now: now),
        'Kamis, 17 Des, 09.00');
    expect(friendlySchedule(DateTime(2027, 1, 4, 9), now: now),
        'Senin, 4 Jan 2027, 09.00',
        reason: 'tahun hanya disebut bila bukan tahun ini');
  });

  test('timeGreeting follows the clock', () {
    expect(timeGreeting(DateTime(2026, 1, 1, 7)), 'Selamat pagi');
    expect(timeGreeting(DateTime(2026, 1, 1, 13)), 'Selamat siang');
    expect(timeGreeting(DateTime(2026, 1, 1, 16)), 'Selamat sore');
    expect(timeGreeting(DateTime(2026, 1, 1, 20)), 'Selamat malam');
  });
}
