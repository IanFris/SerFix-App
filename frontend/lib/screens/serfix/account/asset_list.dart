import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../models/json_utils.dart';
import '../../../providers/serfix_provider.dart';
import '../requests/request_actions.dart';
import '../serfix_helpers.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/form_dialog.dart';
import '../widgets/not_loaded.dart';
import '../widgets/qr_panel.dart';
import '../widgets/serfix_common.dart';

/// Perangkat pelanggan di halaman Akun: data perangkat, jadwal servis
/// berikutnya, riwayat, dan jalan pintas untuk memesan servis lagi.
class AssetList extends StatelessWidget {
  const AssetList({super.key, required this.assets, required this.categories});

  final List<CustomerAsset> assets;
  final List<ServiceCategory> categories;

  Future<void> _saveAsset(BuildContext context,
      {CustomerAsset? existing}) async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_AssetForm>(
      context: context,
      builder: (_) =>
          _AssetFormDialog(existing: existing, categories: categories),
    );
    if (form == null || !context.mounted) return;
    final nextServiceAt = form.nextServiceAt;
    await runWithFeedback(
      context,
      () => provider.saveAsset(
        assetId: existing?.id,
        name: form.name,
        categoryId: form.categoryId,
        brand: form.brand,
        model: form.model,
        serialNumber: form.serialNumber,
        nextServiceAt: nextServiceAt == null ? '' : toServerDate(nextServiceAt),
        // Server mengganti seluruh isi, jadi catatan lama ikut dikirim.
        notes: existing?.notes ?? '',
      ),
      success: existing == null
          ? '${form.name} ditambahkan.'
          : 'Perubahan ${form.name} tersimpan.',
    );
  }

  Future<void> _deleteAsset(BuildContext context, CustomerAsset asset) async {
    final provider = context.read<SerfixProvider>();
    final confirmed = await confirmAction(
      context,
      title: 'Hapus ${asset.name}?',
      message: 'Riwayat servis perangkat ini ikut terhapus. Pesanan dan '
          'garansinya tetap ada.',
      confirmLabel: 'Hapus perangkat',
    );
    if (!confirmed || !context.mounted) return;
    await runWithFeedback(
      context,
      () => provider.deleteAsset(asset.id),
      success: '${asset.name} dihapus.',
    );
  }

  Future<void> _showHistory(BuildContext context, CustomerAsset asset) {
    final provider = context.read<SerfixProvider>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AssetHistorySheet(
        name: asset.name,
        load: () => provider.getAssetHistory(asset.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Perangkat Anda')),
                if (assets.isNotEmpty)
                  IconButton(
                    tooltip: 'Tambah perangkat',
                    onPressed: () => _saveAsset(context),
                    icon: const Icon(Icons.add),
                  ),
              ],
            ),
            if (!provider.hasLoaded)
              Text(notLoadedText(provider))
            else if (assets.isEmpty) ...[
              const SizedBox(height: AppSpacing.x1),
              Text(
                'Simpan AC, kulkas, atau mesin cuci Anda di sini supaya '
                'riwayat servisnya tercatat dan memesan lagi lebih cepat.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.x3),
              OutlinedButton(
                onPressed: () => _saveAsset(context),
                child: const Text('Tambah perangkat'),
              ),
            ] else
              for (var i = 0; i < assets.length; i++) ...[
                if (i > 0) const Divider(),
                _tile(context, assets[i]),
              ],
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, CustomerAsset asset) {
    final saved = asset.id > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(categoryIcon(asset.categoryName ?? asset.name)),
          title: Text(asset.name),
          subtitle: Text(joinFacts([
            '${asset.brand} ${asset.model}',
            if (asset.serialNumber.isNotEmpty)
              'Nomor seri ${asset.serialNumber}',
            _nextService(asset.nextServiceAt),
          ])),
          trailing: PopupMenuButton<String>(
            tooltip: 'Pilihan untuk ${asset.name}',
            onSelected: (value) => switch (value) {
              'qr' => unawaited(_showQr(context, asset)),
              'edit' => unawaited(_saveAsset(context, existing: asset)),
              _ => unawaited(_deleteAsset(context, asset)),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Ubah')),
              const PopupMenuItem(value: 'qr', child: Text('Lihat kode QR')),
              if (saved)
                const PopupMenuItem(value: 'delete', child: Text('Hapus')),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => showRequestForm(
                context,
                initialCategoryId: asset.categoryId,
                initialDeviceName: asset.label,
                initialAssetId: saved ? asset.id : null,
              ),
              child: const Text('Pesan servis'),
            ),
            if (saved)
              TextButton(
                onPressed: () => _showHistory(context, asset),
                child: const Text('Riwayat servis'),
              ),
          ],
        ),
      ],
    );
  }

  static String? _nextService(DateTime? date) {
    if (date == null) return null;
    return date.isAfter(DateUtils.dateOnly(DateTime.now()))
        ? 'Servis berikutnya ${formatDate(date)}'
        : 'Sudah waktunya servis';
  }

  Future<void> _showQr(BuildContext context, CustomerAsset asset) =>
      showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(asset.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrPanel(
                data: 'SERFIX-ASSET-${asset.id}-${asset.serialNumber}',
              ),
              const SizedBox(height: AppSpacing.x3),
              const Text('Kode ini berisi ID perangkat di SerFix dan nomor '
                  'serinya.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
}

typedef _AssetForm = ({
  String name,
  int? categoryId,
  String brand,
  String model,
  String serialNumber,
  DateTime? nextServiceAt,
});

class _AssetFormDialog extends StatefulWidget {
  const _AssetFormDialog({required this.existing, required this.categories});

  final CustomerAsset? existing;
  final List<ServiceCategory> categories;

  @override
  State<_AssetFormDialog> createState() => _AssetFormDialogState();
}

class _AssetFormDialogState extends State<_AssetFormDialog> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _brand = TextEditingController(text: widget.existing?.brand);
  late final _model = TextEditingController(text: widget.existing?.model);
  late final _serial =
      TextEditingController(text: widget.existing?.serialNumber);
  late final _nextService = TextEditingController(text: _dateText);
  late int? _categoryId = widget.existing?.categoryId;
  late DateTime? _nextServiceAt = widget.existing?.nextServiceAt;

  String get _dateText {
    final date = _nextServiceAt;
    return date == null ? '' : formatDate(date);
  }

  @override
  void dispose() {
    for (final controller in [_name, _brand, _model, _serial, _nextService]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _setNextService(DateTime? date) => setState(() {
        _nextServiceAt = date;
        _nextService.text = _dateText;
      });

  Future<void> _pickNextService() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final last = today.add(const Duration(days: 730));
    final current = _nextServiceAt;
    final picked = await showDatePicker(
      context: context,
      initialDate:
          current == null || current.isBefore(today) || current.isAfter(last)
              ? today
              : current,
      firstDate: today,
      lastDate: last,
    );
    if (picked != null && mounted) _setNextService(picked);
  }

  @override
  Widget build(BuildContext context) {
    // Layanan yang sudah dinonaktifkan admin tidak ada di daftar ini.
    final known = widget.categories.any((item) => item.id == _categoryId);
    return AlertDialog(
      scrollable: true,
      title: Text(widget.existing == null
          ? 'Tambah perangkat'
          : 'Ubah ${widget.existing!.name}'),
      content: SizedBox(
        width: dialogFieldWidth,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              maxLength: 160,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nama perangkat',
                hintText: 'Contoh: AC kamar depan',
                counterText: '',
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            DropdownButtonFormField<int>(
              isExpanded: true,
              style: Theme.of(context).textTheme.bodyLarge,
              initialValue: known ? _categoryId : null,
              decoration: const InputDecoration(
                  labelText: 'Layanan yang biasa dipesan'),
              items: [
                for (final category in widget.categories)
                  DropdownMenuItem(
                      value: category.id, child: Text(category.name)),
              ],
              onChanged: (value) => setState(() => _categoryId = value),
            ),
            const SizedBox(height: AppSpacing.x3),
            TextField(
              controller: _brand,
              maxLength: 120,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Merek (opsional)',
                counterText: '',
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            TextField(
              controller: _model,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Tipe (opsional)',
                counterText: '',
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            TextField(
              controller: _serial,
              maxLength: 160,
              decoration: const InputDecoration(
                labelText: 'Nomor seri (opsional)',
                counterText: '',
              ),
            ),
            const SizedBox(height: AppSpacing.x3),
            TextField(
              controller: _nextService,
              readOnly: true,
              onTap: _pickNextService,
              decoration: InputDecoration(
                labelText: 'Servis berikutnya (opsional)',
                helperText: 'Kalau kosong, terisi sendiri 3 bulan setelah '
                    'servis perangkat ini selesai.',
                helperMaxLines: 3,
                suffixIcon: _nextServiceAt == null
                    ? const Icon(Icons.calendar_today_outlined, size: 18)
                    : IconButton(
                        tooltip: 'Kosongkan tanggal',
                        onPressed: () => _setNextService(null),
                        icon: const Icon(Icons.close, size: 18),
                      ),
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
          valueListenable: _name,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty
                ? null
                : () => Navigator.pop<_AssetForm>(context, (
                      name: _name.text.trim(),
                      categoryId: _categoryId,
                      brand: _brand.text.trim(),
                      model: _model.text.trim(),
                      serialNumber: _serial.text.trim(),
                      nextServiceAt: _nextServiceAt,
                    )),
            child: const Text('Simpan'),
          ),
        ),
      ],
    );
  }
}

class _AssetHistorySheet extends StatefulWidget {
  const _AssetHistorySheet({required this.name, required this.load});

  final String name;
  final Future<List<AssetServiceRecord>> Function() load;

  @override
  State<_AssetHistorySheet> createState() => _AssetHistorySheetState();
}

class _AssetHistorySheetState extends State<_AssetHistorySheet> {
  late Future<List<AssetServiceRecord>> _history = widget.load();

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Riwayat servis ${widget.name}',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.x3),
              Flexible(
                child: FutureBuilder<List<AssetServiceRecord>>(
                  future: _history,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final error = snapshot.error;
                    if (error != null) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(friendlyError(error)),
                          const SizedBox(height: AppSpacing.x2),
                          OutlinedButton(
                            // Blok, bukan panah: setState menolak closure yang
                            // mengembalikan Future.
                            onPressed: () => setState(() {
                              _history = widget.load();
                            }),
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      );
                    }
                    final records = snapshot.data ?? const [];
                    if (records.isEmpty) {
                      return const Text(
                        'Belum ada servis yang tercatat. Pesan servis dari '
                        'perangkat ini, dan hasilnya masuk ke sini setelah '
                        'selesai.',
                      );
                    }
                    return ListView(
                      shrinkWrap: true,
                      children: [
                        for (final item in records)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(item.description),
                            subtitle: Text(item.performedAt == null
                                ? item.rawPerformedAt
                                : formatDate(item.performedAt!)),
                            trailing: Text(formatRupiah(item.cost)),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
}
