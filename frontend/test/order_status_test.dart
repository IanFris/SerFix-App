import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/models/serfix_models.dart';
import 'package:serfix/widgets/order_status.dart';

SerfixRequest _request({
  String status = 'requested',
  bool approved = false,
  String? tracking,
  int? eta,
  String payment = 'unpaid',
}) =>
    SerfixRequest.fromJson({
      'id': 7,
      'customer_id': 1,
      'customer_name': 'Rina',
      'category_id': 1,
      'service_name': 'Servis AC',
      'device_name': 'AC 1 PK',
      'issue_description': 'Tidak dingin',
      'service_address': 'Jl. Uji',
      'service_area': 'Surabaya',
      'requested_at': '2026-12-05T09:00:00',
      'status': status,
      'estimate_amount': 150000,
      'payment_status': payment,
      'technician_name': status == 'requested' ? null : 'Budi',
      'technician_id': status == 'requested' ? null : 2,
      'estimate_approved_at': approved ? '2026-12-04 10:00:00' : null,
      'tracking_status': tracking,
      'tracking_eta_minutes': eta,
    });

double _luminance(Color color) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('one status vocabulary (FR-05)', () {
    test('main flow follows the PRD order', () {
      final flow = [
        _request(),
        _request(status: 'assigned', approved: true),
        _request(status: 'assigned', approved: true, tracking: 'heading'),
        _request(status: 'in_progress', approved: true),
        _request(status: 'completed', approved: true),
      ].map((r) => orderStatusOf(r).label).toList();
      expect(flow, [
        'Menunggu konfirmasi',
        'Teknisi ditugaskan',
        'Dalam perjalanan',
        'Sedang dikerjakan',
        'Selesai',
      ]);
      expect(flow, orderTimelineSteps.map((s) => s.label).toList());
    });

    test('an unapproved estimate asks the customer to act', () {
      final customer = orderStatusOf(_request(status: 'assigned'));
      expect(customer.label, 'Perlu persetujuan biaya');
      expect(customer.needsAction, isTrue);

      final technician = orderStatusOf(_request(status: 'assigned'),
          viewer: SerfixRole.technician);
      expect(technician.label, 'Perlu persetujuan biaya');
      expect(technician.needsAction, isFalse);
      expect(
          technician.description,
          'Pelanggan belum menyetujui biayanya. Tunggu dulu sebelum mulai '
          'bekerja.');
      expect(
          orderStatusOf(_request(status: 'assigned'), viewer: SerfixRole.admin)
              .description,
          'Pelanggan belum menyetujui biayanya.');
    });

    test('descriptions address the reader, not someone else', () {
      String describe(SerfixRole viewer, SerfixRequest request) =>
          orderStatusOf(request, viewer: viewer).description;

      final onTheWay =
          _request(status: 'assigned', approved: true, tracking: 'heading');
      expect(describe(SerfixRole.customer, onTheWay),
          'Budi sedang menuju alamat Anda.');
      expect(describe(SerfixRole.technician, onTheWay),
          'Anda sedang menuju alamat pelanggan.');
      expect(describe(SerfixRole.admin, onTheWay),
          'Budi sedang menuju alamat pelanggan.');

      // Admin dan manajer memeriksa pembayaran; teknisi hanya menunggu.
      final paying = _request(status: 'completed', payment: 'pending');
      for (final viewer in [SerfixRole.admin, SerfixRole.manager]) {
        expect(describe(viewer, paying), contains('Cek pembayarannya'));
        expect(orderStatusOf(paying, viewer: viewer).needsAction, isTrue);
      }
      expect(describe(SerfixRole.technician, paying),
          contains('sedang dicek admin'));
      expect(describe(SerfixRole.customer, paying),
          contains('Pembayaran Anda sedang dicek admin'));

      // Hanya admin yang bisa menugaskan teknisi.
      expect(describe(SerfixRole.admin, _request()), contains('Pilih yang'));
      expect(describe(SerfixRole.manager, _request()),
          'Belum ada teknisi. Admin yang akan menugaskannya.');
    });

    test('estimate change during work stays at the working step', () {
      final status = orderStatusOf(_request(status: 'waiting_approval'));
      expect(status.step, 3);
      expect(status.description, contains('melanjutkan'));
    });

    test('ETA is shown only while the technician is on the way', () {
      expect(
          orderStatusOf(_request(
                  status: 'assigned',
                  approved: true,
                  tracking: 'heading',
                  eta: 15))
              .description,
          contains('15 menit'));
      expect(
          orderStatusOf(_request(
                  status: 'assigned', approved: true, tracking: 'arrived'))
              .description,
          contains('sudah sampai di alamat Anda'));
    });

    test('completed orders explain the payment step', () {
      expect(orderStatusOf(_request(status: 'completed')).needsAction, isTrue);
      expect(
          orderStatusOf(_request(status: 'completed', payment: 'paid'))
              .description,
          contains('sudah lunas'));
    });

    test('every filter option matches the badge label it filters', () {
      final samples = [
        _request(),
        _request(status: 'assigned'),
        _request(status: 'assigned', approved: true),
        _request(status: 'assigned', approved: true, tracking: 'heading'),
        _request(status: 'in_progress', approved: true),
        _request(status: 'completed'),
        _request(status: 'cancelled'),
      ];
      for (final request in samples) {
        final key = orderStatusFilterKey(request);
        expect(orderStatusFilters[key], orderStatusOf(request).label,
            reason: 'filter "$key"');
      }
      expect(samples.map(orderStatusFilterKey).toSet(),
          orderStatusFilters.keys.toSet());
    });
  });

  group('accessibility (FR-07)', () {
    test('status text meets 4.5:1 on its badge tint in both themes', () {
      const surfaces = {
        Brightness.light: Color(0xFFFFFFFF),
        Brightness.dark: Color(0xFF152A31),
      };
      for (final entry in surfaces.entries) {
        for (final tone in OrderTone.values) {
          final color = orderToneColor(tone, entry.key);
          final tint =
              Color.alphaBlend(color.withValues(alpha: 0.10), entry.value);
          expect(_contrast(color, tint), greaterThanOrEqualTo(4.5),
              reason: '$tone on ${entry.key}');
        }
      }
    });

    testWidgets('badge announces status as text, not only colour',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: OrderStatusBadge(
              status: orderStatusOf(_request(status: 'assigned'))),
        ),
      ));
      expect(find.bySemanticsLabel('Status: Perlu persetujuan biaya'),
          findsOneWidget);
      expect(find.byIcon(Icons.request_quote_outlined), findsOneWidget);
    });

    testWidgets('timeline lays out at 200% text scale without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 900 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
              size: Size(360, 900), textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: OrderTimeline(
                status: orderStatusOf(_request(
                    status: 'assigned',
                    approved: true,
                    tracking: 'heading',
                    eta: 20)),
              ),
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      expect(
          find.bySemanticsLabel(
              RegExp(r'^Langkah 3 dari 5: Dalam perjalanan, saat ini')),
          findsOneWidget);
    });
  });
}
