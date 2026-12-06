import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:serfix/services/session_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only successfully synced mutations are removed', () async {
    SharedPreferences.setMockInitialValues({});
    await SessionService.queueSerfixMutation({
      'id': 'one',
      'endpoint': 'http://example.test/api',
      'payload': {'action': 'save'},
    });
    await SessionService.queueSerfixMutation({
      'id': 'two',
      'endpoint': 'http://example.test/api',
      'payload': {'action': 'delete'},
    });

    await SessionService.removeSerfixMutations({'one'});

    final remaining = await SessionService.getSerfixMutations();
    expect(remaining.map((item) => item['id']), ['two']);
  });

  test('malformed mutation storage is ignored safely', () async {
    SharedPreferences.setMockInitialValues({
      'serfix_offline_mutations': '{not-json',
    });

    expect(await SessionService.getSerfixMutations(), isEmpty);
  });
}
