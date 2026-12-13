import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/auth_provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/providers/settings_provider.dart';
import 'package:serfix/screens/serfix/serfix_main_screen.dart';
import 'package:serfix/widgets/serfix_components.dart';

import 'support/fake_serfix_server.dart';

/// Tab dan spanduk layar utama untuk tiap peran.
void main() {
  late FakeSerfixServer server;

  setUp(() => server = FakeSerfixServer());

  Future<void> pumpMain(WidgetTester tester, String role) async {
    await pumpSignedIn(tester, signedInAs(role), const SerfixMainScreen());
    await settleRequests(tester);
  }

  List<String> tabs(WidgetTester tester) => [
        for (final item in tester
            .widget<SerfixBottomNavigation>(find.byType(SerfixBottomNavigation))
            .items)
          item.label,
      ];

  testWidgets('each role gets the tabs the server has data for',
      (tester) async {
    await http.runWithClient(() async {
      await pumpMain(tester, 'customer');
      expect(tabs(tester), ['Beranda', 'Pesanan', 'Bantuan', 'Akun']);
      await tester.pumpWidget(const SizedBox());

      await pumpMain(tester, 'technician');
      expect(tabs(tester), ['Beranda', 'Pesanan', 'Chat', 'Akun'],
          reason: 'daftar garansi hanya dibuka server untuk admin');
      await tester.pumpWidget(const SizedBox());

      await pumpMain(tester, 'admin');
      expect(tabs(tester), ['Beranda', 'Pesanan', 'Chat', 'Garansi', 'Akun']);
    }, () => server.client);
  });

  testWidgets('an ended session asks to sign in, not to retry', (tester) async {
    server.getError = (401, 'Sesi Anda sudah berakhir. Silakan masuk lagi.');
    await http.runWithClient(() async {
      await pumpMain(tester, 'customer');

      expect(find.text('Sesi Anda sudah berakhir. Silakan masuk lagi.'),
          findsOneWidget);
      expect(find.text('Masuk lagi'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
    }, () => server.client);
  });

  testWidgets('a failed refresh can be retried from the banner',
      (tester) async {
    server.requests.add(orderJson(5, 'requested'));
    await http.runWithClient(() async {
      await pumpMain(tester, 'customer');
      server.offline = true;
      final context = tester.element(find.byType(SerfixMainScreen));
      await context.read<SerfixProvider>().refresh();
      await settleRequests(tester);

      expect(
          find.text('Anda sedang offline. Yang tampil adalah data terakhir '
              'yang tersimpan di HP ini.'),
          findsOneWidget);
      expect(find.textContaining('AC kamar depan'), findsWidgets,
          reason: 'pesanan yang tersimpan tetap terlihat');

      server.offline = false;
      await tester.tap(find.text('Coba lagi'));
      await settleRequests(tester);
      expect(find.textContaining('Anda sedang offline.'), findsNothing);
    }, () => server.client);
  });

  testWidgets('a guest is invited to sign in instead of booking',
      (tester) async {
    usePhoneView(tester);
    resetSession();
    final auth = AuthProvider();
    await tester.runAsync(() async {
      while (auth.isInitializing) {
        await Future<void>.delayed(Duration.zero);
      }
      await auth.startGuestSession();
    });
    final serfix = SerfixProvider(pollInterval: const Duration(hours: 1));
    addTearDown(serfix.dispose);
    await http.runWithClient(() async {
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<SerfixProvider>.value(value: serfix),
          ChangeNotifierProvider<SettingsProvider>(
              create: (_) => SettingsProvider()),
        ],
        child: const MaterialApp(home: SerfixMainScreen()),
      ));
      await settleRequests(tester);
      await tester.tap(find.text('Pesanan').last);
      await settleRequests(tester);

      expect(find.text('Pesanan Anda tampil di sini'), findsOneWidget);
      expect(find.text('Pesan servis'), findsNothing,
          reason: 'tamu tidak bisa memesan');

      await tester.tap(find.text('Masuk atau daftar').hitTestable());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await settleRequests(tester);
      expect(auth.isGuest, isFalse);
      expect(auth.isAuthenticated, isFalse, reason: 'kembali ke layar masuk');
    }, () => server.client);
  });
}
