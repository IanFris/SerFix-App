import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/field_checks.dart';
import '../../core/theme/app_spacing.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/serfix_components.dart';
import '../serfix/serfix_helpers.dart';
import '../settings/server_address_dialog.dart';
import 'forgot_password_dialog.dart';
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

    if (success || !mounted) return;
    final message =
        auth.errorMessage ?? 'Anda belum berhasil masuk. Coba sekali lagi.';
    // Balasan server untuk akun dengan verifikasi dua langkah menyebut
    // "authenticator": tampilkan kolom kodenya.
    final needsCode =
        !_showOtp && message.toLowerCase().contains('authenticator');
    if (needsCode) setState(() => _showOtp = true);
    showSerfixMessage(context, message, error: !needsCode);
  }

  Future<void> _forgotPassword() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => ForgotPasswordDialog(email: _emailController.text.trim()),
    );
    if (changed == true && mounted) {
      showSerfixMessage(context,
          'Password baru tersimpan. Silakan masuk dengan password itu.');
    }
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
              tooltip: 'Alamat server',
              onPressed: () => changeServerAddress(context),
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
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        hintText: 'nama@email.com',
                      ),
                      validator: checkEmail,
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
                      validator: (value) => value == null || value.isEmpty
                          ? 'Password belum diisi'
                          : null,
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
                          helperText: 'Enam angka yang sedang tampil di '
                              'aplikasi authenticator Anda.',
                          helperMaxLines: 2,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.x1),
                    // Wrap, bukan Row: di layar sempit atau teks besar
                    // tombol kedua turun ke baris berikutnya.
                    Wrap(
                      alignment: _showOtp
                          ? WrapAlignment.end
                          : WrapAlignment.spaceBetween,
                      children: [
                        if (!_showOtp)
                          TextButton(
                            onPressed: () => setState(() => _showOtp = true),
                            child: const Text('Pakai kode authenticator'),
                          ),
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
                      child: const Text('Lihat-lihat dulu tanpa akun'),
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
