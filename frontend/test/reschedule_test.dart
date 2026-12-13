import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:serfix/providers/serfix_provider.dart';
import 'package:serfix/screens/serfix/requests/request_schedule.dart';

import 'support/fake_serfix_server.dart';

/// Usulan jadwal hanya bisa dijawab pihak yang tidak mengusulkannya.
void main() {
  late FakeSerfixServer server;

  setUp(() =>
      server = FakeSerfixServer()..requests.add(orderJson(5, 'assigned')));

  void proposalFrom(int userId, String name) =>
      server.replies['/enhancements/index.php?action=reschedules'] = [
        {
          'id': 3,
          'proposed_by': userId,
          'proposer_name': name,
          'proposed_at': '2030-01-15 13:00:00',
          'status': 'pending',
          'reason': 'Pagi ada acara',
        },
      ];

  Future<void> open(WidgetTester tester, String role) async {
    await pumpSignedIn(
      tester,
      signedInAs(role),
      OpenerPage(
        onPressed: (context) {
          final provider = context.read<SerfixProvider>();
          return openRequestReschedule(
              context, provider, provider.requests.single);
        },
      ),
    );
    await tester.tap(find.text('Buka'));
    await settleRequests(tester);
  }

  testWidgets('the customer answers a proposal from the technician',
      (tester) async {
    proposalFrom(9, 'Rudi Hartono');
    await http.runWithClient(() async {
      await open(tester, 'customer');
      expect(find.text('Selasa, 15 Jan 2030, 13.00'), findsOneWidget);
      expect(
          find.text('Usulan Rudi Hartono · Menunggu jawaban\n'
              'Alasan: Pagi ada acara'),
          findsOneWidget);

      await tester.tap(find.text('Setujui'));
      await settleRequests(tester);

      expect(server.postsTo('/enhancements/index.php').single,
          containsPair('decision', 'approved'));
    }, () => server.client);
  });

  testWidgets('nobody answers their own proposal', (tester) async {
    proposalFrom(7, 'Budi Santoso');
    await http.runWithClient(() async {
      await open(tester, 'customer');
      expect(find.textContaining('Usulan Anda · Menunggu jawaban'),
          findsOneWidget);
      expect(find.text('Setujui'), findsNothing);
      expect(find.text('Tolak'), findsNothing);
    }, () => server.client);
  });

  testWidgets('a technician does not answer for the customer', (tester) async {
    proposalFrom(1, 'Sari Admin');
    await http.runWithClient(() async {
      await open(tester, 'technician');
      expect(find.textContaining('Usulan Sari Admin'), findsOneWidget);
      expect(find.text('Setujui'), findsNothing,
          reason: 'usulan admin dijawab pelanggan');
    }, () => server.client);
  });
}
