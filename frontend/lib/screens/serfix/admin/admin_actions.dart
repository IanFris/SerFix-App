import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/field_checks.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../serfix_helpers.dart';
import '../status_labels.dart';
import '../widgets/form_dialog.dart';
import '../widgets/serfix_common.dart';

Future<void> openStockTransactions(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _StockSheet(),
    );

/// Keluar masuk stok sparepart, terbaru di atas.
class _StockSheet extends StatefulWidget {
  const _StockSheet();

  @override
  State<_StockSheet> createState() => _StockSheetState();
}

class _StockSheetState extends State<_StockSheet> {
  late final SerfixProvider _provider = context.read<SerfixProvider>();
  late Future<List<StockTransaction>> _transactions =
      _provider.getStockTransactions();

  // Blok, bukan panah: setState menolak closure yang mengembalikan Future.
  void _reload() => setState(() {
        _transactions = _provider.getStockTransactions();
      });

  Future<void> _record() async {
    final form = await showDialog<_StockForm>(
      context: context,
      builder: (_) => _StockDialog(parts: _provider.parts),
    );
    if (form == null || !mounted) return;
    await runWithFeedback(
      context,
      () => _provider.adjustStock(
        partId: form.part.id,
        type: form.type,
        quantity: form.quantity,
        unitCost: form.unitCost,
        reference: form.reference,
        notes: form.notes,
      ),
      success: 'Stok ${form.part.name} diperbarui.',
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                      child: SectionHeading(title: 'Keluar masuk stok')),
                  TextButton(
                    onPressed: _provider.parts.isEmpty ? null : _record,
                    child: const Text('Catat'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.x2),
              Flexible(
                child: FutureBuilder<List<StockTransaction>>(
                  future: _transactions,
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
                            onPressed: _reload,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      );
                    }
                    final items = snapshot.data ?? const [];
                    if (items.isEmpty) {
                      return const Text(
                        'Belum ada catatan. Pemakaian sparepart oleh teknisi '
                        'tercatat di pesanannya, bukan di sini.',
                      );
                    }
                    return ListView(
                      shrinkWrap: true,
                      children: [for (final item in items) _tile(item)],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );

  Widget _tile(StockTransaction item) {
    final createdAt = item.createdAt;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(item.partName.isEmpty ? 'Sparepart' : item.partName),
      subtitle: Text(joinFacts([
        item.type == 'adjustment'
            ? '${stockMovementLabel(item.type)} menjadi ${item.quantity} unit'
            : '${stockMovementLabel(item.type)} ${item.quantity} unit',
        item.notes,
        item.actorName,
      ])),
      trailing: createdAt == null ? null : Text(formatDate(createdAt)),
    );
  }
}

typedef _StockForm = ({
  SerfixPart part,
  String type,
  int quantity,
  double unitCost,
  String reference,
  String notes,
});

class _StockDialog extends StatefulWidget {
  const _StockDialog({required this.parts});

  final List<SerfixPart> parts;

  @override
  State<_StockDialog> createState() => _StockDialogState();
}

class _StockDialogState extends State<_StockDialog> {
  static const _types = ['in', 'out', 'adjustment', 'return'];

  final _quantity = TextEditingController();
  final _cost = TextEditingController();
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  SerfixPart? _part;
  String _type = _types.first;

  @override
  void dispose() {
    _quantity.dispose();
    _cost.dispose();
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final part = _part;
    final correction = _type == 'adjustment';
    return FormDialog(
      title: 'Catat keluar masuk stok',
      submitLabel: 'Simpan',
      onSubmit: () => Navigator.pop<_StockForm>(context, (
        part: part!,
        type: _type,
        quantity: FormNumberField.valueOf(_quantity)!,
        unitCost: (FormNumberField.valueOf(_cost) ?? 0).toDouble(),
        reference: _reference.text.trim(),
        notes: _notes.text.trim(),
      )),
      children: [
        DropdownButtonFormField<SerfixPart>(
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: part,
          decoration: InputDecoration(
            labelText: 'Sparepart',
            helperText:
                part == null ? null : 'Stok sekarang ${part.stock} unit.',
          ),
          items: [
            for (final item in widget.parts)
              DropdownMenuItem(value: item, child: Text(item.name)),
          ],
          validator: (value) =>
              value == null ? 'Sparepart belum dipilih' : null,
          onChanged: (value) => setState(() => _part = value),
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: _type,
          decoration: const InputDecoration(labelText: 'Yang terjadi'),
          items: [
            for (final type in _types)
              DropdownMenuItem(
                value: type,
                child: Text(type == 'return'
                    ? 'Retur (stok bertambah lagi)'
                    : stockMovementLabel(type)),
              ),
          ],
          onChanged: (value) => setState(() => _type = value ?? _type),
        ),
        FormNumberField(
          controller: _quantity,
          label: correction ? 'Stok yang benar' : 'Jumlah',
          suffix: 'unit',
          min: correction ? 0 : 1,
        ),
        FormNumberField(
          controller: _cost,
          label: 'Harga beli per unit',
          prefix: 'Rp ',
          optional: true,
        ),
        FormTextField(
          controller: _reference,
          label: 'Nomor nota',
          optional: true,
          maxLength: 150,
        ),
        FormTextField(
          controller: _notes,
          label: 'Catatan',
          optional: true,
          maxLength: 500,
          maxLines: 2,
        ),
      ],
    );
  }
}

Future<void> showPartEditor(BuildContext context, {SerfixPart? part}) async {
  final provider = context.read<SerfixProvider>();
  final form = await showDialog<_PartForm>(
    context: context,
    builder: (_) => _PartDialog(part: part),
  );
  if (form == null || !context.mounted) return;
  await runWithFeedback(
    context,
    () => provider.savePart(
      id: part?.id,
      sku: form.sku,
      name: form.name,
      stock: form.stock,
      unitPrice: form.unitPrice,
      minimumStock: form.minimumStock,
      // Server mengganti seluruh isi, jadi keterangan lama ikut dikirim.
      description: part?.description ?? '',
    ),
    success: part == null
        ? '${form.name} ditambahkan.'
        : 'Perubahan ${form.name} tersimpan.',
  );
}

typedef _PartForm = ({
  String sku,
  String name,
  int stock,
  int minimumStock,
  double unitPrice,
});

class _PartDialog extends StatefulWidget {
  const _PartDialog({this.part});

