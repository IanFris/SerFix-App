import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/serfix_models.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/push_service.dart';
import '../services/session_service.dart';

export '../models/serfix_models.dart';

/// Status notifikasi push di perangkat ini, untuk ditampilkan di Pengaturan.
enum PushStatus {
  /// Pendaftaran perangkat sedang diproses.
  checking,

  /// Perangkat terdaftar dan menerima push.
  active,

  /// Dimatikan pengguna di Pengaturan.
  disabled,

  /// Izin notifikasi ditolak di pengaturan sistem.
  permissionDenied,

  /// Firebase belum dikonfigurasi pada build ini.
  notConfigured,

  /// Platform tidak mendukung push (mis. Windows, web).
  unsupported,

  /// Gagal mendaftarkan perangkat ke server.
  error,
}

class SerfixProvider extends ChangeNotifier {
  SerfixProvider({
    this.pollInterval = const Duration(seconds: 15),
    PushMessaging? push,
  }) : _push = push ?? FirebasePushMessaging.instance;

  /// Interval sinkronisasi saat aplikasi aktif. Saat gagal, jeda bertambah
  /// (backoff) hingga [_maxPollInterval].
  final Duration pollInterval;
  static const _maxPollInterval = Duration(minutes: 2);

  User? _user;
  List<ServiceCategory> _categories = [];
  List<SerfixRequest> _requests = [];
  List<SerfixTechnician> _technicians = [];
  List<SerfixPart> _parts = [];
  List<Map<String, dynamic>> _warranties = [];
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _staff = [];
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _assets = [];
  List<Map<String, dynamic>> _technicianReport = [];
  Map<String, dynamic> _summary = {};
  bool _isLoading = false;
  String? _errorMessage;

  // --- Sinkronisasi real-time (polling) ---
  Timer? _pollTimer;
  bool _polling = false;
  bool _realtimeActive = false;
  int _pollFailures = 0;
  String? _syncVersion;
  int _latestNotificationId = 0;
  bool _notificationsPrimed = false;
  int? _serverUnreadCount;
  DateTime? _lastSyncedAt;
  final _incoming = StreamController<List<Map<String, dynamic>>>.broadcast();
  bool _disposed = false;

  // --- Notifikasi push ---
  final PushMessaging _push;
  PushStatus _pushStatus = PushStatus.checking;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<Map<String, dynamic>>? _pushMessageSub;
  StreamSubscription<Map<String, dynamic>>? _pushOpenedSub;
  final _openedPush = StreamController<Map<String, dynamic>>.broadcast();

  SerfixRole get role => switch (_user?.role) {
        'technician' => SerfixRole.technician,
        'admin' => SerfixRole.admin,
        'manager' => SerfixRole.manager,
        _ => SerfixRole.customer,
      };
  List<ServiceCategory> get categories => List.unmodifiable(_categories);
  List<SerfixRequest> get requests => List.unmodifiable(_requests);
  List<SerfixTechnician> get technicians => List.unmodifiable(_technicians);
  List<SerfixPart> get parts => List.unmodifiable(_parts);
  List<Map<String, dynamic>> get warranties => List.unmodifiable(_warranties);
  List<Map<String, dynamic>> get payments => List.unmodifiable(_payments);
  List<Map<String, dynamic>> get staff => List.unmodifiable(_staff);
  List<Map<String, dynamic>> get notifications =>
      List.unmodifiable(_notifications);
  List<Map<String, dynamic>> get assets => List.unmodifiable(_assets);
  List<Map<String, dynamic>> get technicianReport =>
      List.unmodifiable(_technicianReport);
  Map<String, dynamic> get summary => Map.unmodifiable(_summary);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  /// Jumlah notifikasi belum dibaca (dari server bila tersedia).
  int get unreadCount =>
      _serverUnreadCount ?? _notifications.where(isUnread).length;

