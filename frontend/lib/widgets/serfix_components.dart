import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shimmer/shimmer.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';

class SerfixAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SerfixAppBar({
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(AppSpacing.appBarHeight);

  @override
  Widget build(BuildContext context) {
    // Seperti AppBar bawaan: halaman yang dibuka di atas halaman lain
    // otomatis mendapat tombol kembali bila tidak diberi [leading].
    final leading = this.leading ??
        ((ModalRoute.of(context)?.canPop ?? false) ? const BackButton() : null);
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      // Scaffold memberi tinggi ekstra setinggi status bar; isi header
      // harus berada di bawahnya.
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x4),
          child: Row(
            children: [
              if (leading != null) ...[
                leading,
                const SizedBox(width: AppSpacing.x2),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }
}

/// Tanda merek SerFix: kotak warna utama polos berisi ikon perkakas, tanpa
/// gradien. Dipakai di header, splash, login, dan onboarding agar identitas
/// visualnya satu.
class SerfixBrandMark extends StatelessWidget {
  const SerfixBrandMark({this.size = AppSpacing.appLogoSize, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Dekoratif: nama "SerFix" selalu tampil di sebelahnya.
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: Icon(
          Icons.handyman_rounded,
          color: colors.onPrimary,
          size: size * 0.56,
        ),
      ),
    );
  }
}

/// Avatar inisial untuk orang (pelanggan, teknisi, staf). Inisial membawa
/// informasi tentang siapa orangnya; ikon generik di dalam lingkaran tidak.
class SerfixAvatar extends StatelessWidget {
  const SerfixAvatar({required this.name, this.radius = 22, super.key});

  final String name;
  final double radius;

  /// "Budi Santoso" → "BS", "Rina" → "R", kosong → "?".
  static String initialsOf(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    String first(String word) =>
        String.fromCharCode(word.runes.first).toUpperCase();
    return parts.length == 1
        ? first(parts.first)
        : '${first(parts.first)}${first(parts.last)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Nama orangnya selalu tertulis di sebelah avatar.
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: colors.primary.withValues(alpha: 0.14),
        foregroundColor: theme.brightness == Brightness.light
            ? AppColors.secondary
            : colors.primary,
        child: Text(
          initialsOf(name),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: radius * 0.68,
          ),
        ),
      ),
    );
  }
}

class SerfixPrimaryButton extends StatefulWidget {
  const SerfixPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.expand = true,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool expand;

  @override
  State<SerfixPrimaryButton> createState() => _SerfixPrimaryButtonState();
}

class _SerfixPrimaryButtonState extends State<SerfixPrimaryButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null && !widget.isLoading;
    final button = Listener(
      onPointerDown: enabled ? (_) => setState(() => _isPressed = true) : null,
      onPointerUp: enabled ? (_) => setState(() => _isPressed = false) : null,
      onPointerCancel:
          enabled ? (_) => setState(() => _isPressed = false) : null,
      child: AnimatedScale(
        scale: _isPressed ? 0.98 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: SizedBox(
          height: AppSpacing.buttonHeight,
          width: widget.expand ? double.infinity : null,
          child: FilledButton(
            onPressed: enabled
                ? () {
                    unawaited(HapticFeedback.selectionClick());
                    widget.onPressed!();
                  }
                : null,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: widget.isLoading
                  ? SizedBox(
                      key: const ValueKey('loading'),
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.onPrimary,
                      ),
                    )
                  : Row(
                      key: const ValueKey('label'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.icon != null) ...[
                          Icon(widget.icon, size: 19),
                          const SizedBox(width: AppSpacing.x2),
                        ],
                        Text(widget.label),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );

    return button;
  }
}

class SerfixStatusBadge extends StatelessWidget {
  const SerfixStatusBadge({
    required this.label,
    required this.color,
    this.icon,
    super.key,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        constraints:
            const BoxConstraints(minHeight: AppSpacing.statusBadgeHeight),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x3,
          vertical: AppSpacing.x1,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: AppSpacing.x1),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      );
}

class SerfixBottomNavItem {
  const SerfixBottomNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class SerfixBottomNavigation extends StatelessWidget {
  const SerfixBottomNavigation({
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<SerfixBottomNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final borderColor = Theme.of(context).brightness == Brightness.light
        ? AppColors.neutral200
        : AppColors.darkBorder;
    final unselectedColor = Theme.of(context).brightness == Brightness.light
        ? AppColors.neutral500
        : AppColors.neutral300;
    return SafeArea(
      top: false,
      minimum: EdgeInsets.zero,
      child: Container(
        height: AppSpacing.bottomNavigationHeight,
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(top: BorderSide(color: borderColor)),
        ),
        child: Row(
          children: List.generate(items.length, (index) {
            final item = items[index];
            final selected = selectedIndex == index;
            final color = selected ? colors.primary : unselectedColor;
            return Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                label: item.label,
                child: InkWell(
                  onTap: () {
                    unawaited(HapticFeedback.selectionClick());
                    onSelected(index);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.x1,
                      vertical: AppSpacing.x2,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          selected ? item.selectedIcon : item.icon,
                          size: AppSpacing.iconMedium,
                          color: color,
                        ),
                        const SizedBox(height: AppSpacing.x1),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelMedium?.copyWith(
                                    color: color,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// Keadaan kosong: judul yang menjelaskan, pesan tentang langkah berikutnya,
/// dan (bila ada) tombol untuk melakukannya. Tanpa ilustrasi dekoratif;
/// [icon] opsional bila membantu mengenali konteksnya.
class SerfixEmptyState extends StatelessWidget {
  const SerfixEmptyState({
    required this.title,
    required this.message,
    this.icon,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String message;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = this.icon;
    final actionLabel = this.actionLabel;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.x6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 32, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: AppSpacing.x3),
            ],
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.x2),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.x4),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel)),
            ],
          ],
        ),
      ),
    );
  }
}

class SerfixSkeleton extends StatelessWidget {
  const SerfixSkeleton({
    this.height = 16,
    this.width,
    this.radius = AppSpacing.radiusSm,
    super.key,
  });

  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) => Shimmer.fromColors(
        baseColor: Theme.of(context).brightness == Brightness.light
            ? AppColors.neutral100
            : AppColors.darkBorder,
        highlightColor: Theme.of(context).brightness == Brightness.light
            ? Colors.white
            : AppColors.darkSurface,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.light
                ? AppColors.neutral100
                : AppColors.darkBorder,
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      );
}

class SerfixBottomSheetFrame extends StatelessWidget {
  const SerfixBottomSheetFrame({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.x4),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: AppSpacing.dragHandleWidth,
                  height: AppSpacing.dragHandleHeight,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x4),
              child,
            ],
          ),
        ),
      );
}

class SerfixInputField extends StatelessWidget {
  const SerfixInputField({
    required this.label,
    this.hint,
    this.controller,
    this.validator,
    this.keyboardType,
    this.maxLines = 1,
    this.prefixIcon,
    super.key,
  });

  final String label;
  final String? hint;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final int maxLines;
  final Widget? prefixIcon;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        validator: validator,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: prefixIcon,
          alignLabelWithHint: maxLines > 1,
        ),
      );
}
