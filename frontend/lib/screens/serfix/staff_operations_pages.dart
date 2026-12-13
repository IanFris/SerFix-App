import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_spacing.dart';
import '../../models/json_utils.dart';
import '../../providers/auth_provider.dart';
import '../../providers/serfix_provider.dart';
import '../../widgets/serfix_components.dart';
import 'requests/booking/booking_schedule.dart';
import 'serfix_helpers.dart';
import 'status_labels.dart';
import 'widgets/form_dialog.dart';
import 'widgets/page_data.dart';
import 'widgets/serfix_common.dart';

/// Judul bagian dan isinya. [empty] tampil bila belum ada isinya.
class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.empty,
    required this.children,
  });

  final String title;
  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionHeading(title: title),
      const SizedBox(height: AppSpacing.x2),
      if (children.isEmpty)
        Text(empty, style: Theme.of(context).textTheme.bodyMedium)
      else
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.x2),
          children[i],
        ],
    ],
  );
}

/// "08.00–17.00" dari jam kiriman server ("08:00:00").
String _hours(String start, String end) =>
    '${formatSlotTime(parseAreaTime(start, bookingDefaultOpening))}–'
    '${formatSlotTime(parseAreaTime(end, bookingDefaultClosing))}';

/// "Masuk Hari ini, 08.00 · pulang Hari ini, 17.05", atau "belum pulang".
String _attendanceTimes(AttendanceRecord item) {
  final checkin = item.checkinAt;
  final checkout = item.checkoutAt;
  return joinFacts([
    if (checkin != null) 'Masuk ${formatDateTime(checkin)}',
    checkout == null ? 'belum pulang' : 'pulang ${formatDateTime(checkout)}',
  ]);
}

// ============================================================================
// Pembatalan dan pengembalian dana (admin dan manajer)
// ============================================================================

typedef _CancellationData = ({
  List<CancellationRequest> cancellations,
  List<Refund> refunds,
});

class AdminCancellationsRefundsPage extends StatefulWidget {
  const AdminCancellationsRefundsPage({super.key});

  @override
  State<AdminCancellationsRefundsPage> createState() =>
      _AdminCancellationsRefundsPageState();
}

