import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/shared/widgets/async_view.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/data_table.dart';
import 'package:duma_desktop/shared/widgets/pagination.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:duma_desktop/shared/widgets/toast.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'categories_tab.dart';
import 'item_editor.dart';
import 'modifier_groups_tab.dart';

const _filters = ['All', 'Published', 'Draft', 'Archived'];
const _pageSize = 12;

/// Badge colour for a menu item status (`draft`, `published`, `archived`).
BadgeTone menuItemTone(String status) => switch (status) {
      'published' => BadgeTone.positive,
      'draft' => BadgeTone.waiting,
      _ => BadgeTone.neutral,
    };

enum MenuTab {
  items('Items'),
  categories('Categories'),
  modifiers('Modifier groups');

  const MenuTab(this.label);
  final String label;
}

/// The restaurant's menu: items, categories and modifier groups.
///
/// Editing is offered when the member's abilities include `manage_menu`
/// (a hint; the backend authorizes every write and a refusal is shown).
/// The menu is restaurant-wide; per-branch availability needs branches and
/// is not part of this page yet.
class MenuPage extends ConsumerStatefulWidget {
  const MenuPage({super.key});

  @override
  ConsumerState<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends ConsumerState<MenuPage> {
  final _search = TextEditingController();
  MenuTab _tab = MenuTab.items;
  String _filter = 'All';
  int _page = 1;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<MenuItem> _filtered(RestaurantMenu menu) {
    final q = _search.text.trim().toLowerCase();
    return menu.items.where((item) {
      if (_filter != 'All' && item.status != _filter.toLowerCase()) {
        return false;
      }
      if (q.isEmpty) return true;
      return '${item.name} ${menu.categoryName(item.categoryId)}'
          .toLowerCase()
          .contains(q);
    }).toList();
  }

  Future<void> _openItem(Restaurant restaurant, RestaurantMenu menu,
      [MenuItem? item]) async {
    final saved = await openItemEditor(
      context,
      restaurantId: restaurant.id,
      currency: restaurant.currency ?? '',
      categories: menu.categories,
      item: item,
    );
    if (saved && mounted && item != null) {
      showToast(context, 'Changes saved', tone: ToastTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = ref.watch(currentRestaurantProvider);
    if (restaurant == null) return const NoRestaurantPanel();
    final canManage =
        ref.watch(currentAccessProvider).can(RestaurantAbility.manageMenu);

    return AsyncView<RestaurantMenu>(
      value: ref.watch(menuProvider(restaurant.id)),
      loading: 'Loading the menu',
      onRetry: () => ref.invalidate(menuProvider(restaurant.id)),
      data: (menu) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tabs(restaurant, menu, canManage),
          const SizedBox(height: 16),
          switch (_tab) {
            MenuTab.items => _items(restaurant, menu, canManage),
            MenuTab.categories => CategoriesTab(
                restaurantId: restaurant.id, menu: menu, canManage: canManage),
            MenuTab.modifiers => ModifierGroupsTab(
                restaurantId: restaurant.id,
                currency: restaurant.currency ?? '',
                canManage: canManage),
          },
        ],
      ),
    );
  }

  Widget _tabs(Restaurant restaurant, RestaurantMenu menu, bool canManage) =>
      Row(
        children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(SwivtRadius.control),
              border: Border.all(color: SwivtColors.lineStrong),
            ),
            child: Row(
              children: [
                for (final t in MenuTab.values)
                  Semantics(
                    button: true,
                    selected: _tab == t,
                    child: Tap(
                      key: ValueKey(t),
                      onTap: () => setState(() => _tab = t),
                      color: _tab == t ? SwivtColors.raised : Colors.white,
                      hoverColor:
                          _tab == t ? SwivtColors.raised : SwivtColors.surface,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 9),
                      child: Text(
                          switch (t) {
                            MenuTab.items => 'Items · ${menu.items.length}',
                            MenuTab.categories =>
                              'Categories · ${menu.categories.length}',
                            MenuTab.modifiers => t.label,
                          },
                          style: sans(13,
                              weight: FontWeight.w500,
                              color: _tab == t
                                  ? SwivtColors.ink
                                  : SwivtColors.text2)),
                    ),
                  ),
              ],
            ),
          ),
          const Spacer(),
          if (canManage && _tab == MenuTab.items && menu.categories.isNotEmpty)
            PrimaryAction(
              key: const ValueKey('item-new'),
              label: 'New item',
              onTap: () => _openItem(restaurant, menu),
            ),
        ],
      );

  Widget _items(Restaurant restaurant, RestaurantMenu menu, bool canManage) {
    if (menu.categories.isEmpty) {
      return Panel(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 48),
        child: Column(
          children: [
            const Icon(LucideIcons.utensilsCrossed,
                size: 24, color: SwivtColors.text3),
            const SizedBox(height: 12),
            Text('Start your menu with a category',
                style: sans(15, weight: FontWeight.w500)),
            const SizedBox(height: 6),
            Text(
                'Categories group your items, for example Grills, Sides and '
                'Drinks. Every item belongs to one.',
                textAlign: TextAlign.center,
                style: sans(13, color: SwivtColors.text3, height: 1.6)),
            if (canManage) ...[
              const SizedBox(height: 20),
              PrimaryAction(
                key: const ValueKey('first-category'),
                label: 'Create a category',
                onTap: () => openCategoryEditor(context,
                    restaurantId: restaurant.id),
              ),
            ],
          ],
        ),
      );
    }
    if (menu.items.isEmpty) {
      return EmptyPanel(
        icon: LucideIcons.utensilsCrossed,
        title: 'No menu items yet',
        message: canManage
            ? 'Use New item to add your first dish. It starts as a draft, '
                'so customers only see it once you publish it.'
            : 'Nothing has been added to this menu yet.',
      );
    }

    final currency = restaurant.currency ?? '';
    final slice = PageSlice.of(_filtered(menu), _page, _pageSize);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: DumaTable<MenuItem>(
              rows: slice.items,
              rowKey: (item) => ValueKey('menu-item-${item.id}'),
              onTap: canManage
                  ? (item) => _openItem(restaurant, menu, item)
                  : null,
              columns: [
                DumaColumn(
                    label: 'Item',
                    flex: 14,
                    cell: (item) => Row(
                          children: [
                            if (item.image != null) ...[
                              const Icon(LucideIcons.image,
                                  size: 14, color: SwivtColors.text3),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                                child:
                                    DumaColumn.text(item.name, strong: true)),
                          ],
                        )),
                DumaColumn(
                    label: 'Category',
                    flex: 11,
                    cell: (item) =>
                        DumaColumn.text(menu.categoryName(item.categoryId))),
                DumaColumn(
                    label: 'Price',
                    flex: 9,
                    cell: (item) => DumaColumn.text(_price(item, currency),
                        strong: true)),
                DumaColumn(
                    label: 'Status',
                    flex: 7,
                    cell: (item) => Align(
                          alignment: Alignment.centerLeft,
                          child: StatusBadge(statusLabel(item.status),
                              tone: menuItemTone(item.status)),
                        )),
              ],
              empty: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(children: [
                  Text('No items match these filters',
                      style: sans(12, color: SwivtColors.text3)),
                  const SizedBox(height: 12),
                  TextAction(
                    label: 'Clear filters',
                    icon: null,
                    onTap: () => setState(() {
                      _search.clear();
                      _filter = 'All';
                      _page = 1;
                    }),
                  ),
                ]),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: SwivtColors.line))),
            child: Pagination(
              page: slice.page,
              pageCount: slice.pageCount,
              total: slice.total,
              onPage: (p) => setState(() => _page = p),
            ),
          ),
        ],
      ),
    );
  }

  static String _price(MenuItem item, String currency) {
    final range = item.priceRange;
    if (range == null) return '—';
    final (low, high) = range;
    return low == high
        ? formatMinor(low, currency)
        : 'From ${formatMinor(low, currency)}';
  }

  Widget _toolbar() => Container(
        padding: const EdgeInsets.all(16),
        decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: SwivtColors.line))),
        child: SizedBox(
          height: 36,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(SwivtRadius.control),
                    border: Border.all(color: SwivtColors.lineStrong),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.search,
                          size: 16, color: SwivtColors.text3),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('menu-search'),
                          controller: _search,
                          style: sans(13),
                          onChanged: (_) => setState(() => _page = 1),
                          decoration: InputDecoration.collapsed(
                            hintText: 'Search items or categories...',
                            hintStyle: sans(13, color: SwivtColors.text3),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(SwivtRadius.control),
                  border: Border.all(color: SwivtColors.lineStrong),
                ),
                child: Row(
                  children: [
                    for (final f in _filters)
                      Tap(
                        key: ValueKey('menu-filter-$f'),
                        onTap: () => setState(() {
                          _filter = f;
                          _page = 1;
                        }),
                        color: _filter == f ? SwivtColors.raised : Colors.white,
                        hoverColor: _filter == f
                            ? SwivtColors.raised
                            : SwivtColors.surface,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Center(
                          child: Text(f,
                              style: sans(12,
                                  weight: FontWeight.w500,
                                  color: _filter == f
                                      ? SwivtColors.ink
                                      : SwivtColors.text2)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
