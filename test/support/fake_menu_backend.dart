import 'dart:async';

import 'package:dio/dio.dart';

import 'fakes.dart';

/// An in-memory swivt-api menu for one restaurant: categories, items with
/// variants, modifier groups and images, with versions and the backend's
/// main rules (stale versions → 409, only drafts deleted, non-empty
/// categories kept). Installs itself as [FakeApi.fallback] and replaces the
/// read-only menu routes of `restaurantApi`.
class FakeMenuBackend {
  FakeMenuBackend(this.api, {this.restaurantId = 3}) {
    api.routes.removeWhere((k, _) => k.contains('restaurants/$restaurantId/menu'));
    api.fallback = _handle;
  }

  final FakeApi api;
  final int restaurantId;

  final categories = <Map<String, dynamic>>[];
  final items = <Map<String, dynamic>>[];
  final groups = <Map<String, dynamic>>[];

  /// Item ID → modifier group IDs it offers.
  final itemGroups = <int, List<int>>{};
  var _nextId = 500;

  /// Set to make the next write to this path answer 409 stale_resource, as
  /// if someone else had just changed it.
  final staleOnce = <String>{};

  Map<String, dynamic> addCategory(String name, {bool visible = true}) {
    final c = {
      'id': _nextId++,
      'name': name,
      'description': null,
      'position': categories.length,
      'is_visible': visible,
      'version': 1,
    };
    categories.add(c);
    return c;
  }

  Map<String, dynamic> addItem(int categoryId, String name,
      {String status = 'draft', int price = 500000}) {
    final id = _nextId++;
    final i = {
      'id': id,
      'category_id': categoryId,
      'name': name,
      'description': null,
      'allergen_info': null,
      'status': status,
      'position': items.length,
      'version': 1,
      'image': null,
      'variants': [
        {
          'id': _nextId++,
          'name': 'Regular',
          'description': null,
          'price_minor': price,
          'is_default': true,
          'position': 0,
        }
      ],
    };
    items.add(i);
    return i;
  }

  Map<String, dynamic> addGroup(String name, List<String> options) {
    final g = {
      'id': _nextId++,
      'name': name,
      'description': null,
      'min_selections': 0,
      'max_selections': 1,
      'is_required': false,
      'version': 1,
      'options': [
        for (final o in options)
          {'id': _nextId++, 'name': o, 'price_minor': 0, 'position': 0}
      ],
      'item_count': 0,
    };
    groups.add(g);
    return g;
  }

  /// JSON body of the last request to `METHOD path`.
  Map<String, dynamic> lastBody(String route) =>
      api.sent(route).last.data as Map<String, dynamic>;

