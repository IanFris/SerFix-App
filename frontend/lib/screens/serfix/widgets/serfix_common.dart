import 'package:flutter/material.dart';

import '../../../core/theme/app_spacing.dart';

/// Judul bagian: cukup teks. Hierarki datang dari ukuran dan jarak, tanpa
/// garis atau ikon hiasan.
class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(title, style: Theme.of(context).textTheme.titleSmall),
      );
}

class InfoTile extends StatelessWidget {
  const InfoTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          minVerticalPadding: AppSpacing.x3,
          leading: Icon(icon),
          title: Text(title, style: Theme.of(context).textTheme.titleSmall),
          subtitle: Text(subtitle),
        ),
      );
}

class DetailRow extends StatelessWidget {
  const DetailRow({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon,
            size: AppSpacing.iconSmall,
            color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.x2),
        Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
      ],
    );
  }
}

/// Keterangan kecil yang tidak bisa diketuk, mis. "Lunas". Sengaja tanpa
/// latar warna supaya tidak terlihat seperti tombol.
class MiniTag extends StatelessWidget {
  const MiniTag({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AppSpacing.iconSmall, color: color),
        const SizedBox(width: AppSpacing.x1),
        Text(text, style: theme.textTheme.labelMedium?.copyWith(color: color)),
      ],
    );
  }
}
