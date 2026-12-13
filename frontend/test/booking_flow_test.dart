import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/requests/request_actions.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';

import 'support/fake_serfix_server.dart';

/// Alur pemesanan dari form bertahap: pilih layanan, area, jadwal, isi
/// kendala dan alamat, lalu kirim.
void main() {
  final user = User(id: 7, name: 'Rina', email: 'r@contoh.id', token: 'a' * 64);
  late FakeSerfixServer server;
  late SerfixProvider provider;

  setUp(() {
    server = FakeSerfixServer()
      ..categories.addAll([
        {
          'id': 1,
          'name': 'Servis AC',
          'base_fee': '150000',
          'default_duration_minutes': 90,
        },
        {
          'id': 2,
          'name': 'Servis Kulkas',
          'base_fee': '200000',
          'default_duration_minutes': 120,
        },
      ])
      ..areas.add({
        'id': 3,
        'name': 'Surabaya',
        'opening_time': '08:00:00',
        'closing_time': '17:00:00',
        'operating_days': '',
      })
      ..availability.addAll({'09:00': 2, '10:00': 0});
  });

  Future<void> pumpBookingSheet(WidgetTester tester) async {
    usePhoneView(tester);
    seedSession(user);
    provider = SerfixProvider(pollInterval: const Duration(hours: 1));
    addTearDown(provider.dispose);
    await tester.runAsync(() async {
      await provider.load(user);
      provider.stopRealtime();
    });
    expect(provider.categories, hasLength(2));

    await tester.pumpWidget(ChangeNotifierProvider<SerfixProvider>.value(
      value: provider,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showRequestForm(context),
                child: const Text('Buka form'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Buka form'));
    await settleRequests(tester);
    expect(find.text('Pesan servis'), findsOneWidget);
  }

  /// Gulir daftar vertikal form sampai [finder] terlihat.
  ///
  /// Posisi digeser langsung (bukan drag) karena gestur di tengah layar bisa
  /// tertangkap scroll internal TextField multi-baris.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    // Daftar utama form: vertikal, bukan daftar tanggal horizontal dan
    // bukan scroll internal TextField (restorationId 'editable').
    final position = tester
        .state<ScrollableState>(find.byWidgetPredicate((widget) =>
            widget is Scrollable &&
            widget.axisDirection == AxisDirection.down &&
            widget.restorationId == null))
        .position;
    position.jumpTo(0);
    await tester.pump();
    while (finder.evaluate().isEmpty &&
        position.pixels < position.maxScrollExtent) {
      position
          .jumpTo((position.pixels + 200).clamp(0, position.maxScrollExtent));
      await tester.pump();
    }
    await tester.ensureVisible(finder.first);
    await tester.pump();
  }

  testWidgets('submitting an empty form flags every missing step',
      (tester) async {
    await http.runWithClient(() async {
      await pumpBookingSheet(tester);

      await tester.tap(find.text('Kirim pesanan'));
      await tester.pump();

      expect(
          find.text(
              'Masih ada yang belum diisi. Cek bagian yang bertanda merah.'),
          findsOneWidget);
      expect(find.text('Jadwal belum dipilih'), findsOneWidget);
      await scrollTo(tester, find.text('Pilih jam kedatangan teknisi.'));
      await scrollTo(tester, find.text('Perangkat belum diisi'));
      expect(find.text('Keluhan belum diisi'), findsOneWidget);
      await scrollTo(tester, find.text('Area belum dipilih'));
      expect(server.postsTo('/service_requests/index.php'), isEmpty);
    }, () => server.client);
  });

  testWidgets('fields below the fold are validated too', (tester) async {
    await http.runWithClient(() async {
      await pumpBookingSheet(tester);

      // Jadwal dan kendala diisi; alamat dan area di bawah layar dilewati.
      await tester.tap(find.widgetWithText(ChoiceChip, '09.00'));
      await scrollTo(tester, find.widgetWithText(TextFormField, 'Perangkat'));
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Perangkat'), 'Kulkas Sharp');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Keluhan'), 'Tidak dingin');
      await scrollTo(tester, find.text('Pilih layanan'));
      await tester.tap(find.text('Kirim pesanan'));
      await settleRequests(tester);

      expect(server.postsTo('/service_requests/index.php'), isEmpty);
      expect(
          find.text(
              'Masih ada yang belum diisi. Cek bagian yang bertanda merah.'),
          findsOneWidget);
      await scrollTo(tester, find.text('Alamat lengkap belum diisi'));
      await scrollTo(tester, find.text('Area belum dipilih'));
    }, () => server.client);
  });

  testWidgets('a saved address outside the served areas needs a new choice',
      (tester) async {
    server.replies['/enhancements/index.php?action=addresses'] = [
      {
        'id': 1,
        'label': 'Rumah',
        'address': 'Jl. Veteran 5',
        'area': 'Gresik',
        'is_default': 1,
      },
    ];
    await http.runWithClient(() async {
      await pumpBookingSheet(tester);
      await scrollTo(
          tester, find.widgetWithText(TextFormField, 'Alamat lengkap'));
      expect(find.text('Jl. Veteran 5'), findsOneWidget,
          reason: 'alamat utama terisi sendiri');

      await tester.tap(find.text('Kirim pesanan'));
      await settleRequests(tester);
      await scrollTo(tester, find.text('Area belum dipilih'));
      expect(server.postsTo('/service_requests/index.php'), isEmpty);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Surabaya'));
      await settleRequests(tester);
      expect(find.text('Area belum dipilih'), findsNothing);
    }, () => server.client);
  });

  testWidgets('a fully booked day says so', (tester) async {
    server.availability.updateAll((_, __) => 0);
    await http.runWithClient(() async {
      await pumpBookingSheet(tester);
      await scrollTo(tester, find.widgetWithText(ChoiceChip, 'Surabaya'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Surabaya'));
      await settleRequests(tester);

      await scrollTo(tester, find.text('Pilih jadwal'));
      expect(
          find.text('Teknisi di Surabaya sudah penuh pada tanggal ini. Pilih '
              'tanggal lain.'),
          findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '09.00'), findsNothing);
    }, () => server.client);
  });

  testWidgets('sending scrolls to the first part that is still empty',
      (tester) async {
    await http.runWithClient(() async {
      await pumpBookingSheet(tester);
      await scrollTo(tester, find.widgetWithText(ChoiceChip, 'Surabaya'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Surabaya'));
      await settleRequests(tester);
      expect(find.text('Pilih jadwal').hitTestable(), findsNothing,
          reason: 'jadwalnya sedang di luar layar');

      await tester.tap(find.text('Kirim pesanan'));
      await settleRequests(tester);

      expect(find.text('Pilih jadwal').hitTestable(), findsOneWidget);
      expect(find.text('Pilih jam kedatangan teknisi.').hitTestable(),
          findsOneWidget);
    }, () => server.client);
  });

  testWidgets('customer books a service through all steps', (tester) async {
    await http.runWithClient(() async {
      await pumpBookingSheet(tester);

      // 1. Layanan: harga di ringkasan mengikuti pilihan.
      await tester.tap(find.text('Servis Kulkas'));
      await tester.pump();
      expect(find.text(formatRupiah(200000)), findsWidgets);

      // 4. Area dipilih lebih dulu agar slot menampilkan ketersediaan.
      await scrollTo(tester, find.widgetWithText(ChoiceChip, 'Surabaya'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Surabaya'));
      await settleRequests(tester);
      expect(server.availabilityQueries.last['area'], 'Surabaya');
      expect(server.availabilityQueries.last['category_id'], '2');

      // 2. Jadwal: slot penuh tidak bisa dipilih.
      await scrollTo(tester, find.widgetWithText(ChoiceChip, '09.00'));
      expect(find.text('2 teknisi'), findsOneWidget);
      final fullSlot =
          tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '10.00'));
      expect(fullSlot.onSelected, isNull);
      await tester.tap(find.widgetWithText(ChoiceChip, '09.00'));
      await tester.pump();
      expect(find.text('Jadwal belum dipilih'), findsNothing);

      // 3. Kendala dan alamat.
      await scrollTo(tester, find.widgetWithText(TextFormField, 'Perangkat'));
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Perangkat'), 'Kulkas Sharp');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Keluhan'), 'Tidak dingin');
      await scrollTo(
          tester, find.widgetWithText(TextFormField, 'Alamat lengkap'));
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Alamat lengkap'), 'Jl. Darmo 12');

      await tester.tap(find.text('Kirim pesanan'));
      await settleRequests(tester, frames: 20);

      final body = server.postsTo('/service_requests/index.php').single;
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(body['action'], 'create');
      expect(body['category_id'], 2);
      expect(body['device_name'], 'Kulkas Sharp');
      expect(body['issue_description'], 'Tidak dingin');
      expect(body['service_address'], 'Jl. Darmo 12');
      expect(body['service_area'], 'Surabaya');
      expect(DateTime.parse(body['requested_at'] as String),
          DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9));
      expect(body.containsKey('voucher_code'), isFalse);

      // Sheet tertutup, konfirmasi muncul, dan daftar pesanan diperbarui.
      expect(find.text('Pesan servis'), findsNothing);
      expect(find.textContaining('Pesanan terkirim'), findsOneWidget);
      expect(provider.requests.map((r) => r.device), contains('Kulkas Sharp'));
    }, () => server.client);
  });
}