  /// Notifikasi baru yang masuk selama aplikasi terbuka, untuk ditampilkan
  /// sebagai pemberitahuan in-app.
  Stream<List<Map<String, dynamic>>> get incomingNotifications =>
      _incoming.stream;

  PushStatus get pushStatus => _pushStatus;

  /// Notifikasi push yang diketuk pengguna saat aplikasi di latar belakang;
  /// berisi `id`, `type`, dan `service_request_id` untuk navigasi.
  Stream<Map<String, dynamic>> get openedPushNotifications =>
      _openedPush.stream;

  static bool isUnread(Map<String, dynamic> item) =>
      item['is_read'] == 0 ||
      item['is_read'] == false ||
      item['is_read'] == '0';

  static int _asInt(Object? value) =>
      value is int ? value : int.tryParse('$value') ?? 0;

  Future<void> load(User user) async {
    stopRealtime();
    _user = user;
    _syncVersion = null;
    _latestNotificationId = 0;
    _notificationsPrimed = false;
    _serverUnreadCount = null;
    await refresh();
    if (!user.isGuest) {
      unawaited(_setupPush());
      startRealtime();
    }
  }

  Future<void> refresh({bool silent = false}) async {
    if (_user == null || _user!.isGuest) {
      _categories = [];
      _requests = [];
      _technicians = [];
      _parts = [];
      _warranties = [];
      _payments = [];
      _staff = [];
      _notifications = [];
      _assets = [];
      _technicianReport = [];
      _summary = {};
      _errorMessage = null;
      _serverUnreadCount = null;
      _notify();
      return;
    }
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      _notify();
    }
    try {
      final results = await Future.wait([
        ApiService.getServiceCatalog(),
        ApiService.getServiceRequests(),
        ApiService.getDashboardSummary(),
        // Versi diambil bersamaan dengan data; bila endpoint sync belum
        // tersedia, refresh tetap berjalan.
        ApiService.getSyncState()
            .then<Map<String, dynamic>?>((value) => value)
            .catchError((Object _) => null),
      ]);
      final categories = results[0] as List<ServiceCategory>;
      final requests = results[1] as List<SerfixRequest>;
      final summary = results[2] as Map<String, dynamic>;
      final syncState = results[3] as Map<String, dynamic>?;
      final notifications = await ApiService.getNotifications();
      var technicians = _technicians;
      var parts = _parts;
      var warranties = _warranties;
      var payments = _payments;
      var staff = _staff;
      var assets = _assets;
      var technicianReport = _technicianReport;
      if (role == SerfixRole.admin || role == SerfixRole.manager) {
        technicians = await ApiService.getTechnicians();
        parts = await ApiService.getParts();
        warranties = await ApiService.getWarranties();
        payments = await ApiService.getPayments();
        if (role == SerfixRole.admin) {
          staff = await ApiService.getStaff();
        }
        technicianReport = await ApiService.getTechnicianReport();
      } else if (role == SerfixRole.technician) {
        parts = await ApiService.getParts();
      } else {
        warranties = await ApiService.getWarranties();
        assets = await ApiService.getAssets();
      }
      // Terapkan sekaligus agar UI tidak menampilkan data setengah diperbarui.
      _categories = categories;
      _requests = requests;
      _summary = summary;
      _notifications = notifications;
      _technicians = technicians;
      _parts = parts;
      _warranties = warranties;
      _payments = payments;
      _staff = staff;
      _assets = assets;
      _technicianReport = technicianReport;
      _errorMessage = null;
      _lastSyncedAt = DateTime.now();
      _applyNotificationState(syncState);
      await SessionService.saveSerfixCache({
        'requests': _requests.map((item) => item.toJson()).toList(),
        'categories': _categories.map((item) => item.toJson()).toList(),
        'summary': _summary,
        'notifications': _notifications,
        'assets': _assets,
        'technicianReport': _technicianReport,
      });
    } catch (error) {
      // Refresh di latar belakang yang gagal tidak mengganti data yang tampil.
      if (silent) rethrow;
      final cached = await SessionService.getSerfixCache();
      if (cached != null) {
        _requests = (cached['requests'] as List? ?? [])
            .whereType<Map>()
            .map((item) =>
                SerfixRequest.fromJson(Map<String, dynamic>.from(item)))
            .toList();
        _categories = (cached['categories'] as List? ?? [])
            .whereType<Map>()
            .map((item) =>
                ServiceCategory.fromJson(Map<String, dynamic>.from(item)))
            .toList();
        _summary = Map<String, dynamic>.from(cached['summary'] as Map? ?? {});
        _notifications = (cached['notifications'] as List? ?? [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList();
        _assets = (cached['assets'] as List? ?? [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList();
        _technicianReport = (cached['technicianReport'] as List? ?? [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .toList();
        _errorMessage =
            'Mode offline: menampilkan data terakhir yang tersimpan.';
      } else {
        _errorMessage = error.toString();
      }
    } finally {
      if (!silent) _isLoading = false;
      _notify();
    }
  }

  void _applyNotificationState(Map<String, dynamic>? syncState) {
    final latestLoaded = _notifications.fold<int>(
        0, (max, item) => _asInt(item['id']) > max ? _asInt(item['id']) : max);
    if (latestLoaded > _latestNotificationId) {
      _latestNotificationId = latestLoaded;
    }
    _notificationsPrimed = true;
    if (syncState != null) {
      _syncVersion = syncState['version']?.toString();
      _serverUnreadCount = _asInt(syncState['unread_count']);
    } else {
      _serverUnreadCount = null;
    }
  }

  // ------------------------------------------------------------------
  // Real-time: polling ringan ke endpoint sync selama aplikasi aktif.
  // ------------------------------------------------------------------

  /// Mulai sinkronisasi berkala (dipanggil setelah login).
  void startRealtime() {
    if (_user == null || _user!.isGuest || _disposed) return;
    _realtimeActive = true;
    _pollFailures = 0;
    _scheduleNextPoll(pollInterval);
  }

  /// Hentikan sementara (aplikasi ke latar belakang).
  void pauseRealtime() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Lanjutkan dan langsung periksa pembaruan (aplikasi kembali aktif).
  void resumeRealtime() {
    if (_realtimeActive) _scheduleNextPoll(Duration.zero);
  }

  void stopRealtime() {
    _realtimeActive = false;
    pauseRealtime();
  }

  void _scheduleNextPoll(Duration delay) {
    _pollTimer?.cancel();
    if (!_realtimeActive || _disposed) return;
    _pollTimer = Timer(delay, () async {
      await checkForUpdates();
      if (!_realtimeActive || _disposed) return;
      final factor = 1 << _pollFailures.clamp(0, 3);
      final next = pollInterval * factor;
      _scheduleNextPoll(next > _maxPollInterval ? _maxPollInterval : next);
    });
  }

  /// Satu putaran sinkronisasi. Memuat ulang data hanya bila server
  /// melaporkan perubahan; notifikasi baru diteruskan ke [incomingNotifications].
  Future<void> checkForUpdates() async {
    if (_polling || _isLoading || _user == null || _user!.isGuest) return;
    _polling = true;
    try {
      final state = await ApiService.getSyncState();
      _pollFailures = 0;
      var changed = false;

      final latest = _asInt(state['latest_notification_id']);
      if (latest > _latestNotificationId) {
        final previous = _latestNotificationId;
        _notifications = await ApiService.getNotifications();
        _latestNotificationId = latest;
        final fresh = _notifications
            .where((item) => _asInt(item['id']) > previous && isUnread(item))
            .toList();
        if (_notificationsPrimed && fresh.isNotEmpty && !_incoming.isClosed) {
          _incoming.add(fresh);
        }
        _notificationsPrimed = true;
        changed = true;
      }

      final unread = _asInt(state['unread_count']);
      if (unread != _serverUnreadCount) {
        _serverUnreadCount = unread;
        changed = true;
      }

      final version = state['version']?.toString();
      final recovering = _errorMessage != null;
      if (recovering || (_syncVersion != null && version != _syncVersion)) {
        await refresh(silent: true);
        changed = true;
      }
      _syncVersion = version;
      _lastSyncedAt = DateTime.now();
      if (changed) _notify();
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        stopRealtime(); // sesi berakhir; tidak perlu terus mencoba
      } else {
        _pollFailures++;
      }
    } catch (_) {
      _pollFailures++;
    } finally {
      _polling = false;
    }
  }

  // ------------------------------------------------------------------
  // Notifikasi push (FCM). Push hanya pemicu: data tetap diambil lewat
  // sinkronisasi biasa, sehingga notifikasi in-app dan push selalu sama.
  // ------------------------------------------------------------------

  Future<void> _setupPush() async {
    if (!_push.isAvailable) {
      _pushStatus = _push.isSupportedPlatform
          ? PushStatus.notConfigured
          : PushStatus.unsupported;
      _notify();
      return;
    }
    _listenPush();
    if (!await SessionService.isPushEnabled()) {
      _pushStatus = PushStatus.disabled;
      _notify();
      return;
    }
    await _registerCurrentToken();
  }

  bool get _hasSession => _user != null && !_user!.isGuest && !_disposed;

  Future<void> _registerCurrentToken() async {
    _pushStatus = PushStatus.checking;
    _notify();
    try {
      final token = await _push.requestPermissionAndGetToken();
      if (token == null || token.isEmpty) {
        _pushStatus = PushStatus.permissionDenied;
        return;
      }
      if (!_hasSession) return;
      await registerPushDevice(token, _push.platformName);
      _pushStatus = PushStatus.active;
    } catch (error) {
      debugPrint('Push: pendaftaran perangkat gagal: $error');
      _pushStatus = PushStatus.error;
    } finally {
      _notify();
    }
  }

  void _listenPush() {
    _tokenRefreshSub ??= _push.onTokenRefresh.listen((token) async {
      if (!_hasSession || !await SessionService.isPushEnabled()) return;
      try {
        await registerPushDevice(token, _push.platformName);
        _pushStatus = PushStatus.active;
      } catch (error) {
        debugPrint('Push: token baru gagal didaftarkan: $error');
        _pushStatus = PushStatus.error;
      }
      _notify();
    });
    // Saat aplikasi terbuka, sistem tidak menampilkan push; sinkronisasi
    // langsung memunculkan pemberitahuan in-app lewat [incomingNotifications].
    _pushMessageSub ??= _push.onForegroundMessage.listen((_) {
      if (_hasSession) unawaited(checkForUpdates());
    });
    _pushOpenedSub ??= _push.onMessageOpened.listen((data) {
      if (!_hasSession) return;
      unawaited(checkForUpdates());
      if (!_openedPush.isClosed) _openedPush.add(pushDataToNotification(data));
    });
  }

  /// Notifikasi push yang membuka aplikasi dari kondisi tertutup, bila ada.
  Future<Map<String, dynamic>?> takeInitialPushNotification() async {
    if (!_push.isAvailable) return null;
    try {
      final data = await _push.takeInitialMessage();
      return data == null || data.isEmpty ? null : pushDataToNotification(data);
    } catch (_) {
      return null;
    }
  }

  /// Mengaktifkan/menonaktifkan push dari Pengaturan. Saat dimatikan,
  /// perangkat dihapus dari server lebih dulu; bila gagal (mis. offline),
  /// pilihan tidak disimpan dan error diteruskan ke pemanggil.
  Future<void> setPushEnabled(bool enabled) async {
    if (enabled) {
      await SessionService.setPushEnabled(true);
      if (!_push.isAvailable) return;
      _listenPush();
      await _registerCurrentToken();
      return;
    }
    await unregisterPushDevice();
    await SessionService.setPushEnabled(false);
    _pushStatus = PushStatus.disabled;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopRealtime();
    _incoming.close();
    _tokenRefreshSub?.cancel();
    _pushMessageSub?.cancel();
    _pushOpenedSub?.cancel();
    _openedPush.close();
    super.dispose();
  }

  Future<int?> createRequest({
    required int categoryId,
    required String deviceName,
    required String issue,
    required String address,
    required String area,
    required DateTime scheduledAt,
    int? assetId,
    String? voucherCode,
  }) async {
    final id = await ApiService.createServiceRequest(
      categoryId: categoryId,
      deviceName: deviceName,
      issue: issue,
      address: address,
      area: area,
      scheduledAt: scheduledAt,
      assetId: assetId,
      voucherCode: voucherCode,
    );
    await refresh();
    return id;
  }

  Future<void> assignRequest({
    required int requestId,
    required int technicianId,
    required DateTime scheduledAt,
  }) async {
    await ApiService.assignServiceRequest(
      requestId: requestId,
      technicianId: technicianId,
      scheduledAt: scheduledAt,
    );
    await refresh();
  }

  Future<List<SerfixTechnician>> findAvailableTechnicians(
    SerfixRequest request,
    DateTime scheduledAt,
  ) =>
      ApiService.getTechnicians(
        area: request.area,
        categoryId: request.categoryId,
        requestedAt: scheduledAt,
        durationMinutes: request.durationMinutes,
      );

  Future<void> approveEstimate(int requestId) async {
    await ApiService.updateServiceRequest(requestId, 'approve_estimate');
    await refresh();
  }

  Future<void> cancelRequest(int requestId) async {
    await ApiService.updateServiceRequest(requestId, 'cancel');
    await refresh();
  }

  Future<void> startWork(int requestId) async {
    await ApiService.updateWorkOrder(requestId, 'start');
    await refresh();
  }

  Future<void> saveWorkOrder({
    required int requestId,
    required String diagnosis,
    required String description,
    required String notes,
    required List<Map<String, int>> parts,
  }) async {
    await ApiService.updateWorkOrder(
      requestId,
      'save',
      diagnosis: diagnosis,
      description: description,
      notes: notes,
      parts: parts,
    );
    await refresh();
  }

  Future<void> completeWork(int requestId) async {
    await ApiService.updateWorkOrder(requestId, 'complete');
    await refresh();
  }

  Future<void> createPayment(
    int requestId,
    String method,
    String reference,
  ) async {
    await ApiService.createPayment(requestId, method, reference);
    await refresh();
  }

  Future<void> verifyPayment(int paymentId, String decision) async {
    await ApiService.verifyPayment(paymentId, decision);
    await refresh();
  }

  Future<void> claimWarranty(int warrantyId, String description) async {
    await ApiService.claimWarranty(warrantyId, description);
    await refresh();
  }

  Future<void> decideWarrantyClaim(
    int claimId,
    String decision,
    String notes,
  ) async {
    await ApiService.decideWarrantyClaim(claimId, decision, notes);
    await refresh();
  }

  Future<void> createStaff({
    required String name,
    required String email,
    required String password,
    required String role,
    String area = '',
    String phone = '',
    List<int> skills = const [],
  }) async {
    await ApiService.createStaff(
      name: name,
      email: email,
      password: password,
      role: role,
      area: area,
      phone: phone,
      skills: skills,
    );
    await refresh();
  }

  Future<void> updateTechnician({
    required int id,
    required String area,
    required String phone,
    required bool isAvailable,
    required List<int> skills,
  }) async {
    await ApiService.updateTechnician(
      id: id,
      area: area,
      phone: phone,
      isAvailable: isAvailable,
      skills: skills,
    );
    await refresh();
  }

  /// Tandai semua (atau satu, bila [id] diisi) notifikasi sebagai dibaca.
  /// Tampilan diperbarui lebih dulu agar badge langsung berubah.
  Future<void> readNotifications({int? id}) async {
    final before = _notifications;
    final unreadBefore = _serverUnreadCount;
    final wasUnread = before.any(
        (item) => (id == null || _asInt(item['id']) == id) && isUnread(item));
    if (!wasUnread) return;
    _notifications = [
      for (final item in _notifications)
        if (id == null || _asInt(item['id']) == id)
          {...item, 'is_read': 1}
        else
          item,
    ];
    if (_serverUnreadCount != null) {
      _serverUnreadCount =
          id == null ? 0 : (_serverUnreadCount! - 1).clamp(0, 1 << 30);
    }
    _notify();
    try {
      await ApiService.readNotifications(id: id);
    } catch (_) {
      _notifications = before;
      _serverUnreadCount = unreadBefore;
      _notify();
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> getMessages(int requestId) =>
      ApiService.getMessages(requestId);

  Future<void> sendMessage(int requestId, String message) =>
      ApiService.sendMessage(requestId, message);

  Future<Map<String, dynamic>?> getTracking(int requestId) =>
      ApiService.getTracking(requestId);

  Future<void> updateTracking({
    required int requestId,
    required String status,
    double? latitude,
    double? longitude,
    int? etaMinutes,
    String note = '',
  }) =>
      ApiService.updateTracking(
        requestId: requestId,
        status: status,
        latitude: latitude,
        longitude: longitude,
        etaMinutes: etaMinutes,
        note: note,
      );

  Future<List<Map<String, dynamic>>> getAttachments(int requestId) =>
      ApiService.getAttachments(requestId);

  Future<void> uploadAttachment({
    required int requestId,
    required String kind,
    required String fileName,
    required String base64,
  }) =>
      ApiService.uploadAttachment(
        requestId: requestId,
        kind: kind,
        fileName: fileName,
        base64: base64,
      );

  Future<void> rescheduleRequest(int requestId, DateTime scheduledAt) async {
    await ApiService.rescheduleRequest(requestId, scheduledAt);
    await refresh();
  }

  Future<Map<String, dynamic>?> getReview(int requestId) =>
      ApiService.getReview(requestId);

  Future<void> saveReview(int requestId, int rating, String review) =>
      ApiService.saveReview(requestId, rating, review);

  Future<void> savePart({
    int? id,
    required String sku,
    required String name,
    required int stock,
    required double unitPrice,
    String description = '',
    int minimumStock = 3,
  }) async {
    await ApiService.savePart(
      id: id,
      sku: sku,
      name: name,
      stock: stock,
      unitPrice: unitPrice,
      description: description,
      minimumStock: minimumStock,
    );
    await refresh();
  }

  Future<Map<String, dynamic>> createGatewayPayment(
          int requestId, String provider) =>
      ApiService.createGatewayPayment(requestId, provider);

  Future<void> registerPushDevice(String token, String platform) async {
    final previous = await SessionService.getPushToken();
    await ApiService.registerPushDevice(token, platform,
        previousToken: previous);
    await SessionService.savePushToken(token);
  }

  Future<void> unregisterPushDevice() async {
    final token = await SessionService.getPushToken();
    if (token != null && token.isNotEmpty) {
      await ApiService.unregisterPushDevice(token);
      await SessionService.savePushToken('');
    }
  }

  Future<List<Map<String, dynamic>>> getAssets() => ApiService.getAssets();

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

  Future<List<Map<String, dynamic>>> getAssetHistory(int assetId) =>
      ApiService.getAssetHistory(assetId);

  Future<Map<String, dynamic>?> getInvoice(int requestId) =>
      ApiService.getInvoice(requestId);

  Future<List<Map<String, dynamic>>> getReschedules(int requestId) =>
      ApiService.getReschedules(requestId);

  Future<void> proposeReschedule({
    required int requestId,
    required DateTime scheduledAt,
    String reason = '',
  }) =>
      ApiService.proposeReschedule(
          requestId: requestId, scheduledAt: scheduledAt, reason: reason);

  Future<void> respondReschedule({
    required int requestId,
    required int proposalId,
    required String decision,
  }) =>
      ApiService.respondReschedule(
          requestId: requestId, proposalId: proposalId, decision: decision);

  Future<void> syncOfflineMutations(
      List<Map<String, dynamic>> mutations) async {
    final result = await ApiService.syncOfflineMutations(mutations);
    final syncedIds =
        (result['synced_ids'] as List? ?? []).map((id) => id.toString());
    await SessionService.removeSerfixMutations(syncedIds);
    final failed = result['failed'] as List? ?? [];
    if (failed.isNotEmpty) {
      throw ApiException(
        '${failed.length} perubahan offline belum berhasil disinkronkan.',
      );
    }
  }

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

  Future<List<ServiceCategory>> getAdminCatalog() =>
      ApiService.getServiceCatalog(includeInactive: true);

  Future<void> saveServiceCategory({
    int? id,
    required String name,
    required String description,
    required double baseFee,
    required int durationMinutes,
    required int warrantyMonths,
    bool isActive = true,
  }) async {
    await ApiService.saveServiceCategory(
      id: id,
      name: name,
      description: description,
      baseFee: baseFee,
      durationMinutes: durationMinutes,
      warrantyMonths: warrantyMonths,
      isActive: isActive,
    );
    await refresh();
  }

  Future<List<Map<String, dynamic>>> getSlotAvailability({
    required String area,
    required int categoryId,
    required DateTime date,
  }) =>
      ApiService.getSlotAvailability(
          area: area, categoryId: categoryId, date: date);

  Future<Map<String, dynamic>> getTechnicianProfile(int id) =>
      ApiService.getTechnicianProfile(id);

  Future<List<Map<String, dynamic>>> getServiceAreas() =>
      ApiService.getServiceAreas();

  Future<void> saveServiceArea({
    int? id,
    required String name,
    required int radiusKm,
    required double travelFee,
    required String openingTime,
    required String closingTime,
    required String operatingDays,
  }) =>
      ApiService.saveServiceArea(
        id: id,
        name: name,
        radiusKm: radiusKm,
        travelFee: travelFee,
        openingTime: openingTime,
        closingTime: closingTime,
        operatingDays: operatingDays,
      );

  Future<List<Map<String, dynamic>>> getStockTransactions() =>
      ApiService.getStockTransactions();

  Future<void> adjustStock({
    required int partId,
    required String type,
    required int quantity,
    required double unitCost,
    String reference = '',
    String notes = '',
  }) async {
    await ApiService.adjustStock(
      partId: partId,
      type: type,
      quantity: quantity,
      unitCost: unitCost,
      reference: reference,
      notes: notes,
    );
    await refresh();
  }

  Future<List<SerfixRequest>> searchRequests({
    String? status,
    int? categoryId,
    String? area,
    String? search,
    DateTime? dateFrom,
    DateTime? dateTo,
    int? limit,
    int? offset,
  }) =>
      ApiService.getServiceRequests(
        status: status,
        categoryId: categoryId,
        area: area,
        search: search,
        dateFrom: dateFrom,
        dateTo: dateTo,
        limit: limit,
        offset: offset,
      );

  Future<SerfixRequest> getRequestDetail(int requestId) =>
      ApiService.getServiceRequestDetail(requestId);

  Future<Map<String, dynamic>> getProfile() => ApiService.getProfile();
  Future<void> saveProfile(String name, String phone, String emergencyPhone) =>
      ApiService.saveProfile(name, phone, emergencyPhone);
  Future<Map<String, dynamic>> setTwoFactor(bool enabled) =>
      ApiService.setTwoFactor(enabled);
  Future<List<Map<String, dynamic>>> getAddresses() =>
      ApiService.getAddresses();
  Future<void> saveAddress(Map<String, dynamic> address) =>
      ApiService.saveAddress(address);
  Future<void> deleteAddress(int addressId) =>
      ApiService.deleteAddress(addressId);
  Future<List<Map<String, dynamic>>> getVouchers() => ApiService.getVouchers();
  Future<Map<String, dynamic>> validateVoucher(String code, double amount) =>
      ApiService.validateVoucher(code, amount);
  Future<void> saveVoucher(Map<String, dynamic> voucher) =>
      ApiService.saveVoucher(voucher);
  Future<Map<String, dynamic>> getLoyalty() => ApiService.getLoyalty();
  Future<Map<String, dynamic>> redeemLoyalty(int points) =>
      ApiService.redeemLoyalty(points);
  Future<Map<String, dynamic>> getReferral() => ApiService.getReferral();
  Future<void> useReferral(String code) => ApiService.useReferral(code);
  Future<List<Map<String, dynamic>>> getSubscriptions() =>
      ApiService.getSubscriptions();
  Future<void> saveSubscription(Map<String, dynamic> subscription) =>
      ApiService.saveSubscription(subscription);
  Future<List<Map<String, dynamic>>> getCancellations() =>
      ApiService.getCancellations();
  Future<void> requestCancellation(int requestId, String reason) =>
      ApiService.requestCancellation(requestId, reason);
  Future<void> decideCancellation(int cancellationId, String decision,
          double refundAmount, String notes) =>
      ApiService.decideCancellation(
          cancellationId, decision, refundAmount, notes);
  Future<List<Map<String, dynamic>>> getRefunds() => ApiService.getRefunds();
  Future<void> processRefund(int refundId, String status, String reference) =>
      ApiService.processRefund(refundId, status, reference);
  Future<List<Map<String, dynamic>>> getAttendance() =>
      ApiService.getAttendance();
  Future<void> attendanceCheckin({double? latitude, double? longitude}) =>
      ApiService.attendanceCheckin(latitude: latitude, longitude: longitude);
  Future<void> attendanceCheckout({double? latitude, double? longitude}) =>
      ApiService.attendanceCheckout(latitude: latitude, longitude: longitude);
  Future<List<Map<String, dynamic>>> getShifts() => ApiService.getShifts();
  Future<void> saveShift({
    required String name,
    required String startsAt,
    required String endsAt,
    required List<String> days,
    required int technicianId,
    required String workDate,
  }) =>
      ApiService.saveShift(
        name: name,
        startsAt: startsAt,
        endsAt: endsAt,
        days: days,
        technicianId: technicianId,
        workDate: workDate,
      );
  Future<Map<String, dynamic>?> getRoute(
          {String date = '', int? technicianId}) =>
      ApiService.getRoute(date: date, technicianId: technicianId);
  Future<void> saveRoute({
    required int technicianId,
    required String routeDate,
    required List<dynamic> sequence,
    double? distanceKm,
  }) =>
      ApiService.saveRoute(
        technicianId: technicianId,
        routeDate: routeDate,
        sequence: sequence,
        distanceKm: distanceKm,
      );
  Future<List<Map<String, dynamic>>> getAuditLogs() =>
      ApiService.getAuditLogs();
  Future<List<Map<String, dynamic>>> getBackups() => ApiService.getBackups();
  Future<Map<String, dynamic>> triggerBackup() => ApiService.triggerBackup();
  Future<List<Map<String, dynamic>>> getReports(
          {String from = '', String to = ''}) =>
      ApiService.getReports(from: from, to: to);
  Future<Map<String, dynamic>> exportReportsCsv(
          {required String from, required String to}) =>
      ApiService.exportReportsCsv(from: from, to: to);
}
