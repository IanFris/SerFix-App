import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_typography.dart';

abstract final class AppTheme {
  /// Gaya status bar & navigation bar yang kontras dengan tema:
  /// ikon gelap untuk tema terang, ikon terang untuk tema gelap.
  static SystemUiOverlayStyle overlayStyle(Brightness brightness) =>
      (brightness == Brightness.light
              ? SystemUiOverlayStyle.dark
              : SystemUiOverlayStyle.light)
          .copyWith(statusBarColor: Colors.transparent);

  static ThemeData get lightTheme => _buildTheme(Brightness.light);

  static ThemeData get darkTheme => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final canvas = isLight ? AppColors.neutral50 : AppColors.darkCanvas;
    final surface = isLight ? Colors.white : AppColors.darkSurface;
    final border = isLight ? AppColors.neutral200 : AppColors.darkBorder;
    final text = isLight ? AppColors.neutral900 : AppColors.darkInk;
    final muted = isLight ? AppColors.neutral600 : AppColors.darkMuted;
    final primary = isLight ? AppColors.primary : AppColors.accent;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
      primary: primary,
      onPrimary: isLight ? Colors.white : AppColors.neutral900,
      secondary: isLight ? AppColors.secondary : AppColors.accent,
      onSecondary: isLight ? Colors.white : AppColors.neutral900,
      surface: surface,
      onSurface: text,
      // Dialog, menu, banner, dan pemilih tanggal memakai peran warna ini.
      // Tanpa diisi, warnanya merah muda turunan dari seedColor.
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest:
          isLight ? AppColors.neutral100 : AppColors.darkSurfaceHigh,
      error: isLight ? AppColors.error : AppColors.darkError,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      cardColor: surface,
      textTheme: AppTypography.textTheme(brightness),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.textTheme(brightness).titleMedium,
        systemOverlayStyle: overlayStyle(brightness),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: BorderSide(color: border),
        ),
        margin: EdgeInsets.zero,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        // Latar gelap di kedua mode: teks terang tetap terbaca saat layar
        // mengganti latarnya dengan AppColors.error.
        backgroundColor: isLight ? AppColors.neutral900 : AppColors.neutral800,
        actionTextColor: AppColors.accent,
        // Turunan textTheme: SnackBar tidak menggabungkan gaya bawaan, jadi
        // TextStyle polos akan jatuh ke font sistem.
        contentTextStyle: AppTypography.textTheme(brightness).bodyMedium?.copyWith(
          color: isLight ? Colors.white : AppColors.darkInk,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        floatingLabelBehavior: FloatingLabelBehavior.auto,
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x4,
          vertical: AppSpacing.x4,
        ),
        border: _inputBorder(border),
        enabledBorder: _inputBorder(border),
        focusedBorder: _inputBorder(primary, width: 1.6),
        errorBorder: _inputBorder(scheme.error),
        focusedErrorBorder: _inputBorder(scheme.error, width: 1.6),
        hintStyle: TextStyle(color: muted, fontSize: 14),
        labelStyle: TextStyle(color: muted, fontSize: 14),
        errorStyle: TextStyle(
          color: scheme.error,
          fontWeight: FontWeight.w600,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: isLight ? Colors.white : AppColors.neutral900,
          minimumSize: const Size(0, AppSpacing.tapTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: AppTypography.textTheme(brightness).labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          textStyle: AppTypography.textTheme(brightness).labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: isLight ? Colors.white : AppColors.neutral900,
          disabledBackgroundColor:
              isLight ? AppColors.neutral200 : AppColors.darkBorder,
          disabledForegroundColor: muted,
          elevation: 0,
          minimumSize: const Size(0, AppSpacing.buttonHeight),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x6,
            vertical: AppSpacing.x3,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: AppTypography.textTheme(brightness).labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: BorderSide(color: border, width: 1.2),
          minimumSize: const Size(0, AppSpacing.tapTarget),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: AppTypography.textTheme(brightness).labelLarge,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: primary.withValues(alpha: 0.12),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : muted,
          );
        }),
      ),
      // Bawaannya hampir tanpa jarak atas, jadi teks tiga baris menempel ke
      // tepi.
      bannerTheme: const MaterialBannerThemeData(
        padding: EdgeInsetsDirectional.fromSTEB(
            AppSpacing.x4, AppSpacing.x3, AppSpacing.x2, AppSpacing.x3),
      ),
      dialogTheme: DialogThemeData(
        // Lebih rapat ke tepi dari bawaan (40) supaya label isian tidak
        // terpotong di HP kecil.
        insetPadding: const EdgeInsets.all(AppSpacing.x6),
        titleTextStyle: AppTypography.textTheme(brightness).titleLarge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        // Lebih kecil dari bawaan supaya "Tanggal Mulai – Tanggal Selesai"
        // tidak terpotong.
        rangePickerHeaderHeadlineStyle:
            AppTypography.textTheme(brightness).titleSmall,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        // Pegangan yang sama di semua lembar, tanda bisa ditutup dengan
        // menggeser ke bawah.
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        dragHandleSize:
            const Size(AppSpacing.dragHandleWidth, AppSpacing.dragHandleHeight),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: isLight ? Colors.white : AppColors.neutral900,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(color: color, width: width),
      );
}
