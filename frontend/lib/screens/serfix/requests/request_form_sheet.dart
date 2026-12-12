import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/serfix_components.dart';
import '../serfix_helpers.dart';

class RequestFormSheet extends StatefulWidget {
  const RequestFormSheet({
    super.key,
    this.initialCategoryId,
    this.initialDeviceName,
    this.initialAssetId,
  });

  final int? initialCategoryId;
  final String? initialDeviceName;
  final int? initialAssetId;

  @override
  State<RequestFormSheet> createState() => _RequestFormSheetState();
}

class _RequestFormSheetState extends State<RequestFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _device = TextEditingController();
  final _issue = TextEditingController();
  final _address = TextEditingController();
  final _area = TextEditingController();
  final _voucherController = TextEditingController();
  int? _categoryId;
  int? _assetId;
  late DateTime _selectedDate;
  TimeOfDay? _selectedTime;
  bool _saving = false;
  bool _scheduleMissing = false;
  XFile? _photo;
  Uint8List? _photoBytes;
  List<ServiceArea> _areas = [];
  List<CustomerAddress> _addresses = [];
  List<Voucher> _vouchers = [];
  double _voucherDiscount = 0;
  String? _appliedVoucherCode;
  String? _voucherStatusMessage;
  bool _checkingVoucher = false;
  // Jumlah teknisi tersedia per slot ("HH:mm"). null = belum/tidak tersedia,
  // sehingga form tetap bisa dipakai tanpa data ketersediaan.
  Map<String, int>? _availability;
  String? _availabilityKey;
  bool _availabilityLoading = false;

  static const _dayNames = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  static const _fullDayNames = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu'
  ];
  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate =
        DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final categories = context.read<SerfixProvider>().categories;
    _categoryId = widget.initialCategoryId ??
        (categories.isEmpty ? null : categories.first.id);
    _assetId = widget.initialAssetId;
    if (widget.initialDeviceName != null &&
        widget.initialDeviceName!.trim().isNotEmpty) {
      _device.text = widget.initialDeviceName!.trim();
    }
    unawaited(_loadOptions());
  }

  /// Area layanan dan alamat tersimpan bersifat pelengkap: bila gagal dimuat,
  /// form tetap bisa diisi manual.
  Future<void> _loadOptions() async {
    final provider = context.read<SerfixProvider>();
    try {
      final areas = await provider.getServiceAreas();
      if (mounted) setState(() => _areas = areas);
    } catch (_) {}
    try {
      final addresses = await provider.getAddresses();
      if (!mounted) return;
      setState(() => _addresses = addresses);
      final preferred = addresses.where((a) => a.isDefault);
      if (preferred.isNotEmpty && _address.text.isEmpty) {
        _useAddress(preferred.first);
      }
    } catch (_) {}
    try {
      final vouchers = await provider.getVouchers();
      if (mounted) setState(() => _vouchers = vouchers);
    } catch (_) {}
  }

  @override
  void dispose() {
    _device.dispose();
    _issue.dispose();
    _address.dispose();
    _area.dispose();
    _voucherController.dispose();
    super.dispose();
  }

  Future<void> _applyVoucher(double baseFee) async {
    final code = _voucherController.text.trim();
    if (code.isEmpty) {
      setState(() {
        _appliedVoucherCode = null;
        _voucherDiscount = 0;
        _voucherStatusMessage = null;
      });
      return;
    }
    setState(() {
      _checkingVoucher = true;
      _voucherStatusMessage = null;
    });
    try {
      final res =
          await context.read<SerfixProvider>().validateVoucher(code, baseFee);
      if (!mounted) return;
      setState(() {
        _appliedVoucherCode = res.code.isEmpty ? code.toUpperCase() : res.code;
        _voucherDiscount = res.discountAmount;
        _voucherStatusMessage =
            'Voucher $_appliedVoucherCode diterapkan (-${formatRupiah(_voucherDiscount)})';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _appliedVoucherCode = null;
        _voucherDiscount = 0;
        _voucherStatusMessage = error.toString();
      });
    } finally {
      if (mounted) setState(() => _checkingVoucher = false);
    }
  }

  ServiceCategory? _selectedCategory(List<ServiceCategory> categories) {
    for (final category in categories) {
      if (category.id == _categoryId) return category;
    }
    return null;
  }

  ServiceArea? get _selectedArea {
    final name = _area.text.trim().toLowerCase();
    for (final area in _areas) {
      if (area.name.trim().toLowerCase() == name) return area;
    }
    return null;
  }

  bool _isOperatingDay(DateTime date) {
    final days = _selectedArea?.operatingDays ?? '';
    if (days.trim().isEmpty) return true;
    return days
        .split(',')
        .map((day) => day.trim().toLowerCase())
        .contains(_fullDayNames[date.weekday - 1].toLowerCase());
  }

  TimeOfDay _parseTime(Object? value, TimeOfDay fallback) {
    final parts = '${value ?? ''}'.split(':');
    final hour = int.tryParse(parts.first);
    final minute = parts.length > 1 ? int.tryParse(parts[1]) : 0;
    return hour == null ? fallback : TimeOfDay(hour: hour, minute: minute ?? 0);
  }

  /// Slot per jam di dalam jam operasional area, menyisakan durasi servis
  /// sebelum jam tutup. Slot yang sudah lewat (atau < 1 jam lagi) dinonaktifkan.
  List<(TimeOfDay, bool)> _slots(int durationMinutes) {
    final open = _parseTime(
        _selectedArea?.openingTime, const TimeOfDay(hour: 8, minute: 0));
    final close = _parseTime(
        _selectedArea?.closingTime, const TimeOfDay(hour: 17, minute: 0));
    final latestStart =
        close.hour * 60 + close.minute - durationMinutes.clamp(30, 480);
    final earliest = DateTime.now().add(const Duration(hours: 1));
    final slots = <(TimeOfDay, bool)>[];
    for (var minutes = open.hour * 60 + open.minute;
        minutes <= latestStart;
        minutes += 60) {
      final time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
      final at = DateTime(_selectedDate.year, _selectedDate.month,
          _selectedDate.day, time.hour, time.minute);
      slots.add((time, at.isAfter(earliest)));
    }
    return slots;
  }

  String _slotKey(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  /// Muat ulang ketersediaan bila layanan, area, atau tanggal berubah.
  void _syncAvailability() {
    final area = _area.text.trim();
    final categoryId = _categoryId;
    final key = '$area|$categoryId|$_selectedDate';
    if (key == _availabilityKey) return;
    _availabilityKey = key;
    if (area.isEmpty || categoryId == null || _selectedArea == null) {
      _availability = null;
      return;
    }
    _availabilityLoading = true;
    final provider = context.read<SerfixProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      Map<String, int>? result;
      try {
        final slots = await provider.getSlotAvailability(
            area: area, categoryId: categoryId, date: _selectedDate);
        result = {
          for (final slot in slots) slot.time: slot.available,
        };
      } catch (_) {
        result = null;
      }
      if (!mounted || _availabilityKey != key) return;
      setState(() {
        _availability = result;
        _availabilityLoading = false;
      });
    });
  }

  DateTime? get _scheduledAt => _selectedTime == null
      ? null
      : DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day,
          _selectedTime!.hour, _selectedTime!.minute);

  void _useAddress(CustomerAddress address) {
    _address.text = address.address;
    final area = address.area;
    if (area.isNotEmpty) _area.text = area;
    setState(() {});
  }

  String _hhmm(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}.${time.minute.toString().padLeft(2, '0')}';

  String _duration(int minutes) => minutes < 60
      ? '$minutes menit'
      : minutes % 60 == 0
          ? '${minutes ~/ 60} jam'
          : '${minutes ~/ 60} jam ${minutes % 60} menit';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = context.watch<SerfixProvider>().categories;
    if (_categoryId == null && categories.isNotEmpty) {
      _categoryId = categories.first.id;
    }
    final category = _selectedCategory(categories);
    _syncAvailability();
    final availability = _availability;
    // Slot yang sudah lewat atau tanpa teknisi tersedia tidak bisa dipilih.
    final slots = [
      for (final slot in _slots(category?.durationMinutes ?? 120))
        (
          slot.$1,
          slot.$2 &&
              (availability == null ||
                  (availability[_slotKey(slot.$1)] ?? 0) > 0),
        ),
    ];
    if (_selectedTime != null &&
        !slots.any((slot) => slot.$1 == _selectedTime && slot.$2)) {
      _selectedTime = null;
    }
    final today = DateTime.now();
    final dates = List.generate(
        14,
        (index) => DateTime(today.year, today.month, today.day)
            .add(Duration(days: index)));

    return FractionallySizedBox(
      heightFactor: 0.94,
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            const SizedBox(height: AppSpacing.x2),
            Container(
              width: AppSpacing.dragHandleWidth,
              height: AppSpacing.dragHandleHeight,
              decoration: BoxDecoration(
                color: AppColors.neutral300,
                borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  20, AppSpacing.x3, AppSpacing.x2, AppSpacing.x1),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Pesan layanan',
                        style: theme.textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              // Sengaja bukan ListView: ListView hanya membangun item yang
              // dekat layar, dan Form.validate() hanya memeriksa field yang
              // sedang ter-mount. Dengan Column, alamat & area di bawah
              // layar tetap divalidasi saat "Kirim pesanan" ditekan.
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 0, 20,
                    MediaQuery.viewInsetsOf(context).bottom + AppSpacing.x4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ---------- 1. Layanan (harga & durasi terlihat lebih dulu)
                    const _BookingStepHeading(
                        number: 1, title: 'Pilih layanan'),
                    if (categories.isEmpty)
                      const SerfixEmptyState(
                        title: 'Layanan belum tersedia',
                        message:
                            'Tarik layar beranda untuk memuat ulang katalog.',
                      )
                    else
                      for (final item in categories)
                        _BookingServiceOption(
                          category: item,
                          selected: item.id == _categoryId,
                          priceLabel: 'Mulai ${formatRupiah(item.baseFee)}',
                          durationLabel: '± ${_duration(item.durationMinutes)}',
                          icon: categoryIcon(item.name),
                          onTap: () => setState(() => _categoryId = item.id),
                        ),

                    // ---------- 2. Jadwal
                    const SizedBox(height: AppSpacing.x4),
                    const _BookingStepHeading(number: 2, title: 'Pilih jadwal'),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: dates.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: AppSpacing.x2),
                        itemBuilder: (_, index) {
                          final date = dates[index];
                          final open = _isOperatingDay(date);
                          final selected = date == _selectedDate;
                          final title = index == 0
                              ? 'Hari ini'
                              : index == 1
                                  ? 'Besok'
                                  : _dayNames[date.weekday - 1];
                          return _DateChip(
                            title: title,
                            subtitle:
                                '${date.day} ${_monthNames[date.month - 1]}',
                            selected: selected,
                            enabled: open,
                            semanticLabel:
                                '${_fullDayNames[date.weekday - 1]}, ${date.day} '
                                '${_monthNames[date.month - 1]}'
                                '${open ? '' : ', area tutup'}',
                            onTap: () => setState(() {
                              _selectedDate = date;
                              _scheduleMissing = false;
                            }),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x3),
                    if (!_isOperatingDay(_selectedDate))
                      Text(
                        'Area ${_area.text.trim()} tidak beroperasi pada hari ini. '
                        'Pilih tanggal lain.',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.error),
                      )
                    else if (_availabilityLoading && availability == null)
                      const SerfixSkeleton(
                          height: 44, radius: AppSpacing.radiusMd)
                    else if (slots.every((slot) => !slot.$2))
                      Text(
                        availability != null
                            ? 'Semua teknisi di ${_area.text.trim()} sudah penuh '
                                'pada tanggal ini. Pilih tanggal lain.'
                            : 'Tidak ada slot tersisa pada tanggal ini. Pilih tanggal lain.',
                        style: theme.textTheme.bodySmall,
                      )
                    else
                      Wrap(
                        spacing: AppSpacing.x2,
                        runSpacing: AppSpacing.x2,
                        children: [
                          for (final slot in slots)
                            ChoiceChip(
                              label: availability == null
                                  ? Text(_hhmm(slot.$1))
                                  : Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(_hhmm(slot.$1)),
                                        Text(
                                          (availability[_slotKey(slot.$1)] ??
                                                      0) >
                                                  0
                                              ? '${availability[_slotKey(slot.$1)]} teknisi'
                                              : 'Penuh',
                                          style: theme.textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                              selected: _selectedTime == slot.$1,
                              onSelected: slot.$2
                                  ? (_) => setState(() {
                                        _selectedTime = slot.$1;
                                        _scheduleMissing = false;
                                      })
                                  : null,
                              tooltip: slot.$2
                                  ? null
                                  : (availability != null &&
                                          (availability[_slotKey(slot.$1)] ??
                                                  0) ==
                                              0
                                      ? 'Teknisi penuh'
                                      : 'Slot sudah lewat'),
                            ),
                        ],
                      ),
                    if (_scheduleMissing)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.x2),
                        child: Text(
                          'Pilih jam kedatangan teknisi.',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: theme.colorScheme.error),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.x1),
                    Text(
                      _selectedArea == null
                          ? 'Pilih area di langkah 4 untuk melihat ketersediaan teknisi. '
                              'Jam layanan umum 08.00–17.00.'
                          : 'Jam layanan ${_area.text.trim()}: '
                              '${_hhmm(_parseTime(_selectedArea!.openingTime, const TimeOfDay(hour: 8, minute: 0)))}–'
                              '${_hhmm(_parseTime(_selectedArea!.closingTime, const TimeOfDay(hour: 17, minute: 0)))}. '
                              'Teknisi dikonfirmasi setelah pesanan dikirim.',
                      style: theme.textTheme.bodySmall,
                    ),

                    // ---------- 3. Kendala
                    const SizedBox(height: AppSpacing.x6),
                    const _BookingStepHeading(
                        number: 3, title: 'Ceritakan kendalanya'),
                    _input(_device, 'Perangkat', 'Contoh: AC Daikin 1 PK'),
                    _input(_issue, 'Keluhan',
                        'Contoh: AC menyala tapi tidak dingin',
                        maxLines: 3),
                    const SizedBox(height: AppSpacing.x3),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _pickPhoto,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(
                          _photo == null
                              ? 'Tambah foto kerusakan (opsional)'
                              : 'Ganti foto',
                        ),
                      ),
                    ),
                    if (_photoBytes != null) ...[
                      const SizedBox(height: AppSpacing.x2),
                      ClipRRect(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        child: Image.memory(
                          _photoBytes!,
                          height: 144,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          semanticLabel: 'Foto kerusakan yang dipilih',
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: _saving
                              ? null
                              : () => setState(() {
                                    _photo = null;
                                    _photoBytes = null;
                                  }),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Hapus foto'),
                        ),
                      ),
                    ],

                    // ---------- 4. Alamat
                    const SizedBox(height: AppSpacing.x6),
                    const _BookingStepHeading(
                        number: 4, title: 'Alamat servis'),
                    if (_addresses.isNotEmpty)
                      Wrap(
                        spacing: AppSpacing.x2,
                        runSpacing: AppSpacing.x2,
                        children: [
                          for (final address in _addresses.take(4))
                            ActionChip(
                              avatar:
                                  const Icon(Icons.bookmark_outline, size: 18),
                              label: Text(address.label.isEmpty
                                  ? 'Alamat tersimpan'
                                  : address.label),
                              onPressed: () => _useAddress(address),
                            ),
                        ],
                      ),
                    _input(_address, 'Alamat lengkap',
                        'Nama jalan, nomor rumah, patokan',
                        maxLines: 2),
                    if (_areas.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.x3),
                      Text('Area layanan', style: theme.textTheme.labelLarge),
                      const SizedBox(height: AppSpacing.x2),
                      FormField<String>(
                        validator: (_) => _area.text.trim().isEmpty
                            ? 'Pilih area layanan'
                            : null,
                        builder: (field) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: AppSpacing.x2,
                              runSpacing: AppSpacing.x2,
                              children: [
                                for (final area in _areas)
                                  ChoiceChip(
                                    label: Text(area.name),
                                    selected: _selectedArea == area,
                                    onSelected: (_) {
                                      setState(() => _area.text = area.name);
                                      field.didChange(_area.text);
                                    },
                                  ),
                              ],
                            ),
                            if (field.hasError)
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: AppSpacing.x2),
                                child: Text(
                                  field.errorText!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.error),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ] else
                      _input(_area, 'Area layanan', 'Contoh: Surabaya'),

                    const SizedBox(height: AppSpacing.x6),
                    const _BookingStepHeading(
                        number: 5, title: 'Voucher promo (opsional)'),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _voucherController,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Kode voucher',
                              hintText: 'Masukkan kode voucher',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.x2),
                        FilledButton.tonal(
                          onPressed: _checkingVoucher || category == null
                              ? null
                              : () => _applyVoucher(category.baseFee),
                          child: Text(_checkingVoucher ? '...' : 'Cek'),
                        ),
                      ],
                    ),
                    if (_vouchers.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.x2),
                      Wrap(
                        spacing: AppSpacing.x2,
                        runSpacing: AppSpacing.x2,
                        children: [
                          for (final v in _vouchers.take(4))
                            ActionChip(
                              avatar: const Icon(Icons.local_offer_outlined,
                                  size: 16),
                              label: Text(v.code),
                              onPressed: category == null
                                  ? null
                                  : () {
                                      _voucherController.text = v.code;
                                      unawaited(
                                          _applyVoucher(category.baseFee));
                                    },
                            ),
                        ],
                      ),
                    ],
                    if (_voucherStatusMessage != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.x2),
                        child: Text(
                          _voucherStatusMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _appliedVoucherCode != null
                                ? AppColors.success
                                : theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ---------- Ringkasan sticky + satu CTA
            Material(
              elevation: 8,
              color: theme.colorScheme.surface,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      20, AppSpacing.x3, 20, AppSpacing.x3),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        container: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Estimasi biaya mulai',
                                      style: theme.textTheme.bodySmall),
                                  Text(
                                    category == null
                                        ? '-'
                                        : formatRupiah((category.baseFee -
                                                _voucherDiscount)
                                            .clamp(0, double.infinity)),
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  if (_voucherDiscount > 0)
                                    Text(
                                      'Hemat ${formatRupiah(_voucherDiscount)} ($_appliedVoucherCode)',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(color: AppColors.success),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.x3),
                            Flexible(
                              child: Text(
                                _scheduledAt == null
                                    ? 'Jadwal belum dipilih'
                                    : '${_fullDayNames[_scheduledAt!.weekday - 1]}, '
                                        '${formatDateTime(_scheduledAt!)}',
                                textAlign: TextAlign.end,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: _scheduledAt == null
                                      ? theme.colorScheme.error
                                      : theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.x3),
                      SerfixPrimaryButton(
                        label: 'Kirim pesanan',
                        icon: Icons.send_outlined,
                        isLoading: _saving,
                        onPressed:
                            _saving || categories.isEmpty ? null : _submit,
                      ),
                      const SizedBox(height: AppSpacing.x2),
                      Text(
                        'Harga akhir mengikuti diagnosis teknisi. Setiap '
                        'perubahan biaya menunggu persetujuan Anda, dan pesanan '
                        'dapat dibatalkan sebelum pekerjaan dimulai.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _input(TextEditingController controller, String label, String hint,
          {int maxLines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          controller: controller,
          maxLines: maxLines,
          minLines: 1,
          textInputAction:
              maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
          decoration: InputDecoration(labelText: label, hintText: hint),
          validator: (value) => value == null || value.trim().isEmpty
              ? '$label wajib diisi'
              : null,
        ),
      );

  Future<void> _pickPhoto() async {
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 84,
      );
      if (photo == null || !mounted) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = photo;
        _photoBytes = bytes;
      });
    } catch (error) {
      if (mounted) {
        showSerfixMessage(context, 'Foto belum dapat dipilih: $error',
            error: true);
      }
    }
  }

  Future<void> _submit() async {
    final formValid = _formKey.currentState!.validate();
    final scheduledAt = _scheduledAt;
    setState(() => _scheduleMissing = scheduledAt == null);
    if (!formValid || scheduledAt == null || _categoryId == null) {
      showSerfixMessage(
          context, 'Lengkapi data yang ditandai sebelum mengirim.',
          error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final provider = context.read<SerfixProvider>();
      final requestId = await provider.createRequest(
        categoryId: _categoryId!,
        deviceName: _device.text.trim(),
        issue: _issue.text.trim(),
        address: _address.text.trim(),
        area: _area.text.trim(),
        scheduledAt: scheduledAt,
        assetId: _assetId,
        voucherCode: _appliedVoucherCode,
      );
      if (!mounted) return;
      String? photoMessage;
      final photo = _photo;
      final photoBytes = _photoBytes;
      if (photo != null && photoBytes != null) {
        if (requestId == null) {
          photoMessage = 'Pesanan terkirim, tetapi foto belum tertaut. Anda '
              'dapat menambahkannya dari menu Lampiran.';
        } else {
          try {
            await provider.uploadAttachment(
              requestId: requestId,
              kind: 'damage',
              fileName: photo.name,
              base64: base64Encode(photoBytes),
            );
          } catch (error) {
            photoMessage = 'Pesanan terkirim, tetapi foto belum terunggah: '
                '$error. Anda dapat mengunggahnya lagi dari menu Lampiran.';
          }
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      showSerfixMessage(
        context,
        photoMessage ??
            'Pesanan terkirim. Kami akan memberi tahu Anda saat teknisi '
                'dikonfirmasi.',
        error: photoMessage != null,
      );
    } catch (error) {
      if (mounted) showSerfixMessage(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _BookingStepHeading extends StatelessWidget {
  const _BookingStepHeading({required this.number, required this.title});

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: 'Langkah $number dari 5: $title',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.x3),
        child: Row(
          children: [
            CircleAvatar(
              radius: 12,
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: theme.colorScheme.onPrimary,
              child: Text('$number',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: AppSpacing.x2),
            // Expanded agar judul panjang membungkus, tidak overflow saat
            // ukuran teks aksesibilitas diperbesar.
            Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
          ],
        ),
      ),
    );
  }
}

class _BookingServiceOption extends StatelessWidget {
  const _BookingServiceOption({
    required this.category,
    required this.selected,
    required this.priceLabel,
    required this.durationLabel,
    required this.icon,
    required this.onTap,
  });

  final ServiceCategory category;
  final bool selected;
  final String priceLabel;
  final String durationLabel;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final facts = [
      priceLabel,
      durationLabel,
      if (category.warrantyMonths > 0)
        'Garansi ${category.warrantyMonths} bulan',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x2),
      child: Semantics(
        selected: selected,
        button: true,
        inMutuallyExclusiveGroup: true,
        label: '${category.name}. ${facts.join(', ')}',
        excludeSemantics: true,
        child: Material(
          color: selected
              ? primary.withValues(alpha: 0.08)
              : theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            side: BorderSide(
              color: selected ? primary : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x3),
              child: Row(
                children: [
                  Icon(icon, color: primary),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.name, style: theme.textTheme.titleSmall),
                        if (category.description.isNotEmpty)
                          Text(
                            category.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          facts.join(' · '),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color:
                        selected ? primary : theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.semanticLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final foreground = !enabled
        ? theme.colorScheme.onSurfaceVariant
        : selected
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: selected ? primary : theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          side: BorderSide(
            color: selected ? primary : theme.colorScheme.outlineVariant,
          ),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: SizedBox(
            width: 72,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title,
                    style: theme.textTheme.labelMedium?.copyWith(
                        color: foreground, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(enabled ? subtitle : 'Tutup',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: foreground)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
