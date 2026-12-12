part of '../serfix_provider.dart';

/// Akun dan fitur pelanggan: aset, profil, keamanan, alamat, voucher, loyalti, referral, dan langganan.
extension SerfixAccountActions on SerfixProvider {
  Future<List<CustomerAsset>> getAssets() => ApiService.getAssets();

  Future<void> saveAsset({
    int? assetId,
    required String name,
    int? categoryId,
    String brand = '',
    String model = '',
    String serialNumber = '',
    String nextServiceAt = '',
    String notes = '',
  }) async {
    await ApiService.saveAsset(
      assetId: assetId,
      name: name,
      categoryId: categoryId,
      brand: brand,
      model: model,
      serialNumber: serialNumber,
      nextServiceAt: nextServiceAt,
      notes: notes,
    );
    await refresh();
  }

  Future<void> deleteAsset(int assetId) async {
    await ApiService.deleteAsset(assetId);
    await refresh();
  }

  Future<List<AssetServiceRecord>> getAssetHistory(int assetId) =>
      ApiService.getAssetHistory(assetId);

  Future<void> requestPasswordOtp(String email) =>
      ApiService.requestPasswordOtp(email);

  Future<void> resetPassword({
    required String email,
    required String otp,
    required String password,
  }) =>
      ApiService.resetPassword(email: email, otp: otp, password: password);

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      ApiService.changePassword(
          currentPassword: currentPassword, newPassword: newPassword);

  Future<void> deleteAccount(String password) =>
      ApiService.deleteAccount(password);

  Future<UserProfile> getProfile() => ApiService.getProfile();

  Future<void> saveProfile(String name, String phone, String emergencyPhone) =>
      ApiService.saveProfile(name, phone, emergencyPhone);

  Future<Map<String, dynamic>> setTwoFactor(bool enabled) =>
      ApiService.setTwoFactor(enabled);

  Future<List<CustomerAddress>> getAddresses() => ApiService.getAddresses();

  Future<void> saveAddress(Map<String, dynamic> address) =>
      ApiService.saveAddress(address);

  Future<void> deleteAddress(int addressId) =>
      ApiService.deleteAddress(addressId);

  Future<List<Voucher>> getVouchers() => ApiService.getVouchers();

  Future<VoucherValidation> validateVoucher(String code, double amount) =>
      ApiService.validateVoucher(code, amount);

  Future<LoyaltySummary> getLoyalty() => ApiService.getLoyalty();

  Future<Map<String, dynamic>> redeemLoyalty(int points) =>
      ApiService.redeemLoyalty(points);

  Future<ReferralInfo> getReferral() => ApiService.getReferral();

  Future<void> useReferral(String code) => ApiService.useReferral(code);

  Future<List<MaintenanceSubscription>> getSubscriptions() =>
      ApiService.getSubscriptions();

  Future<void> saveSubscription(Map<String, dynamic> subscription) =>
      ApiService.saveSubscription(subscription);
}
