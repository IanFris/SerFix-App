import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/json_utils.dart';
import '../models/serfix_models.dart';
import '../models/user.dart';
import '../services/api_service.dart';
import '../services/friendly_error.dart';
import '../services/push_service.dart';
import '../services/session_service.dart';

export '../models/serfix_models.dart';

part 'serfix/serfix_provider_account.dart';
part 'serfix/serfix_provider_operations.dart';
part 'serfix/serfix_provider_push.dart';
part 'serfix/serfix_provider_realtime.dart';
part 'serfix/serfix_provider_requests.dart';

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

/// State utama SerFix: data yang tampil, pemuatan ([refresh]), dan cache
/// offline. Aksi lainnya ada di extension pada folder `serfix/`:
/// [SerfixRealtime] (polling), [SerfixPush] (FCM), [SerfixRequestActions]
/// (alur pesanan), [SerfixAccountActions] (akun pelanggan), dan
/// [SerfixOperations] (operasional staf).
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
  // Pagination pengajuan: refresh memuat ulang sebanyak halaman yang sudah
  // dibuka, sehingga polling tidak memotong daftar yang sedang dilihat.
  static const requestPageSize = 30;
  int _requestPages = 1;
  bool _hasMoreRequests = false;
  bool _loadingMoreRequests = false;

  List<SerfixTechnician> _technicians = [];

  List<SerfixPart> _parts = [];

  List<Warranty> _warranties = [];

  List<Payment> _payments = [];

  List<StaffMember> _staff = [];

  List<SerfixNotification> _notifications = [];

  List<CustomerAsset> _assets = [];

  List<TechnicianPerformance> _technicianReport = [];

  DashboardSummary _summary = DashboardSummary.empty;

  bool _isLoading = false;

  String? _errorMessage;

  bool _sessionExpired = false;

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

  bool _hasLoaded = false;

  bool _hasSynced = false;

  final _incoming = StreamController<List<SerfixNotification>>.broadcast();

  bool _disposed = false;

  // --- Notifikasi push ---
  final PushMessaging _push;

  PushStatus _pushStatus = PushStatus.checking;

  StreamSubscription<String>? _tokenRefreshSub;

  StreamSubscription<Map<String, dynamic>>? _pushMessageSub;

  StreamSubscription<Map<String, dynamic>>? _pushOpenedSub;

  final _openedPush = StreamController<SerfixNotification>.broadcast();

  SerfixRole get role => switch (_user?.role) {
        'technician' => SerfixRole.technician,
        'admin' => SerfixRole.admin,
        'manager' => SerfixRole.manager,
        _ => SerfixRole.customer,
      };

  List<ServiceCategory> get categories => List.unmodifiable(_categories);

  List<SerfixRequest> get requests => List.unmodifiable(_requests);

  /// Masih ada pesanan lebih lama di server yang belum dimuat.
  bool get hasMoreRequests => _hasMoreRequests;
  bool get isLoadingMoreRequests => _loadingMoreRequests;

  List<SerfixTechnician> get technicians => List.unmodifiable(_technicians);

  List<SerfixPart> get parts => List.unmodifiable(_parts);

  List<Warranty> get warranties => List.unmodifiable(_warranties);

  List<Payment> get payments => List.unmodifiable(_payments);

  List<StaffMember> get staff => List.unmodifiable(_staff);

  List<SerfixNotification> get notifications =>
      List.unmodifiable(_notifications);

  List<CustomerAsset> get assets => List.unmodifiable(_assets);

  List<TechnicianPerformance> get technicianReport =>
      List.unmodifiable(_technicianReport);

  DashboardSummary get summary => _summary;

  bool get isLoading => _isLoading;

  String? get errorMessage => _errorMessage;

  /// Server sudah menolak sesi ini. Data tidak akan bisa diperbarui sampai
  /// pengguna masuk lagi, jadi "Coba lagi" tidak menolong.
  bool get sessionExpired => _sessionExpired;

  DateTime? get lastSyncedAt => _lastSyncedAt;

  /// Data yang ikut disimpan di HP (pesanan, layanan, ringkasan, perangkat,
  /// notifikasi, hasil kerja teknisi) sudah terisi. Selama false, daftar yang
  /// kosong berarti "belum termuat", bukan "tidak ada".
  bool get hasLoaded => _hasLoaded;

  /// Seperti [hasLoaded], untuk data yang hanya ada di server: garansi,
  /// pembayaran, sparepart, dan staf.
  bool get hasSynced => _hasSynced;

  /// Jumlah notifikasi belum dibaca (dari server bila tersedia).
  int get unreadCount =>
      _serverUnreadCount ?? _notifications.where((n) => !n.isRead).length;

  /// Notifikasi baru yang masuk selama aplikasi terbuka, untuk ditampilkan
  /// sebagai pemberitahuan in-app.
  Stream<List<SerfixNotification>> get incomingNotifications =>
      _incoming.stream;

  PushStatus get pushStatus => _pushStatus;

  /// Notifikasi push yang diketuk pengguna saat aplikasi di latar belakang;
  /// berisi `id`, `type`, dan `service_request_id` untuk navigasi.
  Stream<SerfixNotification> get openedPushNotifications => _openedPush.stream;

  Future<void> load(User user) async {
    stopRealtime();
    // Satu HP bisa dipakai beberapa akun. Data akun sebelumnya tidak boleh
    // tampil di sini, termasuk saat pemuatan pertamanya gagal.
    if (_user?.id != user.id) _clearData();
    _user = user;
    _requestPages = 1;
    _syncVersion = null;
    _latestNotificationId = 0;
    _notificationsPrimed = false;
    _serverUnreadCount = null;
    _sessionExpired = false;
    await refresh();
    if (!user.isGuest) {
      unawaited(_setupPush());
      startRealtime();
    }
  }

  Future<void> refresh({bool silent = false}) async {
    if (_user == null || _user!.isGuest) {
      _clearData();
      // Tamu memang belum punya data, jadi daftar kosongnya sudah benar.
      _hasLoaded = true;
      _hasSynced = true;
      _errorMessage = null;
      _notify();
      return;
    }
    if (!silent) {
      _isLoading = true;
      _errorMessage = null;
      _notify();
    }
    final userId = _user!.id;
    try {
      final isStaffManager =
          role == SerfixRole.admin || role == SerfixRole.manager;
      final isCustomer = role == SerfixRole.customer;
      // Semua request dimulai bersamaan. Data yang tidak dipakai peran ini
      // tidak diambil dan nilai sebelumnya dipertahankan.
      final categoriesFuture = ApiService.getServiceCatalog();
      final requestWindow = _requestPages * requestPageSize;
      final requestsFuture = _fetchRequestWindow(requestWindow);
      final summaryFuture = ApiService.getDashboardSummary();
      final notificationsFuture = ApiService.getNotifications();
      // Bila endpoint sync belum tersedia, refresh tetap berjalan.
      final syncStateFuture = ApiService.getSyncState()
          .then<Map<String, dynamic>?>((value) => value)
          .catchError((Object _) => null);
      final techniciansFuture = isStaffManager
          ? ApiService.getTechnicians()
          : Future.value(_technicians);
      final partsFuture =
          isCustomer ? Future.value(_parts) : ApiService.getParts();
      final warrantiesFuture = isStaffManager || isCustomer
          ? ApiService.getWarranties()
          : Future.value(_warranties);
      final paymentsFuture =
          isStaffManager ? ApiService.getPayments() : Future.value(_payments);
      final staffFuture = role == SerfixRole.admin
          ? ApiService.getStaff()
          : Future.value(_staff);
      final technicianReportFuture = isStaffManager
          ? ApiService.getTechnicianReport()
          : Future.value(_technicianReport);
      final assetsFuture =
          isCustomer ? ApiService.getAssets() : Future.value(_assets);
      // Future.wait menangani error semua request (tidak ada error yang
      // lolos tanpa penanganan) dan melempar error pertama.
      await Future.wait<Object?>([
        categoriesFuture,
        requestsFuture,
        summaryFuture,
        notificationsFuture,
        syncStateFuture,
        techniciansFuture,
        partsFuture,
        warrantiesFuture,
        paymentsFuture,
        staffFuture,
        technicianReportFuture,
        assetsFuture,
      ]);
      // Akunnya berganti selagi menunggu: jawaban ini milik akun sebelumnya.
      if (_user?.id != userId) return;
      // Terapkan sekaligus agar UI tidak menampilkan data setengah diperbarui.
      _categories = await categoriesFuture;
      _requests = await requestsFuture;
      _hasMoreRequests = _requests.length >= requestWindow;
      _summary = await summaryFuture;
      _notifications = await notificationsFuture;
      _technicians = await techniciansFuture;
      _parts = await partsFuture;
      _warranties = await warrantiesFuture;
      _payments = await paymentsFuture;
      _staff = await staffFuture;
      _technicianReport = await technicianReportFuture;
      _assets = await assetsFuture;
      _hasLoaded = true;
      _hasSynced = true;
      _errorMessage = null;
      _sessionExpired = false;
      _lastSyncedAt = DateTime.now();
      _applyNotificationState(await syncStateFuture);
      await _saveCache();
    } catch (error) {
      // Refresh di latar belakang yang gagal tidak mengganti data yang tampil.
      if (silent) rethrow;
      if (_user?.id != userId) return;
      _sessionExpired = error is ApiException && error.statusCode == 401;
      _errorMessage =
          _refreshErrorMessage(error, showingSaved: await _restoreCache());
    } finally {
      if (!silent) _isLoading = false;
      _notify();
    }
  }

  void _clearData() {
    _categories = [];
    _requests = [];
    _hasMoreRequests = false;
    _technicians = [];
    _parts = [];
    _warranties = [];
    _payments = [];
    _staff = [];
    _notifications = [];
    _assets = [];
    _technicianReport = [];
    _summary = DashboardSummary.empty;
    _serverUnreadCount = null;
    _lastSyncedAt = null;
    _hasLoaded = false;
    _hasSynced = false;
  }

  /// "Offline" hanya disebut bila koneksinya memang gagal; penolakan dari
  /// server dijelaskan apa adanya.
  static String _refreshErrorMessage(Object error,
      {required bool showingSaved}) {
    if (!showingSaved) return friendlyError(error);
    return error is ConnectionException
        ? 'Anda sedang offline. Yang tampil adalah data terakhir yang '
            'tersimpan di HP ini.'
        : '${friendlyError(error)} Untuk sementara, yang tampil adalah data '
            'terakhir yang tersimpan.';
  }

  Future<void> _saveCache() => SessionService.saveSerfixCache({
        'user_id': _user?.id,
        'requests': _requests.map((item) => item.toJson()).toList(),
        'categories': _categories.map((item) => item.toJson()).toList(),
        'summary': _summary.toJson(),
        'notifications': _notifications.map((n) => n.toJson()).toList(),
        'assets': _assets.map((a) => a.toJson()).toList(),
        'technicianReport': _technicianReport.map((t) => t.toJson()).toList(),
      });

  /// Memuat data terakhir dari cache offline; false bila cache kosong atau
  /// milik akun lain.
  Future<bool> _restoreCache() async {
    final cached = await SessionService.getSerfixCache();
    if (cached == null || cached['user_id'] != _user?.id) return false;
    _requests = jsonList(cached['requests'], SerfixRequest.fromJson);
    // Halaman berikutnya tidak bisa dimuat tanpa koneksi.
    _hasMoreRequests = false;
    _categories = jsonList(cached['categories'], ServiceCategory.fromJson);
    final cachedSummary = cached['summary'];
    _summary = cachedSummary is Map
        ? DashboardSummary.fromJson(Map<String, dynamic>.from(cachedSummary))
        : DashboardSummary.empty;
    _notifications =
        jsonList(cached['notifications'], SerfixNotification.fromJson);
    _assets = jsonList(cached['assets'], CustomerAsset.fromJson);
    _technicianReport =
        jsonList(cached['technicianReport'], TechnicianPerformance.fromJson);
    _hasLoaded = true;
    return true;
  }

  /// Mengambil [count] pesanan terbaru. Server membatasi 100 per request,
  /// jadi jendela yang lebih besar diambil dalam beberapa request paralel.
  Future<List<SerfixRequest>> _fetchRequestWindow(int count) async {
    const maxPerCall = 100;
    final pages = await Future.wait([
      for (var offset = 0; offset < count; offset += maxPerCall)
        ApiService.getServiceRequests(
          limit: count - offset < maxPerCall ? count - offset : maxPerCall,
          offset: offset,
        ),
    ]);
    return [for (final page in pages) ...page];
  }

  /// Memuat halaman pengajuan berikutnya dan menambahkannya ke [requests].
  Future<void> loadMoreRequests() async {
    if (!_hasMoreRequests || _loadingMoreRequests || _isLoading) return;
    _loadingMoreRequests = true;
    _notify();
    try {
      final page = await ApiService.getServiceRequests(
        limit: requestPageSize,
        offset: _requests.length,
      );
      // Pengajuan baru dapat menggeser offset; abaikan yang sudah tampil.
      final known = {for (final request in _requests) request.id};
      _requests = [
        ..._requests,
        ...page.where((request) => !known.contains(request.id)),
      ];
      _requestPages++;
      _hasMoreRequests = page.length >= requestPageSize;
    } finally {
      _loadingMoreRequests = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopRealtime();
    unawaited(_incoming.close());
    unawaited(_tokenRefreshSub?.cancel());
    unawaited(_pushMessageSub?.cancel());
    unawaited(_pushOpenedSub?.cancel());
    unawaited(_openedPush.close());
    super.dispose();
  }
}