  final SerfixPart? part;

  @override
  State<_PartDialog> createState() => _PartDialogState();
}

class _PartDialogState extends State<_PartDialog> {
  late final _sku = TextEditingController(text: widget.part?.sku);
  late final _name = TextEditingController(text: widget.part?.name);
  late final _stock =
      TextEditingController(text: widget.part?.stock.toString());
  late final _minimum =
      TextEditingController(text: '${widget.part?.minimumStock ?? 3}');
  late final _price =
      TextEditingController(text: widget.part?.unitPrice.toStringAsFixed(0));

  @override
  void dispose() {
    for (final controller in [_sku, _name, _stock, _minimum, _price]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final part = widget.part;
    return FormDialog(
      title: part == null ? 'Tambah sparepart' : 'Ubah ${part.name}',
      submitLabel: 'Simpan',
      onSubmit: () => Navigator.pop<_PartForm>(context, (
        sku: _sku.text.trim(),
        name: _name.text.trim(),
        stock: FormNumberField.valueOf(_stock)!,
        minimumStock: FormNumberField.valueOf(_minimum)!,
        unitPrice: FormNumberField.valueOf(_price)!.toDouble(),
      )),
      children: [
        FormTextField(
          controller: _name,
          label: 'Nama',
          hint: 'Contoh: Kapasitor AC 35 µF',
          maxLength: 150,
        ),
        FormTextField(
          controller: _sku,
          label: 'Kode barang',
          hint: 'Contoh: AC-KAP-35',
          helper: 'Tidak boleh sama dengan sparepart lain.',
          maxLength: 60,
          capitalization: TextCapitalization.characters,
        ),
        FormNumberField(controller: _stock, label: 'Stok', suffix: 'unit'),
        FormNumberField(
          controller: _minimum,
          label: 'Batas stok menipis',
          suffix: 'unit',
          helper: 'Ditandai menipis kalau stoknya segini atau kurang.',
        ),
        FormNumberField(
          controller: _price,
          label: 'Harga per unit',
          prefix: 'Rp ',
          helper: 'Masuk ke biaya servis kalau dipakai teknisi.',
        ),
      ],
    );
  }
}

Future<void> showTechnicianEditor(
  BuildContext context,
  StaffMember member,
  List<ServiceCategory> categories,
) async {
  if (member.id < 1) return;
  final provider = context.read<SerfixProvider>();
  final form = await showDialog<_TechnicianForm>(
    context: context,
    builder: (_) => _TechnicianDialog(member: member, categories: categories),
  );
  if (form == null || !context.mounted) return;
  await runWithFeedback(
    context,
    () => provider.updateTechnician(
      id: member.id,
      area: form.area,
      phone: form.phone,
      isAvailable: form.available,
      skills: form.skills,
    ),
    success: 'Data ${member.name} diperbarui.',
  );
}

typedef _TechnicianForm = ({
  String area,
  String phone,
  bool available,
  List<int> skills,
});

class _TechnicianDialog extends StatefulWidget {
  const _TechnicianDialog({required this.member, required this.categories});

  final StaffMember member;
  final List<ServiceCategory> categories;

  @override
  State<_TechnicianDialog> createState() => _TechnicianDialogState();
}

class _TechnicianDialogState extends State<_TechnicianDialog> {
  late final _area = TextEditingController(text: widget.member.serviceArea);
  late final _phone = TextEditingController(text: widget.member.phone);
  late bool _available = widget.member.isAvailable;
  late final _skills = widget.member.skillIds.toSet();

