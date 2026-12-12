import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/serfix_provider.dart';
import 'admin_actions.dart';
import '../serfix_helpers.dart';
import '../widgets/serfix_common.dart';

class TechnicianReportList extends StatelessWidget {
  const TechnicianReportList({super.key, required this.report});

  final List<Map<String, dynamic>> report;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(title: 'Performa teknisi'),
            if (report.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Belum ada data performa teknisi.'),
              )
            else
              ...report.map((item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.engineering_outlined),
                    title: Text(item['name']?.toString() ?? ''),
                    subtitle: Text('${item['completed_jobs']} servis · '
                        'Rating ${(double.tryParse('${item['average_rating']}') ?? 0).toStringAsFixed(1)}'),
                    trailing: Text(
                      formatRupiah(double.tryParse('${item['revenue']}') ?? 0),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}

class PaymentList extends StatelessWidget {
  const PaymentList(
      {super.key, required this.payments, required this.canVerify});

  final List<Map<String, dynamic>> payments;
  final bool canVerify;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<SerfixProvider>();
    final pending =
        payments.where((payment) => payment['status'] == 'pending').toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeading(title: 'Verifikasi pembayaran'),
            if (pending.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Tidak ada pembayaran yang menunggu verifikasi.'),
              )
            else
              ...pending.map((payment) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        '${payment['customer_name']} · ${formatRupiah(double.tryParse('${payment['amount']}') ?? 0)}'),
                    subtitle: Text(
                        '${payment['method']} · ${payment['reference'] ?? 'Tanpa referensi'}'),
                    trailing: canVerify
                        ? IconButton(
                            tooltip: 'Tandai sudah diverifikasi',
                            onPressed: () => runWithFeedback(
                              context,
                              () => provider.verifyPayment(
                                  (payment['id'] as num).toInt(), 'paid'),
                            ),
                            icon: const Icon(Icons.check_circle_outline),
                          )
                        : null,
                  )),
            if (pending.isNotEmpty)
              const Text(
                'Pastikan dana benar-benar diterima sebelum menandai pembayaran lunas.',
                style: TextStyle(fontSize: 11, color: Color(0xFF72808C)),
              ),
          ],
        ),
      ),
    );
  }
}

class InventoryList extends StatelessWidget {
  const InventoryList({super.key, required this.parts, this.canEdit = false});

  final List<SerfixPart> parts;
  final bool canEdit;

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
                const Expanded(child: SectionHeading(title: 'Stok sparepart')),
                if (canEdit)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Riwayat dan transaksi stok',
                        onPressed: () => openStockTransactions(context),
                        icon: const Icon(Icons.receipt_long_outlined),
                      ),
                      IconButton(
                        tooltip: 'Tambah sparepart',
                        onPressed: () => showPartEditor(context),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
              ],
            ),
            if (parts.isEmpty)
              const Text('Belum ada data sparepart.')
            else
              ...parts.map((part) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.build_outlined),
                    title: Text(part.name),
                    subtitle:
                        Text('${part.sku} · ${formatRupiah(part.unitPrice)}'),
                    trailing: Text(
                      '${part.stock} unit',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: part.stock <= part.minimumStock
                            ? Colors.deepOrange
                            : null,
                      ),
                    ),
                    onTap: canEdit
                        ? () => showPartEditor(context, part: part)
                        : null,
                  )),
          ],
        ),
      ),
    );
  }
}

class StaffList extends StatelessWidget {
  const StaffList({super.key, required this.staff, required this.categories});

  final List<Map<String, dynamic>> staff;
  final List<ServiceCategory> categories;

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
                const Expanded(child: SectionHeading(title: 'Akun staf')),
                IconButton(
                  tooltip: 'Tambah akun staf',
                  onPressed: () => showCreateStaffDialog(context, categories),
                  icon: const Icon(Icons.person_add_alt_1),
                ),
              ],
            ),
            if (staff.isEmpty)
              const Text('Belum ada akun staf.')
            else
              ...staff.map((member) {
                final isTech = member['role'] == 'technician';
                final available = '${member['is_available']}' != '0';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(roleIcon(
                      _roleFromString(member['role'] as String? ?? 'manager'))),
                  title: Text(member['name'] as String? ?? ''),
                  subtitle: Text(
                    '${member['role']} · ${member['service_area'] ?? member['email']}'
                    '${isTech ? ' · ${available ? 'Aktif' : 'Nonaktif'}' : ''}',
                  ),
                  trailing: isTech
                      ? IconButton(
                          tooltip: 'Ubah teknisi',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () =>
                              showTechnicianEditor(context, member, categories),
                        )
                      : null,
                );
              }),
            const Text(
              'Peran pelanggan dibuat melalui registrasi; akun teknisi/admin/manajer dikelola di sini.',
              style: TextStyle(fontSize: 11, color: Color(0xFF72808C)),
            ),
          ],
        ),
      ),
    );
  }
}

SerfixRole _roleFromString(String role) => switch (role) {
      'technician' => SerfixRole.technician,
      'admin' => SerfixRole.admin,
      'manager' => SerfixRole.manager,
      _ => SerfixRole.customer,
    };
