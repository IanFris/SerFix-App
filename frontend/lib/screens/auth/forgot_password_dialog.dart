import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/field_checks.dart';
import '../../core/theme/app_spacing.dart';
import '../../providers/serfix_provider.dart';
import '../serfix/serfix_helpers.dart';
import '../serfix/widgets/form_dialog.dart';

/// Membuat password baru dengan kode 6 angka dari server. Ditutup dengan
/// nilai true setelah password barunya tersimpan.
///
/// Server tidak memberi tahu apakah sebuah email terdaftar, dan belum
/// mengirim kodenya lewat email. Teks di sini sengaja tidak menjanjikan
/// keduanya.
class ForgotPasswordDialog extends StatefulWidget {
  const ForgotPasswordDialog({super.key, required this.email});

  /// Email yang sudah diketik di layar masuk; boleh kosong.
  final String email;

  @override
  State<ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<ForgotPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeRequested = false;
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<SerfixProvider>();
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      if (_codeRequested) {
        await provider.resetPassword(
          email: _email.text.trim(),
          otp: _code.text,
          password: _password.text,
        );
        if (mounted) Navigator.pop(context, true);
        return;
      }
      await provider.requestPasswordOtp(_email.text.trim());
      if (mounted) setState(() => _codeRequested = true);
    } catch (error) {
      if (mounted) setState(() => _problem = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final problem = _problem;
    return AlertDialog(
      scrollable: true,
      title: const Text('Lupa password'),
      content: SizedBox(
        width: dialogFieldWidth,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_codeRequested
                  ? 'Kalau ${_email.text.trim()} terdaftar, kode 6 angkanya '
                      'sudah dibuat dan berlaku 10 menit. Belum menerimanya? '
                      'Hubungi admin SerFix.'
                  : 'Tulis email akun Anda. Untuk mengganti password, Anda perlu '
                      'kode 6 angka dari SerFix.'),
              const SizedBox(height: AppSpacing.x4),
              if (!_codeRequested)
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  validator: checkEmail,
                  decoration: const InputDecoration(labelText: 'Email'),
                )
              else ...[
                TextFormField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  validator: (value) =>
                      value?.length == 6 ? null : 'Kodenya 6 angka',
                  decoration: const InputDecoration(labelText: 'Kode 6 angka'),
                ),
                const SizedBox(height: AppSpacing.x3),
                FormPasswordField(
                  controller: _password,
                  label: 'Password baru',
                  helper: 'Minimal 6 karakter.',
                  validator: checkNewPassword,
                ),
              ],
              if (problem != null) ...[
                const SizedBox(height: AppSpacing.x3),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    problem,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.error),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_codeRequested ? 'Simpan password baru' : 'Minta kode'),
        ),
      ],
    );
  }
}
