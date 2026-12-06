import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/session_service.dart';
import '../../widgets/serfix_components.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _editApiUrl(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final controller = TextEditingController(text: settings.apiBaseUrl);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Alamat server SerFix API'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Base URL API',
            hintText: 'http://10.0.2.2/serfix/api',
            prefixIcon: Icon(Icons.link_rounded),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !context.mounted) return;
    final saved = await settings.setApiBaseUrl(result);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved
            ? 'Alamat server berhasil disimpan.'
            : settings.errorMessage ?? 'Gagal menyimpan alamat server.'),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content:
            const Text('Anda perlu masuk kembali untuk mengakses data SerFix.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) await auth.logout();
  }

  Future<void> _resetApiBaseUrl(BuildContext context) async {
    final settings = context.read<SettingsProvider>();
    final saved = await settings.resetApiBaseUrl();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved
            ? 'URL bawaan berhasil dipulihkan.'
            : settings.errorMessage ?? 'Gagal memulihkan URL bawaan.'),
      ),
    );
  }

  Future<void> _registerPushDevice(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Daftarkan perangkat push'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Push/FCM token',
            hintText: 'Tempel token perangkat',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Daftar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.trim().isEmpty || !context.mounted) return;
    try {
      await context
          .read<SerfixProvider>()
          .registerPushDevice(result.trim(), Theme.of(context).platform.name);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perangkat push berhasil didaftarkan.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  Future<void> _editProfile(BuildContext context) async {
    final provider = context.read<SerfixProvider>();
    final profile = await provider.getProfile();
    if (!context.mounted) return;
    final name = TextEditingController(text: profile['name']?.toString() ?? '');
    final phone =
        TextEditingController(text: profile['phone']?.toString() ?? '');
    final emergency = TextEditingController(
        text: profile['emergency_phone']?.toString() ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Profil pelanggan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Nomor telepon'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: emergency,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Nomor darurat'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (saved == true) {
      await provider.saveProfile(
          name.text.trim(), phone.text.trim(), emergency.text.trim());
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil berhasil diperbarui.')),
        );
      }
    }
    name.dispose();
    phone.dispose();
    emergency.dispose();
  }

  Future<void> _toggleTwoFactor(BuildContext context) async {
    final provider = context.read<SerfixProvider>();
    final profile = await provider.getProfile();
    if (!context.mounted) return;
    final enabled = profile['two_factor_enabled'] == 1 ||
        profile['two_factor_enabled'] == true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(enabled ? 'Nonaktifkan 2FA?' : 'Aktifkan 2FA?'),
        content: Text(enabled
            ? 'Akun tidak lagi memerlukan kode authenticator saat login.'
            : 'Kode authenticator akan diwajibkan saat login setelah konfigurasi berhasil.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(enabled ? 'Nonaktifkan' : 'Aktifkan')),
        ],
      ),
    );
    if (confirmed != true) return;
    final result = await provider.setTwoFactor(!enabled);
    if (!context.mounted) return;
    final secret = result['setup_secret']?.toString();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(secret == null || secret.isEmpty
          ? 'Pengaturan 2FA diperbarui.'
          : 'Tambahkan secret ini ke aplikasi authenticator: $secret'),
      duration: const Duration(seconds: 8),
    ));
  }

  Future<void> _showReferral(BuildContext context) async {
    final result = await context.read<SerfixProvider>().getReferral();
    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Kode referral'),
        content: SelectableText(result['code']?.toString() ?? '-'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup')),
        ],
      ),
    );
  }

  Future<void> _changePassword(BuildContext context) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ubah password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: currentCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password saat ini'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: newCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Password baru (min. 8 karakter)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: confirmCtrl,
              obscureText: true,
              decoration:
                  const InputDecoration(labelText: 'Konfirmasi password baru'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      if (newCtrl.text != confirmCtrl.text) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Konfirmasi password tidak cocok.')),
        );
      } else {
        try {
          await context.read<SerfixProvider>().changePassword(
                currentPassword: currentCtrl.text,
                newPassword: newCtrl.text,
              );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Password berhasil diubah.')),
            );
          }
        } catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(error.toString())),
            );
          }
        }
      }
    }
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final passwordCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Nonaktifkan & hapus akun?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Data pribadi akan dihapus dan akun tidak bisa digunakan kembali. Masukkan password untuk konfirmasi.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passwordCtrl,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password Anda'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hapus akun')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      try {
        final auth = context.read<AuthProvider>();
        await context.read<SerfixProvider>().deleteAccount(passwordCtrl.text);
        if (context.mounted) {
          await auth.logout();
        }
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.toString())),
          );
        }
      }
    }
    passwordCtrl.dispose();
  }

  Future<void> _syncOffline(BuildContext context) async {
    final mutations = await SessionService.getSerfixMutations();
    if (!context.mounted) return;
    if (mutations.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Tidak ada perubahan offline untuk sinkronisasi.')),
      );
      return;
    }
    try {
      await context.read<SerfixProvider>().syncOfflineMutations(mutations);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Perubahan offline berhasil disinkronkan.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    return Scaffold(
      appBar: const SerfixAppBar(
        title: 'Pengaturan',
        subtitle: 'Preferensi dan keamanan akun',
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.x4),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x4),
              child: Row(
                children: [
                  Container(
                    width: AppSpacing.appLogoSize,
                    height: AppSpacing.appLogoSize,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: const Icon(
                      Icons.person_outline,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.name ?? 'Pengguna SerFix',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          '${user?.email ?? ''} · ${user?.role ?? ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.verified_user_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.x6),
          Text('Tampilan', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.x2),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x3),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.settings_suggest_outlined),
                    label: Text('Sistem'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode_outlined),
                    label: Text('Terang'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode_outlined),
                    label: Text('Gelap'),
                  ),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (value) =>
                    settings.setThemeMode(value.single),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.x6),
          Text('Sinkronisasi dan push',
              style: Theme.of(context).textTheme.titleMedium),
          Card(
            child: Column(
              children: [
                FutureBuilder<String?>(
                  future: SessionService.getPushToken(),
                  builder: (_, snapshot) {
                    final token = snapshot.data ?? '';
                    final registered = token.isNotEmpty;
                    return Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.notifications_active_outlined),
                          title: const Text('Daftarkan perangkat push'),
                          subtitle: Text(registered
                              ? 'Token terdaftar (${token.length > 16 ? '${token.substring(0, 16)}...' : token})'
                              : 'Tambahkan token FCM/APNs dari provider push.'),
                          onTap: () => _registerPushDevice(context),
                        ),
                        if (registered) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: const Icon(Icons.notifications_off_outlined),
                            title: const Text('Hapus registrasi push perangkat'),
                            subtitle: const Text(
                                'Hentikan pengiriman notifikasi push ke perangkat ini'),
                            onTap: () async {
                              try {
                                await context
                                    .read<SerfixProvider>()
                                    .unregisterPushDevice();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            'Registrasi push perangkat dihapus.')),
                                  );
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(error.toString())),
                                  );
                                }
                              }
                            },
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: const Text('Sinkronkan data offline'),
                  subtitle: const Text('Unggah perubahan yang masih antre.'),
                  onTap: () => _syncOffline(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.x6),
          Text('Profil dan keamanan',
              style: Theme.of(context).textTheme.titleMedium),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Profil dan kontak darurat'),
                  subtitle: const Text('Nama, telepon, dan alamat darurat'),
                  onTap: () => _editProfile(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.security_outlined),
                  title: const Text('Two-factor authentication'),
                  subtitle: const Text('Aktifkan atau nonaktifkan 2FA TOTP'),
                  onTap: () => _toggleTwoFactor(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.card_giftcard_outlined),
                  title: const Text('Kode referral'),
                  subtitle: const Text('Bagikan kode untuk mendapat poin'),
                  onTap: () => _showReferral(context),
                ),
                if (user?.isGuest != true) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.password_outlined),
                    title: const Text('Ubah password'),
                    subtitle: const Text('Ganti kata sandi akun Anda'),
                    onTap: () => _changePassword(context),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.delete_forever_outlined,
                        color: AppColors.error),
                    title: Text('Hapus / nonaktifkan akun',
                        style: TextStyle(color: AppColors.error)),
                    subtitle: const Text('Hapus data pribadi dan tutup sesi'),
                    onTap: () => _deleteAccount(context),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.x6),
          Text('Server', style: Theme.of(context).textTheme.titleMedium),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.link),
                  title: const Text('Base URL API'),
                  subtitle: Text(settings.apiBaseUrl),
                  onTap: () => _editApiUrl(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restart_alt),
                  title: const Text('Kembalikan URL bawaan'),
                  onTap: () => _resetApiBaseUrl(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () => _logout(context),
            icon: const Icon(Icons.logout),
            label: const Text('Keluar dari akun'),
          ),
        ],
      ),
    );
  }
}
