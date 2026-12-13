import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants/api_constants.dart';
import '../models/serfix_models.dart';
import '../models/user.dart';
import 'session_service.dart';

class ApiException implements Exception {
  const ApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Permintaan tidak sampai ke server atau tidak dijawab tepat waktu.
/// Dibedakan dari penolakan server supaya aplikasi hanya menyebut "offline"
/// saat koneksinya memang bermasalah.
class ConnectionException extends ApiException {
  const ConnectionException(super.message, [super.statusCode]);
}

class ApiService {
  static const _timeout = Duration(seconds: 20);

  static const slowServerMessage =
      'Server SerFix lama tidak menjawab. Periksa internet Anda, lalu coba '
      'lagi.';
  static const unreadableMessage =
      'Jawaban dari server SerFix tidak terbaca. Coba lagi beberapa saat lagi.';
  static const _sessionEndedMessage =
      'Sesi Anda sudah berakhir. Silakan masuk lagi.';

  static String get offlineMessage => ApiConstants.allowCustomBaseUrl
      ? 'Tidak bisa terhubung ke server SerFix. Periksa internet atau alamat '
          'servernya, lalu coba lagi.'
      : 'Tidak bisa terhubung ke SerFix. Periksa internet Anda, lalu coba '
          'lagi.';

  /// Pengganti bila server tidak menyertakan penjelasan, misalnya saat yang
  /// menjawab adalah halaman galat bawaan server web.
  static String _statusMessage(int statusCode) => switch (statusCode) {
        401 => _sessionEndedMessage,
        413 => 'Ukuran berkas terlalu besar untuk dikirim.',
        429 => 'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.',
        >= 500 =>
          'Server SerFix sedang bermasalah. Coba lagi beberapa menit lagi.',
        _ => unreadableMessage,
      };

  /// Menjalankan request HTTP dengan batas waktu dan pesan error yang jelas.
  /// Request tidak diulang otomatis agar operasi mutasi tidak terkirim dua kali.
  static Future<http.Response> _send(Future<http.Response> request) async {
    try {
      return await request.timeout(_timeout);
    } on TimeoutException {
      throw const ConnectionException(slowServerMessage, 408);
    } on Exception {
      // ClientException, sertifikat TLS ditolak, dan sejenisnya: permintaan
      // tidak pernah dijawab server.
      throw ConnectionException(offlineMessage);
    }
  }

  static Future<dynamic> _publicPost(
      String url, Map<String, dynamic> body) async {
    final response = await _send(http.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ));
    return _response(response)['data'];
  }

