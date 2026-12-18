/// Menu data, exactly as swivt-api returns it (`MenuCategoryResource`,
/// `MenuItemResource`, `MenuItemVariantResource`, `ModifierGroupResource`,
/// `ModifierOptionResource`). Prices are integer minor units of the
/// restaurant's currency.
///
/// Every mutable resource carries a `version` for optimistic concurrency:
/// writes send the version they were based on, and the API answers 409
/// `stale_resource` when someone else changed it first.
library;

int? _int(Object? value) => value is num ? value.toInt() : null;

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parse) =>
    value is List
        ? List.unmodifiable(value.whereType<Map<String, dynamic>>().map(parse))
        : const [];

/// `MenuCategoryResource`.
class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.name,
    this.description,
    this.position = 0,
    this.isVisible = true,
    this.version = 1,
  });

  factory MenuCategory.fromJson(Map<String, dynamic> json) => MenuCategory(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        description: json['description'] as String?,
        position: _int(json['position']) ?? 0,
        isVisible: json['is_visible'] as bool? ?? true,
        version: _int(json['version']) ?? 1,
      );

  final int id;
  final String name;
  final String? description;
  final int position;
  final bool isVisible;
  final int version;
}

/// `MenuItemVariantResource`: a portion or size with its own price.
class MenuVariant {
  const MenuVariant({
    required this.id,
    required this.name,
    required this.priceMinor,
    this.description,
    this.isDefault = false,
  });

  factory MenuVariant.fromJson(Map<String, dynamic> json) => MenuVariant(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        description: json['description'] as String?,
        priceMinor: _int(json['price_minor']) ?? 0,
        isDefault: json['is_default'] as bool? ?? false,
      );

  final int id;
  final String name;
  final String? description;
  final int priceMinor;
  final bool isDefault;
}

/// `MenuItemResource.image`. [path] is the protected, bearer-authenticated
/// API path; it cannot be loaded without the token.
class MenuImage {
  const MenuImage({required this.path, this.width, this.height});

  /// Turns the absolute `url` into a path relative to the API base, so the
  /// authenticated client fetches it (and never sends the token elsewhere).
  static MenuImage? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final url = json['url'];
    if (url is! String) return null;
    final marker = url.indexOf('/api/v1/');
    return MenuImage(
      path: marker < 0 ? url : url.substring(marker + '/api/v1/'.length),
      width: _int(json['width']),
      height: _int(json['height']),
    );
  }

  final String path;
  final int? width;
  final int? height;
}

/// `MenuItemResource`.
class MenuItem {
  const MenuItem({
    required this.id,
    required this.categoryId,
    required this.name,
    this.description,
    this.allergenInfo,
    this.status = 'draft',
    this.version = 1,
    this.image,
    this.variants = const [],
    this.firstPublishedAt,
  });

  factory MenuItem.fromJson(Map<String, dynamic> json) => MenuItem(
        id: (json['id'] as num).toInt(),
        categoryId: _int(json['category_id']) ?? 0,
        name: json['name'] as String,
        description: json['description'] as String?,
        allergenInfo: json['allergen_info'] as String?,
        status: json['status'] as String? ?? 'draft',
        version: _int(json['version']) ?? 1,
        image: MenuImage.fromJson(json['image']),
        variants: _list(json['variants'], MenuVariant.fromJson),
        firstPublishedAt: _date(json['first_published_at']),
      );

  final int id;
  final int categoryId;
  final String name;
  final String? description;
  final String? allergenInfo;

  /// `draft`, `published` or `archived`.
  final String status;
  final int version;
  final MenuImage? image;
  final List<MenuVariant> variants;
  final DateTime? firstPublishedAt;

  bool get isPublished => status == 'published';
  bool get isDraft => status == 'draft';
  bool get isArchived => status == 'archived';

  /// Lowest and highest variant price, or null without variants.
  (int, int)? get priceRange {
    if (variants.isEmpty) return null;
    final prices = variants.map((v) => v.priceMinor).toList()..sort();
    return (prices.first, prices.last);
  }