  FutureOr<FakeReply>? _handle(RequestOptions r) {
    final base = 'restaurants/$restaurantId/menu/';
    if (!r.path.startsWith(base)) return null;
    final parts = r.path.substring(base.length).split('/');
    final body = r.data is Map<String, dynamic>
        ? r.data as Map<String, dynamic>
        : <String, dynamic>{};
    final route = '${r.method} ${r.path}';
    if (staleOnce.remove(route)) {
      return FakeReply.json(409, envelope('stale_resource',
          'This was changed by someone else. Reload it and try again.'));
    }

    return switch ((r.method, parts)) {
      ('GET', ['categories']) => _ok(categories),
      ('POST', ['categories']) => _created(_createCategory(body)),
      ('POST', ['categories', 'reorder']) => _reorder(body),
      ('PATCH', ['categories', final id]) =>
        _update(categories, int.parse(id), body),
      ('DELETE', ['categories', final id]) => _deleteCategory(int.parse(id)),
      ('GET', ['items']) => FakeReply.json(200, {
          'data': items,
          'meta': {'current_page': 1, 'last_page': 1},
        }),
      ('POST', ['items']) => _created(_createItem(body)),
      ('GET', ['items', final id]) => _ok(_find(items, int.parse(id))),
      ('PATCH', ['items', final id]) => _update(items, int.parse(id), body),
      ('DELETE', ['items', final id]) => _deleteItem(int.parse(id)),
      ('POST', ['items', final id, final action]) when action != 'image' =>
        _itemAction(int.parse(id), action, body),
      ('PUT', ['items', final id, 'variants']) =>
        _variants(int.parse(id), body),
      ('GET', ['items', final id, 'modifier-groups']) =>
        _itemGroupsReply(int.parse(id)),
      ('PUT', ['items', final id, 'modifier-groups']) =>
        _setItemGroups(int.parse(id), body),
      ('POST', ['items', final id, 'image']) => _upload(int.parse(id), r),
      ('DELETE', ['items', final id, 'image']) =>
        _removeImage(int.parse(id), body),
      ('GET', ['items', _, 'image']) => FakeReply(200, 'PNGDATA'),
      ('GET', ['modifier-groups']) => FakeReply.json(200, {
          'data': groups,
          'meta': {'current_page': 1, 'last_page': 1},
        }),
      ('POST', ['modifier-groups']) => _created(_createGroup(body)),
      ('PATCH', ['modifier-groups', final id]) =>
        _update(groups, int.parse(id), body),
      ('PUT', ['modifier-groups', final id, 'options']) =>
        _options(int.parse(id), body),
      ('DELETE', ['modifier-groups', final id]) => _deleteGroup(int.parse(id)),
      _ => null,
    };
  }

  static FakeReply _ok(Object data) => FakeReply.json(200, {'data': data});
  static FakeReply _created(Object data) => FakeReply.json(201, {'data': data});
  static FakeReply _conflict(String code, String message) =>
      FakeReply.json(409, envelope(code, message));

  Map<String, dynamic> _find(List<Map<String, dynamic>> list, int id) =>
      list.firstWhere((e) => e['id'] == id);

  FakeReply? _checkVersion(Map<String, dynamic> record, Map body) =>
      body['version'] != record['version']
          ? _conflict('stale_resource',
              'This was changed by someone else. Reload it and try again.')
          : null;

  Map<String, dynamic> _createCategory(Map body) {
    final c = addCategory(body['name'] as String,
        visible: body['is_visible'] as bool? ?? true);
    c['description'] = body['description'];
    return c;
  }

  FakeReply _update(List<Map<String, dynamic>> list, int id, Map body) {
    final record = _find(list, id);
    final stale = _checkVersion(record, body);
    if (stale != null) return stale;
    if (body['name'] == '') {
      return FakeReply.json(422, {
        'message': 'The name field must have a value.',
        'code': 'validation_failed',
        'errors': {
          'name': ['The name field must have a value.']
        },
      });
    }
    for (final e in body.entries) {
      if (e.key != 'version') record[e.key as String] = e.value;
    }
    record['version'] = (record['version'] as int) + 1;
    return _ok(record);
  }

  FakeReply _reorder(Map body) {
    final order = (body['categories'] as List).cast<Map>();
    for (final entry in order) {
      final stale = _checkVersion(_find(categories, entry['id'] as int), entry);
      if (stale != null) return stale;
    }
    final sorted = [
      for (final entry in order) _find(categories, entry['id'] as int)
    ];
    categories
      ..clear()
      ..addAll(sorted);
    for (var i = 0; i < categories.length; i++) {
      categories[i]['position'] = i;
      categories[i]['version'] = (categories[i]['version'] as int) + 1;
    }
    return _ok(categories);
  }

  FakeReply _deleteCategory(int id) {
    if (items.any((i) => i['category_id'] == id && i['status'] != 'archived')) {
      return _conflict('category_not_empty',
          'Move or archive the items of this category before deleting it.');
    }
    categories.removeWhere((c) => c['id'] == id);
    return FakeReply(204);
  }

