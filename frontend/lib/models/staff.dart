import 'json_utils.dart';

/// Akun staf (teknisi, admin, manajer) dari api/staff.
class StaffMember {
  const StaffMember({
    required this.id,
    required this.name,
    this.email = '',
    this.role = '',
    this.serviceArea,
    this.phone,
    this.isAvailable = true,
    this.skillIds = const [],
  });

  final int id;
  final String name;
  final String email;

  /// technician, admin, atau manager.
  final String role;

  /// Hanya teknisi yang punya area layanan; null untuk admin/manajer.
  final String? serviceArea;
  final String? phone;
  final bool isAvailable;
  final List<int> skillIds;

  bool get isTechnician => role == 'technician';

  factory StaffMember.fromJson(Map<String, dynamic> json) => StaffMember(
        id: jsonRequiredInt(json['id'], 'id staf'),
        name: jsonString(json['name']),
        email: jsonString(json['email']),
        role: jsonString(json['role']),
        serviceArea: jsonStringOrNull(json['service_area']),
        phone: jsonStringOrNull(json['phone']),
        // Tanpa profil teknisi (admin/manajer) kolom ini kosong: dianggap aktif.
        isAvailable: jsonBool(json['is_available'], fallback: true),
        skillIds: jsonString(json['skill_ids'])
            .split(',')
            .map((value) => int.tryParse(value.trim()))
            .whereType<int>()
            .toList(),
      );
}

/// Ringkasan kinerja teknisi untuk admin/manajer.
class TechnicianPerformance {
  const TechnicianPerformance({
    required this.id,
    required this.name,
    this.completedJobs = 0,
    this.averageRating = 0,
    this.revenue = 0,
  });

  final int id;
  final String name;
  final int completedJobs;
  final double averageRating;
  final double revenue;

  factory TechnicianPerformance.fromJson(Map<String, dynamic> json) =>
      TechnicianPerformance(
        id: jsonRequiredInt(json['id'], 'id teknisi'),
        name: jsonString(json['name']),
        completedJobs: jsonIntOr(json['completed_jobs'], 0),
        averageRating: jsonDoubleOr(json['average_rating'], 0),
        revenue: jsonDoubleOr(json['revenue'], 0),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'completed_jobs': completedJobs,
        'average_rating': averageRating,
        'revenue': revenue,
      };
}
