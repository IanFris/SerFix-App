import 'json_utils.dart';

// Data pendukung detail sebuah pengajuan servis (api/enhancements dengan
// parameter request_id). Semua parser toleran: satu nilai yang janggal tidak
// menggagalkan seluruh daftar yang sedang ditampilkan.

/// Pesan percakapan pelanggan dan teknisi (action=messages).
class ChatMessage {
  const ChatMessage({
    required this.id,
    this.senderId,
    this.senderName = '',
    this.message = '',
    this.createdAt,
  });

  final int id;
  final int? senderId;
  final String senderName;
  final String message;
  final DateTime? createdAt;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: jsonIntOrNull(json['id']) ?? 0,
        senderId: jsonIntOrNull(json['sender_id']),
        senderName: jsonString(json['sender_name']),
        message: jsonString(json['message']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Posisi dan status perjalanan teknisi (action=tracking).
class RequestTracking {
  const RequestTracking({
    this.status = 'not_started',
    this.latitude,
    this.longitude,
    this.etaMinutes,
    this.note = '',
    this.updatedAt,
  });

  /// not_started, heading, arrived, dan sejenisnya.
  final String status;
  final double? latitude;
  final double? longitude;
  final int? etaMinutes;
  final String note;
  final DateTime? updatedAt;

  bool get isHeading => status == 'heading';
  bool get hasPosition => latitude != null && longitude != null;

  factory RequestTracking.fromJson(Map<String, dynamic> json) =>
      RequestTracking(
        status: jsonString(json['status'], 'not_started'),
        latitude: jsonDoubleOrNull(json['latitude']),
        longitude: jsonDoubleOrNull(json['longitude']),
        etaMinutes: jsonIntOrNull(json['eta_minutes']),
        note: jsonString(json['note']),
        updatedAt: jsonDateOrNull(json['updated_at']),
      );
}

/// Foto bukti atau tanda tangan pada pengajuan (action=attachments).
class RequestAttachment {
  const RequestAttachment({
    required this.id,
    this.kind = '',
    this.fileName = '',
    this.filePath = '',
    this.uploaderName = '',
    this.createdAt,
  });

  final int id;

  /// damage, repair, signature, dan sejenisnya.
  final String kind;
  final String fileName;

  /// Path relatif terhadap ApiConstants.baseUrl.
  final String filePath;
  final String uploaderName;
  final DateTime? createdAt;

  static final _imagePattern =
      RegExp(r'\.(jpg|jpeg|png|webp|gif)$', caseSensitive: false);

  bool get isImage => _imagePattern.hasMatch(filePath);
  bool get isSignature => kind == 'signature';

  factory RequestAttachment.fromJson(Map<String, dynamic> json) =>
      RequestAttachment(
        id: jsonIntOrNull(json['id']) ?? 0,
        kind: jsonString(json['kind']),
        fileName: jsonString(json['file_name']),
        filePath: jsonString(json['file_path']),
        uploaderName: jsonString(json['uploader_name']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Rating pelanggan untuk pengajuan yang selesai (action=review).
class ServiceReview {
  const ServiceReview({required this.rating, this.review = '', this.createdAt});

  /// 1 sampai 5.
  final int rating;
  final String review;
  final DateTime? createdAt;

  factory ServiceReview.fromJson(Map<String, dynamic> json) => ServiceReview(
        rating: (jsonIntOrNull(json['rating']) ?? 0).clamp(0, 5),
        review: jsonString(json['review']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Usulan perubahan jadwal (action=reschedules).
class RescheduleProposal {
  const RescheduleProposal({
    required this.id,
    required this.proposedBy,
    this.proposerName,
    this.proposedAt,
    this.rawProposedAt = '',
    this.status = 'pending',
    this.reason = '',
  });

  final int id;
  final int proposedBy;
  final String? proposerName;
  final DateTime? proposedAt;

  /// Nilai asli dari server, ditampilkan bila [proposedAt] tidak terbaca.
  final String rawProposedAt;

  /// pending, approved, rejected, atau cancelled.
  final String status;
  final String reason;

  bool get isPending => status == 'pending';

  factory RescheduleProposal.fromJson(Map<String, dynamic> json) =>
      RescheduleProposal(
        id: jsonIntOrNull(json['id']) ?? 0,
        proposedBy: jsonIntOrNull(json['proposed_by']) ?? 0,
        proposerName: jsonStringOrNull(json['proposer_name']),
        proposedAt: jsonDateOrNull(json['proposed_at']),
        rawProposedAt: jsonString(json['proposed_at']),
        status: jsonString(json['status'], 'pending'),
        reason: jsonString(json['reason']),
      );
}

/// Data invoice pengajuan yang sudah selesai (action=invoice).
class Invoice {
  const Invoice({
    required this.requestId,
    this.customerName = '',
    this.customerEmail = '',
    this.deviceName = '',
    this.serviceName = '',
    this.serviceAddress = '',
    this.estimateAmount,
    this.finalAmount,
    this.lines = const [],
  });

  final int requestId;
  final String customerName;
  final String customerEmail;
  final String deviceName;
  final String serviceName;
  final String serviceAddress;
  final double? estimateAmount;
  final double? finalAmount;
  final List<InvoiceLine> lines;

  factory Invoice.fromJson(Map<String, dynamic> json) => Invoice(
        requestId: jsonIntOrNull(json['id']) ?? 0,
        customerName: jsonString(json['customer_name']),
        customerEmail: jsonString(json['customer_email']),
        deviceName: jsonString(json['device_name']),
        serviceName: jsonString(json['service_name']),
        serviceAddress: jsonString(json['service_address']),
        estimateAmount: jsonDoubleOrNull(json['estimate_amount']),
        finalAmount: jsonDoubleOrNull(json['final_amount']),
        lines: jsonList(json['parts'], InvoiceLine.fromJson),
      );
}

/// Satu baris sparepart pada invoice.
class InvoiceLine {
  const InvoiceLine({this.name = '', this.quantity = 0, this.unitPrice = 0});

  final String name;
  final int quantity;
  final double unitPrice;

  double get total => unitPrice * quantity;

  factory InvoiceLine.fromJson(Map<String, dynamic> json) => InvoiceLine(
        name: jsonString(json['name']),
        quantity: jsonIntOrNull(json['quantity']) ?? 0,
        unitPrice: jsonDoubleOrNull(json['unit_price']) ?? 0,
      );
}
