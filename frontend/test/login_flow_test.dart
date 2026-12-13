import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/auth_provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/providers/settings_provider.dart';
import 'package:serfix/screens/auth/login_screen.dart';
import 'package:serfix/services/session_service.dart';

import 'support/fake_serfix_server.dart';

/// Alur login dari sudut pandang pengguna: validasi form, pesan galat dari
/// server, dan sesi tersimpan setelah berhasil.
void main() {
  late FakeSerfixServer server;
  late AuthProvider auth;

  Future<void> pumpLogin(WidgetTester tester) async {
    usePhoneView(tester);
    resetSession();
    auth = AuthProvider();
    await tester.runAsync(() async {
      while (auth.isInitializing) {
        await Future<void>.delayed(Duration.zero);
      }
    });
    final serfix = SerfixProvider(pollInterval: const Duration(hours: 1));
    addTearDown(serfix.dispose);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<SerfixProvider>.value(value: serfix),
        ChangeNotifierProvider<SettingsProvider>(
            create: (_) => SettingsProvider()),
      ],
      child: const MaterialApp(home: LoginScreen()),
    ));
    await tester.pump();
  }

  Future<void> fillAndSubmit(
      WidgetTester tester, String email, String password) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'), password);
    await tester.tap(find.text('Masuk'));
    await settleRequests(tester);
  }

  setUp(() => server = FakeSerfixServer());

  testWidgets('empty form shows validation errors and sends nothing',
      (tester) async {
    await http.runWithClient(() async {
      await pumpLogin(tester);
      await tester.tap(find.text('Masuk'));
      await tester.pump();

      expect(find.text('Email belum diisi'), findsOneWidget);
      expect(find.text('Password belum diisi'), findsOneWidget);
      expect(server.posts, isEmpty);
      expect(auth.isAuthenticated, isFalse);
    }, () => server.client);
  });

  testWidgets('an incomplete email is caught before anything is sent',
      (tester) async {
    await http.runWithClient(() async {
      await pumpLogin(tester);
      await fillAndSubmit(tester, 'rina-at-contoh', '123');

      expect(find.text('Tulis email lengkap, misalnya nama@email.com'),
          findsOneWidget);
      expect(find.textContaining('minimal'), findsNothing,
          reason: 'panjang password tidak dinilai saat masuk');
      expect(server.posts, isEmpty);
    }, () => server.client);
  });

  testWidgets('server rejection is shown in a snackbar', (tester) async {
    server.loginError = 'Email atau password salah. Coba cek lagi.';
    await http.runWithClient(() async {
      await pumpLogin(tester);
      await fillAndSubmit(tester, 'rina@contoh.id', 'rahasia123');

      expect(server.postsTo('/auth/login.php'), hasLength(1));
      expect(find.text('Email atau password salah. Coba cek lagi.'),
          findsOneWidget);
      expect(auth.isAuthenticated, isFalse);
      expect(auth.isLoading, isFalse);
    }, () => server.client);
  });

  testWidgets('successful login stores the session', (tester) async {
    await http.runWithClient(() async {
      await pumpLogin(tester);
      await fillAndSubmit(tester, '  rina@contoh.id ', 'rahasia123');

      final body = server.postsTo('/auth/login.php').single;
      expect(body['email'], 'rina@contoh.id', reason: 'email di-trim');
      expect(body['password'], 'rahasia123');
      expect(auth.isAuthenticated, isTrue);
      expect(auth.currentUser?.name, 'Rina');

      final stored = await tester.runAsync(SessionService.getUser);
      expect(stored?.token, 'b' * 64);
    }, () => server.client);
  });

  testWidgets('authenticator field stays hidden until it is needed',
      (tester) async {
    await http.runWithClient(() async {
      await pumpLogin(tester);
      expect(find.widgetWithText(TextFormField, 'Kode authenticator'),
          findsNothing);

      await tester.tap(find.text('Pakai kode authenticator'));
      await tester.pump();

      expect(find.widgetWithText(TextFormField, 'Kode authenticator'),
          findsOneWidget);
      expect(find.text('Pakai kode authenticator'), findsNothing);
    }, () => server.client);
  });

  testWidgets('2FA rejection reveals the field and the code is then sent',
      (tester) async {
    server.loginError = 'Masukkan 6 angka dari aplikasi authenticator Anda.';
    await http.runWithClient(() async {
      await pumpLogin(tester);
      await fillAndSubmit(tester, 'rina@contoh.id', 'rahasia123');

      final otpField = find.widgetWithText(TextFormField, 'Kode authenticator');
      expect(otpField, findsOneWidget);

      server.loginError = null;
      await tester.enterText(otpField, '123456');
      // Snackbar penolakan bisa menutupi tombol; kirim lewat keyboard.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settleRequests(tester);

      final bodies = server.postsTo('/auth/login.php');
      expect(bodies, hasLength(2));
      expect(bodies.last.values, contains('123456'));
      expect(auth.isAuthenticated, isTrue);
    }, () => server.client);
  });

  testWidgets('login fits a narrow screen with enlarged text', (tester) async {
    await http.runWithClient(() async {
      await pumpLogin(tester);
      tester.view.physicalSize =
          const Size(320, 640) * tester.view.devicePixelRatio;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Lupa password?'), findsOneWidget);
    }, () => server.client);
  });
}
