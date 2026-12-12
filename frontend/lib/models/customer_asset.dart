import 'json_utils.dart';

/// Perangkat milik pelanggan (tabel customer_assets).
class CustomerAsset {
  const CustomerAsset({
    required this.id,
    required this.name,
    this.categoryId,
    this.categoryName,
    this.brand = '',
    this.model = '',
    this.serialNumber = '',
    this.installedAt,
    this.nextServiceAt,
    this.notes = '',
  });

  final int id;
  final String name;
  final int? categoryId;
  final String? categoryName;
  final String brand;
  final String model;
  final String serialNumber;
  final DateTime? installedAt;
  final DateTime? nextServiceAt;
  final String notes;

  /// Nama, merek, dan model yang terisi, untuk label perangkat.
  String get label =>
      [name, brand, model].where((part) => part.trim().isNotEmpty).join(' ');

  factory CustomerAsset.fromJson(Map<String, dynamic> json) => CustomerAsset(
        id: jsonRequiredInt(json['id'], 'id aset'),
        name: jsonString(json['name']),
        categoryId: jsonIntOrNull(json['category_id']),
        categoryName: jsonStringOrNull(json['category_name']),
        brand: jsonString(json['brand']),
        model: jsonString(json['model']),
        serialNumber: jsonString(json['serial_number']),
        installedAt: jsonDateOrNull(json['installed_at']),
        nextServiceAt: jsonDateOrNull(json['next_service_at']),
        notes: jsonString(json['notes']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category_id': categoryId,
        'category_name': categoryName,
        'brand': brand,
        'model': model,
        'serial_number': serialNumber,
        'installed_at': installedAt == null ? null : toServerDate(installedAt!),
        'next_service_at':
            nextServiceAt == null ? null : toServerDate(nextServiceAt!),
        'notes': notes,
      };
}
