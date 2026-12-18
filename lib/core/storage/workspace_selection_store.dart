import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The restaurant and branch a user last worked in, per account.
///
/// Holds IDs only, never names, tokens or other data. A remembered ID is a
/// preference: callers must check it against what the API returns before
/// using it, so a stale or foreign ID can never select anything.
class WorkspaceSelection {
  const WorkspaceSelection({this.restaurantId, this.branchIds = const {}});

  final int? restaurantId;

  /// Chosen branch per restaurant ID.
  final Map<int, int> branchIds;

  WorkspaceSelection withRestaurant(int id) =>
      WorkspaceSelection(restaurantId: id, branchIds: branchIds);

  WorkspaceSelection withBranch(int restaurantId, int branchId) =>
      WorkspaceSelection(
        restaurantId: this.restaurantId,
        branchIds: {...branchIds, restaurantId: branchId},
      );

  Map<String, Object?> toJson() => {
        'restaurant_id': restaurantId,
        'branch_ids': {
          for (final e in branchIds.entries) '${e.key}': e.value,
        },
      };

  static WorkspaceSelection fromJson(Object? json) {
    if (json is! Map) return const WorkspaceSelection();
    final branches = json['branch_ids'];
    return WorkspaceSelection(
      restaurantId: json['restaurant_id'] is int
          ? json['restaurant_id'] as int
          : null,
      branchIds: {
        if (branches is Map)
          for (final e in branches.entries)
            if (int.tryParse('${e.key}') != null && e.value is int)
              int.parse('${e.key}'): e.value as int,
      },
    );
  }
}

abstract interface class WorkspaceSelectionStore {
  Future<WorkspaceSelection> read(int userId);
  Future<void> write(int userId, WorkspaceSelection selection);
}

/// A small JSON file in the app support folder. Failures are swallowed: a
/// lost preference only means the default restaurant and branch are shown.
class FileWorkspaceSelectionStore implements WorkspaceSelectionStore {
  FileWorkspaceSelectionStore({Future<Directory> Function()? directory})
      : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;
  static const _name = 'workspace_selection.json';

  Future<File> _file() async =>
      File('${(await _directory()).path}${Platform.pathSeparator}$_name');

  Future<Map<String, Object?>> _all() async {
    try {
      final file = await _file();
      if (!await file.exists()) return {};
      final json = jsonDecode(await file.readAsString());
      return json is Map<String, Object?> ? json : {};
    } on Object {
      return {};
    }
  }

  @override
  Future<WorkspaceSelection> read(int userId) async =>
      WorkspaceSelection.fromJson((await _all())['$userId']);

  @override
  Future<void> write(int userId, WorkspaceSelection selection) async {
    try {
      final all = await _all();
      all['$userId'] = selection.toJson();
      final file = await _file();
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(all), flush: true);
      await temp.rename(file.path);
    } on Object {
      // A preference; losing it is harmless.
    }
  }
}

/// In-memory store for tests.
class MemoryWorkspaceSelectionStore implements WorkspaceSelectionStore {
  final Map<int, WorkspaceSelection> saved = {};

  @override
  Future<WorkspaceSelection> read(int userId) async =>
      saved[userId] ?? const WorkspaceSelection();

  @override
  Future<void> write(int userId, WorkspaceSelection selection) async =>
      saved[userId] = selection;
}
