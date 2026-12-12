import 'json_utils.dart';

// Fitur akun pelanggan dari api/enhancements: profil, alamat, voucher,
// loyalti, referral, dan langganan perawatan. Parser toleran: satu nilai
// janggal tidak menggagalkan seluruh halaman.

/// Profil akun yang sedang masuk (action=profile).
class UserProfile {
  const UserProfile({
    required this.id,
    this.name = '',
    this.email = '',
    this.phone = '',
    this.emergencyPhone = '',
    this.twoFactorEnabled = false,
    this.role = '',
    this.createdAt,
  });

  final int id;
  final String name;
  final String email;
  final String phone;
  final String emergencyPhone;
  final bool twoFactorEnabled;
  final String role;
  final DateTime? createdAt;

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: jsonIntOrNull(json['id']) ?? 0,
        name: jsonString(json['name']),
        email: jsonString(json['email']),
        phone: jsonString(json['phone']),
        emergencyPhone: jsonString(json['emergency_phone']),
        twoFactorEnabled: jsonBool(json['two_factor_enabled'], fallback: false),
        role: jsonString(json['role']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Alamat tersimpan pelanggan (action=addresses).
class CustomerAddress {
  const CustomerAddress({
    required this.id,
    this.label = '',
    this.recipientName = '',
    this.phone = '',
    this.address = '',
    this.area = '',
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });

  final int id;
  final String label;
  final String recipientName;
  final String phone;
  final String address;
  final String area;
  final double? latitude;
  final double? longitude;
  final bool isDefault;

  factory CustomerAddress.fromJson(Map<String, dynamic> json) =>
      CustomerAddress(
        id: jsonIntOrNull(json['id']) ?? 0,
        label: jsonString(json['label']),
        recipientName: jsonString(json['recipient_name']),
        phone: jsonString(json['phone']),
        address: jsonString(json['address']),
        area: jsonString(json['area']),
        latitude: jsonDoubleOrNull(json['latitude']),
        longitude: jsonDoubleOrNull(json['longitude']),
        isDefault: jsonBool(json['is_default'], fallback: false),
      );
}

/// Voucher promo (action=vouchers).
class Voucher {
  const Voucher({
    required this.id,
    required this.code,
    this.name = '',
    this.description = '',
    this.discountType = 'fixed',
    this.discountValue = 0,
    this.minimumAmount = 0,
    this.usageLimit,
    this.usedCount = 0,
    this.startsAt,
    this.expiresAt,
  });

  final int id;
  final String code;
  final String name;
  final String description;

  /// `fixed` (rupiah) atau `percent`.
  final String discountType;
  final double discountValue;
  final double minimumAmount;

  /// Null berarti tanpa batas pemakaian.
  final int? usageLimit;
  final int usedCount;
  final DateTime? startsAt;
  final DateTime? expiresAt;

  bool get isPercent => discountType == 'percent';

  factory Voucher.fromJson(Map<String, dynamic> json) => Voucher(
        id: jsonIntOrNull(json['id']) ?? 0,
        code: jsonString(json['code']),
        name: jsonString(json['name']),
        description: jsonString(json['description']),
        discountType: jsonString(json['discount_type'], 'fixed'),
        discountValue: jsonDoubleOrNull(json['discount_value']) ?? 0,
        minimumAmount: jsonDoubleOrNull(json['minimum_amount']) ?? 0,
        usageLimit: jsonIntOrNull(json['usage_limit']),
        usedCount: jsonIntOrNull(json['used_count']) ?? 0,
        startsAt: jsonDateOrNull(json['starts_at']),
        expiresAt: jsonDateOrNull(json['expires_at']),
      );
}

/// Hasil validasi voucher terhadap estimasi biaya (action=validate_voucher).
class VoucherValidation {
  const VoucherValidation({
    required this.code,
    this.discountAmount = 0,
    this.finalEstimate,
  });

  final String code;
  final double discountAmount;
  final double? finalEstimate;

  factory VoucherValidation.fromJson(Map<String, dynamic> json) =>
      VoucherValidation(
        code: jsonString(json['code']),
        discountAmount: jsonDoubleOrNull(json['discount_amount']) ?? 0,
        finalEstimate: jsonDoubleOrNull(json['final_estimate']),
      );
}

/// Saldo dan riwayat poin loyalti (action=loyalty).
class LoyaltySummary {
  const LoyaltySummary({
    this.points = 0,
    this.lifetimePoints = 0,
    this.transactions = const [],
  });

  final int points;
  final int lifetimePoints;
  final List<LoyaltyTransaction> transactions;

  static const empty = LoyaltySummary();

  factory LoyaltySummary.fromJson(Map<String, dynamic> json) => LoyaltySummary(
        points: jsonIntOrNull(json['points']) ?? 0,
        lifetimePoints: jsonIntOrNull(json['lifetime_points']) ?? 0,
        transactions:
            jsonList(json['transactions'], LoyaltyTransaction.fromJson),
      );
}

class LoyaltyTransaction {
  const LoyaltyTransaction({
    required this.id,
    this.points = 0,
    this.reason = '',
    this.requestId,
    this.createdAt,
  });

  final int id;

  /// Positif saat bertambah, negatif saat ditukar.
  final int points;
  final String reason;
  final int? requestId;
  final DateTime? createdAt;

  factory LoyaltyTransaction.fromJson(Map<String, dynamic> json) =>
      LoyaltyTransaction(
        id: jsonIntOrNull(json['id']) ?? 0,
        points: jsonIntOrNull(json['points']) ?? 0,
        reason: jsonString(json['reason']),
        requestId: jsonIntOrNull(json['service_request_id']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Kode referral pelanggan beserta pemakaiannya (action=referral).
class ReferralInfo {
  const ReferralInfo({
    this.code = '',
    this.rewardPoints = 0,
    this.usages = const [],
  });

  final String code;
  final int rewardPoints;
  final List<ReferralUsage> usages;

  static const empty = ReferralInfo();

  factory ReferralInfo.fromJson(Map<String, dynamic> json) => ReferralInfo(
        code: jsonString(json['code']),
        rewardPoints: jsonIntOrNull(json['reward_points']) ?? 0,
        usages: jsonList(json['usages'], ReferralUsage.fromJson),
      );
}

class ReferralUsage {
  const ReferralUsage({
    this.status = '',
    this.newCustomerName = '',
    this.createdAt,
  });

  final String status;
  final String newCustomerName;
  final DateTime? createdAt;

  factory ReferralUsage.fromJson(Map<String, dynamic> json) => ReferralUsage(
        status: jsonString(json['status']),
        newCustomerName: jsonString(json['new_customer_name']),
        createdAt: jsonDateOrNull(json['created_at']),
      );
}

/// Langganan perawatan berkala (action=subscriptions).
class MaintenanceSubscription {
  const MaintenanceSubscription({
    required this.id,
    this.assetId,
    this.assetName,
    this.name = '',
    this.planType = 'monthly',
    this.price = 0,
    this.nextServiceAt,
    this.status = 'active',
  });

  final int id;
  final int? assetId;
  final String? assetName;
  final String name;

  /// monthly, quarterly, atau yearly.
  final String planType;
  final double price;
  final DateTime? nextServiceAt;

  /// active, paused, atau cancelled.
  final String status;

  factory MaintenanceSubscription.fromJson(Map<String, dynamic> json) =>
      MaintenanceSubscription(
        id: jsonIntOrNull(json['id']) ?? 0,
        assetId: jsonIntOrNull(json['asset_id']),
        assetName: jsonStringOrNull(json['asset_name']),
        name: jsonString(json['name']),
        planType: jsonString(json['plan_type'], 'monthly'),
        price: jsonDoubleOrNull(json['price']) ?? 0,
        nextServiceAt: jsonDateOrNull(json['next_service_at']),
        status: jsonString(json['status'], 'active'),
      );
}
