import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/field_checks.dart';
import '../../core/theme/app_spacing.dart';
import '../../models/json_utils.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/session_service.dart';
import '../../widgets/serfix_components.dart';
import '../serfix/customer_features_pages.dart';
import '../serfix/serfix_helpers.dart';
import '../serfix/widgets/confirm_dialog.dart';
import '../serfix/widgets/form_dialog.dart';
import '../serfix/widgets/serfix_common.dart';
import 'server_address_dialog.dart';

/// Keluar dari akun setelah pengguna memastikannya.
Future<void> confirmLogout(BuildContext context) async {
  final confirmed = await confirmAction(
    context,
    title: 'Keluar dari akun?',
    message: 'Untuk melihat pesanan lagi, Anda perlu masuk dengan email dan '
        'password.',
    confirmLabel: 'Keluar',
  );
  if (confirmed && context.mounted) await _leave(context);
}

/// Halaman yang dibuka di atas halaman utama ikut ditutup, supaya layar masuk
/// terlihat.
Future<void> _leave(BuildContext context) async {
  final navigator = Navigator.of(context);
  await context.read<AuthProvider>().logout();
  navigator.popUntil((route) => route.isFirst);
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Profil terbaru dari server; null bila gagal (alasannya sudah tampil).
  Future<UserProfile?> _loadProfile(BuildContext context) async {
    try {
      return await context.read<SerfixProvider>().getProfile();
    } catch (error) {
      if (context.mounted) showSerfixError(context, error);
      return null;
    }
  }

  Future<void> _editProfile(BuildContext context) async {
    final provider = context.read<SerfixProvider>();
    final auth = context.read<AuthProvider>();
    final profile = await _loadProfile(context);
    if (profile == null || !context.mounted) return;
    final form = await showDialog<_ProfileForm>(
      context: context,
      builder: (_) => _ProfileDialog(profile: profile),
    );
    if (form == null || !context.mounted) return;
    await runWithFeedback(
      context,
      () async {
        await provider.saveProfile(form.name, form.phone, form.emergencyPhone);
        await auth.updateName(form.name);
      },
      success: 'Profil Anda tersimpan.',
    );
  }

  Future<void> _changeTwoFactor(BuildContext context) async {
    final provider = context.read<SerfixProvider>();
    final profile = await _loadProfile(context);
    if (profile == null || !context.mounted) return;
    final turnOff = profile.twoFactorEnabled;
    final confirmed = await confirmAction(
      context,
      title: turnOff
          ? 'Matikan verifikasi dua langkah?'
          : 'Nyalakan verifikasi dua langkah?',
      message: turnOff
          ? 'Setelah ini, email dan password saja sudah cukup untuk masuk.'
          : 'Setiap kali masuk, Anda juga diminta kode dari aplikasi '
              'authenticator, misalnya Google Authenticator. Pasang dulu '
              'aplikasinya sebelum melanjutkan.',
      confirmLabel: turnOff ? 'Matikan' : 'Nyalakan',
    );
    if (!confirmed) return;
    try {
      final result = await provider.setTwoFactor(!turnOff);
      if (!context.mounted) return;
      final key = jsonString(result['setup_secret']);
      if (key.isEmpty) {
        showSerfixMessage(context, 'Verifikasi dua langkah dimatikan.');
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _AuthenticatorKeyDialog(secret: key),
      );
    } catch (error) {
      if (context.mounted) showSerfixError(context, error);
    }
  }

  Future<void> _changePassword(BuildContext context) async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_PasswordForm>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (form == null || !context.mounted) return;
    await runWithFeedback(
      context,
      () => provider.changePassword(
        currentPassword: form.current,
        newPassword: form.next,
      ),
      success: 'Password diganti. HP lain yang memakai akun ini otomatis '
          'keluar.',
    );
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final provider = context.read<SerfixProvider>();
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (password == null || !context.mounted) return;
    try {
      await provider.deleteAccount(password);
      if (!context.mounted) return;
      showSerfixMessage(context, 'Akun Anda sudah dihapus.');
      await _leave(context);
    } catch (error) {
      if (context.mounted) showSerfixError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final signedIn = user != null && !user.isGuest;
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Pengaturan'),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.x4),
        children: [
          if (signedIn) ...[
            _AccountCard(name: user.name, email: user.email),
            const SizedBox(height: AppSpacing.x6),
          ],
          const SectionHeading(title: 'Tampilan'),
          const SizedBox(height: AppSpacing.x2),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x3),
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.system, label: Text('Ikuti HP')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (value) =>
                    settings.setThemeMode(value.single),
              ),
            ),
          ),
          if (signedIn) ...[
            const SizedBox(height: AppSpacing.x6),
            const SectionHeading(title: 'Notifikasi'),
            const SizedBox(height: AppSpacing.x2),
            const Card(child: _PushSettingTile()),
            const SizedBox(height: AppSpacing.x6),
            const SectionHeading(title: 'Akun Anda'),
            const SizedBox(height: AppSpacing.x2),
            _accountTiles(context, isCustomer: user.role == 'customer'),
            const _UnsentChangesCard(),
          ],
          // Disembunyikan di aplikasi produksi: alamat servernya dikunci.
          if (settings.canEditApiBaseUrl) ...[
            const SizedBox(height: AppSpacing.x6),
            const SectionHeading(title: 'Untuk pengembang'),
            const SizedBox(height: AppSpacing.x2),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: const Text('Alamat server'),
                    subtitle: Text(settings.apiBaseUrl),
                    onTap: () => changeServerAddress(context),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.restart_alt),
                    title: const Text('Pakai alamat bawaan'),
                    onTap: () => restoreServerAddress(context),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.x6),
          if (signedIn)
            OutlinedButton.icon(
              onPressed: () => confirmLogout(context),
              icon: const Icon(Icons.logout),
              label: const Text('Keluar'),
            )
          else
            SerfixPrimaryButton(
              label: 'Masuk atau daftar',
              onPressed: () => _leave(context),
            ),
        ],
      ),
    );
  }

  Widget _accountTiles(BuildContext context, {required bool isCustomer}) {
    final danger = Theme.of(context).colorScheme.error;
    return Card(
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: const Text('Nama dan nomor HP'),
            subtitle: const Text('Termasuk nomor darurat'),
            onTap: () => _editProfile(context),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.password_outlined),
            title: const Text('Ganti password'),
            subtitle: const Text('HP lain yang memakai akun ini ikut keluar'),
            onTap: () => _changePassword(context),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.security_outlined),
            title: const Text('Verifikasi dua langkah'),
            subtitle: const Text('Kode tambahan setiap kali masuk'),
            onTap: () => _changeTwoFactor(context),
          ),
          if (isCustomer) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.card_giftcard_outlined),
              title: const Text('Kode ajak teman'),
              subtitle: const Text('Ada di halaman Voucher dan poin'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => const CustomerRewardsPage()),
              ),
            ),
          ],
          const Divider(height: 1),
          ListTile(
            leading: Icon(Icons.delete_outline, color: danger),
            title: Text('Hapus akun', style: TextStyle(color: danger)),
            subtitle: const Text('Tidak bisa dikembalikan'),
            onTap: () => _deleteAccount(context),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.name, required this.email});

  final String name;
  final String email;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Row(
          children: [
            SerfixAvatar(name: name),
            const SizedBox(width: AppSpacing.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppSpacing.x1),
                  Text(email, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _ProfileForm = ({String name, String phone, String emergencyPhone});

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({required this.profile});

  final UserProfile profile;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final _name = TextEditingController(text: widget.profile.name);
  late final _phone = TextEditingController(text: widget.profile.phone);
  late final _emergency =
      TextEditingController(text: widget.profile.emergencyPhone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _emergency.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
        title: 'Profil Anda',
        submitLabel: 'Simpan',
        onSubmit: () => Navigator.pop<_ProfileForm>(context, (
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          emergencyPhone: _emergency.text.trim(),
        )),
        children: [
          FormTextField(
            controller: _name,
            label: 'Nama',
            maxLength: 100,
            capitalization: TextCapitalization.words,
          ),
          FormTextField(
            controller: _phone,
            label: 'Nomor HP',
            optional: true,
            maxLength: 30,
            keyboardType: TextInputType.phone,
          ),
          FormTextField(
            controller: _emergency,
            label: 'Nomor darurat',
            helper: 'Nomor orang lain yang bisa dihubungi.',
            optional: true,
            maxLength: 30,
            keyboardType: TextInputType.phone,
          ),
        ],
      );
}

typedef _PasswordForm = ({String current, String next});

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
        title: 'Ganti password',
        submitLabel: 'Ganti password',
        onSubmit: () => Navigator.pop<_PasswordForm>(
            context, (current: _current.text, next: _next.text)),
        children: [
          FormPasswordField(controller: _current, label: 'Password sekarang'),
          FormPasswordField(
            controller: _next,
            label: 'Password baru',
            helper: 'Minimal 8 karakter.',
            validator: (value) => checkNewPassword(value, minLength: 8),
          ),
          FormPasswordField(
            controller: _repeat,
            label: 'Ulangi password baru',
            validator: (value) => value == _next.text
                ? null
                : 'Belum sama dengan password baru di atas',
          ),
        ],
      );
}

