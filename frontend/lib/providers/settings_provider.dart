import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/api_constants.dart';

class SettingsProvider extends ChangeNotifier {
  static const _themeModeKey = 'serfix_theme_mode';
  static const _apiBaseUrlKey = 'serfix_api_base_url';
  static const _onboardingSeenKey = 'serfix_onboarding_seen';

  ThemeMode _themeMode = ThemeMode.system;
  bool _isInitialized = false;
  bool _hasSeenOnboarding = false;
  String? _errorMessage;

  ThemeMode get themeMode => _themeMode;
  bool get isInitialized => _isInitialized;
  bool get hasSeenOnboarding => _hasSeenOnboarding;
  String get apiBaseUrl => ApiConstants.baseUrl;
  bool get canEditApiBaseUrl => ApiConstants.allowCustomBaseUrl;
  String? get errorMessage => _errorMessage;

  SettingsProvider() {
    unawaited(load());
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString(_themeModeKey);
      _hasSeenOnboarding = prefs.getBool(_onboardingSeenKey) ?? false;
      _themeMode = switch (savedTheme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

      final savedBaseUrl = prefs.getString(_apiBaseUrlKey);
      if (savedBaseUrl != null) {
        final migratedBaseUrl = switch (savedBaseUrl) {
          'http://localhost/autolog/api' => 'http://localhost/serfix/api',
          'http://10.0.2.2/autolog/api' => 'http://10.0.2.2/serfix/api',
          _ => savedBaseUrl,
        };
        ApiConstants.setCustomBaseUrl(migratedBaseUrl);
      }
    } catch (_) {
      _errorMessage = 'Pengaturan tersimpan tidak terbaca. Tutup aplikasi, '
          'lalu buka lagi.';
    } finally {
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_onboardingSeenKey, true)) {
      throw StateError('Status onboarding tidak dapat disimpan.');
    }
    _hasSeenOnboarding = true;
    notifyListeners();
  }

  Future<bool> setThemeMode(ThemeMode mode) async {
    _errorMessage = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      if (!await prefs.setString(_themeModeKey, saved)) {
        throw StateError('Preferensi tema tidak dapat disimpan.');
      }
      _themeMode = mode;
      notifyListeners();
      return true;
    } catch (_) {
      _errorMessage = 'Pilihan tampilan belum tersimpan. Coba pilih lagi.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> setApiBaseUrl(String value) async {
    if (!canEditApiBaseUrl) {
      _errorMessage = 'Alamat server tidak bisa diubah di versi aplikasi ini.';
      notifyListeners();
      return false;
    }
    final normalized = value.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty) {
      _errorMessage = 'Alamat server harus lengkap dan diawali http:// atau '
          'https://.';
      notifyListeners();
      return false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(_apiBaseUrlKey, normalized)) {
        throw StateError('URL server tidak dapat disimpan.');
      }
      ApiConstants.setCustomBaseUrl(normalized);
      _errorMessage = null;
      notifyListeners();
      return true;
    } catch (_) {
      _errorMessage = 'Alamat server belum tersimpan. Coba sekali lagi.';
      notifyListeners();
      return false;
    }
  }

  Future<bool> resetApiBaseUrl() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.remove(_apiBaseUrlKey)) {
        throw StateError('URL server tidak dapat direset.');
      }
      ApiConstants.setCustomBaseUrl('');
      _errorMessage = null;
      notifyListeners();
      return true;
    } catch (_) {
      _errorMessage = 'Alamat server bawaan belum kembali. Coba sekali lagi.';
      notifyListeners();
      return false;
    }
  }
}
