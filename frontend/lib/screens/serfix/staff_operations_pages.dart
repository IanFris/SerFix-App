import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/serfix_components.dart';

String _fmtMoney(num amount) {
  final value = amount.round().toString();
  final grouped = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    if (i > 0 && (value.length - i) % 3 == 0) grouped.write('.');
    grouped.write(value[i]);
  }
  return 'Rp $grouped';
}

void _toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : null,
    ),
  );
}

// ============================================================================
// Manajemen Pembatalan & Refund (Admin / Manajer)
// ============================================================================

class AdminCancellationsRefundsPage extends StatefulWidget {
  const AdminCancellationsRefundsPage({super.key});

  @override
  State<AdminCancellationsRefundsPage> createState() =>
      _AdminCancellationsRefundsPageState();
}

class _AdminCancellationsRefundsPageState
    extends State<AdminCancellationsRefundsPage> {
  List<Map<String, dynamic>> _cancellations = [];
  List<Map<String, dynamic>> _refunds = [];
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
        provider.getCancellations(),
        provider.getRefunds(),
      ]);
      if (!mounted) return;
      setState(() {
        _cancellations = results[0];
        _refunds = results[1];
      });
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decideCancellation(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id']}') ?? 0;
    if (id < 1) return;
    String decision = 'approved';
    final refundCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Proses pembatalan #${item['service_request_id']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: decision,
                decoration: const InputDecoration(labelText: 'Keputusan'),
                items: const [
                  DropdownMenuItem(value: 'approved', child: Text('Setujui pembatalan')),
                  DropdownMenuItem(value: 'rejected', child: Text('Tolak pembatalan')),
                ],
                onChanged: (v) => setDialogState(() => decision = v ?? 'approved'),
              ),
              if (decision == 'approved')
                TextField(
                  controller: refundCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Nominal refund (0 jika belum bayar)'),
                ),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Catatan keputusan'),
              ),
            ],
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
    if (ok == true && mounted) {
      try {
        final provider = context.read<SerfixProvider>();
        await provider.decideCancellation(
          id,
          decision,
          double.tryParse(refundCtrl.text) ?? 0,
          notesCtrl.text.trim(),
        );
        await provider.refresh();
        if (mounted) {
          _toast(context, 'Keputusan pembatalan disimpan.');
          await _load();
        }
      } catch (error) {
        if (mounted) _toast(context, error.toString(), error: true);
      }
    }
    refundCtrl.dispose();
    notesCtrl.dispose();
  }

  Future<void> _processRefund(Map<String, dynamic> item) async {
    final id = int.tryParse('${item['id']}') ?? 0;
    if (id < 1) return;
    String status = 'processed';
    final refCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Proses refund ${_fmtMoney(num.tryParse('${item['amount']}') ?? 0)}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'processed', child: Text('Sudah ditransfer / selesai')),
                  DropdownMenuItem(value: 'rejected', child: Text('Tolak refund')),
                ],
                onChanged: (v) => setDialogState(() => status = v ?? 'processed'),
              ),
              TextField(
                controller: refCtrl,
                decoration: const InputDecoration(labelText: 'Nomor referensi transfer'),
              ),
            ],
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
    if (ok == true && mounted) {
      try {
        await context
            .read<SerfixProvider>()
            .processRefund(id, status, refCtrl.text.trim());
        if (mounted) {
          _toast(context, 'Status refund diperbarui.');
          await _load();
        }
      } catch (error) {
        if (mounted) _toast(context, error.toString(), error: true);
      }
    }
    refCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Pembatalan & Refund'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                children: [
                  Text('Permintaan Pembatalan',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  if (_cancellations.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.x4),
                        child: Text('Belum ada permintaan pembatalan.'),
                      ),
                    )
                  else
                    ..._cancellations.map((c) {
                      final pending = c['status'] == 'pending';
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.cancel_schedule_send_outlined,
                              color: AppColors.primary),
                          title: Text(
                              'Pesanan #${c['service_request_id']} · ${c['customer_name']}'),
                          subtitle: Text(
                              '${c['device_name']} · Alasan: ${c['reason']}\nStatus: ${c['status']}'),
                          isThreeLine: true,
                          trailing: pending
                              ? FilledButton.tonal(
                                  onPressed: () => _decideCancellation(c),
                                  child: const Text('Tinjau'),
                                )
                              : null,
                        ),
                      );
                    }),
                  const SizedBox(height: AppSpacing.x6),
                  Text('Antrean Refund',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  if (_refunds.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.x4),
                        child: Text('Belum ada data refund.'),
                      ),
                    )
                  else
                    ..._refunds.map((r) {
                      final pending = r['status'] == 'pending';
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.currency_exchange_outlined,
                              color: AppColors.primary),
                          title: Text(
                              '${_fmtMoney(num.tryParse('${r['amount']}') ?? 0)} · ${r['customer_name'] ?? 'Pelanggan'}'),
                          subtitle: Text(
                              'Pesanan #${r['service_request_id'] ?? '-'} · Status: ${r['status']}'
                              '${(r['reference']?.toString().isNotEmpty ?? false) ? ' · Ref: ${r['reference']}' : ''}'),
                          trailing: pending
                              ? FilledButton.tonal(
                                  onPressed: () => _processRefund(r),
                                  child: const Text('Proses'),
                                )
                              : null,
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}