  /// This item with a newer version (e.g. after its variants or modifier
  /// groups were saved, which bump the item's version).
  MenuItem withVersion(int next, {List<MenuVariant>? variants}) => MenuItem(
        id: id,
        categoryId: categoryId,
        name: name,
        description: description,
        allergenInfo: allergenInfo,
        status: status,
        version: next,
        image: image,
        variants: variants ?? this.variants,
        firstPublishedAt: firstPublishedAt,
      );
}

/// `ModifierOptionResource`: an extra with its added price (may be 0).
class ModifierOption {
  const ModifierOption({
    required this.id,
    required this.name,
    required this.priceMinor,
  });

  factory ModifierOption.fromJson(Map<String, dynamic> json) => ModifierOption(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
        priceMinor: _int(json['price_minor']) ?? 0,
      );

  final int id;
  final String name;
  final int priceMinor;
}

/// `ModifierGroupResource`: a set of extras shared across items.
class ModifierGroup {
  const ModifierGroup({
    required this.id,
    required this.name,
    this.description,
    this.minSelections = 0,
    this.maxSelections = 1,
    this.version = 1,
    this.options = const [],
    this.itemCount,
  });

  factory ModifierGroup.fromJson(Map<String, dynamic> json) => ModifierGroup(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        description: json['description'] as String?,
        minSelections: _int(json['min_selections']) ?? 0,
        maxSelections: _int(json['max_selections']) ?? 1,
        version: _int(json['version']) ?? 1,
        options: _list(json['options'], ModifierOption.fromJson),
        itemCount: _int(json['item_count']),
      );

  final int id;
  final String name;
  final String? description;
  final int minSelections;
  final int maxSelections;
  final int version;
  final List<ModifierOption> options;

  /// How many items use it, when the API counted them.
  final int? itemCount;

  bool get isRequired => minSelections > 0;

  /// e.g. "Required · choose 1" or "Optional · up to 3".
  String get rule {
    final choose = minSelections == maxSelections
        ? 'choose $maxSelections'
        : minSelections > 0
            ? 'choose $minSelections to $maxSelections'
            : 'up to $maxSelections';
    return '${isRequired ? 'Required' : 'Optional'} · $choose';
  }
}

/// A restaurant's full menu: categories in order and every item.
class RestaurantMenu {
  const RestaurantMenu({required this.categories, required this.items});

  final List<MenuCategory> categories;
  final List<MenuItem> items;

  String categoryName(int id) =>
      categories.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? '';

  int itemCountIn(int categoryId) =>
      items.where((i) => i.categoryId == categoryId && !i.isArchived).length;
}

/// A variant as sent in a create or replace request.
class VariantDraft {
  const VariantDraft({
    this.id,
    required this.name,
    required this.priceMinor,
    this.description,
    this.isDefault = false,
  });

  final int? id;
  final String name;
  final String? description;
  final int priceMinor;
  final bool isDefault;

  Map<String, Object?> toJson({required bool withId}) => {
        if (withId) 'id': id,
        'name': name,
        'description': description,
        'price_minor': priceMinor,
        'is_default': isDefault,
      };
}

/// A modifier option as sent in a create or replace request.
class OptionDraft {
  const OptionDraft({this.id, required this.name, required this.priceMinor});

  final int? id;
  final String name;
  final int priceMinor;

  Map<String, Object?> toJson({required bool withId}) => {
        if (withId) 'id': id,
        'name': name,
        'price_minor': priceMinor,
      };
}

/// Parses an amount typed in major units ("12,500" or "12500.50") into
/// minor units. Null when it is not a valid non-negative amount with at
/// most two decimals.
int? parseMinor(String text) {
  final s = text.replaceAll(',', '').replaceAll(' ', '').trim();
  final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(s);
  if (m == null) return null;
  final cents = (m.group(2) ?? '').padRight(2, '0');
  return int.parse(m.group(1)!) * 100 + int.parse(cents);
}

/// The inverse of [parseMinor] for an input field: "12500" or "12500.50".
String minorToInput(int minor) {
  final whole = minor ~/ 100;
  final cents = minor % 100;
  return cents == 0 ? '$whole' : '$whole.${cents.toString().padLeft(2, '0')}';
}
