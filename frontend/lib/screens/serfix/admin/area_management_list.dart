import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../requests/booking/booking_schedule.dart';
import '../serfix_helpers.dart';
import '../widgets/form_dialog.dart';
import '../widgets/serfix_common.dart';

class AreaManagementList extends StatefulWidget {
  const AreaManagementList({super.key});

  @override
  State<AreaManagementList> createState() => _AreaManagementListState();
}

class _AreaManagementListState extends State<AreaManagementList> {
  List<ServiceArea> _areas = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final areas = await context.read<SerfixProvider>().getServiceAreas();
      if (mounted) {
        setState(() {
          _areas = areas;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit({ServiceArea? area}) async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_AreaForm>(
      context: context,
      builder: (_) => _AreaDialog(area: area),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.saveServiceArea(
        id: area?.id,
        name: form.name,
        radiusKm: form.radiusKm,
        travelFee: form.travelFee,
        openingTime: bookingSlotKey(form.opening),
        closingTime: bookingSlotKey(form.closing),
        operatingDays: [
          for (final day in form.days.toList()..sort())
            bookingFullDayNames[day - 1],
        ].join(','),
      ),
      success: area == null
          ? '${form.name} ditambahkan. Pelanggan sudah bisa memilihnya.'
          : 'Perubahan ${form.name} tersimpan.',
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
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
                  onPressed: _edit,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (_loading)
              const LinearProgressIndicator()
            else if (error != null) ...[
              Text(error),
              const SizedBox(height: AppSpacing.x2),
              OutlinedButton(onPressed: _load, child: const Text('Coba lagi')),
            ] else if (_areas.isEmpty)
              const Text('Belum ada area. Pelanggan baru bisa memesan setelah '
                  'ada area layanan.')
            else
              for (final area in _areas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.location_on_outlined),
                  title: Text(area.name),
                  subtitle: Text(joinFacts([
                    '${operatingDaysLabel(area.operatingDays)}, '
                        '${_time(area.openingTime)}–${_time(area.closingTime)}',
                    // Spasi tetap supaya angka dan satuannya tidak terpisah.
                    'Radius ${area.radiusKm} km',
                    if (area.travelFee > 0)
                      'Biaya perjalanan ${formatRupiah(area.travelFee)}',
                  ])),
                  trailing: const Icon(Icons.edit_outlined, size: 18),
                  onTap: () => _edit(area: area),
                ),
          ],
        ),
      ),
    );
  }

  static String _time(String value) =>
      formatSlotTime(parseAreaTime(value, bookingDefaultOpening));
}

typedef _AreaForm = ({
  String name,
  int radiusKm,
  double travelFee,
  TimeOfDay opening,
  TimeOfDay closing,
  Set<int> days,
});

class _AreaDialog extends StatefulWidget {
  const _AreaDialog({this.area});

  final ServiceArea? area;

  @override
  State<_AreaDialog> createState() => _AreaDialogState();
}

class _AreaDialogState extends State<_AreaDialog> {
  late final _name = TextEditingController(text: widget.area?.name);
  late final _radius =
      TextEditingController(text: '${widget.area?.radiusKm ?? 10}');
  late final _fee = TextEditingController(
      text: (widget.area?.travelFee ?? 0).toStringAsFixed(0));
  late TimeOfDay _opening =
      parseAreaTime(widget.area?.openingTime, bookingDefaultOpening);
  late TimeOfDay _closing =
      parseAreaTime(widget.area?.closingTime, bookingDefaultClosing);
  late final Set<int> _days = widget.area == null
      ? {1, 2, 3, 4, 5, 6}
      : operatingWeekdays(widget.area!.operatingDays);

  @override
  void dispose() {
    _name.dispose();
    _radius.dispose();
    _fee.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool opening}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: opening ? _opening : _closing,
      helpText: opening ? 'Jam buka' : 'Jam tutup',
    );
    if (picked == null || !mounted) return;
    setState(() => opening ? _opening = picked : _closing = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final area = widget.area;
    final closesFirst = _closing.hour * 60 + _closing.minute <=
        _opening.hour * 60 + _opening.minute;
    final problem = _days.isEmpty
        ? 'Pilih minimal satu hari buka'
        : closesFirst
            ? 'Jam tutup harus setelah jam buka'
            : null;
    return FormDialog(
      title: area == null ? 'Tambah area' : 'Ubah ${area.name}',
      submitLabel: 'Simpan',
      onSubmit: () {
        if (problem != null) return;
        Navigator.pop<_AreaForm>(context, (
          name: _name.text.trim(),
          radiusKm: FormNumberField.valueOf(_radius)!,
          travelFee: FormNumberField.valueOf(_fee)!.toDouble(),
          opening: _opening,
          closing: _closing,
          days: _days,
        ));
      },
      children: [
        FormTextField(
          controller: _name,
          label: 'Nama kota atau area',
          hint: 'Contoh: Surabaya',
          capitalization: TextCapitalization.words,
        ),
        Text('Hari buka', style: theme.textTheme.bodyMedium),
        Wrap(
          spacing: AppSpacing.x2,
          children: [
            for (var day = 1; day <= DateTime.daysPerWeek; day++)
              FilterChip(
                label: Text(bookingDayNames[day - 1]),
                selected: _days.contains(day),
                onSelected: (selected) => setState(
                    () => selected ? _days.add(day) : _days.remove(day)),
              ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _pickTime(opening: true),
                child: Text('Buka ${formatSlotTime(_opening)}'),
              ),
            ),
            const SizedBox(width: AppSpacing.x2),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _pickTime(opening: false),
                child: Text('Tutup ${formatSlotTime(_closing)}'),
              ),
            ),
          ],
        ),
        if (problem != null)
          Text(
            problem,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.error),
          ),
        FormNumberField(
          controller: _radius,
          label: 'Radius layanan',
          suffix: 'km',
          min: 1,
          max: 1000,
        ),
        FormNumberField(
          controller: _fee,
          label: 'Biaya perjalanan',
          prefix: 'Rp ',
          helper: 'Hanya catatan. Belum ikut dihitung di biaya pesanan.',
        ),
      ],
    );
  }
}