  static Future<Map<String, String>> _headers({
    bool jsonContentType = false,
    String? tokenOverride,
  }) async {
    final token = tokenOverride ?? (await SessionService.getUser())?.token;
    if (token == null || token.isEmpty) {
      throw const ApiException(_sessionEndedMessage, 401);
    }
    return {
      if (jsonContentType) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  static Map<String, dynamic> _response(http.Response response) {
    try {
      final body = response.body.trim();
      final decoded = body.isEmpty ? null : jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw ApiException(
            _statusMessage(response.statusCode), response.statusCode);
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['status'] != 'success') {
        final message = decoded['message'];
        throw ApiException(
          message is String && message.isNotEmpty
              ? message
              : _statusMessage(response.statusCode),
          response.statusCode,
        );
      }
      return decoded;
    } on FormatException {
      throw ApiException(
          _statusMessage(response.statusCode), response.statusCode);
    }
  }

  static Future<dynamic> _getData(String url) async {
    final response = await _send(http.get(
      Uri.parse(url),
      headers: await _headers(),
    ));
    return _response(response)['data'];
  }

  static Future<dynamic> _postData(
      String url, Map<String, dynamic> body) async {
    final response = await _send(http.post(
      Uri.parse(url),
      headers: await _headers(jsonContentType: true),
      body: jsonEncode(body),
    ));
    return _response(response)['data'];
  }

  static List<Map<String, dynamic>> _mapList(dynamic value) {
    if (value is! List) {
      throw const ApiException(unreadableMessage);
    }
    return value
        .whereType<Map<dynamic, dynamic>>()
        .map(Map<String, dynamic>.from)
        .toList();
  }

  /// Objek JSON dari `data`. Aksi yang tidak mengembalikan apa pun (mis.
  /// menonaktifkan 2FA) mengirim null; itu dianggap objek kosong.
  static Map<String, dynamic> _mapObject(dynamic value) {
    if (value == null) return <String, dynamic>{};
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const ApiException(unreadableMessage);
  }

  static Future<User> login(String email, String password,
      {String otp = ''}) async {
    final data = await _publicPost(ApiConstants.login, {
      'email': email,
      'password': password,
      'otp': otp
    }) as Map<String, dynamic>;
    final userData = Map<String, dynamic>.from(
      data['user'] as Map<String, dynamic>,
    )..['token'] = data['token'];
    return User.fromJson(userData);
  }

  static Future<User> register(
    String name,
    String email,
    String password,
  ) async {
    final data = await _publicPost(ApiConstants.register, {
      'name': name,
      'email': email,
      'password': password
    }) as Map<String, dynamic>;
    final userData = Map<String, dynamic>.from(
      data['user'] as Map<String, dynamic>,
    )..['token'] = data['token'];
    return User.fromJson(userData);
  }

  static Future<void> logout(String token) async {
    final response = await http
        .post(
          Uri.parse(ApiConstants.logout),
          headers: await _headers(tokenOverride: token),
        )
        .timeout(const Duration(seconds: 5));
    _response(response);
  }

  static Future<List<ServiceCategory>> getServiceCatalog(
          {bool includeInactive = false}) async =>
      _mapList(await _getData(includeInactive
              ? '${ApiConstants.serviceCatalog}?include_inactive=1'
              : ApiConstants.serviceCatalog))
          .map(ServiceCategory.fromJson)
          .toList();

  static Future<void> saveServiceCategory({
    int? id,
    required String name,
    required String description,
    required double baseFee,
    required int durationMinutes,
    required int warrantyMonths,
    bool isActive = true,
  }) =>
      _postData(ApiConstants.serviceCatalog, {
        if (id != null) 'id': id,
        'name': name,
        'description': description,
        'base_fee': baseFee,
        'default_duration_minutes': durationMinutes,
        'warranty_months': warrantyMonths,
        'is_active': isActive,
      });

  static Future<List<SerfixRequest>> getServiceRequests({
    String? status,
    int? categoryId,
    String? area,
    String? search,
    DateTime? dateFrom,
    DateTime? dateTo,
    int? limit,
    int? offset,
  }) async {
    String fmtDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final uri =
        Uri.parse(ApiConstants.serviceRequests).replace(queryParameters: {
      if (status != null && status.isNotEmpty) 'status': status,
      if (categoryId != null) 'category_id': '$categoryId',
      if (area != null && area.isNotEmpty) 'area': area,
      if (search != null && search.isNotEmpty) 'search': search,
      if (dateFrom != null) 'date_from': fmtDate(dateFrom),
      if (dateTo != null) 'date_to': fmtDate(dateTo),
      if (limit != null) 'limit': '$limit',
      if (offset != null) 'offset': '$offset',
    });
    return _mapList(await _getData(uri.toString()))
        .map(SerfixRequest.fromJson)
        .toList();
  }

  static Future<SerfixRequest> getServiceRequestDetail(int requestId) async {
    final uri = Uri.parse(ApiConstants.serviceRequests)
        .replace(queryParameters: {'id': '$requestId'});
    final data = await _getData(uri.toString());
    if (data is! Map) {
      throw const ApiException(unreadableMessage);
    }
    return SerfixRequest.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<DashboardSummary> getDashboardSummary() async {
    final data = await _getData(ApiConstants.summary);
    if (data is! Map) {
      throw const ApiException(unreadableMessage);
    }
    return DashboardSummary.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<List<SerfixTechnician>> getTechnicians({
    String? area,
    int? categoryId,
    DateTime? requestedAt,
    int? durationMinutes,
  }) async {
    final uri = Uri.parse(ApiConstants.technicians).replace(queryParameters: {
      if (area != null) 'area': area,
      if (categoryId != null) 'category_id': '$categoryId',
      if (requestedAt != null) 'requested_at': requestedAt.toIso8601String(),
      if (durationMinutes != null) 'duration_minutes': '$durationMinutes',
    });
    return _mapList(await _getData(uri.toString()))
        .map(SerfixTechnician.fromJson)
        .toList();
  }

  /// Jumlah teknisi tersedia per slot jam (tanpa identitas teknisi).
  static Future<List<SlotAvailability>> getSlotAvailability({
    required String area,
    required int categoryId,
    required DateTime date,
  }) async {
    final day = '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    final uri = Uri.parse(ApiConstants.technicians).replace(queryParameters: {
      'action': 'availability',
      'area': area,
      'category_id': '$categoryId',
      'date': day,
    });
    return _mapList(await _getData(uri.toString()))
        .map(SlotAvailability.fromJson)
        .toList();
  }

  static Future<TechnicianProfile> getTechnicianProfile(int id) async {
    final uri = Uri.parse(ApiConstants.technicians)
        .replace(queryParameters: {'action': 'profile', 'id': '$id'});
    final data = await _getData(uri.toString());
    if (data is! Map) {
      throw const ApiException(unreadableMessage);
    }
    return TechnicianProfile.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<List<StaffMember>> getStaff() async =>
      _mapList(await _getData(ApiConstants.staff))
          .map(StaffMember.fromJson)
          .toList();

  static Future<List<SerfixPart>> getParts() async =>
      _mapList(await _getData(ApiConstants.parts))
          .map(SerfixPart.fromJson)
          .toList();

  static Future<List<Warranty>> getWarranties() async =>
      _mapList(await _getData(ApiConstants.warranties))
          .map(Warranty.fromJson)
          .toList();

  static Future<List<Payment>> getPayments() async =>
      _mapList(await _getData(ApiConstants.payments))
          .map(Payment.fromJson)
          .toList();

  /// Membuat pesanan dan mengembalikan ID-nya (null bila server tidak mengirim).
  static Future<int?> createServiceRequest({
    required int categoryId,
    required String deviceName,
    required String issue,
    required String address,
    required String area,
    required DateTime scheduledAt,
    int? assetId,
    String? voucherCode,
  }) async {
    final data = await _postData(ApiConstants.serviceRequests, {
      'action': 'create',
      'category_id': categoryId,
      'device_name': deviceName,
      'issue_description': issue,
      'service_address': address,
      'service_area': area,
      'requested_at': scheduledAt.toIso8601String(),
      if (assetId != null) 'asset_id': assetId,
      if (voucherCode != null && voucherCode.trim().isNotEmpty)
        'voucher_code': voucherCode.trim(),
    });
    return data is Map ? int.tryParse('${data['id']}') : null;
  }

  static Future<void> assignServiceRequest({
    required int requestId,
    required int technicianId,
    required DateTime scheduledAt,
  }) async {
    await _postData(ApiConstants.serviceRequests, {
      'action': 'assign',
      'request_id': requestId,
      'technician_id': technicianId,
      'scheduled_at': scheduledAt.toIso8601String(),
    });
  }

  static Future<void> updateServiceRequest(int requestId, String action) async {
    await _postData(ApiConstants.serviceRequests, {
      'action': action,
      'request_id': requestId,
    });
  }

  static Future<void> updateWorkOrder(
    int requestId,
    String action, {
    String diagnosis = '',
    String description = '',
    String notes = '',
    List<Map<String, int>> parts = const [],
  }) async {
    await _postData(ApiConstants.workOrders, {
      'request_id': requestId,
      'action': action,
      'diagnosis': diagnosis,
      'work_description': description,
      'technician_notes': notes,
      'parts': parts,
    });
  }

  static Future<void> createPayment(
    int requestId,
    String method,
    String reference,
  ) async {
    await _postData(ApiConstants.payments, {
      'action': 'create',
      'request_id': requestId,
      'method': method,
      'reference': reference,
    });
  }

  static Future<void> verifyPayment(int paymentId, String decision) async {
    await _postData(ApiConstants.payments, {
      'action': 'verify',
      'payment_id': paymentId,
      'decision': decision,
    });
  }

  static Future<void> claimWarranty(int warrantyId, String description) async {
    await _postData(ApiConstants.warranties, {
      'action': 'claim',
      'warranty_id': warrantyId,
      'description': description,
    });
  }

  static Future<void> decideWarrantyClaim(
    int claimId,
    String decision,
    String notes,
  ) async {
    await _postData(ApiConstants.warranties, {
      'action': 'decide',
      'claim_id': claimId,
      'decision': decision,
      'decision_notes': notes,
    });
  }

  static Future<void> createStaff({
    required String name,
    required String email,
    required String password,
    required String role,
    String area = '',
    String phone = '',
    List<int> skills = const [],
  }) async {
    await _postData(ApiConstants.staff, {
      'name': name,
      'email': email,
      'password': password,
      'role': role,
      'service_area': area,
      'phone': phone,
      'skill_ids': skills,
    });
  }

  static Future<void> updateTechnician({
    required int id,
    required String area,
    required String phone,
    required bool isAvailable,
    required List<int> skills,
  }) async {
    await _postData(ApiConstants.staff, {
      'action': 'update_technician',
      'id': id,
      'service_area': area,
      'phone': phone,
      'is_available': isAvailable,
      'skill_ids': skills,
    });
  }

  static Future<void> savePart({
    int? id,
    required String sku,
    required String name,
    required int stock,
    required double unitPrice,
    String description = '',
    int minimumStock = 3,
  }) async {
    await _postData(ApiConstants.parts, {
      if (id != null) 'id': id,
      'sku': sku,
      'name': name,
      'stock_quantity': stock,
      'minimum_stock': minimumStock,
      'unit_price': unitPrice,
      'description': description,
    });
  }

  static Future<List<SerfixNotification>> getNotifications() async => _mapList(
          await _getData('${ApiConstants.enhancements}?action=notifications'))
      .map(SerfixNotification.fromJson)
      .toList();

  static Future<void> readNotifications({int? id}) async => _postData(
      ApiConstants.enhancements,
      {'action': 'read_notifications', if (id != null) 'id': id});

  /// Status ringan untuk polling: jumlah belum dibaca, ID notifikasi terbaru,
  /// dan `version` yang berubah setiap kali data pengajuan berubah.
  static Future<Map<String, dynamic>> getSyncState() async {
    final data = await _getData('${ApiConstants.enhancements}?action=sync');
    if (data is! Map) {
      throw const ApiException(unreadableMessage);
    }
    return Map<String, dynamic>.from(data);
  }

  static Future<List<ChatMessage>> getMessages(int requestId) async =>
      _mapList(await _getData(
              '${ApiConstants.enhancements}?action=messages&request_id=$requestId'))
          .map(ChatMessage.fromJson)
          .toList();

  static Future<void> sendMessage(int requestId, String message) async =>
      _postData(ApiConstants.enhancements,
          {'action': 'message', 'request_id': requestId, 'message': message});

  static Future<RequestTracking?> getTracking(int requestId) async {
    final data = await _getData(
        '${ApiConstants.enhancements}?action=tracking&request_id=$requestId');
    return data is Map
        ? RequestTracking.fromJson(Map<String, dynamic>.from(data))
        : null;
  }

  static Future<void> updateTracking({
    required int requestId,
    required String status,
    double? latitude,
    double? longitude,
    int? etaMinutes,
    String note = '',
  }) async =>
      _postData(ApiConstants.enhancements, {
        'action': 'tracking',
        'request_id': requestId,
        'status': status,
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
        if (etaMinutes != null) 'eta_minutes': etaMinutes,
        'note': note,
      });

  static Future<List<RequestAttachment>> getAttachments(int requestId) async =>
      _mapList(await _getData(
              '${ApiConstants.enhancements}?action=attachments&request_id=$requestId'))
          .map(RequestAttachment.fromJson)
          .toList();

  static Future<void> uploadAttachment({
    required int requestId,
    required String kind,
    required String fileName,
    required String base64,
  }) async =>
      _postData(ApiConstants.enhancements, {
        'action': 'attachment',
        'request_id': requestId,
        'kind': kind,
        'file_name': fileName,
        'base64': base64,
      });

  static Future<void> rescheduleRequest(
          int requestId, DateTime scheduledAt) async =>
      _postData(ApiConstants.enhancements, {
        'action': 'reschedule',
        'request_id': requestId,
        'scheduled_at': scheduledAt.toIso8601String(),
      });

  static Future<ServiceReview?> getReview(int requestId) async {
    final data = await _getData(
        '${ApiConstants.enhancements}?action=review&request_id=$requestId');
    return data is Map
        ? ServiceReview.fromJson(Map<String, dynamic>.from(data))
        : null;
  }

  static Future<void> saveReview(
          int requestId, int rating, String review) async =>
      _postData(ApiConstants.enhancements, {
        'action': 'review',
        'request_id': requestId,
        'rating': rating,
        'review': review,
      });

  static Future<GatewayTransaction> createGatewayPayment(
    int requestId,
    String provider,
  ) async {
    final data = await _postData(ApiConstants.payments, {
      'action': 'gateway_create',
      'request_id': requestId,
      'provider': provider,
    });
    if (data is! Map) {
      throw const ApiException(unreadableMessage);
    }
    return GatewayTransaction.fromJson(Map<String, dynamic>.from(data));
  }

  static Future<void> registerPushDevice(String token, String platform,
          {String? previousToken}) =>
      _postData(ApiConstants.enhancements, {
        'action': 'register_push',
        'token': token,
        'platform': platform,
        if (previousToken != null && previousToken != token)
          'previous_token': previousToken,
      });

  static Future<void> unregisterPushDevice(String token) => _postData(
      ApiConstants.enhancements, {'action': 'unregister_push', 'token': token});

  static Future<List<CustomerAsset>> getAssets() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=assets'))
          .map(CustomerAsset.fromJson)
          .toList();

  static Future<UserProfile> getProfile() async {
    final data = await _getData('${ApiConstants.enhancements}?action=profile');
    return data is Map
        ? UserProfile.fromJson(Map<String, dynamic>.from(data))
        : const UserProfile(id: 0);
  }

  static Future<void> saveProfile(
          String name, String phone, String emergencyPhone) =>
      _postData(ApiConstants.enhancements, {
        'action': 'profile',
        'name': name,
        'phone': phone,
        'emergency_phone': emergencyPhone,
      });

  static Future<Map<String, dynamic>> setTwoFactor(bool enabled) async =>
      _mapObject(await _postData(ApiConstants.enhancements,
          {'action': 'two_factor', 'enabled': enabled}));

  static Future<List<CustomerAddress>> getAddresses() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=addresses'))
          .map(CustomerAddress.fromJson)
          .toList();

  static Future<void> saveAddress(Map<String, dynamic> address) =>
      _postData(ApiConstants.enhancements, {...address, 'action': 'address'});

  static Future<void> deleteAddress(int addressId) => _postData(
      ApiConstants.enhancements,
      {'action': 'delete_address', 'address_id': addressId});

  static Future<List<Voucher>> getVouchers() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=vouchers'))
          .map(Voucher.fromJson)
          .toList();

  static Future<VoucherValidation> validateVoucher(
          String code, double amount) async =>
      VoucherValidation.fromJson(_mapObject(await _getData(
          '${ApiConstants.enhancements}?action=validate_voucher&code=${Uri.encodeQueryComponent(code)}&amount=$amount')));

  static Future<void> saveVoucher(Map<String, dynamic> voucher) =>
      _postData(ApiConstants.enhancements, {...voucher, 'action': 'voucher'});

  static Future<LoyaltySummary> getLoyalty() async =>
      LoyaltySummary.fromJson(_mapObject(
          await _getData('${ApiConstants.enhancements}?action=loyalty')));

  static Future<Map<String, dynamic>> redeemLoyalty(int points) async =>
      _mapObject(await _postData(ApiConstants.enhancements,
          {'action': 'redeem_loyalty', 'points': points}));

  static Future<ReferralInfo> getReferral() async =>
      ReferralInfo.fromJson(_mapObject(
          await _getData('${ApiConstants.enhancements}?action=referral')));

  static Future<void> useReferral(String code) => _postData(
      ApiConstants.enhancements, {'action': 'referral_use', 'code': code});

  static Future<List<MaintenanceSubscription>> getSubscriptions() async =>
      _mapList(await _getData(
              '${ApiConstants.enhancements}?action=subscriptions'))
          .map(MaintenanceSubscription.fromJson)
          .toList();

  static Future<void> saveSubscription(Map<String, dynamic> subscription) =>
      _postData(ApiConstants.enhancements,
          {...subscription, 'action': 'subscription'});

  static Future<List<CancellationRequest>> getCancellations() async => _mapList(
          await _getData('${ApiConstants.enhancements}?action=cancellations'))
      .map(CancellationRequest.fromJson)
      .toList();

  static Future<void> requestCancellation(int requestId, String reason) =>
      _postData(ApiConstants.enhancements, {
        'action': 'cancellation',
        'request_id': requestId,
        'reason': reason,
      });

  static Future<void> decideCancellation(int cancellationId, String decision,
          double refundAmount, String notes) =>
      _postData(ApiConstants.enhancements, {
        'action': 'decide_cancellation',
        'cancellation_id': cancellationId,
        'decision': decision,
        'refund_amount': refundAmount,
        'notes': notes,
      });

  static Future<List<Refund>> getRefunds() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=refunds'))
          .map(Refund.fromJson)
          .toList();

  static Future<void> processRefund(
          int refundId, String status, String reference) =>
      _postData(ApiConstants.enhancements, {
        'action': 'process_refund',
        'refund_id': refundId,
        'status': status,
        'reference': reference,
      });

  static Future<List<AttendanceRecord>> getAttendance() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=attendance'))
          .map(AttendanceRecord.fromJson)
          .toList();

  static Future<void> attendanceCheckin(
          {double? latitude, double? longitude}) =>
      _postData(ApiConstants.enhancements, {
        'action': 'attendance_checkin',
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      });

  static Future<void> attendanceCheckout(
          {double? latitude, double? longitude}) =>
      _postData(ApiConstants.enhancements, {
        'action': 'attendance_checkout',
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      });

  static Future<List<ShiftAssignment>> getShifts() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=shifts'))
          .map(ShiftAssignment.fromJson)
          .toList();

  static Future<void> saveShift({
    required String name,
    required String startsAt,
    required String endsAt,
    required List<String> days,
    required int technicianId,
    required String workDate,
  }) =>
      _postData(ApiConstants.enhancements, {
        'action': 'shift',
        'name': name,
        'starts_at': startsAt,
        'ends_at': endsAt,
        'days': days,
        'technician_id': technicianId,
        'work_date': workDate,
      });

  static Future<TechnicianRoute?> getRoute(
      {String date = '', int? technicianId}) async {
    final uri = Uri.parse(ApiConstants.enhancements).replace(
      queryParameters: {
        'action': 'routes',
        if (date.isNotEmpty) 'date': date,
        if (technicianId != null) 'technician_id': '$technicianId',
      },
    );
    final data = await _getData(uri.toString());
    return data is Map
        ? TechnicianRoute.fromJson(Map<String, dynamic>.from(data))
        : null;
  }

  static Future<void> saveRoute({
    required int technicianId,
    required String routeDate,
    required List<dynamic> sequence,
    double? distanceKm,
  }) =>
      _postData(ApiConstants.enhancements, {
        'action': 'route',
        'technician_id': technicianId,
        'route_date': routeDate,
        'sequence': sequence,
        if (distanceKm != null) 'distance_km': distanceKm,
      });

  static Future<List<AuditLogEntry>> getAuditLogs() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=audit'))
          .map(AuditLogEntry.fromJson)
          .toList();

  static Future<List<BackupJob>> getBackups() async =>
      _mapList(await _getData('${ApiConstants.enhancements}?action=backups'))
          .map(BackupJob.fromJson)
          .toList();

  static Future<Map<String, dynamic>> triggerBackup() async => _mapObject(
      await _postData(ApiConstants.enhancements, {'action': 'backup'}));

  static Future<List<Map<String, dynamic>>> getReports(
      {String from = '', String to = '', String format = 'json'}) async {
    final uri = Uri.parse(ApiConstants.enhancements).replace(
      queryParameters: {
        'action': 'reports',
        'format': format,
        if (from.isNotEmpty) 'from': from,
        if (to.isNotEmpty) 'to': to,
      },
    );
    return _mapList(await _getData(uri.toString()));
  }

  static Future<Map<String, dynamic>> exportReportsCsv(
      {required String from, required String to}) async {
    final uri = Uri.parse(ApiConstants.enhancements).replace(
      queryParameters: {
        'action': 'reports',
        'format': 'csv',
        'from': from,
        'to': to,
      },
    );
    return _mapObject(await _getData(uri.toString()));
  }

  static Future<void> saveAsset({
    int? assetId,
    required String name,
    int? categoryId,
    String brand = '',
    String model = '',
    String serialNumber = '',
    String nextServiceAt = '',
    String notes = '',
  }) =>
      _postData(ApiConstants.enhancements, {
        'action': 'asset',
        if (assetId != null) 'asset_id': assetId,
        'name': name,
        if (categoryId != null) 'category_id': categoryId,
        'brand': brand,
        'model': model,
        'serial_number': serialNumber,
        'next_service_at': nextServiceAt,
        'notes': notes,
      });

  static Future<void> deleteAsset(int assetId) => _postData(
      ApiConstants.enhancements,
      {'action': 'delete_asset', 'asset_id': assetId});

  static Future<List<AssetServiceRecord>> getAssetHistory(int assetId) async =>
      _mapList(await _getData(
              '${ApiConstants.enhancements}?action=asset_history&asset_id=$assetId'))
          .map(AssetServiceRecord.fromJson)
          .toList();

  static Future<Invoice?> getInvoice(int requestId) async {
    final data = await _getData(
        '${ApiConstants.enhancements}?action=invoice&request_id=$requestId');
    return data is Map
        ? Invoice.fromJson(Map<String, dynamic>.from(data))
        : null;
  }

  static Future<List<RescheduleProposal>> getReschedules(int requestId) async =>
      _mapList(await _getData(
              '${ApiConstants.enhancements}?action=reschedules&request_id=$requestId'))
          .map(RescheduleProposal.fromJson)
          .toList();

  static Future<void> proposeReschedule({
    required int requestId,
    required DateTime scheduledAt,
    String reason = '',
  }) =>
      _postData(ApiConstants.enhancements, {
        'action': 'propose_reschedule',
        'request_id': requestId,
        'scheduled_at': scheduledAt.toIso8601String(),
        'reason': reason,
      });

  static Future<void> respondReschedule({
    required int requestId,
    required int proposalId,
    required String decision,
  }) =>
      _postData(ApiConstants.enhancements, {
        'action': 'respond_reschedule',
        'request_id': requestId,
        'proposal_id': proposalId,
        'decision': decision,
      });

  static Future<List<TechnicianPerformance>> getTechnicianReport() async =>
      _mapList(await _getData(
              '${ApiConstants.enhancements}?action=technician_report'))
          .map(TechnicianPerformance.fromJson)
          .toList();

  static Future<Map<String, dynamic>> syncOfflineMutations(
      List<Map<String, dynamic>> mutations) async {
    final syncedIds = <String>[];
    final failed = <Map<String, dynamic>>[];

    for (final mutation in mutations) {
      final id = mutation['id']?.toString().trim() ?? '';
      final endpoint = mutation['endpoint']?.toString().trim() ?? '';
      final payload = mutation['payload'];
      if (id.isEmpty || endpoint.isEmpty || payload is! Map) {
        failed.add({
          'id': id,
          'message': 'Data perubahan offline tidak valid.',
        });
        continue;
      }

      try {
        final uri = Uri.parse(endpoint);
        final target = uri.hasScheme
            ? uri
            : Uri.parse(
                '${ApiConstants.baseUrl}/${endpoint.replaceFirst(RegExp(r'^/+'), '')}');
        final response = await _send(http.post(
          target,
          headers: await _headers(jsonContentType: true),
          body: jsonEncode(Map<String, dynamic>.from(payload)),
        ));
        _response(response);
        syncedIds.add(id);
      } catch (error) {
        failed.add({
          'id': id,
          'message': error.toString(),
        });
      }
    }

    return {
      'synced_ids': syncedIds,
      'failed': failed,
    };
  }

  static Future<void> requestPasswordOtp(String email) =>
      _publicPost(ApiConstants.password, {'action': 'request', 'email': email});

  static Future<void> resetPassword({
    required String email,
    required String otp,
    required String password,
  }) =>
      _publicPost(ApiConstants.password, {
        'action': 'reset',
        'email': email,
        'otp': otp,
        'password': password
      });

  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      _postData(ApiConstants.password, {
        'action': 'change',
        'current_password': currentPassword,
        'new_password': newPassword,
      });

  static Future<void> deleteAccount(String password) => _postData(
      ApiConstants.enhancements,
      {'action': 'delete_account', 'password': password});

  static Future<List<ServiceArea>> getServiceAreas() async =>
      _mapList(await _getData(ApiConstants.areas))
          .map(ServiceArea.fromJson)
          .toList();

  static Future<void> saveServiceArea({
    int? id,
    required String name,
    required int radiusKm,
    required double travelFee,
    required String openingTime,
    required String closingTime,
    required String operatingDays,
  }) =>
      _postData(ApiConstants.areas, {
        if (id != null) 'id': id,
        'name': name,
        'radius_km': radiusKm,
        'travel_fee': travelFee,
        'opening_time': openingTime,
        'closing_time': closingTime,
        'operating_days': operatingDays,
      });

  static Future<List<StockTransaction>> getStockTransactions() async =>
      _mapList(await _getData('${ApiConstants.parts}?action=transactions'))
          .map(StockTransaction.fromJson)
          .toList();

  static Future<void> adjustStock({
    required int partId,
    required String type,
    required int quantity,
    required double unitCost,
    String reference = '',
    String notes = '',
  }) =>
      _postData(ApiConstants.parts, {
        'action': 'stock_adjust',
        'part_id': partId,
        'type': type,
        'quantity': quantity,
        'unit_cost': unitCost,
        'reference': reference,
        'notes': notes,
      });
}
