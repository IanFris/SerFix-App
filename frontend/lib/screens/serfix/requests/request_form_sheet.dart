import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import 'booking/address_step.dart';
import 'booking/booking_schedule.dart';
import 'booking/problem_step.dart';
import 'booking/schedule_step.dart';
import 'booking/service_step.dart';
import 'booking/summary_bar.dart';
import 'booking/voucher_step.dart';

/// Form pemesanan servis dalam lima langkah (lihat folder `booking/`).
///
/// State ini memegang isian form, memuat data pelengkap (area, alamat,
/// voucher, ketersediaan teknisi), dan mengirim pesanan; tampilan setiap
/// langkah ada di widget terpisah.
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
  final _scheduleKey = GlobalKey();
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
        _voucherStatusMessage = 'Voucher $_appliedVoucherCode dipakai. Hemat '
            '${formatRupiah(_voucherDiscount)}.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _appliedVoucherCode = null;
        _voucherDiscount = 0;
        _voucherStatusMessage = friendlyError(error);
      });
    } finally {
      if (mounted) setState(() => _checkingVoucher = false);
    }
  }

  /// Potongan voucher bergantung pada harga layanan, jadi dicek ulang bila
  /// layanannya berganti.
  void _selectService(int id) {
    setState(() => _categoryId = id);
    final category =
        _selectedCategory(context.read<SerfixProvider>().categories);
    if (_appliedVoucherCode != null && category != null) {
      unawaited(_applyVoucher(category.baseFee));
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final categories = context.watch<SerfixProvider>().categories;
    if (_categoryId == null && categories.isNotEmpty) {
      _categoryId = categories.first.id;
    }
    final category = _selectedCategory(categories);
    final area = _selectedArea;
    _syncAvailability();
    // Slot yang sudah lewat atau tanpa teknisi tersedia tidak bisa dipilih.
    final slots = applyAvailability(
      bookingSlots(
        area: area,
        date: _selectedDate,
        durationMinutes: category?.durationMinutes ?? 120,
      ),
      _availability,
    );
    if (_selectedTime != null &&
        !slots.any((slot) => slot.$1 == _selectedTime && slot.$2)) {
      _selectedTime = null;
    }

    return FractionallySizedBox(
      heightFactor: 0.94,
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  20, 0, AppSpacing.x2, AppSpacing.x1),
              child: Row(
                children: [
                  Expanded(
                    child:
                        Text('Pesan servis', style: theme.textTheme.titleLarge),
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
                    BookingServiceStep(
                      categories: categories,
                      selectedId: _categoryId,
                      onSelected: _selectService,
                    ),
                    const SizedBox(height: AppSpacing.x4),
                    BookingScheduleStep(
                      key: _scheduleKey,
                      area: area,
                      areaName: _area.text.trim(),
                      selectedDate: _selectedDate,
                      selectedTime: _selectedTime,
                      slots: slots,
                      availability: _availability,
                      availabilityLoading: _availabilityLoading,
                      scheduleMissing: _scheduleMissing,
                      onDateSelected: (date) => setState(() {
                        _selectedDate = date;
                        _scheduleMissing = false;
                      }),
                      onTimeSelected: (time) => setState(() {
                        _selectedTime = time;
                        _scheduleMissing = false;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    BookingProblemStep(
                      deviceController: _device,
                      issueController: _issue,
                      photoBytes: _photoBytes,
                      enabled: !_saving,
                      onPickPhoto: _pickPhoto,
                      onRemovePhoto: () => setState(() {
                        _photo = null;
                        _photoBytes = null;
                      }),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    BookingAddressStep(
                      addressController: _address,
                      areaController: _area,
                      savedAddresses: _addresses,
                      areas: _areas,
                      selectedArea: area,
                      onUseAddress: _useAddress,
                      onAreaSelected: (selected) =>
                          setState(() => _area.text = selected.name),
                    ),
                    const SizedBox(height: AppSpacing.x6),
                    BookingVoucherStep(
                      controller: _voucherController,
                      vouchers: _vouchers,
                      checking: _checkingVoucher,
                      statusMessage: _voucherStatusMessage,
                      applied: _appliedVoucherCode != null,
                      onApply: category == null
                          ? null
                          : () => unawaited(_applyVoucher(category.baseFee)),
                    ),
                  ],
                ),
              ),
            ),
            BookingSummaryBar(
              category: category,
              discount: _voucherDiscount,
              voucherCode: _appliedVoucherCode,
              scheduledAt: _scheduledAt,
              scheduleMissing: _scheduleMissing,
              saving: _saving,
              onSubmit: categories.isEmpty ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }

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
      if (mounted) showSerfixError(context, error);
    }
  }

  Future<void> _submit() async {
    final invalid = _formKey.currentState!.validateGranularly();
    final scheduledAt = _scheduledAt;
    setState(() => _scheduleMissing = scheduledAt == null);
    if (invalid.isNotEmpty || scheduledAt == null || _categoryId == null) {
      // Form ini panjang; langsung tunjukkan bagian kosong yang paling atas.
      final first = scheduledAt == null
          ? _scheduleKey.currentContext
          : invalid.firstOrNull?.context;
      if (first != null) {
        unawaited(Scrollable.ensureVisible(first,
            alignment: 0.1,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut));
      }
      showSerfixMessage(
          context,
          'Masih ada yang belum diisi. Cek bagian yang bertanda '
          'merah.',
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
      var photoSent = true;
      final photo = _photo;
      final photoBytes = _photoBytes;
      if (photo != null && photoBytes != null) {
        try {
          if (requestId == null) throw StateError('ID pesanan kosong');
          await provider.uploadAttachment(
            requestId: requestId,
            kind: 'damage',
            fileName: photo.name,
            base64: base64Encode(photoBytes),
          );
        } catch (_) {
          // Pesanannya sudah masuk, jadi cukup arahkan ke tempat kirim foto.
          photoSent = false;
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      showSerfixMessage(
        context,
        photoSent
            ? 'Pesanan terkirim. Kami kabari begitu teknisinya ditentukan.'
            : 'Pesanan terkirim, tetapi fotonya gagal dikirim. Kirim lagi '
                'lewat "Foto & bukti" di kartu pesanannya.',
        error: !photoSent,
      );
    } catch (error) {
      if (mounted) showSerfixError(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
