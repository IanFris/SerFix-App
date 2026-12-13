import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/auth/forgot_password_dialog.dart';

import 'support/fake_serfix_server.dart';

void main() {
  late FakeSerfixServer server;
  bool? saved;

  setUp(() {
    server = FakeSerfixServer();
    saved = null;
  });

  Future<void> open(WidgetTester tester, {String email = ''}) async {
    usePhoneView(tester);
    resetSession();
    final provider = SerfixProvider(pollInterval: const Duration(hours: 1));
    addTearDown(provider.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<SerfixProvider>.value(
      value: provider,
      child: MaterialApp(
        home: OpenerPage(
          onPressed: (context) async => saved = await showDialog<bool>(
            context: context,
            builder: (_) => ForgotPasswordDialog(email: email),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Buka'));
    await settleRequests(tester);
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  testWidgets('asks for a code, then for the new password', (tester) async {
    await http.runWithClient(() async {
      await open(tester, email: 'rina@contoh.id');
      expect(find.text('rina@contoh.id'), findsOneWidget,
          reason: 'email dari layar masuk tidak diketik ulang');
      await tester.tap(find.text('Minta kode'));
      await settleRequests(tester);

      expect(server.postsTo('/auth/password.php').single,
          {'action': 'request', 'email': 'rina@contoh.id'});
      expect(
          find.textContaining('Kalau rina@contoh.id terdaftar'), findsOneWidget,
          reason: 'tidak membocorkan apakah emailnya terdaftar');

      await tester.enterText(field('Kode 6 angka'), '12 34');
      await tester.enterText(field('Password baru'), '12345');
      await tester.tap(find.text('Simpan password baru'));
      await tester.pump();
      expect(find.text('Kodenya 6 angka'), findsOneWidget);
      expect(find.text('Password minimal 6 karakter'), findsOneWidget);
      expect(server.postsTo('/auth/password.php'), hasLength(1));

      await tester.enterText(field('Kode 6 angka'), '123456');
      await tester.enterText(field('Password baru'), 'rahasia-baru');
      await tester.tap(find.text('Simpan password baru'));
      await settleRequests(tester);

      expect(server.postsTo('/auth/password.php').last, {
        'action': 'reset',
        'email': 'rina@contoh.id',
        'otp': '123456',
        'password': 'rahasia-baru',
      });
      expect(saved, isTrue);
      expect(find.text('Lupa password'), findsNothing);
    }, () => server.client);
  });

  testWidgets('a wrong code is explained without losing the input',
      (tester) async {
    server.actionErrors['reset'] =
        'Kodenya salah atau sudah tidak berlaku. Minta kode baru.';
    await http.runWithClient(() async {
      await open(tester, email: 'rina@contoh.id');
      await tester.tap(find.text('Minta kode'));
      await settleRequests(tester);
      await tester.enterText(field('Kode 6 angka'), '123456');
      await tester.enterText(field('Password baru'), 'rahasia-baru');
      await tester.tap(find.text('Simpan password baru'));
      await settleRequests(tester);

      expect(find.text(server.actionErrors['reset']!), findsOneWidget);
      expect(find.text('123456'), findsOneWidget);
      expect(saved, isNull, reason: 'dialognya tetap terbuka');
    }, () => server.client);
  });

  testWidgets('an incomplete email is caught before anything is sent',
      (tester) async {
    await http.runWithClient(() async {
      await open(tester);
      await tester.tap(find.text('Minta kode'));
      await tester.pump();
      expect(find.text('Email belum diisi'), findsOneWidget);
      expect(server.posts, isEmpty);
    }, () => server.client);
  });
}
