import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';

StatusLabel itemStatus(Json item) => StatusLabel(
    switch (item['status']) {
      'published' => 'On the menu',
      'draft' => 'Draft',
      _ => 'Archived',
    },
    good: item['status'] == 'published');

/// The newest version of the item seen so far, shared by the parts of the
/// editor. A part can be saved while the page is still reloading after another,
/// so the version on the page may be behind.
class _Version {
  int _newest = 0;

  /// Goes up when the page brings a change made by someone else. The forms are
  /// keyed on it, so they start again from that instead of saving over it.
  int others = 0;

  void loaded(Json item) {
    if (_newest != 0 && (item['version'] as int) > _newest) others++;
    seen(item);
  }

  void seen(Json item) => _newest = max(_newest, item['version'] as int);

  Future<void> change(Session session, String method, String path,
      [Json body = const {}]) async {
    final reply =
        await session.call(method, path, {...body, 'version': _newest});
    seen(reply['data'] as Json);
  }
}

/// An item's photo, which only members may see until it is published.
class MenuPhoto extends StatelessWidget {
  const MenuPhoto(
      {super.key, required this.path, required this.item, this.size = 44});
  final String path;
  final Json item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(SwivtRadius.control),
      child: Container(
        width: size,
        height: size,
        color: SwivtColors.raised,
        child: item['image'] == null
            ? const Icon(LucideIcons.utensilsCrossed,
                size: 20, color: SwivtColors.text3)
            : Image.network(
                // The version makes a replaced photo load again.
                '${session.api.baseUrl}/api/v1/$path/image?v=${item['version']}',
                headers: session.imageHeaders,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox()),
      ),
    );
  }
}

/// A name and price being edited: a size of an item, or an extra.
class PricedFields {
  PricedFields([Json? j])
      : id = j?['id'] as int?,
        description = j?['description'] as String?,
        isDefault = j?['is_default'] == true,
        name = TextEditingController(text: '${j?['name'] ?? ''}'),
        price = TextEditingController(
            text: j == null ? '' : kwachaText(j['price_minor'] as int));

  final int? id;
  final String? description;
  bool isDefault;
  final TextEditingController name;
  final TextEditingController price;

  Json get variantJson => {
        if (id != null) 'id': id,
        'name': name.text.trim(),
        'description': description,
        'price_minor': parseKwacha(price.text),
        'is_default': isDefault,
      };

  void dispose() {
    name.dispose();
    price.dispose();
  }
}

/// Edits a list of names and prices.
class PricedList extends StatelessWidget {
  const PricedList({
    super.key,
    required this.label,
    required this.addLabel,
    required this.rows,
    required this.onChanged,
    this.allowFree = false,
    this.hasDefault = false,
  });
  final String label;
  final String addLabel;
  final List<PricedFields> rows;
  final VoidCallback onChanged;

  /// Whether a price of 0 is fine.
  final bool allowFree;

