import 'dart:convert';

import 'json_utils.dart';

// Data operasional staf dari api/enhancements: pembatalan, refund, absensi,
// shift, rute, audit log, dan backup. Parser toleran.

/// Permintaan pembatalan pesanan (action=cancellations).
class CancellationRequest {
  const CancellationRequest({
    required this.id,
    required this.requestId,
    this.customerName = '',
    this.deviceName = '',
    this.reason = '',
    this.refundAmount = 0,
    this.status = 'pending',
    this.decisionNotes = '',
    this.createdAt,
  });

  final int id;
  final int requestId;
  final String customerName;
  final String deviceName;
  final String reason;
  final double refundAmount;

  /// pending, approved, atau rejected.
  final String status;
  final String decisionNotes;
  final DateTime? createdAt;

  bool get isPending => status == 'pending';

  factory CancellationRequest.fromJson(Map<String, dynamic> json) =>
      CancellationRequest(
        id: jsonIntOrNull(json['id']) ?? 0,
        requestId: jsonIntOrNull(json['service_request_id']) ?? 0,
        customerName: jsonString(json['customer_name']),
        deviceName: jsonString(json['device_name']),
        reason: jsonString(json['reason']),
        refundAmount: jsonDoubleOrNull(json['refund_amount']) ?? 0,
        status: jsonString(json['status'], 'pending'),
        decisionNotes: jsonString(json['decision_notes']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Pengembalian dana (action=refunds).
class Refund {
  const Refund({
    required this.id,
    this.paymentId,
    this.requestId,
    this.customerName,
    this.amount = 0,
    this.method = '',
    this.reference = '',
    this.status = 'pending',
    this.createdAt,
  });

  final int id;
  final int? paymentId;
  final int? requestId;
  final String? customerName;
  final double amount;
  final String method;
  final String reference;

  /// pending, processed, atau rejected.
  final String status;
  final DateTime? createdAt;

  bool get isPending => status == 'pending';

  factory Refund.fromJson(Map<String, dynamic> json) => Refund(
        id: jsonIntOrNull(json['id']) ?? 0,
        paymentId: jsonIntOrNull(json['payment_id']),
        requestId: jsonIntOrNull(json['service_request_id']),
        customerName: jsonStringOrNull(json['customer_name']),
        amount: jsonDoubleOrNull(json['amount']) ?? 0,
        method: jsonString(json['method']),
        reference: jsonString(json['reference']),
        status: jsonString(json['status'], 'pending'),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Satu sesi absensi teknisi (action=attendance).
class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.technicianId,
    this.technicianName = '',
    this.checkinAt,
    this.checkoutAt,
    this.status = 'present',
    this.notes = '',
  });

  final int id;
  final int technicianId;
  final String technicianName;
  final DateTime? checkinAt;
  final DateTime? checkoutAt;

  /// present, leave, atau absent.
  final String status;
  final String notes;

  /// Sudah check-in tetapi belum check-out.
  bool get isOpen => checkoutAt == null;

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) =>
      AttendanceRecord(
        id: jsonIntOrNull(json['id']) ?? 0,
        technicianId: jsonIntOrNull(json['technician_id']) ?? 0,
        technicianName: jsonString(json['name']),
        checkinAt: jsonDateOrNull(json['checkin_at']),
        checkoutAt: jsonDateOrNull(json['checkout_at']),
        status: jsonString(json['status'], 'present'),
        notes: jsonString(json['notes']),
      );
}

/// Penugasan shift teknisi pada satu tanggal (action=shifts).
class ShiftAssignment {
  const ShiftAssignment({
    required this.id,
    required this.technicianId,
    this.technicianName = '',
    this.shiftName = '',
    this.workDate,
    this.startsAt = '',
    this.endsAt = '',
    this.status = 'scheduled',
  });

  final int id;
  final int technicianId;
  final String technicianName;
  final String shiftName;
  final DateTime? workDate;

  /// Jam mulai/selesai seperti dikirim server ("08:00:00").
  final String startsAt;
  final String endsAt;

  /// scheduled, leave, cancelled, atau completed.
  final String status;

  factory ShiftAssignment.fromJson(Map<String, dynamic> json) =>
      ShiftAssignment(
        id: jsonIntOrNull(json['id']) ?? 0,
        technicianId: jsonIntOrNull(json['technician_id']) ?? 0,
        technicianName: jsonString(json['technician_name']),
        shiftName: jsonString(json['name']),
        workDate: jsonDateOrNull(json['work_date']),
        startsAt: jsonString(json['starts_at']),
        endsAt: jsonString(json['ends_at']),
        status: jsonString(json['status'], 'scheduled'),
      );
}

/// Rute kunjungan teknisi untuk satu hari (action=routes).
class TechnicianRoute {
  const TechnicianRoute({
    this.routeDate,
    this.stops = const [],
    this.optimizedDistanceKm,
  });

  final DateTime? routeDate;

  /// Urutan kunjungan dari kolom sequence_json.
  final List<String> stops;
  final double? optimizedDistanceKm;

  factory TechnicianRoute.fromJson(Map<String, dynamic> json) =>
      TechnicianRoute(
        routeDate: jsonDateOrNull(json['route_date']),
        stops: _parseStops(json['sequence_json']),
        optimizedDistanceKm: jsonDoubleOrNull(json['optimized_distance_km']),
      );

  /// MySQL mengirim kolom JSON sebagai string; daftar langsung juga diterima.
  static List<String> _parseStops(Object? raw) {
    Object? decoded = raw;
    if (raw is String && raw.isNotEmpty) {
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        return const [];
      }
    }
    return decoded is List ? decoded.map((stop) => '$stop').toList() : const [];
  }
}

/// Entri audit log (action=audit).
class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    this.action = '',
    this.entityType = '',
    this.entityId,
    this.actorName,
    this.createdAt,
  });

  final int id;
  final String action;
  final String entityType;
  final String? entityId;

  /// Null untuk aksi sistem.
  final String? actorName;
  final DateTime? createdAt;

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) => AuditLogEntry(
        id: jsonIntOrNull(json['id']) ?? 0,
        action: jsonString(json['action']),
        entityType: jsonString(json['entity_type']),
        entityId: jsonStringOrNull(json['entity_id']),
        actorName: jsonStringOrNull(json['actor_name']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Riwayat pencadangan database (action=backups).
class BackupJob {
  const BackupJob({
    required this.id,
    this.status = 'pending',
    this.filePath = '',
    this.errorMessage = '',
    this.createdAt,
    this.completedAt,
  });

  final int id;

  /// pending, completed, atau failed.
  final String status;
  final String filePath;
  final String errorMessage;
  final DateTime? createdAt;
  final DateTime? completedAt;

  factory BackupJob.fromJson(Map<String, dynamic> json) => BackupJob(
        id: jsonIntOrNull(json['id']) ?? 0,
        status: jsonString(json['status'], 'pending'),
        filePath: jsonString(json['file_path']),
        errorMessage: jsonString(json['error_message']),
        createdAt: jsonDateOrNull(json['created_at']),
        completedAt: jsonDateOrNull(json['completed_at']),
      );
}
