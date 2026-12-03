import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_spacing.dart';
import '../providers/serfix_provider.dart';
import 'serfix_components.dart';

/// Profil teknisi untuk membangun kepercayaan (PRD 7.2-C, FR-03, FR-10):
/// rating agregat, jumlah ulasan, pekerjaan selesai, keahlian, dan ulasan
/// terbaru. Nomor telepon teknisi tidak ditampilkan (NFR keamanan).
Future<void> showTechnicianProfile(
  BuildContext context, {
  required int technicianId,
  required String name,
}) {
  final provider = context.read<SerfixProvider>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (_, controller) => _TechnicianProfileBody(
        load: () => provider.getTechnicianProfile(technicianId),
        fallbackName: name,
        controller: controller,
      ),
    ),
  );
}

class _TechnicianProfileBody extends StatefulWidget {
  const _TechnicianProfileBody({
    required this.load,
    required this.fallbackName,
    required this.controller,
  });

  final Future<Map<String, dynamic>> Function() load;
  final String fallbackName;
  final ScrollController controller;

  @override
  State<_TechnicianProfileBody> createState() => _TechnicianProfileBodyState();
}

class _TechnicianProfileBodyState extends State<_TechnicianProfileBody> {
  late Future<Map<String, dynamic>> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return ListView(
            controller: widget.controller,
            padding: const EdgeInsets.all(AppSpacing.x4),
            children: const [
              SerfixSkeleton(height: 72, radius: AppSpacing.radiusLg),
              SizedBox(height: AppSpacing.x3),
              SerfixSkeleton(height: 88, radius: AppSpacing.radiusLg),
              SizedBox(height: AppSpacing.x3),
              SerfixSkeleton(height: 140, radius: AppSpacing.radiusLg),
            ],
          );
        }
        if (snapshot.hasError || snapshot.data == null) {
          return ListView(
            controller: widget.controller,
            padding: const EdgeInsets.all(AppSpacing.x4),
            children: [
              SerfixEmptyState(
                title: 'Profil belum dapat dimuat',
                message: 'Periksa koneksi Anda, lalu coba lagi.',
                actionLabel: 'Coba lagi',
                onAction: () => setState(() => _future = widget.load()),
              ),
            ],
          );
        }
        return _ProfileContent(
            data: snapshot.data!,
            fallbackName: widget.fallbackName,
            controller: widget.controller);
      },
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent({
    required this.data,
    required this.fallbackName,
    required this.controller,
  });

  final Map<String, dynamic> data;
  final String fallbackName;
  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (data['name'] as String?)?.trim().isNotEmpty == true
        ? data['name'] as String
        : fallbackName;
    final rating = (data['rating_average'] as num?)?.toDouble();
    final reviewCount = (data['review_count'] as num?)?.toInt() ?? 0;
    final jobs = (data['completed_jobs'] as num?)?.toInt() ?? 0;
    final skills = (data['skills'] as String? ?? '')
        .split(',')
        .map((skill) => skill.trim())
        .where((skill) => skill.isNotEmpty)
        .toList();
    final joined = DateTime.tryParse('${data['joined_at']}');
    final reviews = (data['recent_reviews'] as List? ?? [])
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .toList();

    return ListView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.x4, AppSpacing.x2, AppSpacing.x4, AppSpacing.x6),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.onPrimaryContainer,
              child: Text(
                name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: AppSpacing.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleLarge),
                  const SizedBox(height: AppSpacing.x1),
                  // Akun teknisi hanya dibuat oleh admin SerFix, jadi label ini
                  // akurat tanpa mengklaim sertifikasi yang belum tercatat.
                  Semantics(
                    label: 'Teknisi resmi SerFix',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_user,
                            size: 16, color: theme.colorScheme.primary),
                        const SizedBox(width: AppSpacing.x1),
                        Text('Teknisi resmi SerFix',
                            style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.x4),
        Row(
          children: [
            Expanded(
              child: _Stat(
                value: rating == null ? '–' : rating.toStringAsFixed(1),
                label: reviewCount == 0
                    ? 'Belum ada ulasan'
                    : '$reviewCount ulasan',
                icon: Icons.star_rounded,
                semantics: rating == null
                    ? 'Belum ada ulasan'
                    : 'Rating ${rating.toStringAsFixed(1)} dari 5, '
                        '$reviewCount ulasan',
              ),
            ),
            const SizedBox(width: AppSpacing.x2),
            Expanded(
              child: _Stat(
                value: '$jobs',
                label: 'pekerjaan selesai',
                icon: Icons.task_alt_rounded,
                semantics: '$jobs pekerjaan selesai',
              ),
            ),
          ],
        ),
        if (skills.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.x4),
          Text('Keahlian', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.x2),
          Wrap(
            spacing: AppSpacing.x2,
            runSpacing: AppSpacing.x2,
            children: [
              for (final skill in skills)
                Chip(
                  label: Text(skill),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.x3),
        Text(
          [
            if ((data['service_area'] as String?)?.isNotEmpty == true)
              'Area ${data['service_area']}',
            if (joined != null) 'Bergabung ${_monthYear(joined)}',
          ].join(' · '),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.x6),
        Text('Ulasan terbaru', style: theme.textTheme.titleSmall),
        const SizedBox(height: AppSpacing.x2),
        if (reviews.isEmpty)
          Text('Teknisi ini belum menerima ulasan.',
              style: theme.textTheme.bodyMedium)
        else
          for (final review in reviews) _ReviewTile(review: review),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.value,
    required this.label,
    required this.icon,
    required this.semantics,
  });

  final String value;
  final String label;
  final IconData icon;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: semantics,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.x3),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        child: Row(
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.x2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: theme.textTheme.titleLarge),
                  Text(label, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});

  final Map<String, dynamic> review;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rating = (review['rating'] as num?)?.toInt().clamp(0, 5) ?? 0;
    final text = (review['review'] as String? ?? '').trim();
    final date = DateTime.tryParse('${review['created_at']}');
    final author = review['customer_first_name']?.toString() ?? 'Pelanggan';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x3),
      child: Semantics(
        label: '$author memberi $rating dari 5 bintang'
            '${date == null ? '' : ', ${_dayMonthYear(date)}'}. '
            '${text.isEmpty ? 'Tanpa komentar.' : text}',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 0; i < 5; i++)
                  Icon(i < rating ? Icons.star_rounded : Icons.star_border_rounded,
                      size: 16, color: const Color(0xFFB26A00)),
                const SizedBox(width: AppSpacing.x2),
                Expanded(
                  child: Text(
                    '$author${date == null ? '' : ' · ${_dayMonthYear(date)}'}',
                    style: theme.textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            // Ulasan tanpa teks tetap ditampilkan (FR-10).
            Text(
              text.isEmpty ? 'Memberi rating tanpa komentar.' : text,
              style: text.isEmpty
                  ? theme.textTheme.bodySmall
                      ?.copyWith(fontStyle: FontStyle.italic)
                  : theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String _monthYear(DateTime date) => '${_months[date.month - 1]} ${date.year}';

String _dayMonthYear(DateTime date) =>
    '${date.day} ${_months[date.month - 1]} ${date.year}';