  /// Whether one row is picked for the customer to start with.
  final bool hasDefault;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  sans(16, weight: FontWeight.w500, color: SwivtColors.text2)),
          const SizedBox(height: 8),
          for (final r in rows)
            Padding(
              key: ObjectKey(r),
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasDefault) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: IconAction(
                          r.isDefault
                              ? LucideIcons.circleDot
                              : LucideIcons.circle,
                          'Picked first', () {
                        for (final x in rows) {
                          x.isDefault = identical(x, r);
                        }
                        onChanged();
                      }),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    flex: 3,
                    child: PlainInput(
                      controller: r.name,
                      hint: 'Name',
                      validator: (v) {
                        final name = v!.trim().toLowerCase();
                        if (name.isEmpty) return 'Add a name';
                        return rows.any((x) =>
                                !identical(x, r) &&
                                x.name.text.trim().toLowerCase() == name)
                            ? 'Used twice'
                            : maxLength(hasDefault ? 60 : 80)(v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: PlainInput(
                      controller: r.price,
                      hint: 'MWK',
                      validator: (v) {
                        final minor = parseKwacha(v!);
                        return minor == null || (minor == 0 && !allowFree)
                            ? 'Add a price'
                            : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: IconAction(
                        LucideIcons.x,
                        'Remove',
                        rows.length == 1
                            ? null
                            : () async {
                                final name = r.name.text.trim();
                                if (name.isNotEmpty ||
                                    r.price.text.trim().isNotEmpty) {
                                  if (!await confirm(context,
                                      title:
                                          'Remove ${name.isEmpty ? 'this one' : name}?',
                                      text:
                                          'Customers won’t see this change until you save.',
                                      action: 'Remove',
                                      keep: 'Keep it')) {
                                    return;
                                  }
                                  if (!context.mounted) return;
                                }
                                rows.remove(r);
                                if (hasDefault && r.isDefault) {
                                  rows.first.isDefault = true;
                                }
                                onChanged();
                              }),
                  ),
                ],
              ),
            ),
          TextAction(
            label: addLabel,
            icon: LucideIcons.plus,
            size: 16,
            onTap: () {
              rows.add(PricedFields());
              onChanged();
            },
          ),
        ],
      );
}

const _photoRules = 'JPG, PNG or WebP, at least 400 × 300, up to 5 MB';
const _photoBytes = 5 * 1024 * 1024;

/// Creates a draft item, with a photo if one was picked. Closes with its id.
class NewItemForm extends StatefulWidget {
  const NewItemForm(this.path, this.categories, {super.key});
  final String path;
  final List<Json> categories;

  @override
  State<NewItemForm> createState() => _NewItemFormState();
}

class _NewItemFormState extends State<NewItemForm> with ApiForm {
  final _name = TextEditingController();
  final _price = TextEditingController();
  late String _category = widget.categories.first['name'] as String;
  UploadFile? _photo;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (busy) return;
    final file = await pickFile(imageExtensions);
    if (file == null || !mounted) return;
    final fits = file.bytes.length <= _photoBytes;
    setState(() {
      error = fits ? null : 'That photo is over 5 MB. Pick a smaller one';
      if (fits) _photo = file;
    });
  }

  /// The API takes a photo only for an item that exists. When it refuses the
  /// photo the item stays, and its page opens to try another.
  Future<void> _sendPhoto(
      Session session, ScaffoldMessengerState messenger, Json item) async {
    final photo = _photo;
    if (photo == null) return;
    try {
      await session.upload('${widget.path}/items/${item['id']}/image', 'image',
          photo, {'version': '${item['version']}'});
    } catch (e) {
      showToast(messenger,
          'The item was added, but not its photo. ${apiErrorText(e)}');
    }
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Name',
              controller: _name,
              autofocus: true,
              validator: maxLength(120)),
          SwivtSelect(
            label: 'Category',
            value: _category,
            options: [for (final c in widget.categories) c['name'] as String],
            onChanged: (v) => setState(() => _category = v),
          ),
          MoneyInput(
              label: 'Price (MWK)', controller: _price, allowZero: false),
          _PhotoField(
            photo: _photo,
            onPick: _pick,
            onRemove: () => setState(() => _photo = null),
          ),
          const FormIntro(
              'It starts as a draft. You can add sizes and extras before putting it on the menu.'),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Add item',
            busy: busy,
            onPressed: () {
              int? id;
              final session = SessionScope.read(context);
              final messenger = ScaffoldMessenger.of(context);
              send(() async {
                final reply =
                    await session.call('POST', '${widget.path}/items', {
                  'name': _name.text.trim(),
                  'category_id': widget.categories
                      .firstWhere((c) => c['name'] == _category)['id'],
                  'variants': [
                    {
                      'name': 'Regular',
                      'price_minor': parseKwacha(_price.text),
                      'is_default': true,
                    },
                  ],
                });
                final item = reply['data'] as Json;
                id = item['id'] as int;
                await _sendPhoto(session, messenger, item);
              }, then: () => Navigator.of(context).pop(id));
            },
          ),
        ],
      );
}

