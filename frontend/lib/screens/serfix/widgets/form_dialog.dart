import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_spacing.dart';

/// Lebar isi dialog yang punya isian. Di HP dialognya selebar yang muat, di
/// tablet berhenti di sini supaya kolomnya tidak melar.
const dialogFieldWidth = 480.0;

/// Dialog berisi beberapa isian.
///
/// Tombol simpan memeriksa semua isian dulu. Yang kurang ditunjukkan di
/// kolomnya masing-masing, dan isian lain tidak hilang. Untuk satu isian saja,
/// pakai `showTextPrompt`.
class FormDialog extends StatefulWidget {
  const FormDialog({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.onSubmit,
    required this.children,
    this.destructive = false,
  });

  final String title;
  final String submitLabel;

  /// Tombolnya berwarna merah, untuk tindakan yang tidak bisa dibatalkan.
  final bool destructive;

  /// Dipanggil setelah semua isian lolos pemeriksaan.
  final VoidCallback onSubmit;
  final List<Widget> children;

  @override
  State<FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<FormDialog> {
  final _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: dialogFieldWidth,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < widget.children.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.x3),
                widget.children[i],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kembali'),
        ),
        FilledButton(
          style: widget.destructive
              ? FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                )
              : null,
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              widget.onSubmit();
            }
          },
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}

/// Isian teks di dalam [FormDialog]. Kecuali [optional], kolom kosong ditolak
/// dengan "`label` belum diisi".
class FormTextField extends StatelessWidget {
  const FormTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.suffix,
    this.helper,
    this.optional = false,
    this.maxLength = 120,
    this.maxLines = 1,
    this.keyboardType,
    this.capitalization = TextCapitalization.sentences,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? suffix;
  final String? helper;
  final bool optional;
  final int maxLength;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;

  /// Pemeriksaan tambahan; hanya dipanggil bila kolomnya terisi.
  final String? Function(String value)? validator;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        minLines: 1,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboardType,
        textCapitalization: capitalization,
        validator: (value) {
          final text = (value ?? '').trim();
          if (text.isEmpty) return optional ? null : '$label belum diisi';
          return validator?.call(text);
        },
        decoration: InputDecoration(
          labelText: optional ? '$label (opsional)' : label,
          hintText: hint,
          suffixText: suffix,
          helperText: helper,
          helperMaxLines: 3,
          errorMaxLines: 3,
          counterText: '',
        ),
      );
}

/// Isian password dengan tombol untuk melihat isinya. Tanpa [validator],
/// hanya kolom kosong yang ditolak.
class FormPasswordField extends StatefulWidget {
  const FormPasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;
  final String? Function(String? value)? validator;

  @override
  State<FormPasswordField> createState() => _FormPasswordFieldState();
}

class _FormPasswordFieldState extends State<FormPasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _hidden,
        validator: widget.validator ??
            (value) => value == null || value.isEmpty
                ? '${widget.label} belum diisi'
                : null,
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          helperMaxLines: 3,
          errorMaxLines: 3,
          suffixIcon: IconButton(
            tooltip: _hidden ? 'Tampilkan password' : 'Sembunyikan password',
            onPressed: () => setState(() => _hidden = !_hidden),
            icon: Icon(_hidden
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined),
          ),
        ),
      );
}

/// Isian yang dipilih lewat dialog lain, mis. tanggal atau jam. Mengetuknya
/// memanggil [onTap].
class FormPickerField extends StatelessWidget {
  const FormPickerField({
    super.key,
    required this.label,
    required this.text,
    required this.onTap,
    this.icon = Icons.calendar_today_outlined,
    this.helper,
    this.error,
  });

  final String label;
  final String text;
  final VoidCallback onTap;
  final IconData icon;
  final String? helper;
  final String? error;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          onTap: onTap,
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: label,
              helperText: helper,
              helperMaxLines: 3,
              errorText: error,
              errorMaxLines: 3,
              suffixIcon: Icon(icon, size: 18),
            ),
            child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ),
      );
}

/// Isian angka bulat (jumlah, menit, rupiah). Hanya angka yang bisa diketik,
/// jadi "150.000" tidak terbaca sebagai 150.
class FormNumberField extends StatelessWidget {
  const FormNumberField({
    super.key,
    required this.controller,
    required this.label,
    this.prefix,
    this.suffix,
    this.helper,
    this.optional = false,
    this.min = 0,
    this.max,
  });

  final TextEditingController controller;
  final String label;
  final String? prefix;
  final String? suffix;
  final String? helper;
  final bool optional;
  final int min;
  final int? max;

  /// Isi kolom; null bila kosong.
  static int? valueOf(TextEditingController controller) =>
      int.tryParse(controller.text);

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(10),
        ],
        validator: (value) {
          final number = int.tryParse(value ?? '');
          if (number == null) return optional ? null : '$label belum diisi';
          if (number < min) return 'Minimal $min';
          final limit = max;
          if (limit != null && number > limit) return 'Maksimal $limit';
          return null;
        },
        decoration: InputDecoration(
          labelText: optional ? '$label (opsional)' : label,
          prefixText: prefix,
          suffixText: suffix,
          helperText: helper,
          helperMaxLines: 3,
          errorMaxLines: 3,
        ),
      );
}
