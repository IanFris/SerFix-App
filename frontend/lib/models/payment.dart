import 'json_utils.dart';

/// Catatan pembayaran (api/payments dan rincian pengajuan servis).
class Payment {
  const Payment({
    required this.id,
    this.requestId,
    this.amount = 0,
    this.method = '',
    this.status = '',
    this.reference,
    this.paidAt,
    this.createdAt,
    this.customerName = '',
  });

  final int id;
  final int? requestId;
  final double amount;

  /// Metode dari server, mis. bank_transfer, cash, qris.
  final String method;

  /// pending, paid, rejected, refunded.
  final String status;
  final String? reference;
  final DateTime? paidAt;
  final DateTime? createdAt;
  final String customerName;

  bool get isPending => status == 'pending';

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
        id: jsonRequiredInt(json['id'], 'id pembayaran'),
        requestId: jsonIntOrNull(json['service_request_id']),
        amount: jsonDoubleOr(json['amount'], 0),
        method: jsonString(json['method']),
        status: jsonString(json['status']),
        reference: jsonStringOrNull(json['reference']),
        paidAt: jsonDateOrNull(json['paid_at']),
        createdAt: jsonDateOrNull(json['created_at']),
        customerName: jsonString(json['customer_name']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'service_request_id': requestId,
        'amount': amount,
        'method': method,
        'status': status,
        'reference': reference,
        'paid_at': paidAt?.toIso8601String(),
        'created_at': createdAt?.toIso8601String(),
        'customer_name': customerName,
      };
}
