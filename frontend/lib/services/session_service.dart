import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';

class SessionService {
  // Profil (nama, email, peran) disimpan di SharedPreferences; token sesi
  // disimpan terpisah di penyimpanan aman (Keystore/Keychain).
  static const String _keyUser = 'serfix_current_user';
  static const String _keyAuthToken = 'serfix_auth_token';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  // Setiap request API membaca token; cache menghindari akses Keystore/
  // Keychain berulang. Diperbarui oleh saveUser/clearUser.
  static User? _cachedUser;
  static bool _userLoaded = false;

  @visibleForTesting
  static void resetCache() {
    _cachedUser = null;
    _userLoaded = false;
  }

  static const String _keySerfixCache = 'serfix_offline_cache';
  static const String _keySerfixMutations = 'serfix_offline_mutations';
  // Token push milik perangkat (bukan akun), sehingga tetap ada setelah logout
  // dan didaftarkan ulang ke akun berikutnya yang masuk.
  static const String _keyPushToken = 'serfix_push_token';
  static const String _keyPushEnabled = 'serfix_push_enabled';

  static Future<void> savePushToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPushToken, token);
  }

  static Future<String?> getPushToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_keyPushToken);
    return token == null || token.isEmpty ? null : token;
  }

  /// Pilihan pengguna di Pengaturan; bawaan aktif.
  static Future<bool> isPushEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyPushEnabled) ?? true;
  }

  static Future<void> setPushEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyPushEnabled, enabled);
  }

  static Future<void> saveSerfixCache(Map<String, dynamic> cache) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySerfixCache, jsonEncode(cache));
  }

  static Future<Map<String, dynamic>?> getSerfixCache() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keySerfixCache);
    if (value == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(value) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> queueSerfixMutation(Map<String, dynamic> mutation) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keySerfixMutations);
    final mutations = value == null
        ? <Map<String, dynamic>>[]
        : (jsonDecode(value) as List)
            .whereType<Map<dynamic, dynamic>>()
            .map(Map<String, dynamic>.from)
            .toList();
    mutations.removeWhere((item) => item['id'] == mutation['id']);
    mutations.add(mutation);
    await prefs.setString(_keySerfixMutations, jsonEncode(mutations));
  }

  static Future<List<Map<String, dynamic>>> getSerfixMutations() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keySerfixMutations);
    if (value == null) return [];
    try {
      return (jsonDecode(value) as List)
          .whereType<Map<dynamic, dynamic>>()
          .map(Map<String, dynamic>.from)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> removeSerfixMutations(
      Iterable<String> mutationIds) async {
    final ids = mutationIds.toSet();
    if (ids.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_keySerfixMutations);
    if (value == null) return;
    try {
      final remaining = (jsonDecode(value) as List)
          .whereType<Map<dynamic, dynamic>>()
          .map(Map<String, dynamic>.from)
          .where((item) => !ids.contains(item['id']?.toString()))
          .toList();
      if (remaining.isEmpty) {
        await prefs.remove(_keySerfixMutations);
      } else {
        await prefs.setString(_keySerfixMutations, jsonEncode(remaining));
      }
    } catch (_) {}
  }

  static Future<void> clearSerfixMutations() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keySerfixMutations);
  }

  /// Menyimpan sesi. Token masuk ke penyimpanan aman; SharedPreferences hanya
  /// berisi profil tanpa token. Bila penyimpanan aman gagal, sesi tetap
  /// berlaku selama aplikasi terbuka, tetapi pengguna perlu login lagi setelah
  /// aplikasi ditutup (token tidak pernah jatuh ke penyimpanan biasa).
  static Future<void> saveUser(User user) async {
    final token = user.token;
    if (token != null && token.isNotEmpty) {
      // Jangan sampai token akun sebelumnya tertinggal dan terbaca untuk
      // profil akun baru pada peluncuran berikutnya.
      if (!await _writeToken(token)) await _deleteToken();
    } else {
      await _deleteToken();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUser, jsonEncode(_profileJson(user.toJson())));
    _cachedUser = user;
    _userLoaded = true;
  }

  static Future<User?> getUser() async {
    if (_userLoaded) return _cachedUser;
    final prefs = await SharedPreferences.getInstance();
    final str = prefs.getString(_keyUser);
    User? user;
    if (str != null) {
      try {
        final json = Map<String, dynamic>.from(jsonDecode(str) as Map);
        final legacyToken = json['token'];
        String? token;
        if (legacyToken is String && legacyToken.isNotEmpty) {
          // Migrasi dari versi lama yang menyimpan token sebagai teks biasa:
          // pindahkan ke penyimpanan aman, lalu hapus dari SharedPreferences.
          // Bila gagal, token lama dibiarkan dan migrasi dicoba lagi nanti.
          token = legacyToken;
          if (await _writeToken(legacyToken)) {
            await prefs.setString(_keyUser, jsonEncode(_profileJson(json)));
          }
        } else {
          token = await _readToken();
        }
        user = User.fromJson({...json, 'token': token});
      } catch (_) {
        user = null;
      }
    }
    _cachedUser = user;
    _userLoaded = true;
    return user;
  }

  /// Keluar dari akun. Data yang disimpan untuk dibuka tanpa internet ikut
  /// dihapus, supaya tidak terbaca pemakai HP berikutnya.
  static Future<void> clearUser() async {
    await _deleteToken();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyUser);
    await prefs.remove(_keySerfixCache);
    _cachedUser = null;
    _userLoaded = true;
  }

  static Map<String, dynamic> _profileJson(Map<String, dynamic> json) =>
      Map<String, dynamic>.from(json)..remove('token');

  static Future<bool> _writeToken(String token) async {
    try {
      await _secureStorage.write(key: _keyAuthToken, value: token);
      return true;
    } catch (error) {
      debugPrint('SessionService: token tidak dapat disimpan aman: $error');
      return false;
    }
  }

  static Future<String?> _readToken() async {
    try {
      return await _secureStorage.read(key: _keyAuthToken);
    } catch (error) {
      // Mis. kunci Keystore tidak valid setelah restore backup: anggap tidak
      // ada sesi sehingga pengguna diminta login ulang.
      debugPrint('SessionService: token tidak dapat dibaca: $error');
      return null;
    }
  }

  static Future<void> _deleteToken() async {
    try {
      await _secureStorage.delete(key: _keyAuthToken);
    } catch (error) {
      debugPrint('SessionService: token tidak dapat dihapus: $error');
    }
  }
}
