import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../requests/request_actions.dart';
import '../serfix_helpers.dart';
import '../widgets/serfix_common.dart';

class AssetList extends StatelessWidget {
  const AssetList({super.key, required this.assets, required this.categories});

  final List<Map<String, dynamic>> assets;
  final List<ServiceCategory> categories;

  Future<void> _saveAsset(BuildContext context,
      {Map<String, dynamic>? existing}) async {
    final provider = context.read<SerfixProvider>();
    final assetId = int.tryParse('${existing?['id']}');
    final name =
        TextEditingController(text: existing?['name']?.toString() ?? '');
    final brand =
        TextEditingController(text: existing?['brand']?.toString() ?? '');
    final model =
        TextEditingController(text: existing?['model']?.toString() ?? '');
    final serial = TextEditingController(
        text: existing?['serial_number']?.toString() ?? '');
    final nextService = TextEditingController(
        text: existing?['next_service_at']?.toString() ?? '');
    int? categoryId = int.tryParse('${existing?['category_id']}');
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(existing == null
              ? 'Tambah aset/ perangkat'
              : 'Ubah aset/ perangkat'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nama aset')),
                TextField(
                    controller: brand,
                    decoration: const InputDecoration(labelText: 'Merek')),
                TextField(
                    controller: model,
                    decoration: const InputDecoration(labelText: 'Model')),
                TextField(
                    controller: serial,
                    decoration: const InputDecoration(labelText: 'Nomor seri')),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: categoryId,
                  decoration:
                      const InputDecoration(labelText: 'Kategori layanan'),
                  items: categories
                      .map((category) => DropdownMenuItem(
                          value: category.id, child: Text(category.name)))
                      .toList(),
                  onChanged: (value) => setState(() => categoryId = value),
                ),
                TextField(
                  controller: nextService,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Jadwal servis berikutnya (opsional)',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.tryParse(nextService.text) ?? now,
                      firstDate: now.subtract(const Duration(days: 30)),
                      lastDate: now.add(const Duration(days: 730)),
                    );
                    if (picked != null) {
                      nextService.text =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
                    }
                  },
                ),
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
    if (result == true && context.mounted) {
      await runWithFeedback(
          context,
          () => provider.saveAsset(
                assetId: assetId,
                name: name.text.trim(),
                categoryId: categoryId,
                brand: brand.text.trim(),
                model: model.text.trim(),
                serialNumber: serial.text.trim(),
                nextServiceAt: nextService.text.trim(),
              ));
    }
    name.dispose();
    brand.dispose();
    model.dispose();
    serial.dispose();
    nextService.dispose();
  }

  Future<void> _showAssetHistory(
      BuildContext context, Map<String, dynamic> asset) async {
    final assetId = int.tryParse('${asset['id']}') ?? 0;
    if (assetId < 1) return;
    final provider = context.read<SerfixProvider>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.x4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Riwayat servis · ${asset['name']}',
                  style: Theme.of(sheetContext).textTheme.titleMedium),
              const SizedBox(height: AppSpacing.x3),
              FutureBuilder<List<Map<String, dynamic>>>(
                future: provider.getAssetHistory(assetId),
                builder: (_, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final rows = snapshot.data ?? [];
                  if (rows.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child:
                          Text('Belum ada riwayat servis untuk perangkat ini.'),
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 340),
                    child: ListView(
                      shrinkWrap: true,
                      children: rows
                          .map((item) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading:
                                    const Icon(Icons.build_circle_outlined),
                                title:
                                    Text(item['description']?.toString() ?? ''),
                                subtitle: Text(
                                    item['performed_at']?.toString() ?? ''),
                                trailing: Text(formatRupiah(
                                    num.tryParse('${item['cost']}') ?? 0)),
                              ))
                          .toList(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _isServiceDueSoon(Object? rawDate) {
    final date = DateTime.tryParse(rawDate?.toString() ?? '');
    if (date == null) return false;
    return date.difference(DateTime.now()).inDays <= 7;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<SerfixProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Perangkat saya')),
                IconButton(
                  tooltip: 'Tambah aset',
                  onPressed: () => _saveAsset(context),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (assets.isEmpty)
              const Text('Belum ada perangkat yang didaftarkan.')
            else
              ...assets.map((asset) {
                final id = int.tryParse('${asset['id']}') ?? 0;
                final dueSoon = _isServiceDueSoon(asset['next_service_at']);
                final label = [
                  asset['name']?.toString() ?? '',
                  asset['brand']?.toString() ?? '',
                  asset['model']?.toString() ?? '',
                ].where((e) => e.trim().isNotEmpty).join(' ');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.devices_outlined),
                      title: Row(
                        children: [
                          Expanded(
                              child: Text(asset['name']?.toString() ?? '')),
                          if (dueSoon)
                            const Chip(
                              label: Text('Perlu servis'),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                      subtitle: Text(
                          '${asset['brand'] ?? ''} ${asset['model'] ?? ''} · '
                          'SN: ${asset['serial_number']?.toString().isNotEmpty == true ? asset['serial_number'] : '-'} · '
                          'Jadwal: ${asset['next_service_at'] ?? 'belum diatur'}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'qr') {
                            showDialog<void>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: Text(
                                    asset['name']?.toString() ?? 'QR aset'),
                                content: SizedBox(
                                  width: 220,
                                  height: 220,
                                  child: QrImageView(
                                    data:
                                        'SERFIX-ASSET-${asset['id']}-${asset['serial_number'] ?? ''}',
                                    size: 220,
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Tutup'),
                                  ),
                                ],
                              ),
                            );
                          } else if (value == 'edit') {
                            _saveAsset(context, existing: asset);
                          } else if (value == 'delete' && id > 0) {
                            runWithFeedback(
                                context, () => provider.deleteAsset(id));
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'qr', child: Text('QR aset')),
                          PopupMenuItem(
                              value: 'edit', child: Text('Ubah aset')),
                          PopupMenuItem(
                              value: 'delete', child: Text('Hapus aset')),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => showRequestForm(
                            context,
                            initialCategoryId:
                                int.tryParse('${asset['category_id']}'),
                            initialDeviceName: label,
                            initialAssetId: id > 0 ? id : null,
                          ),
                          icon: const Icon(Icons.handyman_outlined, size: 16),
                          label: const Text('Pesan servis'),
                        ),
                        TextButton.icon(
                          onPressed: () => _showAssetHistory(context, asset),
                          icon: const Icon(Icons.history, size: 16),
                          label: const Text('Riwayat servis'),
                        ),
                      ],
                    ),
                    const Divider(),
                  ],
                );
              }),
          ],
        ),
      ),
    );
  }
}