/// Picks a photo that is sent later, and shows it meanwhile.
class _PhotoField extends StatelessWidget {
  const _PhotoField(
      {required this.photo, required this.onPick, required this.onRemove});
  final UploadFile? photo;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    const empty = Icon(LucideIcons.image, size: 22, color: SwivtColors.text3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Photo (optional)',
            style: sans(16, weight: FontWeight.w500, color: SwivtColors.text2)),
        const SizedBox(height: 8),
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(SwivtRadius.control),
              child: Container(
                width: 64,
                height: 64,
                color: SwivtColors.raised,
                child: photo == null
                    ? empty
                    : Image.memory(photo.bytes,
                        fit: BoxFit.cover,
                        cacheWidth: 256,
                        errorBuilder: (_, _, _) => empty),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(photo?.name ?? _photoRules,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: sans(16, color: SwivtColors.text3, height: 1.4)),
            ),
            const SizedBox(width: 12),
            OutlineAction(
                label: photo == null ? 'Choose' : 'Change', onTap: onPick),
            if (photo != null) ...[
              const SizedBox(width: 6),
              IconAction(LucideIcons.x, 'Remove the photo', onRemove),
            ],
          ],
        ),
      ],
    );
  }
}

/// Everything about one item. Each part saves on its own.
class MenuItemEditor extends StatefulWidget {
  const MenuItemEditor({
    super.key,
    required this.path,
    required this.menuPath,
    required this.categories,
    required this.canEdit,
    required this.onBack,
  });
  final String path;
  final String menuPath;
  final List<Json> categories;
  final bool canEdit;
  final VoidCallback onBack;

  @override
  State<MenuItemEditor> createState() => _MenuItemEditorState();
}

class _MenuItemEditorState extends State<MenuItemEditor> {
  final _version = _Version();