// ============================================================================
// Operasional Teknisi: Absensi, Rute Hari Ini, & Shift
// ============================================================================

class TechnicianOperationsPage extends StatefulWidget {
  const TechnicianOperationsPage({super.key});

  @override
  State<TechnicianOperationsPage> createState() =>
      _TechnicianOperationsPageState();
}

class _TechnicianOperationsPageState extends State<TechnicianOperationsPage> {
  List<Map<String, dynamic>> _attendance = [];
  List<Map<String, dynamic>> _shifts = [];
  Map<String, dynamic>? _route;
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final provider = context.read<SerfixProvider>();
    final now = DateTime.now();
    final today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    try {
      final results = await Future.wait([
        provider.getAttendance(),
        provider.getShifts(),
        provider.getRoute(date: today),
      ]);
      if (!mounted) return;
      final myId = context.read<AuthProvider>().currentUser?.id;
      final allShifts = results[1] as List<Map<String, dynamic>>;
      setState(() {
        _attendance = results[0] as List<Map<String, dynamic>>;
        _shifts = myId == null
            ? allShifts
            : allShifts
                .where((s) => int.tryParse('${s['technician_id']}') == myId)
                .toList();
        _route = results[2] as Map<String, dynamic>?;
      });
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<Position?> _getPos() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 6),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _doAttendance({required bool checkin}) async {
    setState(() => _submitting = true);
    try {
      final pos = await _getPos();
      if (!mounted) return;
      final provider = context.read<SerfixProvider>();
      if (checkin) {
        await provider.attendanceCheckin(
            latitude: pos?.latitude, longitude: pos?.longitude);
      } else {
        await provider.attendanceCheckout(
            latitude: pos?.latitude, longitude: pos?.longitude);
      }
      if (mounted) {
        _toast(context,
            checkin ? 'Check-in berhasil dicatat.' : 'Check-out berhasil dicatat.');
        await _load();
      }
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  List<dynamic> _parseSequence(Object? raw) {
    if (raw is List) return raw;
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) return decoded;
      } catch (_) {}
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final openSession =
        _attendance.any((a) => a['checkout_at'] == null);
    final routeSteps = _parseSequence(_route?['sequence_json']);

    return Scaffold(
      appBar: const SerfixAppBar(title: 'Absensi, Shift & Rute'),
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
                          Text('Absensi Harian (GPS)',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          Text(openSession
                              ? 'Anda sedang aktif bekerja (belum check-out).'
                              : 'Silakan check-in saat memulai jam kerja.'),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: _submitting || openSession
                                    ? null
                                    : () => _doAttendance(checkin: true),
                                icon: const Icon(Icons.login),
                                label: const Text('Check-in'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: _submitting || !openSession
                                    ? null
                                    : () => _doAttendance(checkin: false),
                                icon: const Icon(Icons.logout),
                                label: const Text('Check-out'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  Text('Rute Kunjungan Hari Ini',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.x4),
                      child: routeSteps.isEmpty
                          ? const Text('Belum ada rute khusus yang ditetapkan admin hari ini.')
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (_route?['optimized_distance_km'] != null)
                                  Text(
                                      'Estimasi jarak: ${_route!['optimized_distance_km']} km'),
                                const SizedBox(height: 8),
                                for (var i = 0; i < routeSteps.length; i++)
                                  ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: CircleAvatar(
                                      radius: 13,
                                      child: Text('${i + 1}'),
                                    ),
                                    title: Text('${routeSteps[i]}'),
                                  ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  Text('Jadwal Shift Saya',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  if (_shifts.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.x4),
                        child: Text('Belum ada jadwal shift yang ditetapkan.'),
                      ),
                    )
                  else
                    ..._shifts.map((s) => Card(
                          child: ListTile(
                            leading: const Icon(Icons.schedule_outlined),
                            title: Text('${s['name']} · ${s['work_date']}'),
                            subtitle: Text(
                                '${s['starts_at']} - ${s['ends_at']} · Status: ${s['status']}'),
                          ),
                        )),
                  const SizedBox(height: AppSpacing.x4),
                  Text('Riwayat Absensi',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  ..._attendance.take(15).map((a) => Card(
                        child: ListTile(
                          dense: true,
                          leading: const Icon(Icons.fingerprint),
                          title: Text('Masuk: ${a['checkin_at'] ?? '-'}'),
                          subtitle:
                              Text('Pulang: ${a['checkout_at'] ?? 'Belum check-out'}'),
                        ),
                      )),
                ],
              ),
            ),
    );
  }
}

