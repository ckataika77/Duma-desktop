import 'dart:io';

import 'package:duma_desktop/core/storage/workspace_selection_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('duma_sel'));
  tearDown(() => dir.delete(recursive: true));

  test('round-trips per user and keeps users apart', () async {
    final store = FileWorkspaceSelectionStore(directory: () async => dir);
    await store.write(
        7, const WorkspaceSelection().withRestaurant(3).withBranch(3, 31));
    await store.write(8, const WorkspaceSelection().withRestaurant(4));

    final again = FileWorkspaceSelectionStore(directory: () async => dir);
    final seven = await again.read(7);
    expect(seven.restaurantId, 3);
    expect(seven.branchIds, {3: 31});
    expect((await again.read(8)).restaurantId, 4);
    expect((await again.read(9)).restaurantId, isNull);
  });

  test('a corrupt or missing file reads as no selection', () async {
    final store = FileWorkspaceSelectionStore(directory: () async => dir);
    expect((await store.read(7)).restaurantId, isNull);
    File('${dir.path}${Platform.pathSeparator}workspace_selection.json')
        .writeAsStringSync('{not json');
    expect((await store.read(7)).branchIds, isEmpty);
  });

  test('bad values are dropped, not trusted', () {
    final s = WorkspaceSelection.fromJson({
      'restaurant_id': 'x',
      'branch_ids': {'3': 31, 'y': 2, '4': 'z'},
    });
    expect(s.restaurantId, isNull);
    expect(s.branchIds, {3: 31});
  });
}
