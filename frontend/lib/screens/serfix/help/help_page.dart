import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../sub_pages.dart';
import '../widgets/not_loaded.dart';
import '../widgets/serfix_common.dart';

/// Tab Bantuan pelanggan: jalan pintas saat ada masalah + FAQ yang
/// menjelaskan aturan aplikasi yang sebenarnya (PRD 2.2: bantuan minim).
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  /// Arti setiap status, dengan nama yang sama persis seperti di badge.
  static const _statusMeanings = [
    (OrderStatusLabels.awaiting, 'kami sedang mencari teknisi.'),
    (
      OrderStatusLabels.approval,
      'teknisi menunggu Anda menyetujui biayanya.',
    ),
    (OrderStatusLabels.assigned, 'teknisi datang sesuai jadwal.'),
    (OrderStatusLabels.onTheWay, 'teknisi sedang menuju alamat Anda.'),
    (OrderStatusLabels.working, 'teknisi sedang mengerjakan servisnya.'),
    (OrderStatusLabels.completed, 'servis beres dan sudah bisa dibayar.'),
    (OrderStatusLabels.cancelled, 'pesanan tidak dilanjutkan.'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<SerfixProvider>();
    final chats = provider.requests
        .where((request) => request.status != ServiceRequestStatus.cancelled)
        .length;
    final today = DateTime.now();
    final activeWarranties =
        provider.warranties.where((item) => item.isActiveOn(today)).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
      children: [
        Text('Bantuan', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text('Ada kendala? Tanya teknisinya langsung, atau cek '
            'jawaban di bawah.'),
        const SizedBox(height: AppSpacing.x4),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: const Text('Chat dengan teknisi'),
                subtitle: Text(!provider.hasLoaded
                    ? notLoadedText(provider)
                    : chats == 0
                        ? 'Muncul setelah Anda memesan servis'
                        : 'Untuk $chats pesanan Anda'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openConversations(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: const Text('Garansi'),
                subtitle: Text(!provider.hasSynced
                    ? notLoadedText(provider)
                    : activeWarranties == 0
                        ? 'Belum ada garansi yang berlaku'
                        : '$activeWarranties garansi masih berlaku'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openWarranties(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.x6),
        const SectionHeading(title: 'Yang sering ditanyakan'),
        const SizedBox(height: AppSpacing.x2),
        const _FaqTile(
          question: 'Berapa biaya servisnya?',
          answer: 'Harga "Mulai" di daftar layanan adalah biaya dasarnya. '
              'Kalau perlu sparepart, teknisi menambahkan harganya setelah '
              'memeriksa. Setiap kali biayanya berubah, pekerjaan menunggu '
              'persetujuan Anda dulu.',
        ),
        const _FaqTile(
          question: 'Bisa ganti jadwal atau batal?',
          answer: 'Bisa, dari kartu pesanannya di tab Pesanan. Lewat "Ubah '
              'jadwal" Anda mengusulkan waktu baru, dan jadwalnya berubah '
              'setelah disetujui.\n\n'
              'Tombol "Batalkan" langsung berlaku selama teknisi belum '
              'ditugaskan. Sesudah itu, admin meninjau permintaan Anda dulu.',
        ),
        _FaqTile(
          question: 'Apa arti status pesanan saya?',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (label, meaning) in _statusMeanings)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.x2),
                  child: Text.rich(TextSpan(
                    children: [
                      TextSpan(
                        text: '$label: ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: meaning),
                    ],
                  )),
                ),
            ],
          ),
        ),
        const _FaqTile(
          question: 'Kapan saya membayar?',
          answer: 'Setelah servisnya selesai, lewat tombol "Bayar" di kartu '
              'pesanan. Pembayaran tunai dan transfer dicek admin dulu, lalu '
              'statusnya berubah menjadi lunas.',
        ),
        const _FaqTile(
          question: 'Bagaimana kalau rusak lagi?',
          answer: 'Buka "Garansi" di atas. Selama masa berlakunya belum '
              'lewat, ada tombol "Klaim garansi" di servis itu. Ceritakan '
              'masalahnya, lalu jawaban admin masuk lewat notifikasi.\n\n'
              'Lama garansi tiap layanan tertulis di daftar layanan.',
        ),
      ],
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.question, this.answer, this.child})
      : assert(answer != null || child != null, 'Jawaban belum diisi.');

  final String question;
  final String? answer;

  /// Dipakai bila jawabannya bukan teks biasa.
  final Widget? child;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: AppSpacing.x2),
        child: ExpansionTile(
          shape: const Border(),
          title: Text(question, style: Theme.of(context).textTheme.titleSmall),
          childrenPadding: const EdgeInsets.fromLTRB(
              AppSpacing.x4, 0, AppSpacing.x4, AppSpacing.x4),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [child ?? Text(answer!)],
        ),
      );
}