class _AdminCancellationsRefundsPageState
    extends State<AdminCancellationsRefundsPage>
    with PageData<_CancellationData, AdminCancellationsRefundsPage> {
  @override
  Future<_CancellationData> fetch() async {
    final provider = context.read<SerfixProvider>();
    final results = await Future.wait([
      provider.getCancellations(),
      provider.getRefunds(),
    ]);
    return (
      cancellations: results[0] as List<CancellationRequest>,
      refunds: results[1] as List<Refund>,
    );
  }

  Future<void> _answer(CancellationRequest item) async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_CancellationForm>(
      context: context,
      builder: (_) => _CancellationDialog(item: item),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () async {
        await provider.decideCancellation(
          item.id,
          form.approved ? 'approved' : 'rejected',
          form.refund.toDouble(),
          form.message,
        );
        await provider.refresh();
      },
      success: form.approved
          ? 'Pesanan #${item.requestId} dibatalkan. Pelanggan sudah dikabari.'
          : 'Permintaan batal ditolak. Pelanggan sudah dikabari.',
    );
    if (mounted) await reload();
  }

  Future<void> _settleRefund(Refund item) async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_RefundForm>(
      context: context,
      builder: (_) => _RefundDialog(amount: item.amount),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.processRefund(
        item.id,
        form.sent ? 'processed' : 'rejected',
        form.reference,
      ),
      success: form.sent
          ? 'Pengembalian ${formatRupiah(item.amount)} ditandai sudah dikirim.'
          : 'Pengembalian ${formatRupiah(item.amount)} ditolak.',
    );
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SerfixAppBar(title: 'Pembatalan pesanan'),
    body: pageBody(
      failedTitle: 'Permintaan batal belum bisa dimuat',
      builder: (data) => ListView(
        padding: const EdgeInsets.all(AppSpacing.x4),
        children: [
          _Section(
            title: 'Permintaan batal',
            empty: 'Belum ada pelanggan yang minta batal.',
            children: [
              for (final item in data.cancellations) _cancellationTile(item),
            ],
          ),
          const SizedBox(height: AppSpacing.x6),
          _Section(
            title: 'Pengembalian dana',
            empty: 'Belum ada dana yang perlu dikembalikan.',
            children: [for (final item in data.refunds) _refundTile(item)],
          ),
        ],
      ),
    ),
  );

  Widget _cancellationTile(CancellationRequest item) => Card(
    child: ListTile(
      title: Text(joinFacts([item.customerName, item.deviceName])),
      subtitle: Text(
        [
          'Alasan: ${item.reason}',
          joinFacts([
            'Pesanan #${item.requestId}',
            decisionStatusLabel(item.status),
            if (item.refundAmount > 0)
              'dana kembali ${formatRupiah(item.refundAmount)}',
          ]),
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: item.isPending
          ? FilledButton.tonal(
              onPressed: () => _answer(item),
              child: const Text('Jawab'),
            )
          : null,
    ),
  );

  Widget _refundTile(Refund item) => Card(
    child: ListTile(
      title: Text(joinFacts([formatRupiah(item.amount), item.customerName])),
      subtitle: Text(
        joinFacts([
          if (item.requestId != null) 'Pesanan #${item.requestId}',
          refundStatusLabel(item.status),
          if (item.reference.isNotEmpty) 'referensi ${item.reference}',
        ]),
      ),
      trailing: item.isPending
          ? FilledButton.tonal(
              onPressed: () => _settleRefund(item),
              child: const Text('Proses'),
            )
          : null,
    ),
  );
}

typedef _CancellationForm = ({bool approved, int refund, String message});

class _CancellationDialog extends StatefulWidget {
  const _CancellationDialog({required this.item});

  final CancellationRequest item;

  @override
  State<_CancellationDialog> createState() => _CancellationDialogState();
}

class _CancellationDialogState extends State<_CancellationDialog> {
  final _refund = TextEditingController(text: '0');
  final _message = TextEditingController();
  bool _approved = true;

  @override
  void dispose() {
    _refund.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Batalkan pesanan #${widget.item.requestId}?',
    submitLabel: _approved ? 'Batalkan pesanan' : 'Tolak permintaan',
    onSubmit: () => Navigator.pop<_CancellationForm>(context, (
      approved: _approved,
      refund: _approved ? FormNumberField.valueOf(_refund)! : 0,
      message: _message.text.trim(),
    )),
    children: [
      Text('Alasan ${widget.item.customerName}: ${widget.item.reason}'),
      Wrap(
        spacing: AppSpacing.x2,
        children: [
          ChoiceChip(
            label: const Text('Setujui'),
            selected: _approved,
            onSelected: (_) => setState(() => _approved = true),
          ),
          ChoiceChip(
            label: const Text('Tolak'),
            selected: !_approved,
            onSelected: (_) => setState(() => _approved = false),
          ),
        ],
      ),
      Text(
        _approved
            ? 'Pesanan langsung dibatalkan dan teknisinya dikabari. '
                  'Sparepart yang sudah dicatat kembali ke stok.'
            : 'Pesanan tetap berjalan sesuai jadwal.',
      ),
      if (_approved) ...[
        FormNumberField(
          controller: _refund,
          label: 'Dana yang dikembalikan',
          prefix: 'Rp ',
          helper: 'Isi 0 kalau pelanggan belum membayar.',
        ),
        FormTextField(
          controller: _message,
          label: 'Pesan untuk pelanggan',
          optional: true,
          maxLength: 500,
          maxLines: 3,
        ),
      ] else
        FormTextField(
          controller: _message,
          label: 'Alasan ditolak',
          helper: 'Alasan ini dikirim ke pelanggan.',
          maxLength: 500,
          maxLines: 3,
        ),
    ],
  );
}

typedef _RefundForm = ({bool sent, String reference});

class _RefundDialog extends StatefulWidget {
  const _RefundDialog({required this.amount});

  final double amount;

  @override
  State<_RefundDialog> createState() => _RefundDialogState();
}

class _RefundDialogState extends State<_RefundDialog> {
  final _reference = TextEditingController();
  bool _sent = true;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Kembalikan ${formatRupiah(widget.amount)}',
    submitLabel: _sent ? 'Tandai sudah dikirim' : 'Tolak pengembalian',
    onSubmit: () => Navigator.pop<_RefundForm>(context, (
      sent: _sent,
      reference: _sent ? _reference.text.trim() : '',
    )),
    children: [
      Wrap(
        spacing: AppSpacing.x2,
        children: [
          ChoiceChip(
            label: const Text('Sudah dikirim'),
            selected: _sent,
            onSelected: (_) => setState(() => _sent = true),
          ),
          ChoiceChip(
            label: const Text('Tolak'),
            selected: !_sent,
            onSelected: (_) => setState(() => _sent = false),
          ),
        ],
      ),
      Text(
        _sent
            ? 'SerFix tidak mengirim uang. Transfer dulu ke pelanggan, baru '
                  'tandai di sini.'
            : 'Dananya tidak dikembalikan, dan pelanggan dikabari.',
      ),
      if (_sent)
        FormTextField(
          controller: _reference,
          label: 'Nomor referensi transfer',
          optional: true,
          maxLength: 160,
        ),
    ],
  );
}

