import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';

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

  @override
  void initState() {
    super.initState();
    _diagnosis = TextEditingController(text: widget.request.diagnosis ?? '');
    _description =
        TextEditingController(text: widget.request.workDescription ?? '');
    _notes = TextEditingController(text: widget.request.technicianNotes ?? '');
    for (final part in widget.request.parts) {
      final id = (part['id'] as num?)?.toInt();
      final quantity = (part['quantity'] as num?)?.toInt();
      if (id != null && quantity != null && quantity > 0) {
        _selected[id] = quantity;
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
    final parts = context.watch<SerfixProvider>().parts;
    return AlertDialog(
      title: Text('Work order #${widget.request.id}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogInput(_diagnosis, 'Diagnosis'),
              _dialogInput(_description, 'Pekerjaan yang dilakukan'),
              _dialogInput(_notes, 'Catatan teknisi', maxLines: 2),
              const SizedBox(height: 8),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Sparepart',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
              if (parts.isEmpty)
                const Text('Belum ada stok sparepart untuk dipilih.')
              else
                ...parts.map((part) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _selected.containsKey(part.id),
                      title: Text(part.name),
                      subtitle: Text(
                          '${part.stock} tersedia · ${formatRupiah(part.unitPrice)}'),
                      onChanged: part.stock <= 0
                          ? null
                          : (selected) => setState(() {
                                if (selected == true) {
                                  _selected[part.id] = 1;
                                } else {
                                  _selected.remove(part.id);
                                }
                              }),
                    )),
              for (final id in _selected.keys.toList())
                Row(
                  children: [
                    Expanded(
                      child: Text(parts
                              .where((part) => part.id == id)
                              .map((part) => part.name)
                              .firstOrNull ??
                          'Sparepart $id'),
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        final value = _selected[id] ?? 1;
                        if (value > 1) _selected[id] = value - 1;
                      }),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text('${_selected[id]}'),
                    IconButton(
                      onPressed: () => setState(
                          () => _selected[id] = (_selected[id] ?? 0) + 1),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Menyimpan...' : 'Simpan work order'),
        ),
      ],
    );
  }

  Widget _dialogInput(TextEditingController controller, String label,
          {int maxLines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          maxLines: maxLines,
          decoration: InputDecoration(labelText: label),
        ),
      );

  Future<void> _save() async {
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
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) showSerfixMessage(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