// ============================================================================
// Manajemen Shift, Absensi & Rute Teknisi (Admin / Manajer)
// ============================================================================

class AdminWorkforcePage extends StatefulWidget {
  const AdminWorkforcePage({super.key});

  @override
  State<AdminWorkforcePage> createState() => _AdminWorkforcePageState();
}

class _AdminWorkforcePageState extends State<AdminWorkforcePage> {
  List<Map<String, dynamic>> _attendance = [];
  List<Map<String, dynamic>> _shifts = [];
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
        provider.getAttendance(),
        provider.getShifts(),
      ]);
      if (!mounted) return;
      setState(() {
        _attendance = results[0];
        _shifts = results[1];
      });
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _assignShift() async {
    final provider = context.read<SerfixProvider>();
    final techs = provider.technicians;
    if (techs.isEmpty) {
      _toast(context, 'Belum ada data teknisi.', error: true);
      return;
    }
    int techId = techs.first.id;
    final nameCtrl = TextEditingController(text: 'Shift Pagi');
    final startCtrl = TextEditingController(text: '08:00:00');
    final endCtrl = TextEditingController(text: '17:00:00');
    final now = DateTime.now();
    final dateCtrl = TextEditingController(
        text:
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Tetapkan shift teknisi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: techId,
                  decoration: const InputDecoration(labelText: 'Teknisi'),
                  items: techs
                      .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => techId = v ?? techs.first.id),
                ),
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nama shift')),
                TextField(
                    controller: dateCtrl,
                    decoration: const InputDecoration(labelText: 'Tanggal (YYYY-MM-DD)')),
                TextField(
                    controller: startCtrl,
                    decoration: const InputDecoration(labelText: 'Mulai (HH:MM:SS)')),
                TextField(
                    controller: endCtrl,
                    decoration: const InputDecoration(labelText: 'Selesai (HH:MM:SS)')),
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
        await provider.saveShift(
          name: nameCtrl.text.trim(),
          startsAt: startCtrl.text.trim(),
          endsAt: endCtrl.text.trim(),
          days: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
          technicianId: techId,
          workDate: dateCtrl.text.trim(),
        );
        if (mounted) {
          _toast(context, 'Shift teknisi disimpan.');
          await _load();
        }
      } catch (error) {
        if (mounted) _toast(context, error.toString(), error: true);
      }
    }
    nameCtrl.dispose();
    startCtrl.dispose();
    endCtrl.dispose();
    dateCtrl.dispose();
  }

  Future<void> _setRoute() async {
    final provider = context.read<SerfixProvider>();
    final techs = provider.technicians;
    if (techs.isEmpty) return;
    int techId = techs.first.id;
    final now = DateTime.now();
    final dateCtrl = TextEditingController(
        text:
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}');
    final stopsCtrl = TextEditingController();
    final distCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Atur rute kunjungan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: techId,
                  decoration: const InputDecoration(labelText: 'Teknisi'),
                  items: techs
                      .map((t) => DropdownMenuItem(value: t.id, child: Text(t.name)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => techId = v ?? techs.first.id),
                ),
                TextField(
                    controller: dateCtrl,
                    decoration: const InputDecoration(labelText: 'Tanggal (YYYY-MM-DD)')),
                TextField(
                  controller: stopsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Urutan kunjungan (pisahkan baris)',
                    hintText: '#12 Jl. Melati 5\n#15 Jl. Mawar 10',
                  ),
                ),
                TextField(
                  controller: distCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Perkiraan jarak (km)'),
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
      final seq = stopsCtrl.text
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      try {
        await provider.saveRoute(
          technicianId: techId,
          routeDate: dateCtrl.text.trim(),
          sequence: seq,
          distanceKm: double.tryParse(distCtrl.text),
        );
        if (mounted) _toast(context, 'Rute teknisi disimpan.');
      } catch (error) {
        if (mounted) _toast(context, error.toString(), error: true);
      }
    }
    dateCtrl.dispose();
    stopsCtrl.dispose();
    distCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<SerfixProvider>().role == SerfixRole.admin;
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Tenaga Kerja & Absensi'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (isAdmin)
                        FilledButton.icon(
                          onPressed: _assignShift,
                          icon: const Icon(Icons.event_available_outlined),
                          label: const Text('Tetapkan shift'),
                        ),
                      FilledButton.tonalIcon(
                        onPressed: _setRoute,
                        icon: const Icon(Icons.alt_route_outlined),
                        label: const Text('Atur rute teknisi'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.x4),
                  Text('Jadwal Shift',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  if (_shifts.isEmpty)
                    const Text('Belum ada jadwal shift.')
                  else
                    ..._shifts.take(20).map((s) => Card(
                          child: ListTile(
                            dense: true,
                            leading: const Icon(Icons.schedule_outlined),
                            title: Text('${s['technician_name']} · ${s['name']}'),
                            subtitle: Text(
                                '${s['work_date']} · ${s['starts_at']}-${s['ends_at']}'),
                          ),
                        )),
                  const SizedBox(height: AppSpacing.x4),
                  Text('Riwayat Absensi Teknisi',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  if (_attendance.isEmpty)
                    const Text('Belum ada data absensi.')
                  else
                    ..._attendance.take(30).map((a) => Card(
                          child: ListTile(
                            dense: true,
                            leading: const Icon(Icons.fingerprint),
                            title: Text(a['name']?.toString() ?? ''),
                            subtitle: Text(
                                'Masuk: ${a['checkin_at'] ?? '-'} · Pulang: ${a['checkout_at'] ?? '-'}'),
                          ),
                        )),
                ],
              ),
            ),
    );
  }
}

