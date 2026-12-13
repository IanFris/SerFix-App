import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/core/theme/app_theme.dart';
import 'package:serfix/screens/onboarding/onboarding_screen.dart';

import 'support/fake_serfix_server.dart';

void main() {
  late int completed;

  Future<void> pumpOnboarding(WidgetTester tester,
      {Brightness brightness = Brightness.light,
      Future<void> Function()? onComplete}) async {
    usePhoneView(tester);
    completed = 0;
    await tester.pumpWidget(MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.lightTheme
          : AppTheme.darkTheme,
      home: OnboardingScreen(
        onComplete: onComplete ?? () async => completed++,
      ),
    ));
    await tester.pump();
  }

  for (final brightness in Brightness.values) {
    testWidgets(
        'walks through three steps, then completes (${brightness.name})',
        (tester) async {
      await pumpOnboarding(tester, brightness: brightness);

      expect(find.text('Langkah 1 dari 3'), findsOneWidget);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(find.text('Langkah 2 dari 3'), findsOneWidget);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(find.text('Langkah 3 dari 3'), findsOneWidget);
      expect(completed, 0);

      await tester.tap(find.text('Mulai pakai SerFix'));
      await tester.pump();
      expect(completed, 1);
    });
  }

  testWidgets('can be skipped from the first step', (tester) async {
    await pumpOnboarding(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pump();
    expect(completed, 1);
  });

  testWidgets('a failed save lets the user try again', (tester) async {
    await pumpOnboarding(tester,
        onComplete: () async => throw Exception('penyimpanan penuh'));
    await tester.tap(find.text('Lewati'));
    await tester.pump();

    expect(find.text('Belum bisa dilanjutkan. Coba tekan sekali lagi.'),
        findsOneWidget);
    final skip =
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Lewati'));
    expect(skip.onPressed, isNotNull);
  });
}
