import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/models/user.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/requests/request_card.dart';
import 'package:serfix/screens/serfix/requests/request_list.dart';
import 'package:serfix/screens/serfix/serfix_helpers.dart';

import 'support/fake_serfix_server.dart';

void main() {
  test('joinFacts skips empty parts instead of leaving a dangling separator',
      () {
    expect(
        joinFacts(['Wonokromo', 'Jl. Darmo 12']), 'Wonokromo · Jl. Darmo 12');
    expect(joinFacts(['', 'Jl. Darmo 12']), 'Jl. Darmo 12');
    expect(joinFacts([null, '  ']), '');
  });

  testWidgets('clearing filters also empties the search box', (tester) async {
    final user = User(
        id: 7, name: 'Budi Santoso', email: 'b@contoh.id', token: 'a' * 64);
    final server = FakeSerfixServer()
      ..requests.add({
        'id': 1,
        'customer_id': 7,
        'customer_name': 'Budi Santoso',
        'category_id': 1,
        'service_name': 'Servis AC',
        'device_name': 'AC Kamar',
        'issue_description': 'Tidak dingin',
        'service_address': 'Jl. Darmo 12',
        'requested_at': '2026-12-14T09:00:00',
        'status': 'requested',
      });
    await http.runWithClient(() async {
      usePhoneView(tester);
      seedSession(user);
      final provider = SerfixProvider(pollInterval: const Duration(hours: 1));
      addTearDown(provider.dispose);
      await tester.runAsync(() async {
        await provider.load(user);
        provider.stopRealtime();
      });
      await tester.pumpWidget(ChangeNotifierProvider<SerfixProvider>.value(
        value: provider,
        child: const MaterialApp(home: Scaffold(body: RequestList())),
      ));
      await tester.pump();
      expect(find.byType(RequestCard), findsOneWidget);
      expect(find.text('Jl. Darmo 12'), findsOneWidget,
          reason: 'tanpa area, alamat tidak diawali pemisah');

      await tester.enterText(find.byType(TextField).first, 'kulkas');
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(RequestCard), findsNothing);

      await tester.tap(find.text('Tampilkan semua pesanan'));
      await tester.pump();
      expect(find.text('kulkas'), findsNothing);
      expect(find.byType(RequestCard), findsOneWidget);
    }, () => server.client);
  });
}
