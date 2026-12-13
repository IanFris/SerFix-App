import 'json_utils.dart';
import 'payment.dart';

export 'customer_asset.dart';
export 'customer_features.dart';
export 'dashboard_summary.dart';
export 'notification.dart';
export 'payment.dart';
export 'request_details.dart';
export 'service_area.dart';
export 'staff.dart';
export 'staff_operations.dart';
export 'stock_transaction.dart';
export 'technician_profile.dart';
export 'warranty.dart';

enum SerfixRole { customer, technician, admin, manager }

enum ServiceRequestStatus {
  requested,
  assigned,
  inProgress,
  waitingApproval,
  completed,
  cancelled,
}

extension SerfixRoleLabel on SerfixRole {
  String get label => switch (this) {
        SerfixRole.customer => 'Pelanggan',
        SerfixRole.technician => 'Teknisi',
        SerfixRole.admin => 'Admin',
        SerfixRole.manager => 'Manajer',
      };
}

class ServiceCategory {
  const ServiceCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.baseFee,
    required this.durationMinutes,
    required this.warrantyMonths,
    this.isActive = true,
  });

  final int id;
  final String name;
  final String description;
  final double baseFee;
  final int durationMinutes;
  final int warrantyMonths;
  final bool isActive;

  factory ServiceCategory.fromJson(Map<String, dynamic> json) =>
      ServiceCategory(
        id: jsonRequiredInt(json['id'], 'id'),
        name: json['name'] as String? ?? '',
        description: json['description'] as String? ?? '',
        baseFee: jsonDoubleOr(json['base_fee'], 0),
        durationMinutes: jsonIntOr(json['default_duration_minutes'], 120),
        warrantyMonths: jsonIntOr(json['warranty_months'], 0),
        isActive: json['is_active'] == null
            ? true
            : ('${json['is_active']}' == '1' || json['is_active'] == true),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'base_fee': baseFee,
        'default_duration_minutes': durationMinutes,
        'warranty_months': warrantyMonths,
      };
}

class SerfixTechnician {
  const SerfixTechnician({
    required this.id,
    required this.name,
    required this.area,
    required this.skills,
    required this.skillIds,
  });

  final int id;
  final String name;
  final String area;
  final String skills;
  final List<int> skillIds;

  factory SerfixTechnician.fromJson(Map<String, dynamic> json) =>
      SerfixTechnician(
        id: jsonRequiredInt(json['id'], 'id'),
        name: json['name'] as String? ?? '',
        area: json['service_area'] as String? ?? '',
        skills: json['skills'] as String? ?? '',
        skillIds: (json['skill_ids'] as String? ?? '')
            .split(',')
            .where((value) => value.isNotEmpty)
            .map(int.parse)
            .toList(),
      );
}

class SerfixPart {
  const SerfixPart({
    required this.id,
    required this.sku,
    required this.name,
    required this.stock,
    required this.unitPrice,
    this.minimumStock = 3,
    this.description = '',
  });

  final int id;
  final String sku;
  final String name;
  final int stock;
  final double unitPrice;
  final int minimumStock;
  final String description;

  factory SerfixPart.fromJson(Map<String, dynamic> json) => SerfixPart(
        id: jsonRequiredInt(json['id'], 'id'),
        sku: json['sku'] as String? ?? '',
        name: json['name'] as String? ?? '',
        stock: jsonIntOr(json['stock_quantity'], 0),
        unitPrice: jsonDoubleOr(json['unit_price'], 0),
        minimumStock: jsonIntOr(json['minimum_stock'], 3),
        description: jsonString(json['description']),
      );
}