// ============================================================================
// Audit Log, Laporan CSV & Backup Database (Admin / Manajer)
// ============================================================================

class AdminAuditReportsPage extends StatefulWidget {
  const AdminAuditReportsPage({super.key});

  @override
  State<AdminAuditReportsPage> createState() => _AdminAuditReportsPageState();
}

class _AdminAuditReportsPageState extends State<AdminAuditReportsPage> {
  List<Map<String, dynamic>> _logs = [];
  List<Map<String, dynamic>> _backups = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final provider = context.read<SerfixProvider>();
    final isAdmin = provider.role == SerfixRole.admin;
    try {
      final logs = await provider.getAuditLogs();
      final backups =
          isAdmin ? await provider.getBackups() : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _logs = logs;
        _backups = backups;
      });
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _busy = true);
    final now = DateTime.now();
    final from = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
    final to =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    try {
      final res = await context
          .read<SerfixProvider>()
          .exportReportsCsv(from: from, to: to);
      final base64Str = res['content_base64']?.toString() ?? '';
      final filename = res['filename']?.toString() ?? 'serfix-report.csv';
      if (base64Str.isEmpty) {
        if (mounted) _toast(context, 'Data laporan kosong.');
        return;
      }
      final bytes = base64Decode(base64Str);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$filename');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'Laporan SerFix $from - $to',
        ),
      );
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runBackup() async {
    setState(() => _busy = true);
    try {
      final res = await context.read<SerfixProvider>().triggerBackup();
      if (mounted) {
        _toast(context, 'Backup dibuat: ${res['file'] ?? 'berhasil'}');
        await _load();
      }
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<SerfixProvider>().role == SerfixRole.admin;
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Laporan, Audit & Backup'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.x4),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : _exportCsv,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Export laporan CSV bulan ini'),
                      ),
                      if (isAdmin)
                        FilledButton.tonalIcon(
                          onPressed: _busy ? null : _runBackup,
                          icon: const Icon(Icons.backup_outlined),
                          label: const Text('Backup database'),
                        ),
                    ],
                  ),
                  if (isAdmin) ...[
                    const SizedBox(height: AppSpacing.x4),
                    Text('Riwayat Backup',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.x2),
                    if (_backups.isEmpty)
                      const Text('Belum ada riwayat backup.')
                    else
                      ..._backups.take(10).map((b) => Card(
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.storage_outlined),
                              title: Text(b['file_path']?.toString() ?? 'Backup'),
                              subtitle: Text(
                                  'Status: ${b['status']} · ${b['created_at']}'),
                            ),
                          )),
                  ],
                  const SizedBox(height: AppSpacing.x4),
                  Text('Audit Log',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.x2),
                  if (_logs.isEmpty)
                    const Text('Belum ada catatan audit.')
                  else
                    ..._logs.take(50).map((log) => Card(
                          child: ListTile(
                            dense: true,
                            leading: const Icon(Icons.security_outlined),
                            title: Text('${log['action']} · ${log['entity_type']}'),
                            subtitle: Text(
                                'Oleh: ${log['actor_name'] ?? 'Sistem'} · ${log['created_at']}'),
                          ),
                        )),
                ],
              ),
            ),
    );
  }
}