/// Kunci authenticator hanya dikirim server sekali, jadi dialog ini hanya
/// tertutup lewat tombolnya.
class _AuthenticatorKeyDialog extends StatelessWidget {
  const _AuthenticatorKeyDialog({required this.secret});

  final String secret;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Simpan kunci ini sekarang'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tambahkan akun baru di aplikasi authenticator, lalu masukkan '
              'kunci ini. Kuncinya hanya tampil sekali. Tanpa kunci ini, Anda '
              'tidak bisa masuk lagi setelah keluar.',
            ),
            const SizedBox(height: AppSpacing.x4),
            SelectableText(secret, style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.x2),
            OutlinedButton.icon(
              onPressed: () =>
                  unawaited(Clipboard.setData(ClipboardData(text: secret))),
              icon: const Icon(Icons.copy_outlined, size: 18),
              label: const Text('Salin kunci'),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Sudah saya simpan'),
          ),
        ],
      ),
    );
  }
}

/// Ditutup dengan password yang diketik, atau null bila dibatalkan.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
        title: 'Hapus akun Anda?',
        submitLabel: 'Hapus akun',
        destructive: true,
        onSubmit: () => Navigator.pop(context, _password.text),
        children: [
          const Text(
            'Nama, email, dan nomor HP Anda dihapus, dan akun ini tidak bisa '
            'dipakai lagi. Riwayat pesanan, alamat, dan perangkat tetap '
            'tersimpan di SerFix.',
          ),
          const Text('Kalau masih ada pesanan yang berjalan, selesaikan atau '
              'batalkan dulu.'),
          FormPasswordField(controller: _password, label: 'Password Anda'),
        ],
      );
}