  String get path => widget.path;
  bool get canEdit => widget.canEdit;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextAction(
              label: 'All items',
              icon: LucideIcons.cornerUpLeft,
              size: 16,
              onTap: widget.onBack),
        ),
        const SizedBox(height: 14),
        ApiView(
          skeleton: const [
            OpsToolbar(title: 'The menu item', actions: [Bone(width: 140)]),
            SizedBox(height: 24),
            SkeletonRows(count: 1, leading: Bone(width: 72, height: 72)),
            SizedBox(height: 24),
            SkeletonForm(),
          ],
          load: () async => (
            item: await session.one(path),
            groups: await session.list('${widget.menuPath}/modifier-groups?per_page=100'),
            chosen: await session.one('$path/modifier-groups'),
          ),
          builder: (context, data, reload) =>
              _build(context, session, data.item, data.groups, data.chosen,
                  reload),
        ),
      ],
    );
  }

  Widget _build(BuildContext context, Session session, Json item,
      List<Json> groups, Json chosen, Future<void> Function() reload) {
    _version.loaded(item);
    final status = item['status'];
    Future<void> run(Future<void> Function() request, String done) async {
      await act(context, request, done: done);
      reload();
    }

    Future<void> step(String action, String done) => run(
        () => _version.change(session, 'POST', '$path/$action'),
        done);

    void saved() {
      showToast(ScaffoldMessenger.of(context), 'Saved');
      reload();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(title: item['name'] as String, actions: [
          itemStatus(item),
          if (canEdit && status == 'draft')
            OutlineAction(
              label: 'Delete',
              onTap: () async {
                if (!await confirm(context,
                    title: 'Delete ${item['name']}?',
                    text: 'This draft will be gone for good.',
                    action: 'Delete item')) {
                  return;
                }
                if (!context.mounted) return;
                if (await act(context, () => session.call('DELETE', path),
                    done: 'Item deleted')) {
                  widget.onBack();
                }
              },
            ),
          if (canEdit && status == 'published')
            OutlineAction(
                label: 'Take off the menu',
                onTap: () async {
                  if (!await confirm(context,
                      title: 'Take ${item['name']} off the menu?',
                      text: 'Customers can’t order it at any branch until you put it back.',
                      action: 'Take it off',
                      keep: 'Keep it on')) {
                    return;
                  }
                  if (!context.mounted) return;
                  await step('archive', 'Taken off the menu');
                }),
          if (canEdit && status != 'published')
            PrimaryAction(
                label: 'Put on the menu',
                icon: LucideIcons.check,
                onTap: () => step('publish', 'Now on the menu')),
        ]),
        const SizedBox(height: 24),
        RowsPanel(rows: [
          LiveRow(
            leading: MenuPhoto(path: path, item: item, size: 72),
            title: 'Photo',
            subtitle: item['image'] == null
                ? 'None yet. $_photoRules'
                : '',
            trailing: [
              if (canEdit) ...[
                OutlineAction(
                  label: item['image'] == null ? 'Add' : 'Replace',
                  onTap: () async {
                    final file = await pickFile(imageExtensions);
                    if (file == null || !context.mounted) return;
                    await run(() async {
                      final reply = await session.upload('$path/image',
                          'image', file, {'version': '${_version._newest}'});
                      _version.seen(reply['data'] as Json);
                    }, 'Photo saved');
                  },
                ),
                if (item['image'] != null)
                  OutlineAction(
                    label: 'Remove',
                    onTap: () async {
                      if (!await confirm(context,
                          title: 'Remove the photo?',
                          text: 'To have it back you need to add it again.',
                          action: 'Remove photo',
                          keep: 'Keep photo')) {
                        return;
                      }
                      if (!context.mounted) return;
                      await run(
                          () =>
                              _version.change(session, 'DELETE', '$path/image'),
                          'Photo removed');
                    },
                  ),
              ],
            ],
          ),
        ]),
        const SizedBox(height: 20),
        if (canEdit)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.all(24),
                  child: _DetailsForm(
                      key: ValueKey(_version.others),
                      path,
                      item,
                      widget.categories,
                      _version,
                      saved,
                      reload),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Panel(
                      padding: const EdgeInsets.all(24),
                      child: _SizesForm(
                          // New sizes get their ids from the API.
                          key: ValueKey([
                            _version.others,
                            for (final v in item['variants'] as List) v['id'],
                          ].join(',')),
                          path,
                          item,
                          _version,
                          saved,
                          reload),
                    ),
                    const SizedBox(height: 20),
                    Panel(
                      padding: const EdgeInsets.all(24),
                      child: _ItemExtrasForm(
                          key: ValueKey(_version.others),
                          path,
                          groups,
                          chosen,
                          _version,
                          saved,
                          reload),
                    ),
                  ],
                ),
              ),
            ],
          )
        else
          RowsPanel(rows: [
            for (final v in (item['variants'] as List).cast<Json>())
              LiveRow(title: v['name'] as String, trailing: [
                Text(moneyText(v['price_minor'] as int), style: sans(16)),
              ]),
          ]),
      ],
    );
  }
}

class _DetailsForm extends StatefulWidget {
  const _DetailsForm(this.path, this.item, this.categories, this.version,
      this.onSaved, this.onLatest,
      {super.key});
  final String path;
  final Json item;
  final List<Json> categories;
  final _Version version;
  final VoidCallback onSaved;
  final VoidCallback onLatest;

  @override
  State<_DetailsForm> createState() => _DetailsFormState();
}

class _DetailsFormState extends State<_DetailsForm> with ApiForm {
  late final _name = _text('name');
  late final _about = _text('description');
  late final _allergens = _text('allergen_info');
  late int _category = widget.item['category_id'] as int;

