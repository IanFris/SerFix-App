import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Memindahkan data lokal dari nama key era AutoLog ke nama SerFix, agar
/// sesi login, tema, dan alamat server tidak hilang setelah update.
/// Dijalankan sekali di `main()` sebelum provider membaca data.
abstract final class StorageMigration {
  @visibleForTesting
  static const renamedKeys = {
    'autolog_current_user': 'serfix_current_user',
    'autolog_theme_mode': 'serfix_theme_mode',
    'autolog_api_base_url': 'serfix_api_base_url',
  };

  /// Fitur kendaraan AutoLog yang sudah tidak ada di SerFix.
  @visibleForTesting
  static const removedKeys = [
    'autolog_active_vehicle_id',
    'autolog_guest_active_vehicle_id',
  ];

  static Future<void> run() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final MapEntry(key: oldKey, value: newKey) in renamedKeys.entries) {
        final value = prefs.getString(oldKey);
        if (value == null) continue;
        // Key baru yang sudah ada lebih diutamakan; key lama baru dihapus
        // setelah nilainya tersalin.
        final copied =
            prefs.containsKey(newKey) || await prefs.setString(newKey, value);
        if (copied) await prefs.remove(oldKey);
      }
      for (final key in removedKeys) {
        await prefs.remove(key);
      }
    } catch (error) {
      debugPrint('StorageMigration: data lokal lama tidak dipindahkan: $error');
    }
  }
}
