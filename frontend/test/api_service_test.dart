import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:serfix/services/api_service.dart';
import 'package:serfix/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SessionService.resetCache();
    FlutterSecureStorage.setMockInitialValues({'serfix_auth_token': 'a' * 64});
    SharedPreferences.setMockInitialValues({
      'serfix_current_user':
          jsonEncode({'id': 1, 'name': 'Uji', 'email': 'u@contoh.id'}),
    });
  });

  Future<T> withData<T>(Object? data, Future<T> Function() body) =>
      http.runWithClient(
        body,
        () => MockClient((_) async => http.Response(
              jsonEncode({'status': 'success', 'message': 'ok', 'data': data}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            )),
      );

  test('turning 2FA off accepts a response without data', () async {
    // Backend mengirim data: null saat 2FA dinonaktifkan.
    final result = await withData(null, () => ApiService.setTwoFactor(false));
    expect(result, isEmpty);
  });

  test('turning 2FA on returns the setup secret', () async {
    final result = await withData(
        {'setup_secret': 'ABC123'}, () => ApiService.setTwoFactor(true));
    expect(result['setup_secret'], 'ABC123');
  });

  test('an unexpected payload is reported as an ApiException', () async {
    await expectLater(
      withData(['bukan', 'objek'], ApiService.getLoyalty),
      throwsA(isA<ApiException>()),
    );
  });
}
