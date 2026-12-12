import 'json_utils.dart';

/// Area layanan beserta jam operasional (api/areas).
class ServiceArea {
  const ServiceArea({
    required this.id,
    required this.name,
    this.radiusKm = 10,
    this.travelFee = 0,
    this.openingTime = '08:00:00',
    this.closingTime = '17:00:00',
    this.operatingDays = '',
    this.isActive = true,
  });

  final int id;
  final String name;
  final int radiusKm;
  final double travelFee;

  /// Jam buka/tutup seperti dikirim server ("08:00:00").
  final String openingTime;
  final String closingTime;

  /// Nama hari dipisah koma, mis. "Senin,Selasa,Rabu". Kosong berarti
  /// setiap hari.
  final String operatingDays;
  final bool isActive;

  factory ServiceArea.fromJson(Map<String, dynamic> json) => ServiceArea(
        id: jsonRequiredInt(json['id'], 'id area'),
        name: jsonString(json['name']),
        radiusKm: jsonIntOrNull(json['radius_km']) ?? 10,
        travelFee: jsonDoubleOrNull(json['travel_fee']) ?? 0,
        openingTime: jsonString(json['opening_time'], '08:00:00'),
        closingTime: jsonString(json['closing_time'], '17:00:00'),
        operatingDays: jsonString(json['operating_days']),
        isActive: jsonBool(json['is_active'], fallback: true),
      );
}

/// Jumlah teknisi yang tersedia pada satu slot jam (technicians?action=availability).
class SlotAvailability {
  const SlotAvailability({required this.time, required this.available});

  /// "HH:mm".
  final String time;
  final int available;

  factory SlotAvailability.fromJson(Map<String, dynamic> json) =>
      SlotAvailability(
        time: jsonString(json['time']),
        available: jsonIntOrNull(json['available']) ?? 0,
      );
}
