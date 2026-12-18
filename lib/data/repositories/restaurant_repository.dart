import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/restaurant.dart';

/// Read access to the signed-in member's restaurants
/// (swivt-api `routes/api.php`, `restaurants/*`).
class RestaurantRepository {
  RestaurantRepository(this._api);

  final ApiClient _api;

  /// `GET /restaurants`: every restaurant the user belongs to, by name,
  /// with `my_membership`.
  Future<List<Restaurant>> restaurants() async {
    final json = await _api.getJson('restaurants');
    return _list(json, Restaurant.fromJson);
  }

  /// `GET /restaurants/{id}/branches`: the branches this member may see.
  Future<List<Branch>> branches(int restaurantId) async {
    final json = await _api.getJson('restaurants/$restaurantId/branches');
    return _list(json, Branch.fromJson);
  }

  /// `GET /restaurants/{id}/menu/categories` and every page of
  /// `GET /restaurants/{id}/menu/items` (at most 100 per page).
  Future<RestaurantMenu> menu(int restaurantId) async {
    final categories = _list(
        await _api.getJson('restaurants/$restaurantId/menu/categories'),
        MenuCategory.fromJson)
      ..sort((a, b) => a.position.compareTo(b.position));

    final items = <MenuItem>[];
    for (var page = 1;; page++) {
      final json = await _api.getJson('restaurants/$restaurantId/menu/items',
          query: {'per_page': 100, 'page': page});
      items.addAll(_list(json, MenuItem.fromJson));
      final meta = json['meta'];
      final last = meta is Map ? meta['last_page'] : null;
      if (last is! num || page >= last.toInt()) break;
    }
    return RestaurantMenu(
        categories: List.unmodifiable(categories),
        items: List.unmodifiable(items));
  }

  /// `GET /restaurants/{id}/members` and `.../invitations`.
  ///
  /// Returns null when this member's role may not manage staff (403).
  Future<Team?> team(int restaurantId) async {
    try {
      final members = _list(
          await _api.getJson('restaurants/$restaurantId/members'),
          TeamMember.fromJson);
      final invitations = _list(
          await _api.getJson('restaurants/$restaurantId/invitations'),
          Invitation.fromJson);
      return Team(members: members, invitations: invitations);
    } on ApiException catch (e) {
      if (e.statusCode == 403) return null;
      rethrow;
    }
  }

  static List<T> _list<T>(
      Map<String, dynamic> json, T Function(Map<String, dynamic>) parse) {
    try {
      return (json['data'] as List)
          .whereType<Map<String, dynamic>>()
          .map(parse)
          .toList();
    } on ApiException {
      rethrow;
    } on Object {
      throw ApiException.unexpectedResponse();
    }
  }
}
