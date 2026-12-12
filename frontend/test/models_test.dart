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
}
