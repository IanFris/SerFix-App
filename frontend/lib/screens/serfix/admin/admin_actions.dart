import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import '../widgets/serfix_common.dart';

Future<void> openStockTransactions(BuildContext context) async {
  final provider = context.read<SerfixProvider>();
  final transactions = await provider.getStockTransactions();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 620),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                        child: SectionHeading(
                            title: 'Transaksi dan riwayat stok')),
                    IconButton(
                      tooltip: 'Catat transaksi',
                      onPressed: () async {
                        await _recordStockTransaction(sheetContext, provider);
                        final updated = await provider.getStockTransactions();
                        setSheetState(() => transactions
                          ..clear()
                          ..addAll(updated));
                      },
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (transactions.isEmpty)
                  const Text('Belum ada transaksi stok.')
                else
                  Expanded(
                    child: ListView(
                      shrinkWrap: true,
                      children: transactions
                          .map((item) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.swap_horiz),
                                title: Text(item['part_name']?.toString() ??
                                    'Sparepart'),
                                subtitle: Text(
                                    '${item['type']} · ${item['quantity']} unit · ${item['notes'] ?? ''}'),
                                trailing:
                                    Text(item['created_at']?.toString() ?? ''),
                              ))
                          .toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _recordStockTransaction(
    BuildContext context, SerfixProvider provider) async {
  int? partId;
  String type = 'in';
  final quantity = TextEditingController(text: '1');
  final cost = TextEditingController(text: '0');
  final reference = TextEditingController();
  final notes = TextEditingController();
  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        title: const Text('Catat transaksi stok'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: partId,
                decoration: const InputDecoration(labelText: 'Sparepart'),
                items: provider.parts
                    .map((part) => DropdownMenuItem(
                        value: part.id, child: Text(part.name)))
                    .toList(),
                onChanged: (value) => setState(() => partId = value),
              ),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Jenis'),
                items: const [
                  DropdownMenuItem(value: 'in', child: Text('Masuk')),
                  DropdownMenuItem(value: 'out', child: Text('Keluar')),
                  DropdownMenuItem(
                      value: 'adjustment', child: Text('Penyesuaian')),
                  DropdownMenuItem(value: 'return', child: Text('Retur')),
                ],
                onChanged: (value) => setState(() => type = value!),
              ),
              TextField(
                  controller: quantity,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Jumlah / stok baru')),
              TextField(
                  controller: cost,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Nilai satuan')),
              TextField(
                  controller: reference,
                  decoration: const InputDecoration(labelText: 'Referensi')),
              TextField(
                  controller: notes,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Catatan')),
            ],
          ),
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
    ),
  );
  if (saved == true && context.mounted) {
    final amount = int.tryParse(quantity.text);
    final unitCost = double.tryParse(cost.text);
    if (partId == null || amount == null || unitCost == null) {
      showSerfixMessage(context, 'Data transaksi stok tidak valid.',
          error: true);
    } else {
      await runWithFeedback(
        context,
        () => provider.adjustStock(
          partId: partId!,
          type: type,
          quantity: amount,
          unitCost: unitCost,
          reference: reference.text.trim(),
          notes: notes.text.trim(),
        ),
      );
    }
  }
  quantity.dispose();
  cost.dispose();
  reference.dispose();
  notes.dispose();
}

Future<void> showPartEditor(BuildContext context, {SerfixPart? part}) async {
  final provider = context.read<SerfixProvider>();
  final sku = TextEditingController(text: part?.sku ?? '');
  final name = TextEditingController(text: part?.name ?? '');
  final stock = TextEditingController(text: part?.stock.toString() ?? '0');
  final minimumStock =
      TextEditingController(text: part?.minimumStock.toString() ?? '3');
  final price =
      TextEditingController(text: part?.unitPrice.toStringAsFixed(0) ?? '0');
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(part == null ? 'Tambah sparepart' : 'Ubah sparepart'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
              controller: sku,
              decoration: const InputDecoration(labelText: 'SKU')),
          TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama')),
          TextField(
              controller: stock,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Stok')),
          TextField(
              controller: minimumStock,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Stok minimum')),
          TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Harga satuan')),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Simpan'),
        ),
      ],
    ),
  );
  if (result == true && context.mounted) {
    final count = int.tryParse(stock.text);
    final minimum = int.tryParse(minimumStock.text);
    final unitPrice = double.tryParse(price.text);
    if (count == null ||
        minimum == null ||
        unitPrice == null ||
        sku.text.trim().isEmpty ||
        name.text.trim().isEmpty) {
      showSerfixMessage(context, 'SKU, nama, stok, dan harga harus valid.',
          error: true);
    } else {
      await runWithFeedback(
        context,
        () => provider.savePart(
          id: part?.id,
          sku: sku.text.trim(),
          name: name.text.trim(),
          stock: count,
          unitPrice: unitPrice,
          minimumStock: minimum,
        ),
      );
    }
  }
  sku.dispose();
  name.dispose();
  stock.dispose();
  minimumStock.dispose();
  price.dispose();
}

