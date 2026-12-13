import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../models/json_utils.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/serfix_components.dart';
import 'serfix_helpers.dart';
import 'status_labels.dart';
import 'widgets/confirm_dialog.dart';
import 'widgets/form_dialog.dart';
import 'widgets/page_data.dart';
import 'widgets/serfix_common.dart';
import 'widgets/text_prompt_dialog.dart';

/// Persentase tanpa ",0" bila bilangan bulat: "10", atau "12,5".
String _percent(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString().replaceAll('.', ',');

/// "Potongan 10%" atau "Potongan Rp 25.000".
String _discount(Voucher voucher) => voucher.isPercent
    ? 'Potongan ${_percent(voucher.discountValue)}%'
    : 'Potongan ${formatRupiah(voucher.discountValue)}';

void _copy(BuildContext context, String text) {
  unawaited(Clipboard.setData(ClipboardData(text: text)));
  showSerfixMessage(context, '$text disalin.');
}

// ============================================================================
// 1. Alamat tersimpan
// ============================================================================

class CustomerAddressesPage extends StatefulWidget {
  const CustomerAddressesPage({super.key});

  @override
  State<CustomerAddressesPage> createState() => _CustomerAddressesPageState();
}

class _CustomerAddressesPageState extends State<CustomerAddressesPage>
    with PageData<List<CustomerAddress>, CustomerAddressesPage> {
  @override
  Future<List<CustomerAddress>> fetch() =>
      context.read<SerfixProvider>().getAddresses();

  Future<void> _edit([CustomerAddress? item]) async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_AddressForm>(
      context: context,
      builder: (_) => _AddressDialog(item: item),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.saveAddress({
        if (item != null) 'address_id': item.id,
        'label': form.label,
        // Tanpa nama, server memakai nama akun.
        if (form.recipient.isNotEmpty) 'recipient_name': form.recipient,
        'phone': form.phone,
        'area': form.area,
        'address': form.address,
        if (form.latitude != null) 'latitude': form.latitude,
        if (form.longitude != null) 'longitude': form.longitude,
        'is_default': form.isDefault,
      }),
      success: 'Alamat ${form.label} tersimpan.',
    );
    if (mounted) await reload();
  }

  Future<void> _delete(CustomerAddress item) async {
    final provider = context.read<SerfixProvider>();
    final confirmed = await confirmAction(
      context,
      title: 'Hapus alamat ${item.label}?',
      message: 'Pesanan yang sudah dibuat dengan alamat ini tidak berubah.',
      confirmLabel: 'Hapus alamat',
    );
    if (!confirmed || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.deleteAddress(item.id),
      success: 'Alamat ${item.label} dihapus.',
    );
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SerfixAppBar(title: 'Alamat tersimpan'),
    // Saat kosong, tombolnya sudah ada di tengah layar.
    floatingActionButton: data?.isEmpty ?? true
        ? null
        : FloatingActionButton.extended(
            onPressed: _edit,
            icon: const Icon(Icons.add),
            label: const Text('Tambah alamat'),
          ),
    body: pageBody(
      failedTitle: 'Alamat belum bisa dimuat',
      builder: (addresses) => addresses.isEmpty
          ? SerfixEmptyState(
              title: 'Belum ada alamat',
              message:
                  'Simpan alamat rumah atau kantor, supaya nanti '
                  'tinggal pilih saat memesan servis.',
              actionLabel: 'Tambah alamat',
              onAction: _edit,
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x4,
                AppSpacing.x4,
                96,
              ),
              itemCount: addresses.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.x2),
              itemBuilder: (_, index) => _tile(addresses[index]),
            ),
    ),
  );

  Widget _tile(CustomerAddress item) => Card(
    child: ListTile(
      leading: Icon(
        item.isDefault ? Icons.home_outlined : Icons.location_on_outlined,
      ),
      title: Text(item.label.isEmpty ? 'Alamat' : item.label),
      subtitle: Text(
        [
          item.address,
          joinFacts([
            if (item.area.isNotEmpty) 'Area ${item.area}',
            item.recipientName,
            item.phone,
          ]),
          if (item.isDefault) 'Alamat utama',
        ].where((line) => line.isNotEmpty).join('\n'),
      ),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        tooltip: 'Pilihan untuk ${item.label}',
        onSelected: (value) =>
            unawaited(value == 'edit' ? _edit(item) : _delete(item)),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Ubah')),
          PopupMenuItem(value: 'delete', child: Text('Hapus')),
        ],
      ),
    ),
  );
}

