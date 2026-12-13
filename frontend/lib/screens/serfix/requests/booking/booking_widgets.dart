import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../providers/serfix_provider.dart';

/// Komponen kecil yang dipakai bersama oleh langkah-langkah form pemesanan.

class BookingStepHeading extends StatelessWidget {
  const BookingStepHeading(
      {super.key, required this.number, required this.title});

  final int number;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: 'Langkah $number dari 5: $title',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.x3),
        child: Row(
          children: [
            Text('$number.',
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: theme.colorScheme.primary)),
            const SizedBox(width: AppSpacing.x2),
            // Expanded agar judul panjang membungkus, tidak overflow saat
            // ukuran teks aksesibilitas diperbesar.
            Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
          ],
        ),
      ),
    );
  }
}

class BookingServiceOption extends StatelessWidget {
  const BookingServiceOption({
    super.key,
    required this.category,
    required this.selected,
    required this.priceLabel,
    required this.durationLabel,
    required this.icon,
    required this.onTap,
  });

  final ServiceCategory category;
  final bool selected;
  final String priceLabel;
  final String durationLabel;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final facts = [
      priceLabel,
      durationLabel,
      if (category.warrantyMonths > 0)
        'Garansi\u00A0${category.warrantyMonths}\u00A0bulan',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.x2),
      child: Semantics(
        selected: selected,
        button: true,
        inMutuallyExclusiveGroup: true,
        label: '${category.name}. ${facts.join(', ')}',
        excludeSemantics: true,
        child: Material(
          color: selected
              ? primary.withValues(alpha: 0.08)
              : theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            side: BorderSide(
              color: selected ? primary : theme.colorScheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.x3),
              child: Row(
                children: [
                  Icon(icon, color: primary),
                  const SizedBox(width: AppSpacing.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.name, style: theme.textTheme.titleSmall),
                        if (category.description.isNotEmpty)
                          Text(
                            category.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          facts.join(' · '),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color:
                        selected ? primary : theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BookingDateChip extends StatelessWidget {
  const BookingDateChip({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.semanticLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final foreground = !enabled
        ? theme.colorScheme.onSurfaceVariant
        : selected
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: selected ? primary : theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          side: BorderSide(
            color: selected ? primary : theme.colorScheme.outlineVariant,
          ),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: SizedBox(
            width: 72,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title,
                    style: theme.textTheme.labelMedium?.copyWith(
                        color: foreground, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(enabled ? subtitle : 'Tutup',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: foreground)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Field teks yang harus diisi; bila kosong, galatnya "<label> belum diisi".
/// [maxLength] mengikuti batas server supaya kiriman tidak ditolak.
class BookingTextField extends StatelessWidget {
  const BookingTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.maxLength,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final int maxLength;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: TextFormField(
          controller: controller,
          maxLines: maxLines,
          minLines: 1,
          maxLength: maxLength,
          textCapitalization: TextCapitalization.sentences,
          textInputAction:
              maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
          decoration: InputDecoration(
              labelText: label, hintText: hint, counterText: ''),
          validator: (value) => value == null || value.trim().isEmpty
              ? '$label belum diisi'
              : null,
        ),
      );
}