class SerfixRequest {
  const SerfixRequest({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.categoryId,
    required this.service,
    required this.device,
    required this.issue,
    required this.address,
    required this.area,
    required this.scheduledAt,
    required this.durationMinutes,
    required this.status,
    required this.estimate,
    required this.paymentStatus,
    this.technicianName,
    this.technicianId,
    this.finalAmount,
    this.diagnosis,
    this.workDescription,
    this.technicianNotes,
    this.parts = const [],
    this.warrantyMonths = 0,
    this.warrantyEndsAt,
    this.estimateApproved = false,
    this.trackingStatus,
    this.trackingEtaMinutes,
    this.events = const [],
    this.payments = const [],
    this.assetId,
    this.voucherCode,
    this.discountAmount = 0,
    this.reviewRating,
  });

  final int id;
  final int customerId;
  final String customerName;
  final int categoryId;
  final String service;
  final String device;
  final String issue;
  final String address;
  final String area;
  final DateTime scheduledAt;
  final int durationMinutes;
  final ServiceRequestStatus status;
  final double estimate;
  final double? finalAmount;
  final String paymentStatus;
  final String? technicianName;
  final int? technicianId;
  final String? diagnosis;
  final String? workDescription;
  final String? technicianNotes;
  final List<RequestPart> parts;
  final int warrantyMonths;
  final DateTime? warrantyEndsAt;
  final bool estimateApproved;

  /// Status perjalanan teknisi: not_started, heading, arrived, working, completed.
  final String? trackingStatus;
  final int? trackingEtaMinutes;
  final List<RequestEvent> events;
  final List<Payment> payments;
  final int? assetId;
  final String? voucherCode;
  final double discountAmount;

  /// Bintang yang sudah diberikan pelanggan; null bila belum menilai.
  final int? reviewRating;

  /// Biaya (awal atau revisi) belum disetujui pelanggan, jadi pekerjaan belum
  /// boleh dimulai atau dilanjutkan.
  bool get awaitsApproval =>
      (status == ServiceRequestStatus.assigned ||
          status == ServiceRequestStatus.waitingApproval) &&
      !estimateApproved;

  /// Hasil pemeriksaan dan pekerjaannya sudah dicatat. Tanpa keduanya, server
  /// menolak servis ditandai selesai.
  bool get hasWorkNotes =>
      (diagnosis ?? '').trim().isNotEmpty &&
      (workDescription ?? '').trim().isNotEmpty;

  /// Servis selesai dan pelanggan masih perlu membayar. Pembayaran yang
  /// sedang dicek admin tidak termasuk: server menolak pembayaran kedua.
  bool get awaitsPayment =>
      status == ServiceRequestStatus.completed &&
      (paymentStatus == 'unpaid' || paymentStatus == 'rejected');