/// Perubahan yang belum sampai ke server. Tidak tampil selama antreannya
/// kosong.
class _UnsentChangesCard extends StatefulWidget {
  const _UnsentChangesCard();

  @override
  State<_UnsentChangesCard> createState() => _UnsentChangesCardState();
}

class _UnsentChangesCardState extends State<_UnsentChangesCard> {
  List<Map<String, dynamic>> _changes = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final changes = await SessionService.getSerfixMutations();
    if (mounted) setState(() => _changes = changes);
  }

  Future<void> _send() async {
    final provider = context.read<SerfixProvider>();
    await runWithFeedback(
      context,
      () => provider.syncOfflineMutations(_changes),
      success: 'Semua perubahan sudah terkirim.',
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) => _changes.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: AppSpacing.x3),
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: Text('${_changes.length} perubahan belum terkirim'),
              subtitle: const Text('Ketuk untuk mengirimnya ke server'),
              onTap: _send,
            ),
          ),
        );
}

/// Sakelar notifikasi beserta keadaan pendaftaran HP ini.
class _PushSettingTile extends StatefulWidget {
  const _PushSettingTile();

  @override
  State<_PushSettingTile> createState() => _PushSettingTileState();
}

class _PushSettingTileState extends State<_PushSettingTile> {
  bool _busy = false;

  static String _statusText(PushStatus status) => switch (status) {
        PushStatus.checking => 'Sedang disiapkan...',
        PushStatus.active =>
          'Kabar pesanan, biaya, pembayaran, dan chat masuk walau SerFix '
              'ditutup.',
        PushStatus.disabled => 'Kabar baru hanya terlihat saat SerFix dibuka.',
        PushStatus.permissionDenied =>
          'HP Anda menolak notifikasi SerFix. Izinkan lewat pengaturan '
              'notifikasi HP.',
        PushStatus.notConfigured =>
          'Belum tersedia di versi ini. Kabar baru terlihat saat SerFix '
              'dibuka.',
        PushStatus.unsupported =>
          'Tidak tersedia di sini. Kabar baru terlihat saat SerFix dibuka.',
        PushStatus.error =>
          'HP ini belum berhasil didaftarkan. Matikan, lalu nyalakan lagi.',
      };

  Future<void> _toggle(bool enabled) async {
    setState(() => _busy = true);
    try {
      await context.read<SerfixProvider>().setPushEnabled(enabled);
    } catch (error) {
      if (mounted) showSerfixError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = context.watch<SerfixProvider>().pushStatus;
    final configurable =
        status != PushStatus.notConfigured && status != PushStatus.unsupported;
    final enabled = configurable && status != PushStatus.disabled;
    return SwitchListTile(
      secondary: Icon(enabled
          ? Icons.notifications_active_outlined
          : Icons.notifications_off_outlined),
      title: const Text('Notifikasi di HP ini'),
      subtitle: Text(_statusText(status)),
      value: enabled,
      onChanged: configurable && !_busy && status != PushStatus.checking
          ? _toggle
          : null,
    );
  }
}
