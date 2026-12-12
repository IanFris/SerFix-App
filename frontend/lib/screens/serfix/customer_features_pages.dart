import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/serfix_components.dart';

String _formatMoney(num amount) {
  final value = amount.round().toString();
  final grouped = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    if (i > 0 && (value.length - i) % 3 == 0) grouped.write('.');
    grouped.write(value[i]);
  }
  return 'Rp $grouped';
}

void _showSnack(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : null,
    ),
  );
}

// ============================================================================
// 1. Buku Alamat Pelanggan
// ============================================================================

class CustomerAddressesPage extends StatefulWidget {
  const CustomerAddressesPage({super.key});

  @override
  State<CustomerAddressesPage> createState() => _CustomerAddressesPageState();
}

class _CustomerAddressesPageState extends State<CustomerAddressesPage> {
  List<Map<String, dynamic>> _addresses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await context.read<SerfixProvider>().getAddresses();
      if (mounted) setState(() => _addresses = list);
    } catch (error) {
      if (mounted) _showSnack(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editAddress([Map<String, dynamic>? item]) async {
    final provider = context.read<SerfixProvider>();
    final label = TextEditingController(text: item?['label']?.toString() ?? 'Rumah');
    final recipient =
        TextEditingController(text: item?['recipient_name']?.toString() ?? '');
    final phone = TextEditingController(text: item?['phone']?.toString() ?? '');
    final address = TextEditingController(text: item?['address']?.toString() ?? '');
    final area = TextEditingController(text: item?['area']?.toString() ?? '');
    bool isDefault = '${item?['is_default']}' == '1';
    double? lat = double.tryParse('${item?['latitude']}');
    double? lng = double.tryParse('${item?['longitude']}');

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(item == null ? 'Tambah alamat' : 'Ubah alamat'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: label,
                  decoration: const InputDecoration(labelText: 'Label (Rumah/Kantor)'),
                ),
                TextField(
                  controller: recipient,
                  decoration: const InputDecoration(labelText: 'Nama penerima'),
                ),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Nomor telepon'),
                ),
                TextField(
                  controller: area,
                  decoration: const InputDecoration(labelText: 'Area layanan / Kota'),
                ),
                TextField(
                  controller: address,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Alamat lengkap'),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      try {
                        var perm = await Geolocator.checkPermission();
                        if (perm == LocationPermission.denied) {
                          perm = await Geolocator.requestPermission();
                        }
                        if (perm == LocationPermission.denied ||
                            perm == LocationPermission.deniedForever) {
                          if (dialogContext.mounted) {
                            _showSnack(dialogContext, 'Izin lokasi ditolak.',
                                error: true);
                          }
                          return;
                        }
                        final pos = await Geolocator.getCurrentPosition(
                          locationSettings: const LocationSettings(
                            accuracy: LocationAccuracy.high,
                            timeLimit: Duration(seconds: 6),
                          ),
                        );
                        setDialogState(() {
                          lat = pos.latitude;
                          lng = pos.longitude;
                        });
                      } catch (e) {
                        if (dialogContext.mounted) {
                          _showSnack(dialogContext, 'GPS gagal: $e', error: true);
                        }
                      }
                    },
                    icon: const Icon(Icons.my_location_outlined, size: 18),
                    label: Text(lat != null && lng != null
                        ? 'Koordinat: ${lat!.toStringAsFixed(4)}, ${lng!.toStringAsFixed(4)}'
                        : 'Ambil titik GPS'),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isDefault,
                  title: const Text('Jadikan alamat utama'),
                  onChanged: (val) =>
                      setDialogState(() => isDefault = val ?? false),
                ),
              ],
            ),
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
      ),
    );
    if (saved == true) {
      try {
        await provider.saveAddress({
          if (item?['id'] != null) 'address_id': item!['id'],
          'label': label.text.trim().isEmpty ? 'Rumah' : label.text.trim(),
          'recipient_name': recipient.text.trim(),
          'phone': phone.text.trim(),
          'area': area.text.trim(),
          'address': address.text.trim(),
          if (lat != null) 'latitude': lat,
          if (lng != null) 'longitude': lng,
          'is_default': isDefault,
        });
        if (mounted) {
          _showSnack(context, 'Alamat tersimpan.');
          await _load();
        }
      } catch (error) {
        if (mounted) _showSnack(context, error.toString(), error: true);
      }
    }
    label.dispose();
    recipient.dispose();
    phone.dispose();
    address.dispose();
    area.dispose();
  }

  Future<void> _deleteAddress(int id) async {
    try {
      await context.read<SerfixProvider>().deleteAddress(id);
      if (mounted) {
        _showSnack(context, 'Alamat dihapus.');
        await _load();
      }
    } catch (error) {
      if (mounted) _showSnack(context, error.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Buku Alamat'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editAddress(),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Tambah alamat'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _addresses.isEmpty
              ? SerfixEmptyState(
                  title: 'Belum ada alamat',
                  message: 'Simpan alamat rumah atau kantor untuk mempercepat pemesanan.',
                  actionLabel: 'Tambah alamat',
                  onAction: () => _editAddress(),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.x4, AppSpacing.x4, AppSpacing.x4, 96),
                    itemCount: _addresses.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.x2),
                    itemBuilder: (_, index) {
                      final addr = _addresses[index];
                      final isDefault = '${addr['is_default']}' == '1';
                      final id = int.tryParse('${addr['id']}') ?? 0;
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            isDefault
                                ? Icons.home_rounded
                                : Icons.location_on_outlined,
                            color: AppColors.primary,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${addr['label']} · ${addr['recipient_name']}',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              if (isDefault)
                                const Chip(
                                  label: Text('Utama'),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                          subtitle: Text(
                            '${addr['address']}\nArea: ${addr['area']} · ${addr['phone']}',
                          ),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') _editAddress(addr);
                              if (value == 'delete' && id > 0) _deleteAddress(id);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Ubah')),
                              PopupMenuItem(value: 'delete', child: Text('Hapus')),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

// ============================================================================
// 2. Voucher, Loyalty Poin, & Referral Pelanggan
// ============================================================================

class CustomerRewardsPage extends StatefulWidget {
  const CustomerRewardsPage({super.key});

  @override
  State<CustomerRewardsPage> createState() => _CustomerRewardsPageState();
}

class _CustomerRewardsPageState extends State<CustomerRewardsPage> {
  Map<String, dynamic> _loyalty = {};
  Map<String, dynamic> _referral = {};
  List<Map<String, dynamic>> _vouchers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final provider = context.read<SerfixProvider>();
    try {
      final results = await Future.wait([
        provider.getLoyalty(),
        provider.getReferral(),
        provider.getVouchers(),
      ]);
      if (!mounted) return;
      setState(() {
        _loyalty = results[0] as Map<String, dynamic>;
        _referral = results[1] as Map<String, dynamic>;
        _vouchers = results[2] as List<Map<String, dynamic>>;
      });
    } catch (error) {
      if (mounted) _showSnack(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _redeemPoints() async {
    try {
      final res = await context.read<SerfixProvider>().redeemLoyalty(100);
      if (!mounted) return;
      final code = res['voucher_code']?.toString() ?? '';
      _showSnack(context, 'Berhasil ditukar! Kode voucher: $code');
      await _load();
    } catch (error) {
      if (mounted) _showSnack(context, error.toString(), error: true);
    }
  }

  Future<void> _submitReferralCode() async {
    // Diambil sebelum dialog agar context tidak dipakai setelah await.
    final serfix = context.read<SerfixProvider>();
    final controller = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Gunakan kode referral'),
        content: TextField(
          controller: controller,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Kode referral teman',
            hintText: 'Contoh: SF-AB12CD34',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Pakai')),
        ],
      ),
    );
    if (ok == true && controller.text.trim().isNotEmpty) {
      try {
        await serfix.useReferral(controller.text.trim());
        if (mounted) {
          _showSnack(context, 'Kode referral dicatat. Bonus aktif setelah pembayaran pertama.');
          await _load();
        }
      } catch (error) {
        if (mounted) _showSnack(context, error.toString(), error: true);
      }
    }
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final points = int.tryParse('${_loyalty['points'] ?? 0}') ?? 0;
    final lifetime = int.tryParse('${_loyalty['lifetime_points'] ?? 0}') ?? 0;
    final tx = (_loyalty['transactions'] as List? ?? [])
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .toList();
    final refCode = _referral['code']?.toString() ?? '-';

    return Scaffold(
      appBar: const SerfixAppBar(title: 'Voucher, Poin & Referral'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.x4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Saldo Poin Loyalty',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 6),
                          Text('$points poin',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(color: AppColors.primary)),
                          Text('Total perolehan sepanjang waktu: $lifetime poin',
                              style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 12),
                          FilledButton.tonalIcon(
                            onPressed: points >= 100 ? _redeemPoints : null,
                            icon: const Icon(Icons.redeem_outlined),
                            label: const Text(
                                'Tukar 100 poin → Voucher Rp 10.000'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.x4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Kode Referral Saya',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  refCode,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Salin kode',
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: refCode));
                                  _showSnack(context, 'Kode referral disalin.');
                                },
                                icon: const Icon(Icons.copy),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _submitReferralCode,
                            icon: const Icon(Icons.card_giftcard_outlined),
                            label: const Text('Masukkan kode referral teman'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  Text('Voucher Tersedia',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  if (_vouchers.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.x4),
                        child: Text('Belum ada voucher promo aktif saat ini.'),
                      ),
                    )
                  else
                    ..._vouchers.map((v) {
                      final isPercent = v['discount_type'] == 'percent';
                      final val = num.tryParse('${v['discount_value']}') ?? 0;
                      final minAmt = num.tryParse('${v['minimum_amount']}') ?? 0;
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.local_offer_outlined,
                              color: AppColors.primary),
                          title: Text('${v['code']} · ${v['name']}'),
                          subtitle: Text(
                            'Diskon ${isPercent ? '$val%' : _formatMoney(val)}'
                            '${minAmt > 0 ? ' · Min. ${_formatMoney(minAmt)}' : ''}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Salin kode voucher',
                            icon: const Icon(Icons.copy),
                            onPressed: () {
                              Clipboard.setData(
                                  ClipboardData(text: '${v['code']}'));
                              _showSnack(context, 'Kode ${v['code']} disalin.');
                            },
                          ),
                        ),
                      );
                    }),
                  if (tx.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.x4),
                    Text('Riwayat Poin',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.x2),
                    Card(
                      child: Column(
                        children: tx.take(20).map((item) {
                          final pts = int.tryParse('${item['points']}') ?? 0;
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              pts >= 0
                                  ? Icons.add_circle_outline
                                  : Icons.remove_circle_outline,
                              color: pts >= 0 ? AppColors.success : AppColors.error,
                            ),
                            title: Text(item['reason']?.toString() ?? ''),
                            subtitle: Text(item['created_at']?.toString() ?? ''),
                            trailing: Text(
                              pts >= 0 ? '+$pts' : '$pts',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

// ============================================================================
// 3. Langganan Perawatan Berkala
// ============================================================================

class CustomerSubscriptionsPage extends StatefulWidget {
  const CustomerSubscriptionsPage({super.key});

  @override
  State<CustomerSubscriptionsPage> createState() =>
      _CustomerSubscriptionsPageState();
}

class _CustomerSubscriptionsPageState extends State<CustomerSubscriptionsPage> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await context.read<SerfixProvider>().getSubscriptions();
      if (mounted) setState(() => _items = list);
    } catch (error) {
      if (mounted) _showSnack(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createSubscription() async {
    final provider = context.read<SerfixProvider>();
    final assets = provider.assets;
    final name = TextEditingController(text: 'Cuci AC Berkala');
    String planType = 'quarterly';
    int? assetId = assets.isNotEmpty ? int.tryParse('${assets.first['id']}') : null;
    final price = TextEditingController(text: '135000');

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Buat langganan perawatan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nama paket'),
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: planType,
                  decoration: const InputDecoration(labelText: 'Frekuensi'),
                  items: const [
                    DropdownMenuItem(value: 'monthly', child: Text('Bulanan')),
                    DropdownMenuItem(value: 'quarterly', child: Text('Per 3 bulan')),
                    DropdownMenuItem(value: 'yearly', child: Text('Tahunan')),
                  ],
                  onChanged: (v) => setDialogState(() => planType = v ?? 'quarterly'),
                ),
                if (assets.isNotEmpty)
                  DropdownButtonFormField<int?>(
                    isExpanded: true,
                    initialValue: assetId,
                    decoration: const InputDecoration(labelText: 'Perangkat'),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('Semua perangkat')),
                      ...assets.map((a) => DropdownMenuItem<int?>(
                            value: int.tryParse('${a['id']}'),
                            child: Text(a['name']?.toString() ?? 'Aset'),
                          )),
                    ],
                    onChanged: (v) => setDialogState(() => assetId = v),
                  ),
                TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Estimasi biaya per kunjungan'),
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
                child: const Text('Aktifkan')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final days = planType == 'monthly'
          ? 30
          : planType == 'yearly'
              ? 365
              : 90;
      final nextDate = DateTime.now().add(Duration(days: days));
      final formattedDate =
          '${nextDate.year}-${nextDate.month.toString().padLeft(2, '0')}-${nextDate.day.toString().padLeft(2, '0')}';
      try {
        await provider.saveSubscription({
          'name': name.text.trim(),
          'plan_type': planType,
          if (assetId != null) 'asset_id': assetId,
          'price': double.tryParse(price.text) ?? 0,
          'next_service_at': formattedDate,
        });
        if (mounted) {
          _showSnack(context, 'Langganan perawatan diaktifkan.');
          await _load();
        }
      } catch (error) {
        if (mounted) _showSnack(context, error.toString(), error: true);
      }
    }
    name.dispose();
    price.dispose();
  }

  Future<void> _updateStatus(int id, String status) async {
    try {
      await context.read<SerfixProvider>().saveSubscription({
        'subscription_id': id,
        'status': status,
      });
      if (mounted) {
        _showSnack(context, 'Status langganan diperbarui.');
        await _load();
      }
    } catch (error) {
      if (mounted) _showSnack(context, error.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Langganan Perawatan'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createSubscription,
        icon: const Icon(Icons.autorenew),
        label: const Text('Buat langganan'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? SerfixEmptyState(
                  title: 'Belum ada langganan',
                  message: 'Jadwalkan perawatan rutin AC atau elektronik Anda.',
                  actionLabel: 'Buat langganan',
                  onAction: _createSubscription,
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.x4, AppSpacing.x4, AppSpacing.x4, 96),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.x2),
                    itemBuilder: (_, index) {
                      final item = _items[index];
                      final id = int.tryParse('${item['id']}') ?? 0;
                      final status = item['status']?.toString() ?? 'active';
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.event_repeat_outlined,
                              color: AppColors.primary),
                          title: Text(item['name']?.toString() ?? ''),
                          subtitle: Text(
                            'Paket: ${item['plan_type']} · ${_formatMoney(num.tryParse('${item['price']}') ?? 0)}'
                            '${item['asset_name'] != null ? '\nPerangkat: ${item['asset_name']}' : ''}'
                            '\nJadwal berikutnya: ${item['next_service_at'] ?? '-'} · Status: $status',
                          ),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (val) => _updateStatus(id, val),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'active', child: Text('Aktifkan')),
                              PopupMenuItem(value: 'paused', child: Text('Jeda')),
                              PopupMenuItem(value: 'cancelled', child: Text('Batalkan')),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

// ============================================================================
// 4. Kelola Voucher Promo (Admin / Manajer)
// ============================================================================

class AdminVouchersPage extends StatefulWidget {
  const AdminVouchersPage({super.key});

  @override
  State<AdminVouchersPage> createState() => _AdminVouchersPageState();
}

class _AdminVouchersPageState extends State<AdminVouchersPage> {
  List<Map<String, dynamic>> _vouchers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await context.read<SerfixProvider>().getVouchers();
      if (mounted) setState(() => _vouchers = list);
    } catch (error) {
      if (mounted) _showSnack(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createVoucher() async {
    // Diambil sebelum dialog agar context tidak dipakai setelah await.
    final serfix = context.read<SerfixProvider>();
    final code = TextEditingController();
    final name = TextEditingController();
    final value = TextEditingController(text: '25000');
    final minAmount = TextEditingController(text: '100000');
    final limit = TextEditingController(text: '50');
    String type = 'fixed';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Tambah / Ubah Voucher'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Kode (mis. HEMAT25)'),
                ),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nama promo'),
                ),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Tipe diskon'),
                  items: const [
                    DropdownMenuItem(value: 'fixed', child: Text('Nominal (Rp)')),
                    DropdownMenuItem(value: 'percent', child: Text('Persentase (%)')),
                  ],
                  onChanged: (v) => setDialogState(() => type = v ?? 'fixed'),
                ),
                TextField(
                  controller: value,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Nilai diskon'),
                ),
                TextField(
                  controller: minAmount,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Minimal transaksi'),
                ),
                TextField(
                  controller: limit,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Batas pemakaian (opsional)'),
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
    if (ok == true) {
      try {
        await serfix.saveVoucher({
          'code': code.text.trim(),
          'name': name.text.trim(),
          'discount_type': type,
          'discount_value': double.tryParse(value.text) ?? 0,
          'minimum_amount': double.tryParse(minAmount.text) ?? 0,
          'usage_limit': int.tryParse(limit.text),
        });
        if (mounted) {
          _showSnack(context, 'Voucher disimpan.');
          await _load();
        }
      } catch (error) {
        if (mounted) _showSnack(context, error.toString(), error: true);
      }
    }
    code.dispose();
    name.dispose();
    value.dispose();
    minAmount.dispose();
    limit.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Kelola Voucher Promo'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createVoucher,
        icon: const Icon(Icons.add),
        label: const Text('Buat voucher'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.x4, AppSpacing.x4, AppSpacing.x4, 96),
                itemCount: _vouchers.length,
                itemBuilder: (_, index) {
                  final v = _vouchers[index];
                  final isPercent = v['discount_type'] == 'percent';
                  final val = num.tryParse('${v['discount_value']}') ?? 0;
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.confirmation_number_outlined,
                          color: AppColors.primary),
                      title: Text('${v['code']} · ${v['name']}'),
                      subtitle: Text(
                        'Diskon ${isPercent ? '$val%' : _formatMoney(val)} · '
                        'Terpakai ${v['used_count']}/${v['usage_limit'] ?? '∞'}',
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
