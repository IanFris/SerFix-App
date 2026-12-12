import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/models/serfix_models.dart';

void main() {
  group('SerfixNotification', () {
    test('parses numbers sent as strings and keeps unread state', () {
      final n = SerfixNotification.fromJson({
        'id': '12',
        'service_request_id': '7',
        'type': 'payment',
        'title': 'Pembayaran diterima',
        'message': 'Terima kasih',
        'is_read': '0',
        'created_at': '2026-03-01 10:00:00',
      });
      expect(n.id, 12);
      expect(n.requestId, 7);
      expect(n.isRead, isFalse);
      expect(n.createdAt, DateTime(2026, 3, 1, 10));
      expect(n.copyWith(isRead: true).isRead, isTrue);
    });

    test('a missing is_read counts as read', () {
      expect(SerfixNotification.fromJson({'id': 1}).isRead, isTrue);
    });

    test('survives a cache round trip', () {
      final original = SerfixNotification.fromJson({
        'id': 3,
        'type': 'message',
        'title': 'Pesan baru',
        'is_read': 0,
      });
      final restored = SerfixNotification.fromJson(original.toJson());
      expect(restored.id, 3);
      expect(restored.type, 'message');
      expect(restored.title, 'Pesan baru');
      expect(restored.isRead, isFalse);
    });

    test('push data without an id falls back to 0 and general', () {
      final n = SerfixNotification.fromPushData({'service_request_id': ''});
      expect(n.id, 0);
      expect(n.type, 'general');
      expect(n.requestId, isNull);
      expect(n.isRead, isFalse);
    });
  });

  group('Warranty', () {
    Warranty warranty(String status, String endsAt) =>
        Warranty.fromJson({'id': '4', 'status': status, 'ends_at': endsAt});

    test('is active through its last day', () {
      final today = DateTime(2026, 5, 10, 18);
      expect(warranty('active', '2026-05-10').isActiveOn(today), isTrue);
      expect(warranty('active', '2026-05-09').isActiveOn(today), isFalse);
      expect(warranty('expired', '2026-06-01').isActiveOn(today), isFalse);
    });
  });

  group('StaffMember', () {
    test('parses skills and treats a missing availability as available', () {
      final admin = StaffMember.fromJson({'id': 1, 'name': 'Admin'});
      expect(admin.isAvailable, isTrue);
      expect(admin.skillIds, isEmpty);

      final tech = StaffMember.fromJson({
        'id': '2',
        'name': 'Budi',
        'role': 'technician',
        'is_available': '0',
        'skill_ids': '3, 5,x',
      });
      expect(tech.isTechnician, isTrue);
      expect(tech.isAvailable, isFalse);
      expect(tech.skillIds, [3, 5]);
    });
  });

  group('DashboardSummary', () {
    test('parses string counts and survives a cache round trip', () {
      final summary = DashboardSummary.fromJson({
        'requested': '4',
        'in_progress': 2,
        'pending_warranty_claims': '1',
        'average_rating': '4.5',
      });
      expect(summary.requested, 4);
      expect(summary.inProgress, 2);
      expect(summary.pendingWarrantyClaims, 1);
      expect(summary.averageRating, 4.5);

      final restored = DashboardSummary.fromJson(summary.toJson());
      expect(restored.requested, 4);
      expect(restored.averageRating, 4.5);
    });
  });

  group('CustomerAsset', () {
    test('label joins filled fields and dates round trip', () {
      final asset = CustomerAsset.fromJson({
        'id': '9',
        'name': 'AC Kamar',
        'brand': '',
        'model': 'X200',
        'next_service_at': '2026-07-01',
      });
      expect(asset.label, 'AC Kamar X200');
      expect(asset.toJson()['next_service_at'], '2026-07-01');
    });
  });

  group('SerfixRequest parts', () {
    test('typed parts survive the offline cache', () {
      final request = SerfixRequest.fromJson({
        'id': 1,
        'status': 'in_progress',
        'parts': [
          {
            'id': '5',
            'name': 'Kapasitor',
            'quantity': '2',
            'unit_price': '45000'
          },
        ],
      });
      expect(request.parts.single.id, 5);
      expect(request.parts.single.quantity, 2);
      expect(request.parts.single.unitPrice, 45000);

      final restored = SerfixRequest.fromJson(request.toJson());
      expect(restored.parts.single.name, 'Kapasitor');
      expect(restored.parts.single.quantity, 2);
    });
  });

  group('request details', () {
    test('chat messages keep the sender id even when sent as a string', () {
      final message = ChatMessage.fromJson({
        'id': '8',
        'sender_id': '3',
        'sender_name': 'Budi',
        'message': 'Saya menuju lokasi',
        'created_at': '2026-04-02 09:15:00',
      });
      expect(message.id, 8);
      expect(message.senderId, 3);
      expect(message.createdAt, DateTime(2026, 4, 2, 9, 15));
    });

    test('tracking without a position is not mappable', () {
      final idle = RequestTracking.fromJson({
        'status': 'not_started',
        'latitude': null,
        'longitude': null,
        'eta_minutes': null,
        'note': 'Teknisi belum memulai perjalanan.',
      });
      expect(idle.hasPosition, isFalse);
      expect(idle.isHeading, isFalse);

      final heading = RequestTracking.fromJson({
        'status': 'heading',
        'latitude': '-7.2575',
        'longitude': '112.7521',
        'eta_minutes': '15',
      });
      expect(heading.hasPosition, isTrue);
      expect(heading.latitude, closeTo(-7.2575, 1e-9));
      expect(heading.etaMinutes, 15);
    });

    test('attachments detect images by extension', () {
      final photo = RequestAttachment.fromJson(
          {'id': 1, 'kind': 'damage', 'file_path': 'uploads/a/foto.JPG'});
      final signature = RequestAttachment.fromJson(
          {'id': 2, 'kind': 'signature', 'file_path': 'uploads/a/ttd.pdf'});
      expect(photo.isImage, isTrue);
      expect(signature.isImage, isFalse);
      expect(signature.isSignature, isTrue);
    });

    test('reschedule keeps the raw time when it cannot be parsed', () {
      final proposal = RescheduleProposal.fromJson({
        'id': '4',
        'proposed_by': '9',
        'proposed_at': 'besok pagi',
        'status': 'pending',
      });
      expect(proposal.proposedAt, isNull);
      expect(proposal.rawProposedAt, 'besok pagi');
      expect(proposal.isPending, isTrue);
      expect(proposal.proposerName, isNull);
    });

    test('invoice lines compute their totals', () {
      final invoice = Invoice.fromJson({
        'id': '5',
        'customer_name': 'Sari',
        'final_amount': '250000.00',
        'parts': [
          {'name': 'Freon', 'quantity': '2', 'unit_price': '45000.00'},
        ],
      });
      expect(invoice.finalAmount, 250000);
      expect(invoice.lines.single.total, 90000);
    });
  });

  group('areas and scheduling', () {
    test('service area parses hours and fees', () {
      final area = ServiceArea.fromJson({
        'id': '2',
        'name': 'Surabaya Timur',
        'radius_km': '15',
        'travel_fee': '20000.00',
        'opening_time': '09:00:00',
        'closing_time': '18:00:00',
        'operating_days': 'Senin,Selasa',
        'is_active': '1',
      });
      expect(area.radiusKm, 15);
      expect(area.travelFee, 20000);
      expect(area.openingTime, '09:00:00');
      expect(area.isActive, isTrue);
    });

    test('slot availability tolerates string counts', () {
      final slot =
          SlotAvailability.fromJson({'time': '10:00', 'available': '3'});
      expect(slot.time, '10:00');
      expect(slot.available, 3);
    });
  });

  group('TechnicianProfile', () {
    test('splits skills and keeps a missing rating as null', () {
      final profile = TechnicianProfile.fromJson({
        'id': 7,
        'name': ' Andi ',
        'skills': 'AC, Kulkas, ',
        'completed_jobs': 12,
        'review_count': 0,
        'rating_average': null,
        'recent_reviews': [
          {'rating': 9, 'review': ' Mantap ', 'customer_first_name': 'Rina'},
        ],
      });
      expect(profile.name, 'Andi');
      expect(profile.skills, ['AC', 'Kulkas']);
      expect(profile.ratingAverage, isNull);
      expect(profile.recentReviews.single.rating, 5, reason: 'dibatasi 0-5');
      expect(profile.recentReviews.single.review, 'Mantap');
    });
  });

  group('inventory and asset history', () {
    test('stock transactions and asset records parse costs', () {
      final tx = StockTransaction.fromJson({
        'id': '1',
        'part_id': '4',
        'part_name': 'Kapasitor',
        'type': 'in',
        'quantity': '10',
        'unit_cost': '30000.00',
        'created_at': '2026-02-01 08:00:00',
      });
      expect(tx.quantity, 10);
      expect(tx.unitCost, 30000);
      expect(tx.actorName, isNull);

      final record = AssetServiceRecord.fromJson({
        'id': 3,
        'performed_at': '2026-01-15 13:00:00',
        'description': 'Cuci AC',
        'cost': '75000.00',
      });
      expect(record.performedAt, DateTime(2026, 1, 15, 13));
      expect(record.cost, 75000);
    });
  });

  group('customer features', () {
    test('profile reads 2FA from 0/1 and addresses from strings', () {
      final profile = UserProfile.fromJson(
          {'id': '1', 'name': 'Sari', 'two_factor_enabled': '1'});
      expect(profile.twoFactorEnabled, isTrue);
      expect(profile.emergencyPhone, '');

      final address = CustomerAddress.fromJson({
        'id': '6',
        'label': 'Rumah',
        'address': 'Jl. Mawar 1',
        'latitude': '-7.25',
        'longitude': null,
        'is_default': '1',
      });
      expect(address.isDefault, isTrue);
      expect(address.latitude, -7.25);
      expect(address.longitude, isNull);
    });

    test('vouchers keep an unlimited usage limit as null', () {
      final voucher = Voucher.fromJson({
        'id': 2,
        'code': 'HEMAT10',
        'discount_type': 'percent',
        'discount_value': '10.00',
        'minimum_amount': '100000.00',
        'usage_limit': null,
        'used_count': '3',
      });
      expect(voucher.isPercent, isTrue);
      expect(voucher.discountValue, 10);
      expect(voucher.usageLimit, isNull);
      expect(voucher.usedCount, 3);

      final validation = VoucherValidation.fromJson({
        'code': 'HEMAT10',
        'discount_amount': 15000,
        'final_estimate': 135000
      });
      expect(validation.discountAmount, 15000);
    });

    test('loyalty and referral parse nested lists', () {
      final loyalty = LoyaltySummary.fromJson({
        'points': '250',
        'lifetime_points': '400',
        'transactions': [
          {'id': 1, 'points': '-100', 'reason': 'Tukar voucher'},
        ],
      });
      expect(loyalty.points, 250);
      expect(loyalty.transactions.single.points, -100);

      final referral = ReferralInfo.fromJson({
        'code': 'SF-ABCD1234',
        'reward_points': '100',
        'usages': [
          {'status': 'rewarded', 'new_customer_name': 'Budi'},
        ],
      });
      expect(referral.code, 'SF-ABCD1234');
      expect(referral.usages.single.newCustomerName, 'Budi');
    });

    test('subscriptions parse price and next date', () {
      final sub = MaintenanceSubscription.fromJson({
        'id': '3',
        'name': 'Cuci AC Berkala',
        'plan_type': 'quarterly',
        'price': '135000.00',
        'next_service_at': '2026-09-01',
        'asset_name': null,
      });
      expect(sub.price, 135000);
      expect(sub.nextServiceAt, DateTime(2026, 9, 1));
      expect(sub.assetName, isNull);
      expect(sub.status, 'active');
    });

    test('gateway transaction falls back to the reference without a URL', () {
      final tx = GatewayTransaction.fromJson({
        'payment_id': 11,
        'gateway_reference': 'SFX-11',
        'amount': 250000.0,
        'checkout_url': '',
      });
      expect(tx.reference, 'SFX-11');
      expect(tx.checkoutUrl, isEmpty);
      expect(tx.amount, 250000);
    });
  });

  group('staff operations', () {
    test('cancellations and refunds expose pending state', () {
      final cancel = CancellationRequest.fromJson({
        'id': '1',
        'service_request_id': '20',
        'refund_amount': '50000.00',
        'status': 'pending',
      });
      expect(cancel.requestId, 20);
      expect(cancel.isPending, isTrue);

      final refund = Refund.fromJson({
        'id': 2,
        'amount': '50000.00',
        'status': 'processed',
        'service_request_id': null,
        'customer_name': null,
      });
      expect(refund.isPending, isFalse);
      expect(refund.requestId, isNull);
      expect(refund.customerName, isNull);
    });

    test('attendance without checkout is an open session', () {
      final open = AttendanceRecord.fromJson({
        'id': 1,
        'technician_id': '5',
        'name': 'Andi',
        'checkin_at': '2026-03-03 08:01:00',
        'checkout_at': null,
      });
      expect(open.isOpen, isTrue);
      expect(open.technicianId, 5);
      expect(open.checkinAt, DateTime(2026, 3, 3, 8, 1));
    });

    test('shifts and routes parse server formats', () {
      final shift = ShiftAssignment.fromJson({
        'id': 1,
        'technician_id': '5',
        'name': 'Pagi',
        'work_date': '2026-03-04',
        'starts_at': '08:00:00',
        'ends_at': '16:00:00',
      });
      expect(shift.shiftName, 'Pagi');
      expect(shift.workDate, DateTime(2026, 3, 4));
      expect(shift.status, 'scheduled');

      final route = TechnicianRoute.fromJson({
        'route_date': '2026-03-04',
        'sequence_json': '["Pesanan #12", "Pesanan #15"]',
        'optimized_distance_km': '12.50',
      });
      expect(route.stops, ['Pesanan #12', 'Pesanan #15']);
      expect(route.optimizedDistanceKm, 12.5);

      final broken = TechnicianRoute.fromJson({'sequence_json': 'bukan json'});
      expect(broken.stops, isEmpty);
    });

    test('audit entries and backups tolerate missing actors and files', () {
      final log = AuditLogEntry.fromJson({
        'id': '9',
        'action': 'login',
        'entity_type': 'user',
        'actor_name': null,
      });
      expect(log.actorName, isNull);

      final backup = BackupJob.fromJson({'id': 1, 'status': 'failed'});
      expect(backup.filePath, isEmpty);
      expect(backup.status, 'failed');
    });
  });
}
