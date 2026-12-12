import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:serfix/providers/auth_provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/providers/settings_provider.dart';
import 'package:serfix/screens/serfix/serfix_main_screen.dart';
import 'package:serfix/services/session_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Smoke test layar utama: memastikan setiap tab dapat dirender tanpa error
/// setelah layar dipecah ke beberapa file. Tamu tidak memanggil server.
void main() {
  testWidgets('guest can open every customer tab', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    SessionService.resetCache();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});

    final auth = AuthProvider();
    await tester.runAsync(() async {
      while (auth.isInitializing) {
        await Future<void>.delayed(Duration.zero);
      }
      await auth.startGuestSession();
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
      child: const MaterialApp(home: SerfixMainScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);

    for (final tab in ['Pesanan', 'Bantuan', 'Akun', 'Beranda']) {
      await tester.tap(find.text(tab).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  });
}
