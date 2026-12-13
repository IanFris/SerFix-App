import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/core/theme/app_colors.dart';
import 'package:serfix/core/theme/app_theme.dart';
import 'package:serfix/widgets/order_status.dart';
import 'package:serfix/widgets/serfix_components.dart';

/// Rasio kontras WCAG antara dua warna tanpa transparansi.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('SerfixAppBar', () {
    testWidgets('pushed pages get a working back button', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            appBar: const SerfixAppBar(title: 'Beranda'),
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    appBar: SerfixAppBar(title: 'Buku Alamat'),
                  ),
                ),
              ),
              child: const Text('Buka'),
            ),
          ),
        ),
      ));
      expect(find.byType(BackButton), findsNothing);

      await tester.tap(find.text('Buka'));
      await tester.pumpAndSettle();
      expect(find.text('Buku Alamat'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Buku Alamat'), findsNothing);
      expect(find.text('Beranda'), findsOneWidget);
    });

    testWidgets('title sits below the status bar', (tester) async {
      tester.view.padding =
          FakeViewPadding(top: 40 * tester.view.devicePixelRatio);
      addTearDown(tester.view.resetPadding);
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(appBar: SerfixAppBar(title: 'Pengaturan')),
      ));
      expect(tester.getTopLeft(find.text('Pengaturan')).dy,
          greaterThanOrEqualTo(40));
    });
  });

  test('SerfixAvatar uses the first and last initial', () {
    expect(SerfixAvatar.initialsOf('Budi Santoso'), 'BS');
    expect(SerfixAvatar.initialsOf('  siti  nur aisyah '), 'SA');
    expect(SerfixAvatar.initialsOf('Rina'), 'R');
    expect(SerfixAvatar.initialsOf('   '), '?');
  });

  for (final brightness in Brightness.values) {
    final name = brightness.name;
    testWidgets('coloured text stays readable on cards and canvas ($name)',
        (tester) async {
      final theme = brightness == Brightness.light
          ? AppTheme.lightTheme
          : AppTheme.darkTheme;
      final colors = {
        'primary': theme.colorScheme.primary,
        'error': theme.colorScheme.error,
        'muted': theme.colorScheme.onSurfaceVariant,
        'success': AppColors.successOn(brightness),
        'warning': AppColors.warningOn(brightness),
        for (final tone in OrderTone.values)
          'status ${tone.name}': orderToneColor(tone, brightness),
      };
      for (final background in [
        theme.colorScheme.surface,
        theme.scaffoldBackgroundColor,
      ]) {
        colors.forEach((label, color) {
          expect(contrast(color, background), greaterThanOrEqualTo(4.5),
              reason: '$label di mode $name');
        });
      }

      // Layar mengganti latar snackbar dengan merah untuk pesan galat.
      final snackBar = theme.snackBarTheme;
      for (final background in [snackBar.backgroundColor!, AppColors.error]) {
        expect(contrast(snackBar.contentTextStyle!.color!, background),
            greaterThanOrEqualTo(4.5),
            reason: 'teks snackbar di mode $name');
      }
      expect(contrast(snackBar.actionTextColor!, snackBar.backgroundColor!),
          greaterThanOrEqualTo(4.5),
          reason: 'tombol snackbar di mode $name');
    });
  }
}
