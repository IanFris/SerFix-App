import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import '../widgets/form_dialog.dart';
import '../widgets/not_loaded.dart';

/// Catatan teknisi untuk satu pesanan: hasil pemeriksaan, yang dikerjakan,
/// dan sparepart yang dipakai. Server menghitung ulang biayanya dari sini.
class WorkOrderDialog extends StatefulWidget {
  const WorkOrderDialog({super.key, required this.request});

  final SerfixRequest request;

  @override
  State<WorkOrderDialog> createState() => _WorkOrderDialogState();
}

class _WorkOrderDialogState extends State<WorkOrderDialog> {
  late final TextEditingController _diagnosis;
  late final TextEditingController _description;
  late final TextEditingController _notes;
  final Map<int, int> _selected = {};
  bool _saving = false;

  /// Sudah mencoba menyimpan: kolom wajib yang kosong ditandai.
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _diagnosis = TextEditingController(text: widget.request.diagnosis ?? '');
    _description =
        TextEditingController(text: widget.request.workDescription ?? '');
    _notes = TextEditingController(text: widget.request.technicianNotes ?? '');
    for (final part in widget.request.parts) {
      if (part.quantity > 0) {
        _selected[part.id] = part.quantity;
      }
    }
  }

  @override
  void dispose() {
    _diagnosis.dispose();
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final parts = provider.parts;
    return AlertDialog(
      title: Text('Catatan pekerjaan #${widget.request.id}'),
      content: SizedBox(
        width: dialogFieldWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _input(_diagnosis, 'Hasil pemeriksaan',
                  hint: 'Contoh: kapasitor kipas lemah', required: true),
              _input(_description, 'Yang dikerjakan',
                  hint: 'Contoh: ganti kapasitor, cuci filter', required: true),
              _input(_notes, 'Catatan lain (opsional)'),
              const SizedBox(height: AppSpacing.x2),
              Text('Sparepart yang dipakai', style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.x1),
              if (parts.isEmpty)
                Text(provider.hasSynced
                    ? 'Belum ada sparepart di gudang.'
                    : notLoadedText(provider))
              else
                for (final part in parts)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _selected.containsKey(part.id),
                    title: Text(part.name),
                    subtitle: Text(joinFacts([
                      part.stock > 0 ? 'Sisa ${part.stock}' : 'Stok habis',
                      formatRupiah(part.unitPrice),
                    ])),
                    // Yang sudah tercatat tetap bisa dilepas walau stok habis.
                    onChanged:
                        part.stock <= 0 && !_selected.containsKey(part.id)
                            ? null
                            : (selected) => setState(() {
                                  if (selected ?? false) {
                                    _selected[part.id] = 1;
                                  } else {
                                    _selected.remove(part.id);
                                  }
                                }),
                  ),
              for (final id in _selected.keys.toList()) _quantityRow(id, parts),
              if (widget.request.estimateApproved) ...[
                const SizedBox(height: AppSpacing.x3),
                Text(
                  'Kalau biayanya berubah, pekerjaan menunggu persetujuan '
                  'pelanggan lagi.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Kembali'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan catatan'),
        ),
      ],
    );
  }

  Widget _quantityRow(int id, List<SerfixPart> parts) {
    final quantity = _selected[id] ?? 1;
    final name = parts
            .where((part) => part.id == id)
            .map((part) => part.name)
            .firstOrNull ??
        widget.request.parts
            .where((part) => part.id == id)
            .map((part) => part.name)
            .firstOrNull ??
        'Sparepart lama';
    return Row(
      children: [
        Expanded(child: Text(name)),
        IconButton(
          tooltip: 'Kurangi $name',
          onPressed: quantity > 1
              ? () => setState(() => _selected[id] = quantity - 1)
              : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text('$quantity'),
        IconButton(
          tooltip: 'Tambah $name',
          onPressed: () => setState(() => _selected[id] = quantity + 1),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }

  Widget _input(TextEditingController controller, String label,
          {String? hint, bool required = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.x3),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (_, value, __) => TextField(
            controller: controller,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
              errorText: required && _checked && value.text.trim().isEmpty
                  ? '$label belum diisi'
                  : null,
            ),
          ),
        ),
      );

  Future<void> _save() async {
    setState(() => _checked = true);
    if (_diagnosis.text.trim().isEmpty || _description.text.trim().isEmpty) {
      return;
    }
    setState(() => _saving = true);
    try {
      await context.read<SerfixProvider>().saveWorkOrder(
            requestId: widget.request.id,
            diagnosis: _diagnosis.text.trim(),
            description: _description.text.trim(),
            notes: _notes.text.trim(),
            parts: _selected.entries
                .map((entry) => {
                      'part_id': entry.key,
                      'quantity': entry.value,
                    })
                .toList(),
          );
      if (!mounted) return;
      Navigator.pop(context);
      showSerfixMessage(
          context, 'Catatan pekerjaan #${widget.request.id} tersimpan.');
    } catch (error) {
      if (mounted) showSerfixError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