  @override
  void dispose() {
    _area.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
        title: 'Ubah data ${widget.member.name}',
        submitLabel: 'Simpan',
        onSubmit: () => Navigator.pop<_TechnicianForm>(context, (
          area: _area.text.trim(),
          phone: _phone.text.trim(),
          available: _available,
          skills: _skills.toList(),
        )),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _available,
            title: const Text('Menerima tugas baru'),
            subtitle: const Text('Kalau mati, namanya tidak bisa ditugaskan.'),
            onChanged: (value) => setState(() => _available = value),
          ),
          _AreaNameField(controller: _area),
          _PhoneField(controller: _phone),
          _SkillPicker(categories: widget.categories, selected: _skills),
        ],
      );
}

Future<void> showCreateStaffDialog(
  BuildContext context,
  List<ServiceCategory> categories,
) async {
  final provider = context.read<SerfixProvider>();
  final form = await showDialog<_StaffForm>(
    context: context,
    builder: (_) => _StaffDialog(categories: categories),
  );
  if (form == null || !context.mounted) return;
  await runWithFeedback(
    context,
    () => provider.createStaff(
      name: form.name,
      email: form.email,
      password: form.password,
      role: form.role,
      area: form.area,
      phone: form.phone,
      skills: form.skills,
    ),
    success: 'Akun ${form.name} dibuat dan sudah bisa dipakai masuk.',
  );
}

typedef _StaffForm = ({
  String name,
  String email,
  String password,
  String role,
  String area,
  String phone,
  List<int> skills,
});

class _StaffDialog extends StatefulWidget {
  const _StaffDialog({required this.categories});

  final List<ServiceCategory> categories;

  @override
  State<_StaffDialog> createState() => _StaffDialogState();
}

class _StaffDialogState extends State<_StaffDialog> {
  static const _roles = {
    'technician': SerfixRole.technician,
    'admin': SerfixRole.admin,
    'manager': SerfixRole.manager,
  };

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _area = TextEditingController();
  final _phone = TextEditingController();
  final _skills = <int>{};
  String _role = 'technician';

  @override
  void dispose() {
    for (final controller in [_name, _email, _password, _area, _phone]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isTechnician = _role == 'technician';
    return FormDialog(
      title: 'Buat akun staf',
      submitLabel: 'Buat akun',
      onSubmit: () => Navigator.pop<_StaffForm>(context, (
        name: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        role: _role,
        area: isTechnician ? _area.text.trim() : '',
        phone: isTechnician ? _phone.text.trim() : '',
        skills: isTechnician ? _skills.toList() : const <int>[],
      )),
      children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyLarge,
          initialValue: _role,
          decoration: const InputDecoration(labelText: 'Peran'),
          items: [
            for (final MapEntry(key: code, value: role) in _roles.entries)
              DropdownMenuItem(value: code, child: Text(role.label)),
          ],
          onChanged: (value) => setState(() => _role = value ?? _role),
        ),
        FormTextField(
          controller: _name,
          label: 'Nama',
          maxLength: 100,
          capitalization: TextCapitalization.words,
        ),
        FormTextField(
          controller: _email,
          label: 'Email',
          maxLength: 150,
          keyboardType: TextInputType.emailAddress,
          capitalization: TextCapitalization.none,
          validator: checkEmail,
        ),
        FormPasswordField(
          controller: _password,
          label: 'Password awal',
          helper: 'Minimal 8 karakter. Bisa mereka ganti sendiri di '
              'Pengaturan.',
          validator: (value) => checkNewPassword(value, minLength: 8),
        ),
        if (isTechnician) ...[
          _AreaNameField(controller: _area),
          _PhoneField(controller: _phone),
          _SkillPicker(categories: widget.categories, selected: _skills),
        ],
      ],
    );
  }
}

/// Teknisi hanya bisa ditugaskan ke pesanan yang nama areanya sama persis.
class _AreaNameField extends StatelessWidget {
  const _AreaNameField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => FormTextField(
        controller: controller,
        label: 'Area',
        hint: 'Contoh: Surabaya',
        helper: 'Tulis sama persis seperti di daftar Area layanan.',
        capitalization: TextCapitalization.words,
      );
}

class _PhoneField extends StatelessWidget {
  const _PhoneField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => FormTextField(
        controller: controller,
        label: 'Nomor HP',
        optional: true,
        maxLength: 30,
        keyboardType: TextInputType.phone,
      );
}

/// Layanan yang dikuasai teknisi; minimal satu.
class _SkillPicker extends StatelessWidget {
  const _SkillPicker({required this.categories, required this.selected});

  final List<ServiceCategory> categories;

  /// Diubah langsung saat pilihan berganti.
  final Set<int> selected;

  @override
  Widget build(BuildContext context) => FormField<Set<int>>(
        initialValue: selected,
        validator: (_) =>
            selected.isEmpty ? 'Pilih minimal satu layanan' : null,
        builder: (field) {
          final theme = Theme.of(context);
          final error = field.errorText;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Layanan yang dikuasai', style: theme.textTheme.bodyMedium),
              if (error != null)
                Text(
                  error,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              for (final category in categories)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: selected.contains(category.id),
                  title: Text(category.name),
                  onChanged: (checked) {
                    checked == true
                        ? selected.add(category.id)
                        : selected.remove(category.id);
                    field.didChange(selected);
                  },
                ),
            ],
          );
        },
      );
}
