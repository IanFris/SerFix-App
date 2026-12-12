import 'json_utils.dart';

/// Profil publik teknisi yang dilihat pelanggan (technicians?action=profile).
class TechnicianProfile {
  const TechnicianProfile({
    required this.id,
    this.name = '',
    this.serviceArea,
    this.skills = const [],
    this.joinedAt,
    this.completedJobs = 0,
    this.reviewCount = 0,
    this.ratingAverage,
    this.recentReviews = const [],
  });

  final int id;
  final String name;
  final String? serviceArea;
  final List<String> skills;
  final DateTime? joinedAt;
  final int completedJobs;
  final int reviewCount;

  /// Null bila teknisi belum pernah diulas.
  final double? ratingAverage;
  final List<TechnicianReview> recentReviews;

  factory TechnicianProfile.fromJson(Map<String, dynamic> json) =>
      TechnicianProfile(
        id: jsonIntOrNull(json['id']) ?? 0,
        name: jsonString(json['name']).trim(),
        serviceArea: jsonStringOrNull(json['service_area']),
        skills: jsonString(json['skills'])
            .split(',')
            .map((skill) => skill.trim())
            .where((skill) => skill.isNotEmpty)
            .toList(),
        joinedAt: jsonDateOrNull(json['joined_at']),
        completedJobs: jsonIntOrNull(json['completed_jobs']) ?? 0,
        reviewCount: jsonIntOrNull(json['review_count']) ?? 0,
        ratingAverage: jsonDoubleOrNull(json['rating_average']),
        recentReviews:
            jsonList(json['recent_reviews'], TechnicianReview.fromJson),
      );
}

/// Ulasan pelanggan pada profil teknisi; hanya nama depan pelanggan.
class TechnicianReview {
  const TechnicianReview({
    required this.rating,
    this.review = '',
    this.createdAt,
    this.customerFirstName = 'Pelanggan',
  });

  /// 0 sampai 5.
  final int rating;
  final String review;
  final DateTime? createdAt;
  final String customerFirstName;

  factory TechnicianReview.fromJson(Map<String, dynamic> json) =>
      TechnicianReview(
        rating: (jsonIntOrNull(json['rating']) ?? 0).clamp(0, 5),
        review: jsonString(json['review']).trim(),
        createdAt: jsonDateOrNull(json['created_at']),
        customerFirstName: jsonString(json['customer_first_name'], 'Pelanggan'),
      );
}
