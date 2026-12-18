import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../models/menu.dart';

/// Menu management against swivt-api `restaurants/{id}/menu/*`.
///
/// Every update sends the `version` it was based on; a 409
/// `stale_resource` [ApiException] means someone else changed it first and
/// the caller must reload before trying again. Nothing here retries a
/// write.
class MenuRepository {
  MenuRepository(this._api);

  final ApiClient _api;

  String _base(int restaurantId) => 'restaurants/$restaurantId/menu';

  // Categories

  /// `POST .../categories`. New categories go last.
  Future<MenuCategory> createCategory(
    int restaurantId, {
    required String name,
    String? description,
    bool isVisible = true,
  }) async =>
      _data(
          await _api.postJson('${_base(restaurantId)}/categories', data: {
            'name': name,
            'description': description,
            'is_visible': isVisible,
          }),
          MenuCategory.fromJson);

  /// `PATCH .../categories/{id}`.
  Future<MenuCategory> updateCategory(
    int restaurantId,
    MenuCategory category, {
    required String name,
    String? description,
    required bool isVisible,
  }) async =>
      _data(
          await _api.sendJson(
              'PATCH', '${_base(restaurantId)}/categories/${category.id}',
              data: {
                'name': name,
                'description': description,
                'is_visible': isVisible,
                'version': category.version,
              }),
          MenuCategory.fromJson);

  /// `DELETE .../categories/{id}`. 409 `category_not_empty` while it holds
  /// draft or published items.
  Future<void> deleteCategory(int restaurantId, int categoryId) =>
      _api.delete('${_base(restaurantId)}/categories/$categoryId');

  /// `POST .../categories/reorder` with every category in the new order.
  Future<List<MenuCategory>> reorderCategories(
      int restaurantId, List<MenuCategory> ordered) async {
    final json = await _api.postJson('${_base(restaurantId)}/categories/reorder',
        data: {
          'categories': [
            for (final c in ordered) {'id': c.id, 'version': c.version}
          ],
        });
    return _listOf(json, MenuCategory.fromJson);
  }

  // Items

  /// `GET .../items/{id}`: the latest version, e.g. after a conflict.
  Future<MenuItem> item(int restaurantId, int itemId) async => _data(
      await _api.getJson('${_base(restaurantId)}/items/$itemId'),
      MenuItem.fromJson);

  /// `POST .../items`: a new draft with at least one variant.
  Future<MenuItem> createItem(
    int restaurantId, {
    required int categoryId,
    required String name,
    String? description,
    String? allergenInfo,
    required List<VariantDraft> variants,
  }) async =>
      _data(
          await _api.postJson('${_base(restaurantId)}/items', data: {
            'category_id': categoryId,
            'name': name,
            'description': description,
            'allergen_info': allergenInfo,
            'variants': [for (final v in variants) v.toJson(withId: false)],
          }),
          MenuItem.fromJson);

  /// `PATCH .../items/{id}`: name, description and allergen information.
  Future<MenuItem> updateItem(
    int restaurantId,
    MenuItem item, {
    required String name,
    String? description,
    String? allergenInfo,
  }) async =>
      _data(
          await _api.sendJson('PATCH', '${_base(restaurantId)}/items/${item.id}',
              data: {
                'name': name,
                'description': description,
                'allergen_info': allergenInfo,
                'version': item.version,
              }),
          MenuItem.fromJson);

  /// `PUT .../items/{id}/variants`: replaces every variant. Keeps the IDs
  /// of variants that stay. Returns the item with its new version.
  Future<MenuItem> replaceVariants(
      int restaurantId, MenuItem item, List<VariantDraft> variants) async {
    final json = await _api.sendJson(
        'PUT', '${_base(restaurantId)}/items/${item.id}/variants',
        data: {
          'version': item.version,
          'variants': [for (final v in variants) v.toJson(withId: true)],
        });
    return _data(json, (d) {
      final version = (d['version'] as num).toInt();
      return item.withVersion(version,
          variants: (d['variants'] as List)
              .whereType<Map<String, dynamic>>()
              .map(MenuVariant.fromJson)
              .toList());
    });
  }

  /// `POST .../items/{id}/move` to another category.
  Future<MenuItem> moveItem(int restaurantId, MenuItem item, int categoryId) =>
      _itemAction(restaurantId, item, 'move', {'category_id': categoryId});

  /// `POST .../items/{id}/publish`: makes it visible to customers.
  Future<MenuItem> publishItem(int restaurantId, MenuItem item) =>
      _itemAction(restaurantId, item, 'publish');

  /// `POST .../items/{id}/archive`: hides it; it can be published again.
  Future<MenuItem> archiveItem(int restaurantId, MenuItem item) =>
      _itemAction(restaurantId, item, 'archive');

  /// `DELETE .../items/{id}`. Only drafts (409 `item_not_draft`).
  Future<void> deleteItem(int restaurantId, int itemId) =>
      _api.delete('${_base(restaurantId)}/items/$itemId');

  Future<MenuItem> _itemAction(int restaurantId, MenuItem item, String action,
          [Map<String, Object?> extra = const {}]) async =>
      _data(
          await _api.postJson(
              '${_base(restaurantId)}/items/${item.id}/$action',
              data: {'version': item.version, ...extra}),
          MenuItem.fromJson);

  // Images

