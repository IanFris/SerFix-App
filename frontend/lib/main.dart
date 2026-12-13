import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/serfix_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/main_navigation_screen.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'services/push_service.dart';
import 'services/storage_migration.dart';
import 'widgets/serfix_components.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Harus sebelum provider dibuat: provider membaca key yang sudah dipindah.
  await StorageMigration.run();

  // Tidak pernah gagal: tanpa konfigurasi Firebase, push saja yang nonaktif.
  await FirebasePushMessaging.initialize();

  // Gaya status bar mengikuti tema aktif: lihat `builder` pada MaterialApp
  // dan AppBarTheme.systemOverlayStyle.
  runApp(const SerfixApp());
}

class SerfixApp extends StatelessWidget {
  const SerfixApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<SerfixProvider>(create: (_) => SerfixProvider()),
        ChangeNotifierProvider<SettingsProvider>(
            create: (_) => SettingsProvider()),
      ],
      child: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          return Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              return MaterialApp(
                title: 'SerFix',
                debugShowCheckedModeBanner: false,
                // Teks bawaan Flutter (pemilih tanggal dan jam, menu salin,
                // label pembaca layar) ikut berbahasa Indonesia.
                locale: const Locale('id'),
                supportedLocales: const [Locale('id')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: settings.themeMode,
                // Halaman tanpa AppBar (login, onboarding, splash) tetap
                // mendapat ikon status bar yang kontras dengan tema.
                builder: (context, child) =>
                    AnnotatedRegion<SystemUiOverlayStyle>(
                  value: AppTheme.overlayStyle(Theme.of(context).brightness),
                  child: child ?? const SizedBox.shrink(),
                ),
                home: auth.isInitializing || !settings.isInitialized
                    ? Scaffold(
                        body: SafeArea(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 380),
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.x6),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  // Splash cukup merek + tanda memuat; tanpa
                                  // gradien dan tanpa skeleton palsu yang
                                  // tidak cocok dengan layar mana pun.
                                  children: [
                                    const SerfixBrandMark(size: 64),
                                    const SizedBox(height: AppSpacing.x4),
                                    Text(
                                      'SerFix',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    const SizedBox(height: AppSpacing.x6),
                                    const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        semanticsLabel: 'Memuat SerFix',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    : !settings.hasSeenOnboarding
                        ? OnboardingScreen(
                            onComplete: settings.completeOnboarding,
                          )
                        : auth.isAuthenticated
                            ? const MainNavigationScreen()
                            : const LoginScreen(),
              );
            },
          );
        },
      ),
    );
  }
}