typedef _AddressForm = ({
  String label,
  String recipient,
  String phone,
  String area,
  String address,
  double? latitude,
  double? longitude,
  bool isDefault,
});

class _AddressDialog extends StatefulWidget {
  const _AddressDialog({this.item});

  final CustomerAddress? item;

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  late final _label = TextEditingController(
    text: widget.item?.label ?? 'Rumah',
  );
  late final _recipient = TextEditingController(
    text: widget.item?.recipientName,
  );
  late final _phone = TextEditingController(text: widget.item?.phone);
  late final _address = TextEditingController(text: widget.item?.address);
  late final _area = TextEditingController(text: widget.item?.area);
  late bool _isDefault = widget.item?.isDefault ?? false;
  late double? _latitude = widget.item?.latitude;
  late double? _longitude = widget.item?.longitude;
  List<String> _areas = const [];
  bool _locating = false;
  bool _locationFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadAreas());
  }

  @override
  void dispose() {
    for (final controller in [_label, _recipient, _phone, _address, _area]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Kalau daftar area gagal dimuat, nama areanya diketik sendiri.
  Future<void> _loadAreas() async {
    try {
      final areas = await context.read<SerfixProvider>().getServiceAreas();
      if (!mounted) return;
      setState(() => _areas = {for (final area in areas) area.name}.toList());
    } catch (_) {}
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _locationFailed = false;
    });
    try {
      if (await Geolocator.checkPermission() == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      // Tanpa izin atau tanpa GPS, baris ini gagal dan pesannya tampil.
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
      });
    } catch (_) {
      if (mounted) setState(() => _locationFailed = true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPoint = _latitude != null && _longitude != null;
    return FormDialog(
      title: widget.item == null ? 'Tambah alamat' : 'Ubah alamat',
      submitLabel: 'Simpan',
      onSubmit: () => Navigator.pop<_AddressForm>(context, (
        label: _label.text.trim(),
        recipient: _recipient.text.trim(),
        phone: _phone.text.trim(),
        area: _area.text.trim(),
        address: _address.text.trim(),
        latitude: _latitude,
        longitude: _longitude,
        isDefault: _isDefault,
      )),
      children: [
        FormTextField(
          controller: _label,
          label: 'Nama alamat',
          hint: 'Contoh: Rumah, Kantor',
          maxLength: 60,
        ),
        FormTextField(
          controller: _address,
          label: 'Alamat lengkap',
          hint: 'Nama jalan, nomor rumah, patokan',
          maxLength: 500,
          maxLines: 3,
        ),
        if (_areas.isEmpty)
          FormTextField(
            controller: _area,
            label: 'Area',
            hint: 'Contoh: Surabaya',
            optional: true,
            capitalization: TextCapitalization.words,
          )
        else
          DropdownButtonFormField<String>(
            isExpanded: true,
            style: Theme.of(context).textTheme.bodyLarge,
            initialValue: _areas.contains(_area.text) ? _area.text : null,
            decoration: const InputDecoration(
              labelText: 'Area (opsional)',
              helperText: 'Supaya areanya ikut terisi saat memesan.',
            ),
            items: [
              for (final area in _areas)
                DropdownMenuItem(value: area, child: Text(area)),
            ],
            onChanged: (value) => _area.text = value ?? '',
          ),
        FormTextField(
          controller: _recipient,
          label: 'Nama orang di alamat ini',
          helper: 'Kalau kosong, memakai nama akun Anda.',
          optional: true,
          maxLength: 100,
          capitalization: TextCapitalization.words,
        ),
        FormTextField(
          controller: _phone,
          label: 'Nomor HP',
          optional: true,
          maxLength: 30,
          keyboardType: TextInputType.phone,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              onPressed: _locating ? null : _locate,
              icon: Icon(
                hasPoint ? Icons.check : Icons.my_location_outlined,
                size: 18,
              ),
              label: Text(
                _locating
                    ? 'Mencari posisi Anda...'
                    : hasPoint
                    ? 'Titik GPS ditambahkan'
                    : 'Tambahkan titik GPS saya',
              ),
            ),
            if (_locationFailed)
              Text(
                'Posisi Anda belum terbaca. Nyalakan GPS dan izinkan SerFix '
                'memakai lokasi, lalu coba lagi.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
          ],
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _isDefault,
          title: const Text('Jadikan alamat utama'),
          subtitle: const Text('Terisi sendiri saat Anda memesan servis.'),
          onChanged: (value) => setState(() => _isDefault = value ?? false),
        ),
      ],
    );
  }
}