Future<void> showTechnicianEditor(
  BuildContext context,
  Map<String, dynamic> member,
  List<ServiceCategory> categories,
) async {
  final id = int.tryParse('${member['id']}') ?? 0;
  if (id < 1) return;
  final provider = context.read<SerfixProvider>();
  final area =
      TextEditingController(text: member['service_area']?.toString() ?? '');
  final phone = TextEditingController(text: member['phone']?.toString() ?? '');
  bool available = '${member['is_available']}' != '0';
  final skills = <int>{
    for (final raw in (member['skill_ids']?.toString() ?? '').split(','))
      if (int.tryParse(raw.trim()) != null) int.parse(raw.trim()),
  };
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Ubah teknisi · ${member['name']}'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: area,
                    decoration:
                        const InputDecoration(labelText: 'Area layanan')),
                TextField(
                    controller: phone,
                    decoration:
                        const InputDecoration(labelText: 'Nomor telepon')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: available,
                  title: const Text('Tersedia untuk penugasan'),
                  onChanged: (v) => setState(() => available = v),
                ),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Keahlian teknisi'),
                  ),
                ),
                ...categories.map((category) => CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: skills.contains(category.id),
                      title: Text(category.name),
                      onChanged: (selected) => setState(() {
                        if (selected == true) {
                          skills.add(category.id);
                        } else {
                          skills.remove(category.id);
                        }
                      }),
                    )),
              ],
            ),
          ),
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
    ),
  );
  if (ok == true && context.mounted) {
    await runWithFeedback(
      context,
      () => provider.updateTechnician(
        id: id,
        area: area.text.trim(),
        phone: phone.text.trim(),
        isAvailable: available,
        skills: skills.toList(),
      ),
    );
  }
  area.dispose();
  phone.dispose();
}

Future<void> showCreateStaffDialog(
  BuildContext context,
  List<ServiceCategory> categories,
) async {
  final provider = context.read<SerfixProvider>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final area = TextEditingController();
  final phone = TextEditingController();
  String role = 'technician';
  final skills = <int>{};
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('Buat akun staf'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nama')),
                TextField(
                    controller: email,
                    decoration: const InputDecoration(labelText: 'Email')),
                TextField(
                    controller: password,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Password (min. 8 karakter)')),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'Peran'),
                  items: const [
                    DropdownMenuItem(
                        value: 'technician', child: Text('Teknisi')),
                    DropdownMenuItem(value: 'admin', child: Text('Admin')),
                    DropdownMenuItem(value: 'manager', child: Text('Manajer')),
                  ],
                  onChanged: (value) => setState(() => role = value!),
                ),
                if (role == 'technician') ...[
                  TextField(
                      controller: area,
                      decoration:
                          const InputDecoration(labelText: 'Area layanan')),
                  TextField(
                      controller: phone,
                      decoration:
                          const InputDecoration(labelText: 'Nomor telepon')),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text('Keahlian teknisi'),
                    ),
                  ),
                  ...categories.map((category) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: skills.contains(category.id),
                        title: Text(category.name),
                        onChanged: (selected) => setState(() {
                          if (selected == true) {
                            skills.add(category.id);
                          } else {
                            skills.remove(category.id);
                          }
                        }),
                      )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Buat akun'),
          ),
        ],
      ),
    ),
  );
  if (result == true && context.mounted) {
    await runWithFeedback(
      context,
      () => provider.createStaff(
        name: name.text.trim(),
        email: email.text.trim(),
        password: password.text,
        role: role,
        area: area.text.trim(),
        phone: phone.text.trim(),
        skills: skills.toList(),
      ),
    );
  }
  name.dispose();
  email.dispose();
  password.dispose();
  area.dispose();
  phone.dispose();
}
