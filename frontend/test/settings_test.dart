import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/auth_provider.dart';
import 'package:serfix/screens/settings/settings_screen.dart';

import 'support/fake_serfix_server.dart';

void main() {
  late FakeSerfixServer server;

  setUp(() {
    server = FakeSerfixServer()
      ..replies['/enhancements/index.php?action=profile'] = {
        'id': 7,
        'name': 'Budi Santoso',
        'email': 'customer@contoh.id',
        'phone': '081234567890',
        'two_factor_enabled': 0,
      };
  });

  /// Seperti di aplikasi: halaman utama diganti layar masuk begitu sesinya
  /// berakhir, sedangkan Pengaturan adalah halaman terpisah di atasnya.
  Future<void> openSettings(WidgetTester tester) async {
    await pumpSignedIn(
      tester,
      signedInAs('customer'),
      Consumer<AuthProvider>(
        builder: (_, auth, __) => auth.isAuthenticated
            ? OpenerPage(
                onPressed: (context) => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen()),
                ),
              )
            : const Scaffold(body: Text('Layar masuk')),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  }

  Future<void> tapItem(WidgetTester tester, String label) async {
    await tester.scrollUntilVisible(find.text(label), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text(label));
    await settleRequests(tester);
  }

  testWidgets('logging out from settings returns to the login screen',
      (tester) async {
    await http.runWithClient(() async {
      await openSettings(tester);
      await tapItem(tester, 'Keluar');
      expect(find.text('Keluar dari akun?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.text('Layar masuk').hitTestable(), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('the authenticator key stays until it has been saved',
      (tester) async {
    server.actionReplies['two_factor'] = {'setup_secret': 'JBSWY3DPEHPK3PXP'};
    await http.runWithClient(() async {
      await openSettings(tester);
      await tapItem(tester, 'Verifikasi dua langkah');
      await tester.tap(find.text('Nyalakan'));
      await settleRequests(tester);

      expect(server.postsTo('/enhancements/index.php').single,
          {'action': 'two_factor', 'enabled': true});
      expect(find.textContaining('JBSWY3DPEHPK3PXP'), findsOneWidget);

      // Tanpa kuncinya pengguna tidak bisa masuk lagi, jadi ketukan di luar
      // dialog tidak menutupnya.
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(seconds: 10));
      expect(find.textContaining('JBSWY3DPEHPK3PXP'), findsOneWidget);
    }, () => server.client);
  });

  testWidgets('changing your mind keeps you signed in', (tester) async {
    await http.runWithClient(() async {
      await openSettings(tester);
      await tapItem(tester, 'Keluar');
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(server.postsTo('/auth/logout.php'), isEmpty);
    }, () => server.client);
  });
}
