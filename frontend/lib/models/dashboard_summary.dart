import 'json_utils.dart';

/// Ringkasan dashboard (api/dashboard). Angka staf (teknisi, stok, dll.)
/// hanya dikirim untuk admin/manajer; untuk peran lain bernilai 0.
class DashboardSummary {
  const DashboardSummary({
    this.total = 0,
    this.requested = 0,
    this.assigned = 0,
    this.inProgress = 0,
    this.waitingApproval = 0,
    this.completed = 0,
    this.completedRevenue = 0,
    this.technicians = 0,
    this.lowStockParts = 0,
    this.pendingPayments = 0,
    this.pendingWarrantyClaims = 0,
    this.averageRating = 0,
    this.topCategory = '-',
    this.topCategoryCount = 0,
    this.monthlyJobs = 0,
    this.monthlyRevenue = 0,
  });

  static const empty = DashboardSummary();

  final int total;
  final int requested;
  final int assigned;
  final int inProgress;
  final int waitingApproval;
  final int completed;
  final double completedRevenue;
  final int technicians;
  final int lowStockParts;
  final int pendingPayments;
  final int pendingWarrantyClaims;
  final double averageRating;
  final String topCategory;
  final int topCategoryCount;
  final int monthlyJobs;
  final double monthlyRevenue;

  factory DashboardSummary.fromJson(Map<String, dynamic> json) =>
      DashboardSummary(
        total: jsonIntOr(json['total'], 0),
        requested: jsonIntOr(json['requested'], 0),
        assigned: jsonIntOr(json['assigned'], 0),
        inProgress: jsonIntOr(json['in_progress'], 0),
        waitingApproval: jsonIntOr(json['waiting_approval'], 0),
        completed: jsonIntOr(json['completed'], 0),
        completedRevenue: jsonDoubleOr(json['completed_revenue'], 0),
        technicians: jsonIntOr(json['technicians'], 0),
        lowStockParts: jsonIntOr(json['low_stock_parts'], 0),
        pendingPayments: jsonIntOr(json['pending_payments'], 0),
        pendingWarrantyClaims: jsonIntOr(json['pending_warranty_claims'], 0),
        averageRating: jsonDoubleOr(json['average_rating'], 0),
        topCategory: jsonString(json['top_category'], '-'),
        topCategoryCount: jsonIntOr(json['top_category_count'], 0),
        monthlyJobs: jsonIntOr(json['monthly_jobs'], 0),
        monthlyRevenue: jsonDoubleOr(json['monthly_revenue'], 0),
      );

  Map<String, dynamic> toJson() => {
        'total': total,
        'requested': requested,
        'assigned': assigned,
        'in_progress': inProgress,
        'waiting_approval': waitingApproval,
        'completed': completed,
        'completed_revenue': completedRevenue,
        'technicians': technicians,
        'low_stock_parts': lowStockParts,
        'pending_payments': pendingPayments,
        'pending_warranty_claims': pendingWarrantyClaims,
        'average_rating': averageRating,
        'top_category': topCategory,
        'top_category_count': topCategoryCount,
        'monthly_jobs': monthlyJobs,
        'monthly_revenue': monthlyRevenue,
      };
}
