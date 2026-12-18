import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage/workspace_selection_store.dart';
import '../data/models/restaurant.dart';
import '../data/repositories/menu_repository.dart';
import '../data/repositories/restaurant_repository.dart';
import 'core_providers.dart';
import 'session_provider.dart';

final restaurantRepositoryProvider = Provider<RestaurantRepository>(
  (ref) => RestaurantRepository(ref.watch(apiClientProvider)),
);

/// Remembers the chosen restaurant and branch per account. Overridden in
/// tests.
final workspaceSelectionStoreProvider = Provider<WorkspaceSelectionStore>(
  (ref) => FileWorkspaceSelectionStore(),
);

/// The signed-in user's restaurants. Reloads when a different user signs in.
final restaurantsProvider = FutureProvider<List<Restaurant>>((ref) async {
  final userId = ref.watch(currentUserProvider.select((u) => u?.id));
  if (userId == null) return const [];
  return ref.watch(restaurantRepositoryProvider).restaurants();
});

/// The user's remembered restaurant and branch. Rebuilt for each account,
/// so one user's choice never applies to another.
class WorkspaceSelectionController extends AsyncNotifier<WorkspaceSelection> {
  int? _userId;

  @override
  Future<WorkspaceSelection> build() async {
    _userId = ref.watch(currentUserProvider.select((u) => u?.id));
    if (_userId == null) return const WorkspaceSelection();
    return ref.read(workspaceSelectionStoreProvider).read(_userId!);
  }

  WorkspaceSelection get _current =>
      state.value ?? const WorkspaceSelection();

  Future<void> selectRestaurant(int restaurantId) =>
      _save(_current.withRestaurant(restaurantId));

  Future<void> selectBranch(int restaurantId, int branchId) =>
      _save(_current.withBranch(restaurantId, branchId));

  Future<void> _save(WorkspaceSelection next) async {
    final userId = _userId;
    state = AsyncData(next);
    if (userId != null) {
      await ref.read(workspaceSelectionStoreProvider).write(userId, next);
    }
  }
}

final workspaceSelectionProvider =
    AsyncNotifierProvider<WorkspaceSelectionController, WorkspaceSelection>(
        WorkspaceSelectionController.new);

/// The restaurant the hub shows: the remembered one if the user still
/// belongs to it, else the first they own, else the first they belong to.
/// Null while loading, on failure, or with no membership.
final currentRestaurantProvider = Provider<Restaurant?>((ref) {
  final restaurants = ref.watch(restaurantsProvider).value;
  if (restaurants == null || restaurants.isEmpty) return null;
  final chosen = ref.watch(workspaceSelectionProvider).value?.restaurantId;
  return restaurants.where((r) => r.id == chosen).firstOrNull ??
      restaurants.where((r) => r.membership?.isOwner ?? false).firstOrNull ??
      restaurants.first;
});

/// The member's abilities in the current restaurant. Navigation hints only.
final currentAccessProvider = Provider<RestaurantAccess>((ref) =>
    ref.watch(currentRestaurantProvider)?.membership?.access ??
    RestaurantAccess.none);

/// Every branch the API returns for the restaurant. The API already limits
/// this to what the member may see.
final branchesProvider =
    FutureProvider.family<List<Branch>, int>((ref, restaurantId) {
  return ref.watch(restaurantRepositoryProvider).branches(restaurantId);
});

/// The branches of the current restaurant this member may work at: the API
/// list, also narrowed to `my_membership.branch_ids` when the membership is
/// branch-scoped (defence in depth; the API is the authority).
final accessibleBranchesProvider =
    Provider<AsyncValue<List<Branch>>>((ref) {
  final restaurant = ref.watch(currentRestaurantProvider);
  if (restaurant == null) return const AsyncData([]);
  final membership = restaurant.membership;
  return ref.watch(branchesProvider(restaurant.id)).whenData((branches) =>
      List.unmodifiable(branches.where(
          (b) => membership == null || membership.coversBranch(b.id))));
});

/// The branch branch-specific work applies to: the remembered one if still
/// accessible, else the first active, else the first. Null with no
/// accessible branch or while loading.
final currentBranchProvider = Provider<Branch?>((ref) {
  final restaurant = ref.watch(currentRestaurantProvider);
  final branches = ref.watch(accessibleBranchesProvider).value;
  if (restaurant == null || branches == null || branches.isEmpty) return null;
  final chosen = ref
      .watch(workspaceSelectionProvider)
      .value
      ?.branchIds[restaurant.id];
  return branches.where((b) => b.id == chosen).firstOrNull ??
      branches.where((b) => b.isActive).firstOrNull ??
      branches.first;
});

final menuProvider =
    FutureProvider.family<RestaurantMenu, int>((ref, restaurantId) {
  return ref.watch(restaurantRepositoryProvider).menu(restaurantId);
});

/// Null when the member's role may not see the team.
final teamProvider = FutureProvider.family<Team?, int>((ref, restaurantId) {
  return ref.watch(restaurantRepositoryProvider).team(restaurantId);
});

final menuRepositoryProvider = Provider<MenuRepository>(
  (ref) => MenuRepository(ref.watch(apiClientProvider)),
);

/// Every modifier group of the restaurant, with options.
final modifierGroupsProvider =
    FutureProvider.family<List<ModifierGroup>, int>((ref, restaurantId) {
  return ref.watch(menuRepositoryProvider).modifierGroups(restaurantId);
});

/// A menu item image's bytes, fetched with the bearer token. Keyed by the
/// item's version too, so a replaced image is fetched again.
final menuImageProvider =
    FutureProvider.autoDispose.family<List<int>, (String, int)>(
        (ref, key) => ref.watch(menuRepositoryProvider).imageBytes(key.$1));
