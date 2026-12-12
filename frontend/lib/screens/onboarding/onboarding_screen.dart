import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../widgets/order_status.dart';
import '../../widgets/serfix_components.dart';

/// Tiga langkah cara kerja SerFix. Setiap halaman menampilkan potongan
/// tampilan aplikasi yang sebenarnya (bukan ilustrasi), diberi label
/// "Contoh tampilan".
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    required this.onComplete,
    super.key,
  });

  final Future<void> Function() onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _pages = [
    _OnboardingPageData(
      title: 'Pilih layanan dan jam kedatangan',
      description: 'Harga awal tiap layanan dan jumlah teknisi yang masih '
          'kosong terlihat sebelum Anda memesan.',
      preview: _SlotPreview(),
    ),
    _OnboardingPageData(
      title: 'Setujui biaya sebelum dikerjakan',
      description: 'Teknisi memeriksa dulu, lalu mengirim estimasi. '
          'Pekerjaan baru dimulai setelah Anda setuju.',
      preview: _ApprovalPreview(),
    ),
    _OnboardingPageData(
      title: 'Pantau sampai selesai',
      description: 'Lacak teknisi yang sedang menuju rumah, chat langsung, '
          'dan simpan garansi setiap servis.',
      preview: _TrackingPreview(),
    ),
  ];

  final _pageController = PageController();
  int _currentPage = 0;
  bool _isCompleting = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    setState(() => _isCompleting = true);
    try {
      await widget.onComplete();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Onboarding belum tersimpan. $error'),
            backgroundColor: AppColors.error,
          ),
        );
        setState(() => _isCompleting = false);
      }
    }
  }

  void _next() {
    if (_currentPage == _pages.length - 1) {
      unawaited(_complete());
      return;
    }
    unawaited(_pageController.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _currentPage == _pages.length - 1;
    return Scaffold(
      appBar: SerfixAppBar(
        title: 'SerFix',
        leading: const SerfixBrandMark(),
        actions: [
          TextButton(
            onPressed: _isCompleting ? null : _complete,
            child: const Text('Lewati'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _pages.length,
                    onPageChanged: (index) =>
                        setState(() => _currentPage = index),
                    itemBuilder: (context, index) {
                      final page = _pages[index];
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(AppSpacing.x5,
                            AppSpacing.x6, AppSpacing.x5, AppSpacing.x4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Langkah ${index + 1} dari ${_pages.length}',
                              style: theme.textTheme.labelMedium,
                            ),
                            const SizedBox(height: AppSpacing.x2),
                            Text(page.title,
                                style: theme.textTheme.headlineSmall),
                            const SizedBox(height: AppSpacing.x2),
                            Text(
                              page.description,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: AppSpacing.x8),
                            Text('Contoh tampilan',
                                style: theme.textTheme.labelSmall),
                            const SizedBox(height: AppSpacing.x2),
                            // Hanya gambaran: tidak bisa diketuk dan tidak
                            // dibacakan sebagai tombol sungguhan.
                            ExcludeSemantics(
                              child: IgnorePointer(child: page.preview),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.x5,
                      AppSpacing.x2, AppSpacing.x5, AppSpacing.x4),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(_pages.length, (index) {
                          final selected = index == _currentPage;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.x1),
                            width: selected ? AppSpacing.x6 : AppSpacing.x2,
                            height: AppSpacing.x2,
                            decoration: BoxDecoration(
                              color: selected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outlineVariant,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusPill),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: AppSpacing.x4),
                      SerfixPrimaryButton(
                        label: last ? 'Mulai pakai SerFix' : 'Lanjut',
                        isLoading: _isCompleting,
                        onPressed: _isCompleting ? null : _next,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.title,
    required this.description,
    required this.preview,
  });

  final String title;
  final String description;
  final Widget preview;
}

/// Potongan pemilihan jam seperti di form pemesanan.
class _SlotPreview extends StatelessWidget {
  const _SlotPreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget chip(String time, String note, {bool selected = false}) =>
        ChoiceChip(
          label: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(time),
              Text(note, style: theme.textTheme.labelSmall),
            ],
          ),
          selected: selected,
          onSelected: note == 'Penuh' ? null : (_) {},
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Servis AC · mulai Rp 150.000',
                style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.x3),
            Wrap(
              spacing: AppSpacing.x2,
              runSpacing: AppSpacing.x2,
              children: [
                chip('08.00', 'Penuh'),
                chip('09.00', '2 teknisi', selected: true),
                chip('10.00', '1 teknisi'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Potongan kartu pesanan yang menunggu persetujuan biaya.
class _ApprovalPreview extends StatelessWidget {
  const _ApprovalPreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _StatusLine(
                tone: OrderTone.attention, label: 'Perlu Persetujuan Biaya'),
            const SizedBox(height: AppSpacing.x2),
            Text('Servis AC · AC Kamar', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.x1),
            Text('Ganti kapasitor dan isi freon. Estimasi Rp 350.000.',
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.x3),
            FilledButton(
              onPressed: () {},
              child: const Text('Setujui Rp 350.000'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Potongan status teknisi yang sedang menuju lokasi.
class _TrackingPreview extends StatelessWidget {
  const _TrackingPreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _StatusLine(
                tone: OrderTone.active, label: 'Dalam Perjalanan'),
            const SizedBox(height: AppSpacing.x2),
            Text('Servis AC · AC Kamar', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.x1),
            Text('Teknisi sedang menuju lokasi, perkiraan tiba 12 menit lagi.',
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: AppSpacing.x3),
            Row(
              children: [
                FilledButton(
                  onPressed: () {},
                  child: const Text('Lacak teknisi'),
                ),
                const SizedBox(width: AppSpacing.x2),
                OutlinedButton(
                  onPressed: () {},
                  child: const Text('Chat'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.tone, required this.label});

  final OrderTone tone;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = orderToneColor(tone, theme.brightness);
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.x2),
        Text(label, style: theme.textTheme.labelMedium?.copyWith(color: color)),
      ],
    );
  }
}
