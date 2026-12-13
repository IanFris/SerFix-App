part of '../serfix_provider.dart';

/// Sinkronisasi real-time: polling ringan ke endpoint sync selama aplikasi aktif, serta status baca notifikasi.
extension SerfixRealtime on SerfixProvider {
  void _applyNotificationState(Map<String, dynamic>? syncState) {
    final latestLoaded = _notifications.fold<int>(
        0, (max, item) => item.id > max ? item.id : max);
    if (latestLoaded > _latestNotificationId) {
      _latestNotificationId = latestLoaded;
    }
    _notificationsPrimed = true;
    if (syncState != null) {
      _syncVersion = syncState['version']?.toString();
      _serverUnreadCount = jsonIntOr(syncState['unread_count'], 0);
    } else {
      _serverUnreadCount = null;
    }
  }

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
      _scheduleNextPoll(next > SerfixProvider._maxPollInterval
          ? SerfixProvider._maxPollInterval
          : next);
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

      final latest = jsonIntOr(state['latest_notification_id'], 0);
      if (latest > _latestNotificationId) {
        final previous = _latestNotificationId;
        _notifications = await ApiService.getNotifications();
        _latestNotificationId = latest;
        final fresh = _notifications
            .where((item) => item.id > previous && !item.isRead)
            .toList();
        if (_notificationsPrimed && fresh.isNotEmpty && !_incoming.isClosed) {
          _incoming.add(fresh);
        }
        _notificationsPrimed = true;
        changed = true;
      }

      final unread = jsonIntOr(state['unread_count'], 0);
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
        _sessionExpired = true;
        _errorMessage = error.message;
        _notify();
      } else {
        _pollFailures++;
      }
    } catch (_) {
      _pollFailures++;
    } finally {
      _polling = false;
    }
  }

  /// Tandai semua (atau satu, bila [id] diisi) notifikasi sebagai dibaca.
  /// Tampilan diperbarui lebih dulu agar badge langsung berubah.
  Future<void> readNotifications({int? id}) async {
    final before = _notifications;
    final unreadBefore = _serverUnreadCount;
    final wasUnread =
        before.any((item) => (id == null || item.id == id) && !item.isRead);
    if (!wasUnread) return;
    _notifications = [
      for (final item in _notifications)
        if (id == null || item.id == id) item.copyWith(isRead: true) else item,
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
}
