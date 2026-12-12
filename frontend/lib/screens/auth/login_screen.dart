import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/serfix_components.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _otpController = TextEditingController();
  bool _obscurePassword = true;

  /// Kolom kode authenticator hanya untuk akun dengan 2FA. Disembunyikan
  /// sampai pengguna memintanya atau server menolak karena kode kosong.
  bool _showOtp = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final success = await auth.login(
      _emailController.text.trim(),
      _passwordController.text,
      otp: _otpController.text.trim(),
    );

    if (!success && mounted) {
      // Server membalas "Kode authenticator tidak valid." untuk akun 2FA
      // yang login tanpa kode: tampilkan kolomnya.
      if ((auth.errorMessage ?? '').toLowerCase().contains('authenticator')) {
        setState(() => _showOtp = true);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'Login gagal.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _forgotPassword() async {
    final emailController =
        TextEditingController(text: _emailController.text.trim());
    final otpController = TextEditingController();
    final passwordController = TextEditingController();
    var otpRequested = false;

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Reset password'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                if (otpRequested) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: otpController,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Kode OTP 6 digit'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    decoration:
                        const InputDecoration(labelText: 'Password baru'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final provider = dialogContext.read<SerfixProvider>();
                  if (!otpRequested) {
                    await provider
                        .requestPasswordOtp(emailController.text.trim());
                    setDialogState(() => otpRequested = true);
                  } else {
                    await provider.resetPassword(
                      email: emailController.text.trim(),
                      otp: otpController.text.trim(),
                      password: passwordController.text,
                    );
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, true);
                    }
                  }
                } catch (error) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(content: Text(error.toString())),
                    );
                  }
                }
              },
              child: Text(otpRequested ? 'Reset password' : 'Kirim OTP'),
            ),
          ],
        ),
      ),
    );
    emailController.dispose();
    otpController.dispose();
    passwordController.dispose();
    if (result == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password berhasil diperbarui.')),
      );
    }
  }

  Future<void> _showServerConfigDialog() async {
    final settings = context.read<SettingsProvider>();
    final controller = TextEditingController(text: settings.apiBaseUrl);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Konfigurasi Server Laragon'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Pilih atau masukkan Base URL REST API PHP:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Base URL API',
                prefixIcon: Icon(Icons.link),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                ActionChip(
                  label: const Text('Localhost (Web/Desktop)',
                      style: TextStyle(fontSize: 11)),
                  onPressed: () =>
                      controller.text = 'http://localhost/serfix/api',
                ),
                ActionChip(
                  label: const Text('10.0.2.2 (Emulator Android)',
                      style: TextStyle(fontSize: 11)),
                  onPressed: () =>
                      controller.text = 'http://10.0.2.2/serfix/api',
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || !mounted) return;

    final saved = await settings.setApiBaseUrl(value);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved
            ? 'Alamat server berhasil disimpan.'
            : settings.errorMessage ?? 'Gagal menyimpan alamat server.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: SerfixAppBar(
        title: 'SerFix',
        leading: const SerfixBrandMark(),
        actions: [
          // Disembunyikan pada build produksi (alamat server dikunci).
          if (context.read<SettingsProvider>().canEditApiBaseUrl)
            IconButton(
              constraints: const BoxConstraints(
                minWidth: AppSpacing.tapTarget,
                minHeight: AppSpacing.tapTarget,
              ),
              icon: const Icon(Icons.tune_rounded),
              tooltip: 'Konfigurasi server',
              onPressed: _showServerConfigDialog,
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x5,
                AppSpacing.x6,
                AppSpacing.x5,
                AppSpacing.x8,
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Masuk ke akun Anda',
                        style: theme.textTheme.headlineSmall),
                    const SizedBox(height: AppSpacing.x2),
                    Text(
                      'Pesan teknisi, setujui biaya sebelum dikerjakan, dan '
                      'pantau servis AC dan elektronik di rumah.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Alamat email',
                        hintText: 'nama@email.com',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Email wajib diisi';
                        }
                        if (!value.contains('@')) {
                          return 'Format email tidak valid';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.x3),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: _showOtp
                          ? TextInputAction.next
                          : TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) {
                        if (!_showOtp && !auth.isLoading) unawaited(_login());
                      },
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Tampilkan password'
                              : 'Sembunyikan password',
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Password wajib diisi';
                        }
                        if (value.length < 6) {
                          return 'Password minimal 6 karakter';
                        }
                        return null;
                      },
                    ),
                    if (_showOtp) ...[
                      const SizedBox(height: AppSpacing.x3),
                      TextFormField(
                        controller: _otpController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        onFieldSubmitted: (_) {
                          if (!auth.isLoading) unawaited(_login());
                        },
                        decoration: const InputDecoration(
                          labelText: 'Kode authenticator',
                          helperText: 'Akun ini memakai verifikasi dua '
                              'langkah. Buka aplikasi authenticator Anda.',
                          helperMaxLines: 2,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.x1),
                    Row(
                      children: [
                        if (!_showOtp)
                          TextButton(
                            onPressed: () => setState(() => _showOtp = true),
                            child: const Text('Pakai kode authenticator'),
                          ),
                        const Spacer(),
                        TextButton(
                          onPressed: _forgotPassword,
                          child: const Text('Lupa password?'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.x3),
                    SerfixPrimaryButton(
                      label: 'Masuk',
                      isLoading: auth.isLoading,
                      onPressed: auth.isLoading ? null : _login,
                    ),
                    const SizedBox(height: AppSpacing.x2),
                    TextButton(
                      onPressed: auth.isLoading
                          ? null
                          : () =>
                              context.read<AuthProvider>().startGuestSession(),
                      child: const Text('Lanjutkan sebagai tamu'),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    const Divider(),
                    const SizedBox(height: AppSpacing.x3),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('Belum punya akun?',
                            style: theme.textTheme.bodyMedium),
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const RegisterScreen(),
                              ),
                            );
                          },
                          child: const Text('Daftar sekarang'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
