import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/periods.dart';
import 'branch_menu.dart';
import 'menu_item.dart';

/// The restaurant's menu: items, categories, extras, and what each branch has.
class MenuPage extends StatefulWidget {
  const MenuPage({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  String _tab = 'Items';

  @override
  Widget build(BuildContext context) {
    final path = 'restaurants/${widget.restaurant.id}';
    final canEdit = widget.restaurant.canEditMenu;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tabs(
          labels: const ['Items', 'Categories', 'Extras', 'Branch stock'],
          active: _tab,
          onSelect: (t) => setState(() => _tab = t),
        ),
        const SizedBox(height: 24),
        switch (_tab) {
          'Categories' => _Categories('$path/menu', canEdit),
          'Extras' => _Extras('$path/menu', canEdit),
          'Branch stock' => BranchMenu(widget.restaurant),
          _ => _Items('$path/menu', canEdit),
        },
      ],
    );
  }
}

class _Items extends StatefulWidget {
  const _Items(this.path, this.canEdit);
  final String path;
  final bool canEdit;

  @override
  State<_Items> createState() => _ItemsState();
}

class _ItemsState extends State<_Items> {
  static const _all = 'All categories';
  static const _pageSize = 12;

  /// The API's status for each filter.
  static const _statuses = {
    'All': null,
    'On the menu': 'published',
    'Draft': 'draft',
    'Archived': 'archived',
  };

  final _search = TextEditingController();
  int? _open;
  String _category = _all;
  String _status = 'All';
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() => _page = 0));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      skeleton: const [
        OpsToolbar(title: 'Menu items', actions: [Bone(width: 110)]),
        SizedBox(height: 20),
        Row(children: [
          Expanded(child: Bone(height: 64)),
          SizedBox(width: 16),
          Bone(width: 260, height: 64),
        ]),
        SizedBox(height: 16),
        Align(
            alignment: Alignment.centerLeft,
            child: Bone(width: 320, height: 38)),
        SizedBox(height: 16),
        SkeletonRows(
            count: 6, leading: Bone(width: 44, height: 44)),
      ],
      load: () => Future.wait([
        session.list('${widget.path}/categories'),
        session.list('${widget.path}/items?per_page=100'),
      ]),
      builder: (context, data, reload) {
        final [categories, items] = data;
        if (_open != null) {
          return MenuItemEditor(
            key: ValueKey(_open),
            path: '${widget.path}/items/$_open',
            menuPath: widget.path,
            categories: categories,
            canEdit: widget.canEdit,
            onBack: () {
              setState(() => _open = null);
              reload();
            },
          );
        }
        final names = {
          for (final c in categories) c['id'] as int: c['name'] as String,
        };
        final search = _search.text.trim().toLowerCase();
        final status = _statuses[_status];
        final found = items.where((i) {
          final category = names[i['category_id']] ?? '';
          return (_category == _all || category == _category) &&
              (status == null || i['status'] == status) &&
              '${i['name']} $category'.toLowerCase().contains(search);
        }).toList();
        final pages = (found.length / _pageSize).ceil();
        final page = _page.clamp(0, pages == 0 ? 0 : pages - 1);
        final shown = found.skip(page * _pageSize).take(_pageSize);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpsToolbar(title: 'Menu items', actions: [
              if (widget.canEdit && categories.isNotEmpty)
                PrimaryAction(
                  label: 'Add item',
                  onTap: () async {
                    final id = await showSwivtDialog<int>(context,
                        title: 'Add a menu item',
                        builder: (_) => NewItemForm(widget.path, categories));
                    if (id == null || !mounted) return;
                    setState(() => _open = id);
                  },
                ),
            ]),
            const SizedBox(height: 20),
            if (categories.isEmpty)
              const FormIntro('Add a category first, such as Mains or Drinks.')
            else ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SwivtInput(
                        label: 'Search',
                        controller: _search,
                        hint: 'Item or category',
                        optional: true),
                  ),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 260,
                    child: SwivtSelect(
                      label: 'Category',
                      value: _category,
                      options: [_all, ...names.values],
                      onChanged: (v) => setState(() {
                        _category = v;
                        _page = 0;
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Tabs(
                labels: _statuses.keys.toList(),
                active: _status,
                onSelect: (s) => setState(() {
                  _status = s;
                  _page = 0;
                }),
              ),
              const SizedBox(height: 16),
              RowsPanel(
                empty: items.isEmpty
                    ? 'No items here yet.'
                    : 'No items match. Try another word or filter.',
                rows: [
                  for (final i in shown)
                    LiveRow(
                      leading: MenuPhoto(
                          path: '${widget.path}/items/${i['id']}', item: i),
                      title: i['name'] as String,
                      subtitle: '${names[i['category_id']] ?? ''} · '
                          '${_prices(i)}',
                      trailing: [itemStatus(i)],
                      onTap: () => setState(() => _open = i['id'] as int),
                    ),
                ],
              ),
              Pager(
                  page: page,
                  pages: pages,
                  onPage: (p) => setState(() => _page = p)),
            ],
          ],
        );
      },
    );
  }
}

