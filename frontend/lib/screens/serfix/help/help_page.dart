import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../sub_pages.dart';
import '../widgets/serfix_common.dart';

/// Tab Bantuan pelanggan: jalan pintas saat ada masalah + FAQ yang
/// menjelaskan aturan aplikasi yang sebenarnya (PRD 2.2: bantuan minim).
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final activeChats = provider.requests
        .where((request) =>
            request.technicianId != null &&
            request.status != ServiceRequestStatus.cancelled)
        .length;
    final activeWarranties = provider.warranties
        .where((item) => item['status']?.toString() == 'active')
        .length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        Text('Bantuan', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text(
            'Hubungi teknisi, klaim garansi, atau temukan jawaban cepat.'),
        const SizedBox(height: AppSpacing.x4),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: const Text('Percakapan dengan teknisi'),
                subtitle: Text(activeChats == 0
                    ? 'Tersedia setelah teknisi ditugaskan'
                    : '$activeChats pesanan dapat dihubungi'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openConversations(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: const Text('Garansi & klaim'),
                subtitle: Text(activeWarranties == 0
                    ? 'Lihat masa garansi servis Anda'
                    : '$activeWarranties garansi aktif'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openWarranties(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        const SectionHeading(title: 'Pertanyaan umum'),
        const SizedBox(height: AppSpacing.x2),
        const _FaqTile(
          question: 'Bagaimana biaya servis ditentukan?',
          answer: 'Harga "mulai" pada setiap layanan adalah biaya dasar. '
              'Setelah memeriksa, teknisi mengirim estimasi biaya termasuk '
              'sparepart. Pekerjaan baru dimulai setelah Anda menyetujui '
              'estimasi, dan setiap perubahan biaya selalu meminta persetujuan '
              'Anda lagi.',
        ),
        const _FaqTile(
          question: 'Bisakah saya membatalkan atau mengubah jadwal?',
          answer: 'Bisa. Buka tab Pesanan, lalu pilih "Ubah jadwal" atau '
              '"Batalkan" pada kartu pesanan. Pesanan dapat dibatalkan '
              'sebelum pekerjaan dimulai.',
        ),
        _FaqTile(
          question: 'Apa arti status pesanan saya?',
          answer: [
            for (final step in orderTimelineSteps) '• ${step.label}',
            '• Perlu Persetujuan Biaya: teknisi menunggu Anda menyetujui '
                'estimasi.',
          ].join('\n'),
        ),
        const _FaqTile(
          question: 'Kapan dan bagaimana saya membayar?',
          answer: 'Pembayaran dilakukan setelah servis selesai, melalui tombol '
              '"Bayar servis" pada kartu pesanan. Pembayaran tunai atau transfer '
              'diverifikasi admin sebelum berstatus lunas.',
        ),
        const _FaqTile(
          question: 'Bagaimana cara klaim garansi?',
          answer: 'Buka "Garansi & klaim" di halaman ini, pilih servis yang '
              'masih dalam masa garansi, lalu jelaskan kendalanya. Tim kami '
              'akan meninjau dan memberi kabar melalui notifikasi.',
        ),
      ],
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.x2),
        child: ExpansionTile(
          shape: const Border(),
          title: Text(question, style: Theme.of(context).textTheme.titleSmall),
          childrenPadding: const EdgeInsets.fromLTRB(
              AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(answer)],
        ),
      );
}
