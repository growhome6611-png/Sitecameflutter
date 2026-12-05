import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sitecam_flutter/workspace.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Invalid workspace is not replaced by empty data', () async {
    for (final raw in ['{broken', '{}', '[42]', '[{"id":"p","drawings":null}]']) {
      SharedPreferences.setMockInitialValues({'workspace74': raw});
      final prefs = await SharedPreferences.getInstance();
      final store = LocalWorkspace(prefs)..load();
      expect(store.loadError, isNotNull);
      await expectLater(store.save(), throwsStateError);
      expect(prefs.getString('workspace74'), raw);
    }
  });
  test('Existing workspace stays compatible', () async {
    SharedPreferences.setMockInitialValues({'workspace74':'[{"id":"p","name":"Site","drawings":[]}]'});
    final prefs = await SharedPreferences.getInstance();
    final store = LocalWorkspace(prefs)..load();
    expect(store.loadError, isNull);
    expect(store.projects.single['id'], 'p');
    await store.save();
    expect(prefs.getString('workspace74'), contains('Site'));
  });
}
