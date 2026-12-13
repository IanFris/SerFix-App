import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';
import 'form_dialog.dart';

/// Dialog dengan satu isian teks. Mengembalikan isinya tanpa spasi di ujung,
/// atau null bila dibatalkan.
///
/// Kecuali [optional], tombol kirim baru aktif setelah ada isinya, jadi
/// pengguna tidak menekan tombol lalu baru tahu ada yang kurang.
Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  required String label,
  required String submitLabel,
  String? message,
  String? hint,
  bool optional = false,
  int maxLines = 3,
  int maxLength = 500,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _TextPromptDialog(
        title: title,
        label: label,
        submitLabel: submitLabel,
        message: message,
        hint: hint,
        optional: optional,
        maxLines: maxLines,
        maxLength: maxLength,
      ),
    );

class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog({
    required this.title,
    required this.label,
    required this.submitLabel,
    required this.message,
    required this.hint,
    required this.optional,
    required this.maxLines,
    required this.maxLength,
  });

  final String title;
  final String label;
  final String submitLabel;
  final String? message;
  final String? hint;
  final bool optional;
  final int maxLines;
  final int maxLength;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: SizedBox(
        width: dialogFieldWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) ...[
              Text(message),
              const SizedBox(height: AppSpacing.x4),
            ],
            TextField(
              controller: _controller,
              minLines: 1,
              maxLines: widget.maxLines,
              maxLength: widget.maxLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: widget.label,
                hintText: widget.hint,
                hintMaxLines: 2,
                counterText: '',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kembali'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) {
            final text = value.text.trim();
            return FilledButton(
              onPressed: text.isEmpty && !widget.optional
                  ? null
                  : () => Navigator.pop(context, text),
              child: Text(widget.submitLabel),
            );
          },
        ),
      ],
    );
  }
}