  Map<String, dynamic> _createItem(Map body) {
    final i = addItem(body['category_id'] as int, body['name'] as String);
    i['description'] = body['description'];
    i['allergen_info'] = body['allergen_info'];
    i['variants'] = [
      for (final v in (body['variants'] as List).cast<Map>())
        {...v, 'id': _nextId++, 'position': 0}
    ];
    return i;
  }

  FakeReply _deleteItem(int id) {
    if (_find(items, id)['status'] != 'draft') {
      return _conflict('item_not_draft',
          'Only draft items can be deleted. Archive this item instead.');
    }
    items.removeWhere((i) => i['id'] == id);
    return FakeReply(204);
  }

  FakeReply _itemAction(int id, String action, Map body) {
    final item = _find(items, id);
    final stale = _checkVersion(item, body);
    if (stale != null) return stale;
    switch (action) {
      case 'publish':
        item['status'] = 'published';
      case 'archive':
        item['status'] = 'archived';
      case 'move':
        item['category_id'] = body['category_id'];
    }
    item['version'] = (item['version'] as int) + 1;
    return _ok(item);
  }

  FakeReply _variants(int id, Map body) {
    final item = _find(items, id);
    final stale = _checkVersion(item, body);
    if (stale != null) return stale;
    item['variants'] = [
      for (final v in (body['variants'] as List).cast<Map>())
        {...v, 'id': v['id'] ?? _nextId++, 'position': 0}
    ];
    item['version'] = (item['version'] as int) + 1;
    return _ok({
      'item_id': id,
      'version': item['version'],
      'variants': item['variants'],
    });
  }

  FakeReply _itemGroupsReply(int id) => _ok({
        'item_id': id,
        'version': _find(items, id)['version'],
        'modifier_groups': [
          for (final g in itemGroups[id] ?? const <int>[]) _find(groups, g)
        ],
      });

  FakeReply _setItemGroups(int id, Map body) {
    final item = _find(items, id);
    final stale = _checkVersion(item, body);
    if (stale != null) return stale;
    itemGroups[id] = (body['modifier_group_ids'] as List).cast<int>();
    item['version'] = (item['version'] as int) + 1;
    return _itemGroupsReply(id);
  }

  FakeReply _upload(int id, RequestOptions r) {
    final item = _find(items, id);
    final form = r.data as FormData;
    final version =
        int.parse(form.fields.firstWhere((f) => f.key == 'version').value);
    if (version != item['version']) {
      return _conflict('stale_resource', 'Changed by someone else.');
    }
    item['image'] = {
      'url': 'https://api.duma.test/api/v1/restaurants/$restaurantId/menu/items/$id/image',
      'public_url': null,
      'width': 800,
      'height': 600,
    };
    item['version'] = version + 1;
    return _ok(item);
  }

  FakeReply _removeImage(int id, Map body) {
    final item = _find(items, id);
    final stale = _checkVersion(item, body);
    if (stale != null) return stale;
    item['image'] = null;
    item['version'] = (item['version'] as int) + 1;
    return _ok(item);
  }

  Map<String, dynamic> _createGroup(Map body) {
    final g = addGroup(body['name'] as String, const []);
    g['description'] = body['description'];
    g['min_selections'] = body['min_selections'];
    g['max_selections'] = body['max_selections'];
    g['options'] = [
      for (final o in (body['options'] as List).cast<Map>())
        {...o, 'id': _nextId++, 'position': 0}
    ];
    return g;
  }

  FakeReply _options(int id, Map body) {
    final g = _find(groups, id);
    final stale = _checkVersion(g, body);
    if (stale != null) return stale;
    g['options'] = [
      for (final o in (body['options'] as List).cast<Map>())
        {...o, 'id': o['id'] ?? _nextId++, 'position': 0}
    ];
    g['version'] = (g['version'] as int) + 1;
    return _ok({
      'modifier_group_id': id,
      'version': g['version'],
      'options': g['options'],
    });
  }

  FakeReply _deleteGroup(int id) {
    groups.removeWhere((g) => g['id'] == id);
    return FakeReply(204);
  }
}
