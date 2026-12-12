import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart' show GoogleFonts;

import 'app_colors.dart';

/// Satu keluarga font, Plus Jakarta Sans, dengan hierarki dari ukuran dan
/// ketebalan, bukan dari campuran beberapa font.
abstract final class AppTypography {
  static TextTheme textTheme(Brightness brightness) {
    final light = brightness == Brightness.light;
    final ink = light ? AppColors.neutral900 : AppColors.darkInk;
    final muted = light ? AppColors.neutral600 : AppColors.darkMuted;
    TextStyle font({
      required double size,
      required double height,
      FontWeight weight = FontWeight.w400,
      double letterSpacing = 0,
      Color? color,
    }) =>
        GoogleFonts.plusJakartaSans(
          fontSize: size,
          height: height,
          fontWeight: weight,
          letterSpacing: letterSpacing,
          color: color ?? ink,
        );

    return TextTheme(
      displayLarge: font(
          size: 32, height: 1.15, weight: FontWeight.w800, letterSpacing: -1),
      headlineSmall: font(
          size: 26, height: 1.2, weight: FontWeight.w800, letterSpacing: -0.6),
      titleLarge: font(
          size: 22, height: 1.25, weight: FontWeight.w800, letterSpacing: -0.4),
      titleMedium: font(size: 18, height: 1.35, weight: FontWeight.w700),
      titleSmall: font(size: 16, height: 1.35, weight: FontWeight.w700),
      bodyLarge: font(size: 16, height: 1.5),
      bodyMedium: font(size: 14, height: 1.5),
      bodySmall: font(size: 12.5, height: 1.45, color: muted),
      labelLarge: font(size: 14, height: 1.3, weight: FontWeight.w700),
      labelMedium:
          font(size: 12, height: 1.3, weight: FontWeight.w600, color: muted),
      labelSmall:
          font(size: 11, height: 1.3, weight: FontWeight.w600, color: muted),
    );
  }

  /// Angka tabular (lebar sama) agar harga dan jam rata saat disusun.
  static TextStyle? figures(TextStyle? style) => style?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}