  /// The item's image bytes. The URL is protected, so it goes through the
  /// authenticated client.
  Future<List<int>> imageBytes(String path) => _api.getBytes(path);

  /// `POST .../items/{id}/image` (multipart field `image`; JPEG, PNG or
  /// WebP up to 5 MB). Replaces any current image.
  Future<MenuItem> uploadImage(
    int restaurantId,
    MenuItem item, {
    required List<int> bytes,
    required String filename,
    required String mimeType,
    ProgressCallback? onProgress,
  }) async {
    final form = FormData.fromMap({
      'version': '${item.version}',
      'image': MultipartFile.fromBytes(bytes,
          filename: filename, contentType: DioMediaType.parse(mimeType)),
    });
    return _data(
        await _api.postMultipart('${_base(restaurantId)}/items/${item.id}/image',
            data: form, onSendProgress: onProgress),
        MenuItem.fromJson);
  }

  /// `DELETE .../items/{id}/image`.
  Future<MenuItem> removeImage(int restaurantId, MenuItem item) async => _data(
      await _api.deleteJson('${_base(restaurantId)}/items/${item.id}/image',
          data: {'version': item.version}),
      MenuItem.fromJson);

  // Modifier groups

  /// Every modifier group with its options (all pages, 100 per page).
  Future<List<ModifierGroup>> modifierGroups(int restaurantId) async {
    final groups = <ModifierGroup>[];
    for (var page = 1;; page++) {
      final json = await _api.getJson('${_base(restaurantId)}/modifier-groups',
          query: {'per_page': 100, 'page': page});
      groups.addAll(_listOf(json, ModifierGroup.fromJson));
      final meta = json['meta'];
      final last = meta is Map ? meta['last_page'] : null;
      if (last is! num || page >= last.toInt()) break;
    }
    return List.unmodifiable(groups);
  }

  Future<ModifierGroup> createModifierGroup(
    int restaurantId, {
    required String name,
    String? description,
    required int minSelections,
    required int maxSelections,
    required List<OptionDraft> options,
  }) async =>
      _data(
          await _api.postJson('${_base(restaurantId)}/modifier-groups', data: {
            'name': name,
            'description': description,
            'min_selections': minSelections,
            'max_selections': maxSelections,
            'options': [for (final o in options) o.toJson(withId: false)],
          }),
          ModifierGroup.fromJson);

  /// `PATCH .../modifier-groups/{id}`: name, description, selection limits.
  Future<ModifierGroup> updateModifierGroup(
    int restaurantId,
    ModifierGroup group, {
    required String name,
    String? description,
    required int minSelections,
    required int maxSelections,
  }) async =>
      _data(
          await _api.sendJson(
              'PATCH', '${_base(restaurantId)}/modifier-groups/${group.id}',
              data: {
                'name': name,
                'description': description,
                'min_selections': minSelections,
                'max_selections': maxSelections,
                'version': group.version,
              }),
          ModifierGroup.fromJson);

  /// `PUT .../modifier-groups/{id}/options`: replaces every option. Returns
  /// the new group version.
  Future<int> replaceOptions(
      int restaurantId, ModifierGroup group, List<OptionDraft> options) async {
    final json = await _api.sendJson(
        'PUT', '${_base(restaurantId)}/modifier-groups/${group.id}/options',
        data: {
          'version': group.version,
          'options': [for (final o in options) o.toJson(withId: true)],
        });
    return _data(json, (d) => (d['version'] as num).toInt());
  }

  Future<void> deleteModifierGroup(int restaurantId, int groupId) =>
      _api.delete('${_base(restaurantId)}/modifier-groups/$groupId');

  /// `GET .../items/{id}/modifier-groups`: the groups the item offers, in
  /// order, and the item's version.
  Future<(int, List<ModifierGroup>)> itemModifierGroups(
      int restaurantId, int itemId) async {
    final json = await _api
        .getJson('${_base(restaurantId)}/items/$itemId/modifier-groups');
    return _data(json, _itemGroups);
  }

  /// `PUT .../items/{id}/modifier-groups`: the groups the item offers, in
  /// order. Returns the item's new version.
  Future<(int, List<ModifierGroup>)> replaceItemModifierGroups(
      int restaurantId, MenuItem item, List<int> groupIds) async {
    final json = await _api.sendJson(
        'PUT', '${_base(restaurantId)}/items/${item.id}/modifier-groups',
        data: {'version': item.version, 'modifier_group_ids': groupIds});
    return _data(json, _itemGroups);
  }

  static (int, List<ModifierGroup>) _itemGroups(Map<String, dynamic> d) => (
        (d['version'] as num).toInt(),
        (d['modifier_groups'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ModifierGroup.fromJson)
            .toList(),
      );

  static T _data<T>(
      Map<String, dynamic> json, T Function(Map<String, dynamic>) parse) {
    try {
      return parse(json['data'] as Map<String, dynamic>);
    } on Object {
      throw ApiException.unexpectedResponse();
    }
  }

  static List<T> _listOf<T>(
      Map<String, dynamic> json, T Function(Map<String, dynamic>) parse) {
    try {
      return (json['data'] as List)
          .whereType<Map<String, dynamic>>()
          .map(parse)
          .toList();
    } on Object {
      throw ApiException.unexpectedResponse();
    }
  }
}