  factory SerfixRequest.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['status'] as String? ?? 'requested';
    return SerfixRequest(
      id: jsonRequiredInt(json['id'], 'id'),
      customerId: jsonIntOr(json['customer_id'], 0),
      customerName: json['customer_name'] as String? ?? '',
      categoryId: jsonIntOr(json['category_id'], 0),
      service: json['service_name'] as String? ?? '',
      device: json['device_name'] as String? ?? '',
      issue: json['issue_description'] as String? ?? '',
      address: json['service_address'] as String? ?? '',
      area: json['service_area'] as String? ?? '',
      scheduledAt: DateTime.tryParse(json['requested_at']?.toString() ?? '') ??
          DateTime.now(),
      durationMinutes: jsonIntOr(json['duration_minutes'], 120),
      status: switch (rawStatus) {
        'assigned' => ServiceRequestStatus.assigned,
        'in_progress' => ServiceRequestStatus.inProgress,
        'waiting_approval' => ServiceRequestStatus.waitingApproval,
        'completed' => ServiceRequestStatus.completed,
        'cancelled' => ServiceRequestStatus.cancelled,
        _ => ServiceRequestStatus.requested,
      },
      estimate: jsonDoubleOr(json['estimate_amount'], 0),
      finalAmount: json['final_amount'] == null
          ? null
          : jsonDoubleOr(json['final_amount'], 0),
      paymentStatus: json['payment_status'] as String? ?? 'unpaid',
      technicianName: json['technician_name'] as String?,
      technicianId: json['technician_id'] == null
          ? null
          : jsonRequiredInt(json['technician_id'], 'id teknisi'),
      diagnosis: json['diagnosis'] as String?,
      workDescription: json['work_description'] as String?,
      technicianNotes: json['technician_notes'] as String?,
      parts: jsonList(json['parts'], RequestPart.fromJson),
      warrantyMonths: (json['warranty_months'] as num?)?.toInt() ?? 0,
      warrantyEndsAt:
          DateTime.tryParse(json['warranty_ends_at']?.toString() ?? ''),
      estimateApproved: json['estimate_approved_at'] != null,
      trackingStatus: json['tracking_status'] as String?,
      trackingEtaMinutes: json['tracking_eta_minutes'] == null
          ? null
          : jsonIntOr(json['tracking_eta_minutes'], 0),
      events: jsonList(json['events'], RequestEvent.fromJson),
      payments: jsonList(json['payments'], Payment.fromJson),
      assetId: json['asset_id'] == null ? null : jsonIntOr(json['asset_id'], 0),
      voucherCode: json['voucher_code'] as String?,
      discountAmount: jsonDoubleOr(json['discount_amount'], 0),
      reviewRating: jsonIntOrNull(json['review_rating']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'customer_id': customerId,
        'customer_name': customerName,
        'category_id': categoryId,
        'service_name': service,
        'device_name': device,
        'issue_description': issue,
        'service_address': address,
        'service_area': area,
        'requested_at': scheduledAt.toIso8601String(),
        'duration_minutes': durationMinutes,
        'status': switch (status) {
          ServiceRequestStatus.assigned => 'assigned',
          ServiceRequestStatus.inProgress => 'in_progress',
          ServiceRequestStatus.waitingApproval => 'waiting_approval',
          ServiceRequestStatus.completed => 'completed',
          ServiceRequestStatus.cancelled => 'cancelled',
          _ => 'requested',
        },
        'estimate_amount': estimate,
        'final_amount': finalAmount,
        'payment_status': paymentStatus,
        'technician_name': technicianName,
        'technician_id': technicianId,
        'diagnosis': diagnosis,
        'work_description': workDescription,
        'technician_notes': technicianNotes,
        'parts': parts.map((part) => part.toJson()).toList(),
        'warranty_months': warrantyMonths,
        'warranty_ends_at': warrantyEndsAt?.toIso8601String(),
        'estimate_approved_at':
            estimateApproved ? scheduledAt.toIso8601String() : null,
        'tracking_status': trackingStatus,
        'tracking_eta_minutes': trackingEtaMinutes,
        'asset_id': assetId,
        'voucher_code': voucherCode,
        'discount_amount': discountAmount,
        'review_rating': reviewRating,
      };
}

/// Sparepart yang tercatat dipakai pada sebuah pesanan.
class RequestPart {
  const RequestPart({
    required this.id,
    this.sku = '',
    this.name = '',
    this.quantity = 0,
    this.unitPrice = 0,
  });

  final int id;
  final String sku;
  final String name;
  final int quantity;
  final double unitPrice;

  factory RequestPart.fromJson(Map<String, dynamic> json) => RequestPart(
        id: jsonRequiredInt(json['id'], 'id sparepart'),
        sku: jsonString(json['sku']),
        name: jsonString(json['name']),
        quantity: jsonIntOr(json['quantity'], 0),
        unitPrice: jsonDoubleOr(json['unit_price'], 0),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sku': sku,
        'name': name,
        'quantity': quantity,
        'unit_price': unitPrice,
      };
}

/// Satu kejadian pada sebuah pesanan (service_request_events).
class RequestEvent {
  const RequestEvent({
    required this.type,
    this.description = '',
    this.createdAt,
  });

  final String type;
  final String description;
  final DateTime? createdAt;

  factory RequestEvent.fromJson(Map<String, dynamic> json) => RequestEvent(
        type: jsonString(json['event_type']),
        description: jsonString(json['description']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}
