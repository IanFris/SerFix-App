import 'json_utils.dart';

/// Mutasi stok sparepart (parts?action=transactions).
class StockTransaction {
  const StockTransaction({
    required this.id,
    required this.partId,
    this.partName = '',
    this.type = '',
    this.quantity = 0,
    this.unitCost = 0,
    this.reference = '',
    this.notes = '',
    this.actorName,
    this.createdAt,
  });

  final int id;
  final int partId;
  final String partName;

  /// in, out, adjustment, atau return.
  final String type;
  final int quantity;
  final double unitCost;
  final String reference;
  final String notes;
  final String? actorName;
  final DateTime? createdAt;

  factory StockTransaction.fromJson(Map<String, dynamic> json) =>
      StockTransaction(
        id: jsonIntOrNull(json['id']) ?? 0,
        partId: jsonIntOrNull(json['part_id']) ?? 0,
        partName: jsonString(json['part_name']),
        type: jsonString(json['type']),
        quantity: jsonIntOrNull(json['quantity']) ?? 0,
        unitCost: jsonDoubleOrNull(json['unit_cost']) ?? 0,
        reference: jsonString(json['reference']),
        notes: jsonString(json['notes']),
        actorName: jsonStringOrNull(json['actor_name']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}