/// `MWK 4,500`, or `From MWK 4,500` with several sizes.
String _prices(Json item) {
  final prices = [
    for (final v in item['variants'] as List) v['price_minor'] as int,
  ]..sort();
  if (prices.isEmpty) return 'No price';
  return '${prices.length > 1 ? 'From ' : ''}${moneyText(prices.first)}';
}

class _Categories extends StatelessWidget {
  const _Categories(this.path, this.canEdit);
  final String path;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      key: const ValueKey('categories'),
      skeleton: const [
        OpsToolbar(title: 'Categories', actions: [Bone(width: 130)]),
        SizedBox(height: 20),
        SkeletonRows(),
      ],
      load: () => session.list('$path/categories'),
      builder: (context, categories, reload) {
        Future<void> open(String title, Widget Function(Json? c) form,
            [Json? category]) async {
          await editRecord(context,
              title: title,
              form: form,
              record: category,
              path: '$path/categories/${category?['id']}');
          reload();
        }

        Future<void> move(int from, int to) async {
          final order = [...categories];
          order.insert(to, order.removeAt(from));
          await act(
              context,
              () => session.call('POST', '$path/categories/reorder', {
                    'categories': [
                      for (final c in order)
                        {'id': c['id'], 'version': c['version']},
                    ],
                  }));
          reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpsToolbar(title: 'Categories', actions: [
              if (canEdit)
                PrimaryAction(
                    label: 'Add category',
                    onTap: () =>
                        open('Add a category', (c) => _CategoryForm(path, c))),
            ]),
            const SizedBox(height: 20),
            RowsPanel(
              empty: 'No categories yet.',
              rows: [
                for (final (i, c) in categories.indexed)
                  LiveRow(
                    title: c['name'] as String,
                    subtitle: [
                      if (c['description'] != null) '${c['description']}',
                      (c['windows'] as List? ?? const []).isEmpty
                          ? 'Served whenever you’re open'
                          : 'Served at set times',
                    ].join(' · '),
                    trailing: [
                      if (c['is_visible'] != true)
                        const StatusLabel('Hidden', good: false),
                      if (canEdit) ...[
                        IconAction(LucideIcons.arrowUp, 'Move up',
                            i == 0 ? null : () => move(i, i - 1)),
                        IconAction(
                            LucideIcons.arrowDown,
                            'Move down',
                            i == categories.length - 1
                                ? null
                                : () => move(i, i + 1)),
                        IconAction(
                            LucideIcons.clock3,
                            'Serving times',
                            () => open(
                                'When ${c['name']} is served',
                                (latest) => WeekEditor(
                                      closedLabel: 'Not served',
                                      periods: (latest!['windows'] as List? ??
                                              const [])
                                          .cast<Json>(),
                                      onSave: (windows) => session.call(
                                          'PUT',
                                          '$path/categories/${c['id']}/windows',
                                          {
                                            'version': latest['version'],
                                            'windows': windows,
                                          }),
                                    ),
                                c)),
                        IconAction(LucideIcons.trash2, 'Delete ${c['name']}',
                            () async {
                          if (!await confirm(context,
                              title: 'Delete ${c['name']}?',
                              text: 'Only an empty category can be deleted.',
                              action: 'Delete category')) {
                            return;
                          }
                          if (!context.mounted) return;
                          if (await act(
                              context,
                              () => session.call(
                                  'DELETE', '$path/categories/${c['id']}'))) {
                            reload();
                          }
                        }),
                      ],
                    ],
                    onTap: canEdit
                        ? () =>
                            open('Category', (c) => _CategoryForm(path, c), c)
                        : null,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _CategoryForm extends StatefulWidget {
  const _CategoryForm(this.path, this.category);
  final String path;
  final Json? category;

  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> with ApiForm {
  late final _name =
      TextEditingController(text: '${widget.category?['name'] ?? ''}');
  late final _about =
      TextEditingController(text: '${widget.category?['description'] ?? ''}');
  late bool _visible = widget.category?['is_visible'] as bool? ?? true;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Name',
              controller: _name,
              autofocus: true,
              validator: maxLength(80)),
          SwivtInput(
              label: 'Description (optional)',
              controller: _about,
              optional: true,
              validator: maxLength(500)),
          SwivtSwitch('Show to customers', _visible,
              (v) => setState(() => _visible = v)),
          if (error != null) failure(),
          FormSubmit(
            label: 'Save',
            busy: busy,
            onPressed: () => send(() {
              final c = widget.category;
              return SessionScope.read(context).call(
                  c == null ? 'POST' : 'PATCH',
                  '${widget.path}/categories${c == null ? '' : '/${c['id']}'}',
                  {
                    'name': _name.text.trim(),
                    'description': textOrNull(_about),
                    'is_visible': _visible,
                    if (c != null) 'version': c['version'],
                  });
            }),
          ),
        ],
      );
}

/// Groups of extras customers pick from, such as sauces.
class _Extras extends StatelessWidget {
  const _Extras(this.path, this.canEdit);
  final String path;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      key: const ValueKey('extras'),
      skeleton: const [
        OpsToolbar(title: 'Extras', actions: [Bone(width: 110)]),
        SizedBox(height: 20),
        SkeletonRows(),
      ],
      load: () => session.list('$path/modifier-groups?per_page=100'),
      builder: (context, groups, reload) {
        Future<void> edit([Json? group]) async {
          await editRecord(context,
              title: group == null ? 'Add a group of extras' : 'Extras',
              form: (g) => _ExtrasForm(path, g),
              record: group,
              path: '$path/modifier-groups/${group?['id']}');
          reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OpsToolbar(title: 'Extras', actions: [
              if (canEdit) PrimaryAction(label: 'Add group', onTap: edit),
            ]),
            const SizedBox(height: 20),
            RowsPanel(
              empty:
                  'No extras yet. Add a group such as Sauces, then attach it to items.',
              rows: [
                for (final g in groups)
                  LiveRow(
                    title: g['name'] as String,
                    subtitle: '${choiceText(g)} · '
                        '${(g['options'] as List).map((o) => o['name']).join(', ')}',
                    trailing: [
                      Text('On ${g['item_count'] ?? 0} items',
                          style: sans(12, color: SwivtColors.text3)),
                      if (canEdit)
                        IconAction(LucideIcons.trash2, 'Delete ${g['name']}',
                            () async {
                          if (!await confirm(context,
                              title: 'Delete ${g['name']}?',
                              text:
                                  'Take it off every item first, or it can’t be deleted.',
                              action: 'Delete group')) {
                            return;
                          }
                          if (!context.mounted) return;
                          if (await act(
                              context,
                              () => session.call('DELETE',
                                  '$path/modifier-groups/${g['id']}'))) {
                            reload();
                          }
                        }),
                    ],
                    onTap: canEdit ? () => edit(g) : null,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// `Choose 1 to 3`.
String choiceText(Json group) {
  final low = group['min_selections'] as int;
  final high = group['max_selections'] as int;
  if (low == high) return 'Choose $low';
  return low == 0 ? 'Choose up to $high' : 'Choose $low to $high';
}

class _ExtrasForm extends StatefulWidget {
  const _ExtrasForm(this.path, this.group);
  final String path;
  final Json? group;

  @override
  State<_ExtrasForm> createState() => _ExtrasFormState();
}

class _ExtrasFormState extends State<_ExtrasForm> with ApiForm {
  late final _name =
      TextEditingController(text: '${widget.group?['name'] ?? ''}');
  late final _low =
      TextEditingController(text: '${widget.group?['min_selections'] ?? 0}');
  late final _high =
      TextEditingController(text: '${widget.group?['max_selections'] ?? 1}');
  late int? _version = widget.group?['version'] as int?;
  late final _options = [
    for (final o in (widget.group?['options'] as List? ?? const []))
      PricedFields(o as Json),
    if (widget.group == null) PricedFields(),
  ];

  @override
  void dispose() {
    _name.dispose();
    _low.dispose();
    _high.dispose();
    for (final o in _options) {
      o.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final session = SessionScope.read(context);
    final low = int.tryParse(_low.text) ?? 0;
    final details = {
      'name': _name.text.trim(),
      'min_selections': low,
      'max_selections': int.tryParse(_high.text) ?? 1,
    };
    final options = [
      for (final o in _options)
        {
          if (o.id != null) 'id': o.id,
          'name': o.name.text.trim(),
          'price_minor': parseKwacha(o.price.text),
        },
    ];
    await send(() async {
      final group = widget.group;
      if (group == null) {
        await session.call('POST', '${widget.path}/modifier-groups',
            {...details, 'options': options});
        return;
      }
      // Two requests, each moving the version on. The minimum may never pass
      // the number of options, so options go first unless that would break it.
      final path = '${widget.path}/modifier-groups/${group['id']}';
      Future<void> put(String method, String path, Json body) async {
        final reply =
            await session.call(method, path, {...body, 'version': _version});
        _version = (reply['data'] as Json)['version'] as int;
      }

      final optionsFirst = options.length >= (group['min_selections'] as int);
      if (optionsFirst) await put('PUT', '$path/options', {'options': options});
      await put('PATCH', path, details);
      if (!optionsFirst) {
        await put('PUT', '$path/options', {'options': options});
      }
    });
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Group name',
              controller: _name,
              hint: 'Sauces',
              validator: maxLength(80)),
          FormTwo(
            SwivtInput(
                label: 'Choose at least',
                controller: _low,
                numeric: true,
                validator: between(0, 50)),
            SwivtInput(
              label: 'Choose at most',
              controller: _high,
              numeric: true,
              validator: (v) =>
                  between(1, 50)(v) ??
                  (int.parse(v!) < (int.tryParse(_low.text) ?? 0)
                      ? 'Less than the minimum'
                      : null),
            ),
          ),
          PricedList(
              label: 'Options',
              addLabel: 'Add an option',
              rows: _options,
              allowFree: true,
              onChanged: () => setState(() {})),
          if (error != null) failure(),
          FormSubmit(label: 'Save', busy: busy, onPressed: _save),
        ],
      );
}
