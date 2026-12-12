import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/providers/settings_provider.dart';
import 'package:serfix/services/storage_migration.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AutoLog-era keys are renamed and vehicle keys removed', () async {
    SharedPreferences.setMockInitialValues({
      'autolog_current_user': '{"id":1}',
      'autolog_theme_mode': 'dark',
      'autolog_api_base_url': 'http://192.168.1.10/serfix/api',
      'autolog_active_vehicle_id': 4,
      'autolog_guest_active_vehicle_id': 2,
      'serfix_onboarding_seen': true,
    });

    await StorageMigration.run();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {
      'serfix_current_user',
      'serfix_theme_mode',
      'serfix_api_base_url',
      'serfix_onboarding_seen',
    });
    expect(prefs.getString('serfix_current_user'), '{"id":1}');
    expect(prefs.getString('serfix_theme_mode'), 'dark');
  });

  test('an existing new key is kept over the old one', () async {
    SharedPreferences.setMockInitialValues({
      'autolog_theme_mode': 'dark',
      'serfix_theme_mode': 'light',
    });

    await StorageMigration.run();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('serfix_theme_mode'), 'light');
    expect(prefs.containsKey('autolog_theme_mode'), isFalse);
  });

  test('settings read the migrated theme after update', () async {
    SharedPreferences.setMockInitialValues({'autolog_theme_mode': 'dark'});

    await StorageMigration.run();
    final settings = SettingsProvider();
    while (!settings.isInitialized) {
      await Future<void>.delayed(Duration.zero);
    }

    expect(settings.themeMode, ThemeMode.dark);
  });
}
