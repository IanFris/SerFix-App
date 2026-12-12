part of '../serfix_provider.dart';

/// Notifikasi push (FCM). Push hanya pemicu: data tetap diambil lewat
/// sinkronisasi biasa, sehingga notifikasi in-app dan push selalu sama.
extension SerfixPush on SerfixProvider {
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
      if (!_openedPush.isClosed) {
        _openedPush.add(SerfixNotification.fromPushData(data));
      }
    });
  }

  /// Notifikasi push yang membuka aplikasi dari kondisi tertutup, bila ada.
  Future<SerfixNotification?> takeInitialPushNotification() async {
    if (!_push.isAvailable) return null;
    try {
      final data = await _push.takeInitialMessage();
      return data == null || data.isEmpty
          ? null
          : SerfixNotification.fromPushData(data);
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
}
