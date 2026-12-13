import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';

import 'support/fake_serfix_server.dart';

/// SnackBar menempel di halaman, jadi tertutup lembar bawah dan dialog. Pesan
/// dari dalam keduanya harus tetap terbaca.
void main() {
  Future<void> open(
      WidgetTester tester, void Function(BuildContext) onPressed) async {
    usePhoneView(tester);
    await tester
        .pumpWidget(MaterialApp(home: OpenerPage(onPressed: onPressed)));
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
  }

  testWidgets('an error inside a bottom sheet is shown on top of it',
      (tester) async {
    await open(
      tester,
      (context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (sheetContext) => SizedBox(
          height: 900,
          child: TextButton(
            onPressed: () => showSerfixMessage(
                sheetContext, 'Usulan belum terkirim.',
                error: true),
            child: const Text('Kirim'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Kirim'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Usulan belum terkirim.').hitTestable(), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Usulan belum terkirim.'), findsNothing,
        reason: 'hilang sendiri');
    expect(find.text('Kirim'), findsOneWidget, reason: 'lembarnya tetap ada');
  });

  testWidgets('a newer message replaces the one still on screen',
      (tester) async {
    var count = 0;
    await open(
      tester,
      (context) => showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: TextButton(
            onPressed: () =>
                showSerfixMessage(dialogContext, 'Pesan ke-${++count}'),
            child: const Text('Salin'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Salin'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Salin'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Pesan ke-1'), findsNothing);
    expect(find.text('Pesan ke-2').hitTestable(), findsOneWidget);

    // Diketuk untuk menutupnya lebih cepat.
    await tester.tap(find.text('Pesan ke-2'));
    await tester.pump();
    expect(find.text('Pesan ke-2'), findsNothing);
  });

  testWidgets('without a sheet or dialog it is an ordinary snackbar',
      (tester) async {
    await open(
        tester, (context) => showSerfixMessage(context, 'Kode disalin.'));

    expect(
      find.descendant(
          of: find.byType(SnackBar), matching: find.text('Kode disalin.')),
      findsOneWidget,
    );
  });
}
