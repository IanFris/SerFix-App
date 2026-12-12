import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import '../widgets/serfix_common.dart';

class AreaManagementList extends StatefulWidget {
  const AreaManagementList({super.key});

  @override
  State<AreaManagementList> createState() => _AreaManagementListState();
}

class _AreaManagementListState extends State<AreaManagementList> {
  List<ServiceArea> _areas = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final areas = await context.read<SerfixProvider>().getServiceAreas();
      if (mounted) setState(() => _areas = areas);
    } catch (error) {
      if (mounted) showSerfixMessage(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit({ServiceArea? area}) async {
    final name = TextEditingController(text: area?.name ?? '');
    final radius =
        TextEditingController(text: area?.radiusKm.toString() ?? '10');
    final fee = TextEditingController(
        text: area == null ? '0' : _feeText(area.travelFee));
    final opening = TextEditingController(text: area?.openingTime ?? '08:00');
    final closing = TextEditingController(text: area?.closingTime ?? '17:00');
    final days =
        TextEditingController(text: area?.operatingDays ?? 'Senin-Sabtu');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(area == null ? 'Tambah area' : 'Ubah area'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  decoration:
                      const InputDecoration(labelText: 'Nama kota/area')),
              TextField(
                  controller: radius,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Radius layanan (km)')),
              TextField(
                  controller: fee,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Biaya perjalanan')),
              TextField(
                  controller: opening,
                  decoration:
                      const InputDecoration(labelText: 'Jam buka (HH:mm)')),
              TextField(
                  controller: closing,
                  decoration:
                      const InputDecoration(labelText: 'Jam tutup (HH:mm)')),
              TextField(
                  controller: days,
                  decoration:
                      const InputDecoration(labelText: 'Hari operasional')),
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
    );
    if (saved == true && mounted) {
      final radiusKm = int.tryParse(radius.text);
      final travelFee = double.tryParse(fee.text);
      if (name.text.trim().isEmpty || radiusKm == null || travelFee == null) {
        showSerfixMessage(context, 'Data area tidak valid.', error: true);
      } else {
        await runWithFeedback(
          context,
          () => context.read<SerfixProvider>().saveServiceArea(
                id: area?.id,
                name: name.text.trim(),
                radiusKm: radiusKm,
                travelFee: travelFee,
                openingTime: opening.text.trim(),
                closingTime: closing.text.trim(),
                operatingDays: days.text.trim(),
              ),
        );
        await _load();
      }
    }
    name.dispose();
    radius.dispose();
    fee.dispose();
    opening.dispose();
    closing.dispose();
    days.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(child: SectionHeading(title: 'Area layanan')),
                IconButton(
                    tooltip: 'Tambah area',
                    onPressed: () => _edit(),
                    icon: const Icon(Icons.add_location_alt_outlined)),
              ],
            ),
            if (_loading)
              const LinearProgressIndicator()
            else if (_areas.isEmpty)
              const Text('Belum ada area layanan.')
            else
              ..._areas.map((area) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text(area.name),
                    subtitle: Text(
                        '${area.radiusKm} km · ${area.openingTime}–${area.closingTime} · ${area.operatingDays}'),
                    trailing: Text(formatRupiah(area.travelFee)),
                    onTap: () => _edit(area: area),
                  )),
          ],
        ),
      ),
    );
  }
}

/// Biaya untuk kolom isian: tanpa ".0" bila bilangan bulat.
String _feeText(double fee) =>
    fee == fee.roundToDouble() ? fee.toStringAsFixed(0) : fee.toString();