// ============================================================================
// 2. Voucher, poin, dan ajak teman
// ============================================================================

/// Poin yang ditukar sekali tekan; server memberi Rp 10.000 tiap 100 poin.
const _pointsPerVoucher = 100;

typedef _Rewards = ({
  LoyaltySummary loyalty,
  ReferralInfo referral,
  List<Voucher> vouchers,
});

class CustomerRewardsPage extends StatefulWidget {
  const CustomerRewardsPage({super.key});

  @override
  State<CustomerRewardsPage> createState() => _CustomerRewardsPageState();
}

class _CustomerRewardsPageState extends State<CustomerRewardsPage>
    with PageData<_Rewards, CustomerRewardsPage> {
  @override
  Future<_Rewards> fetch() async {
    final provider = context.read<SerfixProvider>();
    final results = await Future.wait([
      provider.getLoyalty(),
      provider.getReferral(),
      provider.getVouchers(),
    ]);
    return (
      loyalty: results[0] as LoyaltySummary,
      referral: results[1] as ReferralInfo,
      vouchers: results[2] as List<Voucher>,
    );
  }

  Future<void> _redeemPoints() async {
    final provider = context.read<SerfixProvider>();
    final confirmed = await confirmAction(
      context,
      title: 'Tukar $_pointsPerVoucher poin?',
      message:
          'Anda mendapat kode voucher Rp 10.000. Berlaku 30 hari dan '
          'hanya bisa dipakai sekali.',
      confirmLabel: 'Tukar poin',
    );
    if (!confirmed) return;
    try {
      final result = await provider.redeemLoyalty(_pointsPerVoucher);
      if (!mounted) return;
      showSerfixMessage(
        context,
        'Poin ditukar. Voucher ${jsonString(result['voucher_code'])} sudah '
        'masuk ke daftar voucher Anda.',
      );
    } catch (error) {
      if (mounted) showSerfixError(context, error);
    }
    if (mounted) await reload();
  }

  Future<void> _useFriendCode() async {
    final provider = context.read<SerfixProvider>();
    final code = await showTextPrompt(
      context,
      title: 'Pakai kode teman',
      message:
          'Poinnya untuk teman Anda, setelah servis Anda lunas. Kode '
          'teman hanya bisa dipakai satu kali.',
      label: 'Kode teman',
      hint: 'Contoh: SF-AB12CD34',
      submitLabel: 'Pakai kode',
      maxLines: 1,
      maxLength: 40,
    );
    if (code == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.useReferral(code),
      success:
          'Kode teman tercatat. Poinnya masuk ke teman Anda setelah '
          'servis Anda lunas.',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SerfixAppBar(title: 'Voucher dan poin'),
    body: pageBody(
      failedTitle: 'Voucher dan poin belum bisa dimuat',
      builder: (rewards) => ListView(
        padding: const EdgeInsets.all(AppSpacing.x4),
        children: [
          _pointsCard(rewards.loyalty),
          const SizedBox(height: AppSpacing.x6),
          ..._voucherSection(rewards.vouchers),
          const SizedBox(height: AppSpacing.x6),
          _referralCard(rewards.referral),
          if (rewards.loyalty.transactions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.x6),
            const SectionHeading(title: 'Riwayat poin'),
            const SizedBox(height: AppSpacing.x2),
            Card(
              child: Column(
                children: [
                  for (final item in rewards.loyalty.transactions.take(20))
                    _transactionTile(item),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _pointsCard(LoyaltySummary loyalty) {
    final theme = Theme.of(context);
    final missing = _pointsPerVoucher - loyalty.points;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(title: 'Poin Anda'),
            const SizedBox(height: AppSpacing.x1),
            Text(
              '${loyalty.points} poin',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: AppSpacing.x2),
            Text(
              'Tiap Rp 10.000 yang Anda bayar jadi 1 poin, dan '
              '$_pointsPerVoucher poin bisa ditukar dengan voucher Rp 10.000.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.x3),
            FilledButton.tonal(
              onPressed: missing > 0 ? null : _redeemPoints,
              child: const Text('Tukar $_pointsPerVoucher poin'),
            ),
            if (missing > 0) ...[
              const SizedBox(height: AppSpacing.x1),
              Text(
                'Kurang $missing poin lagi.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _voucherSection(List<Voucher> vouchers) => [
    const SectionHeading(title: 'Voucher yang bisa dipakai'),
    const SizedBox(height: AppSpacing.x1),
    Text(
      vouchers.isEmpty
          ? 'Belum ada voucher yang berlaku sekarang.'
          : 'Pakai di langkah terakhir saat memesan servis.',
      style: Theme.of(context).textTheme.bodyMedium,
    ),
    if (vouchers.isNotEmpty) const SizedBox(height: AppSpacing.x2),
    for (final voucher in vouchers)
      Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.x2),
        child: ListTile(
          leading: const Icon(Icons.local_offer_outlined),
          title: Text(voucher.code),
          subtitle: Text(
            [
              voucher.name,
              joinFacts([
                _discount(voucher),
                if (voucher.minimumAmount > 0)
                  'layanan mulai ${formatRupiah(voucher.minimumAmount)}',
                if (voucher.expiresAt != null)
                  'sampai ${formatDate(voucher.expiresAt!)}',
              ]),
            ].join('\n'),
          ),
          trailing: IconButton(
            tooltip: 'Salin kode ${voucher.code}',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () => _copy(context, voucher.code),
          ),
        ),
      ),
  ];

  Widget _referralCard(ReferralInfo referral) {
    final theme = Theme.of(context);
    final friends = referral.usages.length;
    final rewarded = referral.usages
        .where((item) => item.status == 'rewarded')
        .length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(title: 'Ajak teman'),
            const SizedBox(height: AppSpacing.x1),
            Text(
              'Anda mendapat ${referral.rewardPoints} poin kalau teman memakai '
              'kode ini dan servisnya sudah lunas.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.x2),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    referral.code,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Salin kode Anda',
                  onPressed: () => _copy(context, referral.code),
                  icon: const Icon(Icons.copy_outlined),
                ),
              ],
            ),
            if (friends > 0)
              Text(
                rewarded == 0
                    ? 'Sudah dipakai $friends teman. Poinnya masuk setelah '
                        'servis mereka lunas.'
                    : rewarded == friends
                        ? 'Sudah dipakai $friends teman, dan semua poinnya '
                            'sudah masuk.'
                        : 'Sudah dipakai $friends teman. Poin dari $rewarded '
                            'teman sudah masuk.',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: AppSpacing.x2),
            OutlinedButton(
              onPressed: _useFriendCode,
              child: const Text('Saya punya kode teman'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _transactionTile(LoyaltyTransaction item) {
    final theme = Theme.of(context);
    final createdAt = item.createdAt;
    final earned = item.points >= 0;
    return ListTile(
      dense: true,
      title: Text(item.reason),
      subtitle: createdAt == null ? null : Text(formatDate(createdAt)),
      trailing: Text(
        earned ? '+${item.points}' : '${item.points}',
        style: theme.textTheme.labelLarge?.copyWith(
          color: earned
              ? AppColors.successOn(theme.brightness)
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ============================================================================
// 3. Jadwal perawatan rutin
// ============================================================================

/// Catatan pribadi pelanggan. Server hanya menyimpannya: tidak ada pesanan
/// atau pengingat yang dibuat otomatis, jadi teksnya tidak menjanjikan itu.
class CustomerSubscriptionsPage extends StatefulWidget {
  const CustomerSubscriptionsPage({super.key});

  @override
  State<CustomerSubscriptionsPage> createState() =>
      _CustomerSubscriptionsPageState();
}

class _CustomerSubscriptionsPageState extends State<CustomerSubscriptionsPage>
    with PageData<List<MaintenanceSubscription>, CustomerSubscriptionsPage> {
  @override
  Future<List<MaintenanceSubscription>> fetch() =>
      context.read<SerfixProvider>().getSubscriptions();

  Future<void> _create() async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_PlanForm>(
      context: context,
      builder: (_) => _PlanDialog(assets: provider.assets),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.saveSubscription({
        'name': form.name,
        'plan_type': form.plan,
        if (form.assetId != null) 'asset_id': form.assetId,
        'price': form.price,
        'next_service_at': toServerDate(form.next),
      }),
      success: 'Jadwal ${form.name} tersimpan.',
    );
    if (mounted) await reload();
  }

  Future<void> _setStatus(MaintenanceSubscription item, String status) async {
    final provider = context.read<SerfixProvider>();
    await runWithFeedback(
      context,
      () => provider.saveSubscription({
        'subscription_id': item.id,
        'status': status,
      }),
      success: switch (status) {
        'paused' => 'Jadwal ${item.name} dijeda.',
        'cancelled' => 'Jadwal ${item.name} dihentikan.',
        _ => 'Jadwal ${item.name} berjalan lagi.',
      },
    );
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SerfixAppBar(title: 'Jadwal perawatan rutin'),
    floatingActionButton: data?.isEmpty ?? true
        ? null
        : FloatingActionButton.extended(
            onPressed: _create,
            icon: const Icon(Icons.add),
            label: const Text('Catat jadwal'),
          ),
    body: pageBody(
      failedTitle: 'Jadwal belum bisa dimuat',
      builder: (items) => items.isEmpty
          ? SerfixEmptyState(
              title: 'Belum ada jadwal',
              message:
                  'Catat kapan AC atau perangkat lain perlu dirawat '
                  'lagi. Ini catatan untuk Anda sendiri; servisnya tetap '
                  'Anda pesan seperti biasa.',
              actionLabel: 'Catat jadwal',
              onAction: _create,
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x4,
                AppSpacing.x4,
                96,
              ),
              itemCount: items.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.x2),
              itemBuilder: (_, index) => _tile(items[index]),
            ),
    ),
  );

  Widget _tile(MaintenanceSubscription item) => Card(
    child: ListTile(
      leading: const Icon(Icons.event_repeat_outlined),
      title: Text(item.name),
      subtitle: Text(
        [
          joinFacts([
            planLabel(item.planType),
            item.assetName,
            if (item.price > 0) 'sekitar ${formatRupiah(item.price)}',
          ]),
          _progress(item),
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        tooltip: 'Pilihan untuk ${item.name}',
        onSelected: (status) => _setStatus(item, status),
        itemBuilder: (_) => [
          if (item.status == 'active')
            const PopupMenuItem(value: 'paused', child: Text('Jeda'))
          else
            const PopupMenuItem(value: 'active', child: Text('Lanjutkan')),
          if (item.status != 'cancelled')
            const PopupMenuItem(value: 'cancelled', child: Text('Hentikan')),
        ],
      ),
    ),
  );

  static String _progress(MaintenanceSubscription item) {
    final next = item.nextServiceAt;
    if (item.status != 'active' || next == null) {
      return planStatusLabel(item.status);
    }
    return next.isAfter(DateUtils.dateOnly(DateTime.now()))
        ? 'Berikutnya ${formatDate(next)}'
        : 'Sudah waktunya dirawat, sejak ${formatDate(next)}';
  }
}

typedef _PlanForm = ({
  String name,
  String plan,
  int? assetId,
  double price,
  DateTime next,
});

class _PlanDialog extends StatefulWidget {
  const _PlanDialog({required this.assets});

  final List<CustomerAsset> assets;

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  static const _months = {'monthly': 1, 'quarterly': 3, 'yearly': 12};

  final _name = TextEditingController();
  final _price = TextEditingController();
  String _plan = 'quarterly';
  int? _assetId;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  /// Tanggal yang sama beberapa bulan lagi; 31 Januari menjadi 28 Februari.
  DateTime get _next {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month + _months[_plan]!);
    final lastDay = DateUtils.getDaysInMonth(month.year, month.month);
    return DateTime(month.year, month.month, math.min(now.day, lastDay));
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Catat jadwal perawatan',
    submitLabel: 'Simpan',
    onSubmit: () => Navigator.pop<_PlanForm>(context, (
      name: _name.text.trim(),
      plan: _plan,
      assetId: _assetId,
      price: (FormNumberField.valueOf(_price) ?? 0).toDouble(),
      next: _next,
    )),
    children: [
      FormTextField(
        controller: _name,
        label: 'Nama perawatan',
        hint: 'Contoh: Cuci AC kamar',
        maxLength: 160,
      ),
      DropdownButtonFormField<String>(
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyLarge,
        initialValue: _plan,
        decoration: InputDecoration(
          labelText: 'Seberapa sering',
          helperText: 'Berikutnya ${formatDate(_next)}.',
        ),
        items: [
          for (final plan in _months.keys)
            DropdownMenuItem(value: plan, child: Text(planLabel(plan))),
        ],
        onChanged: (value) => setState(() => _plan = value ?? _plan),
      ),
      if (widget.assets.isNotEmpty)
        DropdownButtonFormField<int?>(
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: _assetId,
          decoration: const InputDecoration(labelText: 'Perangkat'),
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('Tidak untuk satu perangkat'),
            ),
            for (final asset in widget.assets)
              DropdownMenuItem<int?>(value: asset.id, child: Text(asset.name)),
          ],
          onChanged: (value) => setState(() => _assetId = value),
        ),
      FormNumberField(
        controller: _price,
        label: 'Perkiraan biaya',
        prefix: 'Rp ',
        optional: true,
      ),
    ],
  );
}

// ============================================================================
// 4. Voucher untuk pelanggan (admin dan manajer)
// ============================================================================

class AdminVouchersPage extends StatefulWidget {
  const AdminVouchersPage({super.key});

  @override
  State<AdminVouchersPage> createState() => _AdminVouchersPageState();
}

class _AdminVouchersPageState extends State<AdminVouchersPage>
    with PageData<List<Voucher>, AdminVouchersPage> {
  @override
  Future<List<Voucher>> fetch() => context.read<SerfixProvider>().getVouchers();

  Future<void> _create() async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_VoucherForm>(
      context: context,
      builder: (_) => const _VoucherDialog(),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.saveVoucher({
        'code': form.code,
        'name': form.name,
        'discount_type': form.type,
        'discount_value': form.value,
        'minimum_amount': form.minimum,
        'usage_limit': form.limit,
      }),
      success:
          'Voucher ${form.code.toUpperCase()} sudah bisa dipakai '
          'pelanggan.',
    );
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SerfixAppBar(title: 'Voucher'),
    floatingActionButton: data?.isEmpty ?? true
        ? null
        : FloatingActionButton.extended(
            onPressed: _create,
            icon: const Icon(Icons.add),
            label: const Text('Buat voucher'),
          ),
    body: pageBody(
      failedTitle: 'Voucher belum bisa dimuat',
      builder: (vouchers) => vouchers.isEmpty
          ? SerfixEmptyState(
              title: 'Belum ada voucher',
              message:
                  'Buat kode potongan harga. Kodenya langsung '
                  'terlihat oleh semua pelanggan di halaman Voucher dan '
                  'poin.',
              actionLabel: 'Buat voucher',
              onAction: _create,
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x4,
                AppSpacing.x4,
                96,
              ),
              itemCount: vouchers.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.x2),
              itemBuilder: (_, index) => _tile(vouchers[index]),
            ),
    ),
  );

  Widget _tile(Voucher voucher) {
    final limit = voucher.usageLimit;
    final expiresAt = voucher.expiresAt;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.confirmation_number_outlined),
        title: Text(voucher.code),
        subtitle: Text(
          [
            voucher.name,
            joinFacts([
              _discount(voucher),
              if (voucher.minimumAmount > 0)
                'layanan mulai ${formatRupiah(voucher.minimumAmount)}',
            ]),
            joinFacts([
              limit == null
                  ? 'Dipakai ${voucher.usedCount} kali'
                  : 'Dipakai ${voucher.usedCount} dari $limit kali',
              if (expiresAt != null)
                expiresAt.isBefore(DateTime.now())
                    ? 'sudah lewat ${formatDate(expiresAt)}'
                    : 'sampai ${formatDate(expiresAt)}',
            ]),
          ].join('\n'),
        ),
        isThreeLine: true,
      ),
    );
  }
}

typedef _VoucherForm = ({
  String code,
  String name,
  String type,
  int value,
  int minimum,
  int? limit,
});

class _VoucherDialog extends StatefulWidget {
  const _VoucherDialog();

  @override
  State<_VoucherDialog> createState() => _VoucherDialogState();
}

class _VoucherDialogState extends State<_VoucherDialog> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _value = TextEditingController();
  final _minimum = TextEditingController();
  final _limit = TextEditingController();
  String _type = 'fixed';

  @override
  void dispose() {
    for (final controller in [_code, _name, _value, _minimum, _limit]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final percent = _type == 'percent';
    return FormDialog(
      title: 'Buat voucher',
      submitLabel: 'Simpan',
      onSubmit: () => Navigator.pop<_VoucherForm>(context, (
        code: _code.text.trim(),
        name: _name.text.trim(),
        type: _type,
        value: FormNumberField.valueOf(_value)!,
        minimum: FormNumberField.valueOf(_minimum) ?? 0,
        limit: FormNumberField.valueOf(_limit),
      )),
      children: [
        FormTextField(
          controller: _code,
          label: 'Kode',
          hint: 'Contoh: HEMAT25',
          helper:
              'Huruf, angka, dan tanda hubung. Kalau kodenya sudah ada, '
              'voucher yang lama diganti.',
          maxLength: 40,
          capitalization: TextCapitalization.characters,
          validator: (value) => RegExp(r'^[A-Za-z0-9-]+$').hasMatch(value)
              ? null
              : 'Pakai huruf, angka, atau tanda hubung saja',
        ),
        FormTextField(
          controller: _name,
          label: 'Nama voucher',
          hint: 'Contoh: Promo musim hujan',
          maxLength: 160,
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: _type,
          decoration: const InputDecoration(labelText: 'Bentuk potongan'),
          items: const [
            DropdownMenuItem(value: 'fixed', child: Text('Rupiah')),
            DropdownMenuItem(value: 'percent', child: Text('Persen')),
          ],
          onChanged: (value) => setState(() => _type = value ?? _type),
        ),
        FormNumberField(
          controller: _value,
          label: 'Besar potongan',
          prefix: percent ? null : 'Rp ',
          suffix: percent ? '%' : null,
          min: 1,
          max: percent ? 100 : null,
        ),
        FormNumberField(
          controller: _minimum,
          label: 'Harga layanan minimal',
          prefix: 'Rp ',
          helper: 'Kosongkan kalau berlaku untuk semua layanan.',
          optional: true,
        ),
        FormNumberField(
          controller: _limit,
          label: 'Batas pemakaian',
          suffix: 'kali',
          helper:
              'Total untuk semua pelanggan. Kosongkan kalau tidak '
              'dibatasi.',
          optional: true,
          min: 1,
        ),
      ],
    );
  }
}
