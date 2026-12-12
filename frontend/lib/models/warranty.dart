import 'json_utils.dart';

/// Garansi servis beserta klaim terakhirnya (api/warranties).
class Warranty {
  const Warranty({
    required this.id,
    required this.requestId,
    this.startsAt,
    this.endsAt,
    this.terms = '',
    this.status = '',
    this.customerId,
    this.serviceName,
    this.deviceName,
    this.claimId,
    this.claimDescription,
    this.claimStatus,
  });

  final int id;
  final int requestId;
  final DateTime? startsAt;
  final DateTime? endsAt;
  final String terms;

  /// Status garansi dari server, mis. `active`.
  final String status;
  final int? customerId;
  final String? serviceName;
  final String? deviceName;
  final int? claimId;
  final String? claimDescription;

  /// Status klaim terakhir: pending, approved, rejected; null bila belum ada.
  final String? claimStatus;

  /// Berstatus aktif dan belum melewati tanggal berakhir pada [today].
  bool isActiveOn(DateTime today) {
    final end = endsAt;
    if (status != 'active' || end == null) return false;
    final endDay = DateTime(end.year, end.month, end.day);
    final day = DateTime(today.year, today.month, today.day);
    return !endDay.isBefore(day);
  }

  factory Warranty.fromJson(Map<String, dynamic> json) => Warranty(
        id: jsonRequiredInt(json['id'], 'id garansi'),
        requestId: jsonIntOr(json['service_request_id'], 0),
        startsAt: jsonDateOrNull(json['starts_at']),
        endsAt: jsonDateOrNull(json['ends_at']),
        terms: jsonString(json['terms']),
        status: jsonString(json['status']),
        customerId: jsonIntOrNull(json['customer_id']),
        serviceName: jsonStringOrNull(json['service_name']),
        deviceName: jsonStringOrNull(json['device_name']),
        claimId: jsonIntOrNull(json['claim_id']),
        claimDescription: jsonStringOrNull(json['claim_description']),
        claimStatus: jsonStringOrNull(json['claim_status']),
      );
}