// ============================================================================
// Absen, shift, dan rute (teknisi)
// ============================================================================

typedef _TechnicianDay = ({
  List<AttendanceRecord> attendance,
  List<ShiftAssignment> shifts,
  TechnicianRoute? route,
});

class TechnicianOperationsPage extends StatefulWidget {
  const TechnicianOperationsPage({super.key});

  @override
  State<TechnicianOperationsPage> createState() =>
      _TechnicianOperationsPageState();
}

class _TechnicianOperationsPageState extends State<TechnicianOperationsPage>
    with PageData<_TechnicianDay, TechnicianOperationsPage> {
  bool _submitting = false;

  @override
  Future<_TechnicianDay> fetch() async {
    final provider = context.read<SerfixProvider>();
    final myId = context.read<AuthProvider>().currentUser?.id;
    final results = await Future.wait<Object?>([
      provider.getAttendance(),
      provider.getShifts(),
      provider.getRoute(date: toServerDate(DateTime.now())),
    ]);
    return (
      attendance: results[0]! as List<AttendanceRecord>,
      shifts: [
        for (final shift in results[1]! as List<ShiftAssignment>)
          if (shift.technicianId == myId) shift,
      ],
      route: results[2] as TechnicianRoute?,
    );
  }

  /// null bila GPS mati atau tidak diizinkan; absennya tetap tercatat.
  Future<Position?> _position() async {
    try {
      if (await Geolocator.checkPermission() == LocationPermission.denied) {
        await Geolocator.requestPermission();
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

  Future<void> _record({required bool checkin}) async {
    final provider = context.read<SerfixProvider>();
    setState(() => _submitting = true);
    final position = await _position();
    if (!mounted) return;
    await runWithFeedback(
      context,
      () => checkin
          ? provider.attendanceCheckin(
              latitude: position?.latitude,
              longitude: position?.longitude,
            )
          : provider.attendanceCheckout(
              latitude: position?.latitude,
              longitude: position?.longitude,
            ),
      success: checkin
          ? 'Absen masuk tercatat. Selamat bekerja.'
          : 'Absen pulang tercatat. Terima kasih untuk hari ini.',
    );
    if (!mounted) return;
    await reload();
    if (mounted) setState(() => _submitting = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SerfixAppBar(title: 'Absen, shift, dan rute'),
    body: pageBody(
      failedTitle: 'Data kerja Anda belum bisa dimuat',
      builder: (data) => ListView(
        padding: const EdgeInsets.all(AppSpacing.x4),
        children: [
          _attendanceCard(data.attendance),
          const SizedBox(height: AppSpacing.x6),
          _routeSection(data.route),
          const SizedBox(height: AppSpacing.x6),
          _Section(
            title: 'Shift Anda',
            empty: 'Belum ada shift untuk Anda. Admin yang mengaturnya.',
            children: [
              for (final shift in data.shifts)
                InfoTile(
                  icon: Icons.schedule_outlined,
                  title: joinFacts([
                    if (shift.workDate != null) formatDate(shift.workDate!),
                    _hours(shift.startsAt, shift.endsAt),
                  ]),
                  subtitle: joinFacts([
                    shift.shiftName,
                    shiftStatusLabel(shift.status),
                  ]),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.x6),
          _Section(
            title: 'Riwayat absen',
            empty: 'Belum ada absen yang tercatat.',
            children: [
              for (final item in data.attendance.take(15))
                Text(
                  _attendanceTimes(item),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _attendanceCard(List<AttendanceRecord> attendance) {
    final theme = Theme.of(context);
    final open = attendance.where((item) => item.isOpen).toList();
    final since = open.isEmpty ? null : open.first.checkinAt;
    final working = open.isNotEmpty;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeading(
              title: working ? 'Anda sedang bekerja' : 'Belum absen masuk',
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(
              working
                  ? '${since == null ? '' : 'Masuk ${formatDateTime(since)}. '}'
                        'Jangan lupa absen pulang setelah selesai.'
                  : 'Lokasi Anda ikut dicatat kalau GPS menyala.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.x3),
            FilledButton(
              onPressed: _submitting ? null : () => _record(checkin: !working),
              child: Text(
                _submitting
                    ? 'Mencatat...'
                    : working
                    ? 'Absen pulang'
                    : 'Absen masuk',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _routeSection(TechnicianRoute? route) {
    final theme = Theme.of(context);
    final stops = route?.stops ?? const <String>[];
    final distance = route?.optimizedDistanceKm;
    return _Section(
      title: 'Rute kunjungan hari ini',
      empty:
          'Admin belum mengatur urutan kunjungan hari ini. Tugas Anda tetap '
          'ada di tab Pesanan.',
      children: [
        if (stops.isNotEmpty) ...[
          if (distance != null)
            Text(
              'Perkiraan jarak ${_kilometers(distance)} km',
              style: theme.textTheme.bodyMedium,
            ),
          Card(
            child: Column(
              children: [
                for (final (index, stop) in stops.indexed)
                  ListTile(
                    dense: true,
                    leading: Text(
                      '${index + 1}',
                      style: theme.textTheme.titleSmall,
                    ),
                    title: Text(stop),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  static String _kilometers(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString().replaceAll('.', ',');
}

// ============================================================================
// Absen, shift, dan rute teknisi (admin dan manajer)
// ============================================================================

typedef _Workforce = ({
  List<AttendanceRecord> attendance,
  List<ShiftAssignment> shifts,
});

class AdminWorkforcePage extends StatefulWidget {
  const AdminWorkforcePage({super.key});

  @override
  State<AdminWorkforcePage> createState() => _AdminWorkforcePageState();
}

class _AdminWorkforcePageState extends State<AdminWorkforcePage>
    with PageData<_Workforce, AdminWorkforcePage> {
  @override
  Future<_Workforce> fetch() async {
    final provider = context.read<SerfixProvider>();
    final results = await Future.wait([
      provider.getAttendance(),
      provider.getShifts(),
    ]);
    return (
      attendance: results[0] as List<AttendanceRecord>,
      shifts: results[1] as List<ShiftAssignment>,
    );
  }

  /// Daftar teknisi untuk dialog; null bila belum ada seorang pun.
  List<SerfixTechnician>? _technicians() {
    final technicians = context.read<SerfixProvider>().technicians;
    if (technicians.isNotEmpty) return technicians;
    showSerfixMessage(
      context,
      'Belum ada akun teknisi. Admin bisa membuatnya di tab Akun.',
      error: true,
    );
    return null;
  }

  Future<void> _assignShift() async {
    final provider = context.read<SerfixProvider>();
    final technicians = _technicians();
    if (technicians == null) return;
    final form = await showDialog<_ShiftForm>(
      context: context,
      builder: (_) => _ShiftDialog(technicians: technicians),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.saveShift(
        name: form.name,
        startsAt: bookingSlotKey(form.start),
        endsAt: bookingSlotKey(form.end),
        days: const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
        technicianId: form.technician.id,
        workDate: toServerDate(form.date),
      ),
      success:
          'Shift ${form.technician.name} untuk ${formatDate(form.date)} '
          'tersimpan.',
    );
    if (mounted) await reload();
  }

  Future<void> _setRoute() async {
    final provider = context.read<SerfixProvider>();
    final technicians = _technicians();
    if (technicians == null) return;
    final form = await showDialog<_RouteForm>(
      context: context,
      builder: (_) => _RouteDialog(technicians: technicians),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.saveRoute(
        technicianId: form.technician.id,
        routeDate: toServerDate(form.date),
        sequence: form.stops,
        distanceKm: form.distanceKm,
      ),
      success:
          'Rute ${form.technician.name} untuk ${formatDate(form.date)} '
          'tersimpan.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<SerfixProvider>().role == SerfixRole.admin;
    return Scaffold(
      appBar: const SerfixAppBar(title: 'Absen, shift, dan rute teknisi'),
      body: pageBody(
        failedTitle: 'Data teknisi belum bisa dimuat',
        builder: (data) => ListView(
          padding: const EdgeInsets.all(AppSpacing.x4),
          children: [
            Wrap(
              spacing: AppSpacing.x2,
              runSpacing: AppSpacing.x2,
              children: [
                if (isAdmin)
                  FilledButton(
                    onPressed: _assignShift,
                    child: const Text('Atur shift'),
                  ),
                FilledButton.tonal(
                  onPressed: _setRoute,
                  child: const Text('Atur rute'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.x6),
            _Section(
              title: 'Jadwal shift',
              empty: isAdmin
                  ? 'Belum ada shift. Tekan "Atur shift" untuk menjadwalkan '
                        'teknisi.'
                  : 'Belum ada shift. Admin yang mengaturnya.',
              children: [
                for (final shift in data.shifts.take(20))
                  InfoTile(
                    icon: Icons.schedule_outlined,
                    title: shift.technicianName,
                    subtitle: joinFacts([
                      if (shift.workDate != null) formatDate(shift.workDate!),
                      _hours(shift.startsAt, shift.endsAt),
                      shift.shiftName,
                      if (shift.status != 'scheduled')
                        shiftStatusLabel(shift.status),
                    ]),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.x6),
            _Section(
              title: 'Absen teknisi',
              empty: 'Belum ada teknisi yang absen.',
              children: [
                for (final item in data.attendance.take(30))
                  InfoTile(
                    icon: item.isOpen
                        ? Icons.work_outline
                        : Icons.check_circle_outline,
                    title: item.technicianName,
                    subtitle: _attendanceTimes(item),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Pilihan teknisi di dialog shift dan rute.
class _TechnicianField extends StatelessWidget {
  const _TechnicianField({required this.technicians, required this.onChanged});

  final List<SerfixTechnician> technicians;
  final ValueChanged<SerfixTechnician?> onChanged;

  @override
  Widget build(BuildContext context) =>
      DropdownButtonFormField<SerfixTechnician>(
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: const InputDecoration(labelText: 'Teknisi'),
        items: [
          for (final technician in technicians)
            DropdownMenuItem(value: technician, child: Text(technician.name)),
        ],
        validator: (value) => value == null ? 'Teknisi belum dipilih' : null,
        onChanged: onChanged,
      );
}

/// Tanggal kerja di dialog shift dan rute, mulai hari ini.
class _WorkDateField extends StatelessWidget {
  const _WorkDateField({
    required this.date,
    required this.helper,
    required this.onChanged,
  });

  final DateTime date;
  final String helper;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => FormPickerField(
    label: 'Tanggal',
    text: formatDate(date),
    helper: helper,
    onTap: () async {
      final today = DateUtils.dateOnly(DateTime.now());
      final picked = await showDatePicker(
        context: context,
        initialDate: date,
        firstDate: today,
        lastDate: today.add(const Duration(days: 365)),
      );
      if (picked != null) onChanged(picked);
    },
  );
}

typedef _ShiftForm = ({
  SerfixTechnician technician,
  DateTime date,
  String name,
  TimeOfDay start,
  TimeOfDay end,
});

class _ShiftDialog extends StatefulWidget {
  const _ShiftDialog({required this.technicians});

  final List<SerfixTechnician> technicians;

  @override
  State<_ShiftDialog> createState() => _ShiftDialogState();
}

class _ShiftDialogState extends State<_ShiftDialog> {
  final _name = TextEditingController(text: 'Shift pagi');
  SerfixTechnician? _technician;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  TimeOfDay _start = bookingDefaultOpening;
  TimeOfDay _end = bookingDefaultClosing;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
      helpText: start ? 'Jam mulai' : 'Jam selesai',
    );
    if (picked == null || !mounted) return;
    setState(() => start ? _start = picked : _end = picked);
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Atur shift',
    submitLabel: 'Simpan',
    onSubmit: () => Navigator.pop<_ShiftForm>(context, (
      technician: _technician!,
      date: _date,
      name: _name.text.trim(),
      start: _start,
      end: _end,
    )),
    children: [
      _TechnicianField(
        technicians: widget.technicians,
        onChanged: (value) => _technician = value,
      ),
      _WorkDateField(
        date: _date,
        helper:
            'Satu teknisi satu shift per hari. Shift lamanya di '
            'tanggal ini diganti.',
        onChanged: (date) => setState(() => _date = date),
      ),
      Row(
        children: [
          Expanded(
            child: FormPickerField(
              label: 'Mulai',
              text: formatSlotTime(_start),
              icon: Icons.schedule_outlined,
              onTap: () => _pickTime(start: true),
            ),
          ),
          const SizedBox(width: AppSpacing.x2),
          Expanded(
            child: FormPickerField(
              label: 'Selesai',
              text: formatSlotTime(_end),
              icon: Icons.schedule_outlined,
              onTap: () => _pickTime(start: false),
            ),
          ),
        ],
      ),
      FormTextField(
        controller: _name,
        label: 'Nama shift',
        hint: 'Contoh: Shift pagi',
        maxLength: 80,
      ),
    ],
  );
}

typedef _RouteForm = ({
  SerfixTechnician technician,
  DateTime date,
  List<String> stops,
  double? distanceKm,
});

class _RouteDialog extends StatefulWidget {
  const _RouteDialog({required this.technicians});

  final List<SerfixTechnician> technicians;

  @override
  State<_RouteDialog> createState() => _RouteDialogState();
}

class _RouteDialogState extends State<_RouteDialog> {
  final _stops = TextEditingController();
  final _distance = TextEditingController();
  SerfixTechnician? _technician;
  DateTime _date = DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    _stops.dispose();
    _distance.dispose();
    super.dispose();
  }

  /// Jarak boleh ditulis "12,5" maupun "12.5".
  static double? _parseKilometers(String value) =>
      double.tryParse(value.trim().replaceAll(',', '.'));

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Atur rute',
    submitLabel: 'Simpan',
    onSubmit: () => Navigator.pop<_RouteForm>(context, (
      technician: _technician!,
      date: _date,
      stops: [
        for (final line in _stops.text.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ],
      distanceKm: _parseKilometers(_distance.text),
    )),
    children: [
      _TechnicianField(
        technicians: widget.technicians,
        onChanged: (value) => _technician = value,
      ),
      _WorkDateField(
        date: _date,
        helper: 'Rute lamanya di tanggal ini diganti.',
        onChanged: (date) => setState(() => _date = date),
      ),
      FormTextField(
        controller: _stops,
        label: 'Urutan kunjungan',
        hint: '#12 Jl. Melati 5',
        helper: 'Satu baris satu tempat, mulai dari yang pertama.',
        maxLength: 2000,
        maxLines: 6,
        keyboardType: TextInputType.multiline,
      ),
      FormTextField(
        controller: _distance,
        label: 'Perkiraan jarak',
        suffix: 'km',
        optional: true,
        maxLength: 8,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) => _parseKilometers(value) == null
            ? 'Tulis angka saja, misalnya 12,5'
            : null,
      ),
    ],
  );
}

// ============================================================================
// Laporan pesanan dan cadangan (admin dan manajer)
// ============================================================================

typedef _Reports = ({List<AuditLogEntry> logs, List<BackupJob> backups});

class AdminAuditReportsPage extends StatefulWidget {
  const AdminAuditReportsPage({super.key});

  @override
  State<AdminAuditReportsPage> createState() => _AdminAuditReportsPageState();
}

class _AdminAuditReportsPageState extends State<AdminAuditReportsPage>
    with PageData<_Reports, AdminAuditReportsPage> {
  bool _busy = false;

  /// Dari tanggal 1 sampai hari ini.
  DateTimeRange get _period {
    final today = DateUtils.dateOnly(DateTime.now());
    return DateTimeRange(start: DateTime(today.year, today.month), end: today);
  }

  @override
  Future<_Reports> fetch() async {
    final provider = context.read<SerfixProvider>();
    final isAdmin = provider.role == SerfixRole.admin;
    return (
      logs: await provider.getAuditLogs(),
      backups: isAdmin ? await provider.getBackups() : const <BackupJob>[],
    );
  }

  Future<void> _downloadReport() async {
    final provider = context.read<SerfixProvider>();
    final period = _period;
    setState(() => _busy = true);
    try {
      final result = await provider.exportReportsCsv(
        from: toServerDate(period.start),
        to: toServerDate(period.end),
      );
      final bytes = base64Decode(jsonString(result['content_base64']));
      // Baris pertama hanya judul kolom.
      final rows = const LineSplitter()
          .convert(utf8.decode(bytes))
          .where((line) => line.isNotEmpty)
          .length;
      if (rows < 2) {
        if (!mounted) return;
        showSerfixMessage(
          context,
          'Belum ada pesanan dengan jadwal ${formatDateRange(period)}.',
        );
        return;
      }
      final folder = await getTemporaryDirectory();
      final file = File(
        '${folder.path}/${jsonString(result['filename'], 'laporan-serfix.csv')}',
      );
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'Laporan SerFix ${formatDateRange(period)}',
        ),
      );
    } catch (error) {
      if (mounted) showSerfixError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backUp() async {
    final provider = context.read<SerfixProvider>();
    setState(() => _busy = true);
    await runWithFeedback(
      context,
      provider.triggerBackup,
      success: 'Cadangan susunan tabel tersimpan di server.',
    );
    if (!mounted) return;
    await reload();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<SerfixProvider>().role == SerfixRole.admin;
    return Scaffold(
      appBar: SerfixAppBar(
        title: isAdmin ? 'Laporan dan cadangan' : 'Laporan pesanan',
      ),
      body: pageBody(
        failedTitle: 'Halaman ini belum bisa dimuat',
        builder: (data) => ListView(
          padding: const EdgeInsets.all(AppSpacing.x4),
          children: [
            _actionCard(
              title: 'Pesanan ${formatDateRange(_period)}',
              message:
                  'Semua pesanan dengan jadwal di tanggal itu: layanan, '
                  'pelanggan, teknisi, status, dan biayanya.',
              action: 'Unduh CSV',
              onPressed: _downloadReport,
            ),
            if (isAdmin) ...[
              const SizedBox(height: AppSpacing.x4),
              _actionCard(
                title: 'Cadangan susunan tabel',
                message:
                    'Hanya susunan tabel database, tanpa data pelanggan '
                    'dan pesanan. Filenya disimpan di server, di folder '
                    'backups.',
                action: 'Buat cadangan',
                onPressed: _backUp,
              ),
              const SizedBox(height: AppSpacing.x6),
              _Section(
                title: 'Cadangan yang pernah dibuat',
                empty: 'Belum ada.',
                children: [
                  for (final item in data.backups.take(10))
                    InfoTile(
                      icon: Icons.storage_outlined,
                      title: item.createdAt == null
                          ? 'Cadangan'
                          : formatDateTime(item.createdAt!),
                      subtitle: [
                        backupStatusLabel(item.status),
                        if (item.filePath.isNotEmpty)
                          item.filePath.split('/').last,
                      ].join('\n'),
                    ),
                ],
              ),
            ],
            // Server belum mengisi catatan ini; bagiannya baru tampil setelah
            // ada isinya.
            if (data.logs.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.x6),
              _Section(
                title: 'Catatan aktivitas',
                empty: '',
                children: [
                  for (final log in data.logs.take(50))
                    InfoTile(
                      icon: Icons.history,
                      title: joinFacts([log.action, log.entityType]),
                      subtitle: joinFacts([
                        log.actorName ?? 'Sistem',
                        if (log.createdAt != null)
                          formatDateTime(log.createdAt!),
                      ]),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionCard({
    required String title,
    required String message,
    required String action,
    required VoidCallback onPressed,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeading(title: title),
          const SizedBox(height: AppSpacing.x1),
          Text(message, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: AppSpacing.x3),
          FilledButton.tonal(
            onPressed: _busy ? null : onPressed,
            child: Text(action),
          ),
        ],
      ),
    ),
  );
}

// ============================================================================
// Daftar layanan (admin)
// ============================================================================

class AdminCatalogPage extends StatefulWidget {
  const AdminCatalogPage({super.key});

  @override
  State<AdminCatalogPage> createState() => _AdminCatalogPageState();
}

class _AdminCatalogPageState extends State<AdminCatalogPage>
    with PageData<List<ServiceCategory>, AdminCatalogPage> {
  @override
  Future<List<ServiceCategory>> fetch() =>
      context.read<SerfixProvider>().getAdminCatalog();

  Future<void> _edit([ServiceCategory? item]) async {
    final provider = context.read<SerfixProvider>();
    final form = await showDialog<_ServiceForm>(
      context: context,
      builder: (_) => _ServiceDialog(item: item),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => provider.saveServiceCategory(
        id: item?.id,
        name: form.name,
        description: form.description,
        baseFee: form.baseFee.toDouble(),
        durationMinutes: form.durationMinutes,
        warrantyMonths: form.warrantyMonths,
        isActive: form.isActive,
      ),
      success: item == null
          ? '${form.name} ditambahkan.'
          : 'Perubahan ${form.name} tersimpan.',
    );
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SerfixAppBar(title: 'Daftar layanan'),
    floatingActionButton: data?.isEmpty ?? true
        ? null
        : FloatingActionButton.extended(
            onPressed: _edit,
            icon: const Icon(Icons.add),
            label: const Text('Tambah layanan'),
          ),
    body: pageBody(
      failedTitle: 'Daftar layanan belum bisa dimuat',
      builder: (services) => services.isEmpty
          ? SerfixEmptyState(
              title: 'Belum ada layanan',
              message:
                  'Pelanggan baru bisa memesan setelah ada layanan '
                  'di sini.',
              actionLabel: 'Tambah layanan',
              onAction: _edit,
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.x4,
                AppSpacing.x4,
                AppSpacing.x4,
                96,
              ),
              itemCount: services.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.x2),
              itemBuilder: (_, index) => _tile(services[index]),
            ),
    ),
  );

  Widget _tile(ServiceCategory item) => Card(
    child: ListTile(
      leading: Icon(
        item.isActive ? categoryIcon(item.name) : Icons.visibility_off_outlined,
      ),
      title: Text(item.name),
      subtitle: Text(
        joinFacts([
          'Mulai ${formatRupiah(item.baseFee)}',
          formatServiceDuration(item.durationMinutes),
          item.warrantyMonths > 0
              ? 'garansi ${item.warrantyMonths} bulan'
              : 'tanpa garansi',
          if (!item.isActive) 'tidak tampil ke pelanggan',
        ]),
      ),
      trailing: const Icon(Icons.edit_outlined, size: 18),
      onTap: () => _edit(item),
    ),
  );
}

typedef _ServiceForm = ({
  String name,
  String description,
  int baseFee,
  int durationMinutes,
  int warrantyMonths,
  bool isActive,
});

class _ServiceDialog extends StatefulWidget {
  const _ServiceDialog({this.item});

  final ServiceCategory? item;

  @override
  State<_ServiceDialog> createState() => _ServiceDialogState();
}

class _ServiceDialogState extends State<_ServiceDialog> {
  late final _name = TextEditingController(text: widget.item?.name);
  late final _description = TextEditingController(
    text: widget.item?.description,
  );
  late final _fee = TextEditingController(
    text: widget.item?.baseFee.toStringAsFixed(0),
  );
  late final _duration = TextEditingController(
    text: '${widget.item?.durationMinutes ?? 120}',
  );
  late final _warranty = TextEditingController(
    text: '${widget.item?.warrantyMonths ?? 0}',
  );
  late bool _isActive = widget.item?.isActive ?? true;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _description,
      _fee,
      _duration,
      _warranty,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return FormDialog(
      title: item == null ? 'Tambah layanan' : 'Ubah ${item.name}',
      submitLabel: 'Simpan',
      onSubmit: () => Navigator.pop<_ServiceForm>(context, (
        name: _name.text.trim(),
        description: _description.text.trim(),
        baseFee: FormNumberField.valueOf(_fee)!,
        durationMinutes: FormNumberField.valueOf(_duration)!,
        warrantyMonths: FormNumberField.valueOf(_warranty)!,
        isActive: _isActive,
      )),
      children: [
        FormTextField(
          controller: _name,
          label: 'Nama layanan',
          hint: 'Contoh: Cuci AC',
        ),
        FormTextField(
          controller: _description,
          label: 'Keterangan',
          hint: 'Contoh: Cuci unit dalam dan luar, cek freon',
          optional: true,
          maxLength: 500,
          maxLines: 3,
        ),
        FormNumberField(
          controller: _fee,
          label: 'Harga dasar',
          prefix: 'Rp ',
          helper: 'Tampil ke pelanggan sebagai harga mulai.',
        ),
        FormNumberField(
          controller: _duration,
          label: 'Lama pengerjaan',
          suffix: 'menit',
          helper: 'Dipakai untuk menghitung jam kedatangan yang masih kosong.',
          min: 30,
          max: 720,
        ),
        FormNumberField(
          controller: _warranty,
          label: 'Garansi',
          suffix: 'bulan',
          helper: 'Isi 0 kalau tanpa garansi.',
          max: 60,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _isActive,
          title: const Text('Bisa dipesan pelanggan'),
          onChanged: (value) => setState(() => _isActive = value),
        ),
      ],
    );
  }
}