  TextEditingController _text(String f) =>
      TextEditingController(text: '${widget.item[f] ?? ''}');

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    _allergens.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final session = SessionScope.read(context);
    await send(() async {
      await widget.version.change(session, 'PATCH', widget.path, {
        'name': _name.text.trim(),
        'description': textOrNull(_about),
        'allergen_info': textOrNull(_allergens),
      });
      if (_category != widget.item['category_id']) {
        await widget.version.change(session, 'POST', '${widget.path}/move',
            {'category_id': _category});
      }
    }, then: widget.onSaved);
  }

  @override
  Widget build(BuildContext context) {
    final names = {
      for (final c in widget.categories) c['id'] as int: c['name'] as String,
    };
    return ProductForm(
      formKey: formKey,
      children: [
        Text('Details', style: sans(18, weight: FontWeight.w500)),
        SwivtInput(
            label: 'Name', controller: _name, validator: maxLength(120)),
        SwivtSelect(
          label: 'Category',
          value: names[_category] ?? '',
          options: names.values.toList(),
          onChanged: (v) => setState(() =>
              _category = names.entries.firstWhere((e) => e.value == v).key),
        ),
        SwivtInput(
            label: 'Description (optional)',
            controller: _about,
            optional: true,
            maxLines: 5,
            validator: maxLength(1000)),
        SwivtInput(
            label: 'Allergens (optional)',
            controller: _allergens,
            hint: 'Contains nuts and milk',
            optional: true,
            validator: maxLength(500)),
        if (error != null) failure(widget.onLatest),
        FormSubmit(label: 'Save details', busy: busy, onPressed: _save),
      ],
    );
  }
}

class _SizesForm extends StatefulWidget {
  const _SizesForm(
      this.path, this.item, this.version, this.onSaved, this.onLatest,
      {super.key});
  final String path;
  final Json item;
  final _Version version;
  final VoidCallback onSaved;
  final VoidCallback onLatest;

  @override
  State<_SizesForm> createState() => _SizesFormState();
}

class _SizesFormState extends State<_SizesForm> with ApiForm {
  late final _rows = [
    for (final v in widget.item['variants'] as List) PricedFields(v as Json),
  ];

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          PricedList(
              label: 'Sizes and prices',
              addLabel: 'Add a size',
              rows: _rows,
              hasDefault: true,
              onChanged: () => setState(() {})),
          if (error != null) failure(widget.onLatest),
          FormSubmit(
            label: 'Save prices',
            busy: busy,
            onPressed: () => send(
                () => widget.version.change(SessionScope.read(context), 'PUT',
                        '${widget.path}/variants', {
                      'variants': [for (final r in _rows) r.variantJson],
                    }),
                then: widget.onSaved),
          ),
        ],
      );
}

class _ItemExtrasForm extends StatefulWidget {
  const _ItemExtrasForm(this.path, this.groups, this.chosen, this.version,
      this.onSaved, this.onLatest,
      {super.key});
  final String path;
  final List<Json> groups;
  final Json chosen;
  final _Version version;
  final VoidCallback onSaved;
  final VoidCallback onLatest;

  @override
  State<_ItemExtrasForm> createState() => _ItemExtrasFormState();
}

class _ItemExtrasFormState extends State<_ItemExtrasForm> with ApiForm {
  late List<int> _chosen = [
    for (final g in widget.chosen['modifier_groups'] as List) g['id'] as int,
  ];

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          Text('Extras', style: sans(18, weight: FontWeight.w500)),
          if (widget.groups.isEmpty)
            const FormIntro('Add groups under the Extras tab first.')
          else ...[
            CheckList(
              options: {
                for (final g in widget.groups)
                  g['id'] as int: g['name'] as String,
              },
              selected: _chosen,
              onChanged: (v) => setState(() => _chosen = v),
            ),
            if (error != null) failure(widget.onLatest),
            FormSubmit(
              label: 'Save extras',
              busy: busy,
              onPressed: () => send(
                  () => widget.version.change(SessionScope.read(context), 'PUT',
                      '${widget.path}/modifier-groups',
                      {'modifier_group_ids': _chosen}),
                  then: widget.onSaved),
            ),
          ],
        ],
      );
}