// ============================================================================
// Manajemen Katalog Layanan (Admin)
// ============================================================================

class AdminCatalogPage extends StatefulWidget {
  const AdminCatalogPage({super.key});

  @override
  State<AdminCatalogPage> createState() => _AdminCatalogPageState();
}

class _AdminCatalogPageState extends State<AdminCatalogPage> {
  List<ServiceCategory> _categories = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await context.read<SerfixProvider>().getAdminCatalog();
      if (mounted) setState(() => _categories = list);
    } catch (error) {
      if (mounted) _toast(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editCategory([ServiceCategory? item]) async {
    // Diambil sebelum dialog agar context tidak dipakai setelah await.
    final serfix = context.read<SerfixProvider>();
    final name = TextEditingController(text: item?.name ?? '');
    final desc = TextEditingController(text: item?.description ?? '');
    final fee =
        TextEditingController(text: item?.baseFee.toStringAsFixed(0) ?? '150000');
    final duration = TextEditingController(
        text: item?.durationMinutes.toString() ?? '120');
    final warranty = TextEditingController(
        text: item?.warrantyMonths.toString() ?? '1');
    bool isActive = item?.isActive ?? true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(item == null ? 'Tambah layanan' : 'Ubah layanan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nama layanan')),
                TextField(
                    controller: desc,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Deskripsi')),
                TextField(
                    controller: fee,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Biaya dasar (Rp)')),
                TextField(
                    controller: duration,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Durasi default (menit)')),
                TextField(
                    controller: warranty,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Masa garansi (bulan)')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isActive,
                  title: const Text('Aktif di katalog'),
                  onChanged: (v) => setDialogState(() => isActive = v),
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
        await serfix.saveServiceCategory(
              id: item?.id,
              name: name.text.trim(),
              description: desc.text.trim(),
              baseFee: double.tryParse(fee.text) ?? 0,
              durationMinutes: int.tryParse(duration.text) ?? 120,
              warrantyMonths: int.tryParse(warranty.text) ?? 0,
              isActive: isActive,
            );
        if (mounted) {
          _toast(context, 'Katalog layanan diperbarui.');
          await _load();
        }
      } catch (error) {
        if (mounted) _toast(context, error.toString(), error: true);
      }
    }
    name.dispose();
    desc.dispose();
    fee.dispose();
    duration.dispose();
    warranty.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Kelola Katalog Layanan'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editCategory(),
        icon: const Icon(Icons.add),
        label: const Text('Tambah layanan'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                    AppSpacing.x4, AppSpacing.x4, AppSpacing.x4, 96),
                itemCount: _categories.length,
                itemBuilder: (_, index) {
                  final cat = _categories[index];
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        cat.isActive
                            ? Icons.handyman_outlined
                            : Icons.visibility_off_outlined,
                        color: cat.isActive ? AppColors.primary : Colors.grey,
                      ),
                      title: Text(cat.name),
                      subtitle: Text(
                        '${_fmtMoney(cat.baseFee)} · ${cat.durationMinutes} mnt · Garansi ${cat.warrantyMonths} bln'
                        '${cat.isActive ? '' : ' · Nonaktif'}',
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => _editCategory(cat),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
