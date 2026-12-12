import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/core/constants/api_constants.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const userKey = 'serfix_current_user';
  const tokenKey = 'serfix_auth_token';
  const secure = FlutterSecureStorage();
  final user = User(
    id: 7,
    name: 'Nadia',
    email: 'nadia@contoh.id',
    role: 'customer',
    token: 'rahasia-token-sesi',
  );

  setUp(() {
    SessionService.resetCache();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
  });

  Future<Map<String, dynamic>> storedProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return jsonDecode(prefs.getString(userKey)!) as Map<String, dynamic>;
  }

  test('token disimpan di penyimpanan aman, bukan di SharedPreferences',
      () async {
    await SessionService.saveUser(user);

    expect(await secure.read(key: tokenKey), 'rahasia-token-sesi');
    final profile = await storedProfile();
    expect(profile.containsKey('token'), isFalse);
    expect(profile['email'], 'nadia@contoh.id');

    // Peluncuran berikutnya: profil dan token digabung kembali.
    SessionService.resetCache();
    final restored = await SessionService.getUser();
    expect(restored?.id, 7);
    expect(restored?.role, 'customer');
    expect(restored?.token, 'rahasia-token-sesi');
  });

  test('token teks biasa dari versi lama dipindahkan tanpa logout', () async {
    SharedPreferences.setMockInitialValues({
      userKey: jsonEncode(user.toJson()),
    });

    final restored = await SessionService.getUser();

    expect(restored?.token, 'rahasia-token-sesi');
    expect(await secure.read(key: tokenKey), 'rahasia-token-sesi');
    expect((await storedProfile()).containsKey('token'), isFalse);
  });

  test('logout menghapus token dari penyimpanan aman', () async {
    await SessionService.saveUser(user);
    await SessionService.clearUser();

    expect(await secure.read(key: tokenKey), isNull);
    expect(await SessionService.getUser(), isNull);
    SessionService.resetCache();
    expect(await SessionService.getUser(), isNull);
  });

  test('profil tanpa token di penyimpanan aman dianggap belum login', () async {
    SharedPreferences.setMockInitialValues({
      userKey: jsonEncode(user.toJson()..remove('token')),
    });

    final restored = await SessionService.getUser();
    expect(restored?.token, isNull);
  });

  test('alamat server dapat diubah pada build debug', () {
    expect(ApiConstants.allowCustomBaseUrl, isTrue);
  });
}
