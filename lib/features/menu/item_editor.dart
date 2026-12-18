import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/core/network/api_error_text.dart';
import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:duma_desktop/data/models/menu.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/conflict_notice.dart';
import 'package:duma_desktop/shared/widgets/dialogs.dart';
import 'package:duma_desktop/shared/widgets/forms.dart';
import 'package:duma_desktop/shared/widgets/states.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:duma_desktop/shared/widgets/toast.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'image_picker.dart';
import 'menu_page.dart' show menuItemTone;
import 'widgets/price_rows.dart';

/// Opens the item editor; null [item] creates a draft. Resolves true when
/// anything was saved.
Future<bool> openItemEditor(
  BuildContext context, {
  required int restaurantId,
  required String currency,
  required List<MenuCategory> categories,
  MenuItem? item,
  int? categoryId,
}) async {
  final saved = await showDumaDialog<bool>(
    context,
    width: 680,
    title: item == null ? 'New menu item' : 'Edit ${item.name}',
    builder: (_) => _ItemForm(
      restaurantId: restaurantId,
      currency: currency,
      categories: categories,
      item: item,
      categoryId: categoryId,
    ),
  );
  return saved ?? false;
}

class _ItemForm extends ConsumerStatefulWidget {
  const _ItemForm({
    required this.restaurantId,
    required this.currency,
    required this.categories,
    this.item,
    this.categoryId,
  });

  final int restaurantId;
  final String currency;
  final List<MenuCategory> categories;
  final MenuItem? item;
  final int? categoryId;

  @override
  ConsumerState<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends ConsumerState<_ItemForm> {
  final _key = GlobalKey<FormState>();
  MenuItem? _item;
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _allergens = TextEditingController();
  late int _categoryId;
  List<PriceRow> _variants = [];

  /// Modifier groups the item offers, in order; null until loaded.
  List<int>? _groupIds;
  List<int> _savedGroupIds = const [];

  bool _busy = false;
  bool _stale = false;
  bool _saved = false;
  String? _error;
  String? _notice;
  Map<String, String> _fieldErrors = const {};

  int get _rid => widget.restaurantId;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _categoryId = item?.categoryId ??
        widget.categoryId ??
        widget.categories.first.id;
    if (item == null) {
      _variants = [PriceRow(name: 'Regular', isDefault: true)];
      _groupIds = [];
    } else {
      _fill(item);
      _loadGroups();
    }
  }

  void _fill(MenuItem item) {
    _item = item;
    _name.text = item.name;
    _description.text = item.description ?? '';
    _allergens.text = item.allergenInfo ?? '';
    _categoryId = item.categoryId;
    disposeRowsLater(_variants);
    _variants = [
      for (final v in item.variants)
        PriceRow(
            id: v.id,
            name: v.name,
            priceMinor: v.priceMinor,
            isDefault: v.isDefault),
    ];
  }

  Future<void> _loadGroups() async {
    try {
      final (_, groups) = await ref
          .read(menuRepositoryProvider)
          .itemModifierGroups(_rid, widget.item!.id);
      if (!mounted) return;
      setState(() {
        _savedGroupIds = [for (final g in groups) g.id];
        _groupIds = [..._savedGroupIds];
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _allergens.dispose();
    for (final r in _variants) {
      r.dispose();
    }
    super.dispose();
  }

  String? _text(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  List<VariantDraft> get _variantDrafts => [
        for (final r in _variants)
          VariantDraft(
            id: r.id,
            name: r.name.text.trim(),
            priceMinor: r.priceMinor ?? 0,
            isDefault: r.isDefault,
          ),
      ];

  bool _variantsChanged(MenuItem item) {
    final drafts = _variantDrafts;
    if (drafts.length != item.variants.length) return true;
    for (var i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      final v = item.variants[i];
      if (d.id != v.id ||
          d.name != v.name ||
          d.priceMinor != v.priceMinor ||
          d.isDefault != v.isDefault) {
        return true;
      }
    }
    return false;
  }

  bool _sameGroups() {
    final a = _groupIds ?? const [];
    if (a.length != _savedGroupIds.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != _savedGroupIds[i]) return false;
    }
    return true;
  }

  /// Runs [action], handling busy state, conflicts and errors the same way
  /// for every write.
  Future<bool> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
      _stale = false;
      _fieldErrors = const {};
    });
    try {
      await action();
      _saved = true;
      ref.invalidate(menuProvider(_rid));
      if (mounted) setState(() => _busy = false);
      return true;
    } on Object catch (e) {
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _stale = e is ApiException && e.isStaleResource;
        _fieldErrors = fieldErrorsOf(e);
        _error = _stale
            ? null
            : _fieldErrors.isEmpty
                ? describeError(e)
                : 'Some details need fixing: ${_fieldErrors.values.first}';
      });
      if (_fieldErrors.isNotEmpty) _key.currentState?.validate();
      // A partial save (e.g. details saved, variants refused) may have
      // moved the version on; the menu is reloaded so nothing is stale.
      if (_saved) ref.invalidate(menuProvider(_rid));
      return false;
    }
  }

  Future<void> _save() async {
    setState(() => _fieldErrors = const {});
    if (!_key.currentState!.validate()) return;
    final repo = ref.read(menuRepositoryProvider);
    final existing = _item;

    if (existing == null) {
      final ok = await _run(() async {
        var created = await repo.createItem(_rid,
            categoryId: _categoryId,
            name: _name.text.trim(),
            description: _text(_description),
            allergenInfo: _text(_allergens),
            variants: _variantDrafts);
        _item = created;
        final groups = _groupIds ?? const [];
        if (groups.isNotEmpty) {
          final (version, _) =
              await repo.replaceItemModifierGroups(_rid, created, groups);
          created = created.withVersion(version);
          _savedGroupIds = [...groups];
        }
        _item = created;
      });
      if (ok && mounted) {
        _fill(_item!);
        setState(() => _notice =
            'Draft created. Add a photo, then publish it when it is ready.');
      }
      return;
    }

    final ok = await _run(() async {
      var item = existing;
      final name = _name.text.trim();
      final description = _text(_description);
      final allergens = _text(_allergens);
      if (name != item.name ||
          description != item.description ||
          allergens != item.allergenInfo) {
        item = await repo.updateItem(_rid, item,
            name: name, description: description, allergenInfo: allergens);
        _item = item;
      }
      if (_categoryId != item.categoryId) {
        item = await repo.moveItem(_rid, item, _categoryId);
        _item = item;
      }
      if (_variantsChanged(item)) {
        item = await repo.replaceVariants(_rid, item, _variantDrafts);
        _item = item;
      }
      if (!_sameGroups()) {
        final (version, groups) = await repo.replaceItemModifierGroups(
            _rid, item, _groupIds ?? const []);
        item = item.withVersion(version);
        _item = item;
        _savedGroupIds = [for (final g in groups) g.id];
      }
    });
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _status(String action) async {
    final repo = ref.read(menuRepositoryProvider);
    final item = _item!;
    final ok = await _run(() async {
      _item = await switch (action) {
        'publish' => repo.publishItem(_rid, item),
        _ => repo.archiveItem(_rid, item),
      };
    });
    if (ok && mounted) {
      setState(() {});
      showToast(
          context,
          action == 'publish'
              ? '${item.name} is now on the menu'
              : '${item.name} archived',
          tone: ToastTone.success);
    }
  }

  Future<void> _delete() async {
    final item = _item!;
    final deleted = await showConfirmDialog(
      context,
      title: 'Delete ${item.name}?',
      message: 'This draft is deleted for good. Published items cannot be '
          'deleted; archive them instead.',
      confirmLabel: 'Delete draft',
      destructive: true,
      describeError: describeError,
      onConfirm: () => ref.read(menuRepositoryProvider).deleteItem(_rid, item.id),
    );
    if (!deleted) return;
    ref.invalidate(menuProvider(_rid));
    if (mounted) {
      Navigator.of(context).pop(true);
      showToast(context, '${item.name} deleted', tone: ToastTone.success);
    }
  }

  /// After a conflict: load the latest item and its modifier groups.
  Future<void> _reload() async {
    setState(() => _busy = true);
    final repo = ref.read(menuRepositoryProvider);
    try {
      final latest = await repo.item(_rid, _item!.id);
      final (_, groups) = await repo.itemModifierGroups(_rid, latest.id);
      ref.invalidate(menuProvider(_rid));
      if (!mounted) return;
      setState(() {
        _fill(latest);
        _savedGroupIds = [for (final g in groups) g.id];
        _groupIds = [..._savedGroupIds];
        _busy = false;
        _stale = false;
        _notice = 'Loaded the latest version. Review it and make your '
            'change again.';
      });
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, result) {
        // Closing with the X after a save still refreshes the caller.
        if (didPop && result == null && _saved) {
          ref.invalidate(menuProvider(_rid));
        }
      },
      child: ProductForm(
        formKey: _key,
        children: [
          if (item != null) _statusBar(item),
          FormTwo(
            SwivtInput(
              key: const ValueKey('item-name'),
              label: 'Name',
              controller: _name,
              autofocus: item == null,
              validator: (v) => _fieldErrors['name'] ??
                  ((v ?? '').trim().length > 120 ? 'At most 120 characters' : null),
            ),
            FieldLabel(
              label: 'Category',
              child: DropdownButtonFormField<int>(
                key: const ValueKey('item-category'),
                initialValue: _categoryId,
                isExpanded: true,
                style: sans(14),
                dropdownColor: Colors.white,
                decoration: fieldDecoration().copyWith(
                    errorText: _fieldErrors['category_id']),
                items: [
                  for (final c in widget.categories)
                    DropdownMenuItem(
                        value: c.id, child: Text(c.name, style: sans(14))),
                ],
                onChanged: _busy
                    ? null
                    : (v) => setState(() => _categoryId = v ?? _categoryId),
              ),
            ),
          ),
          SwivtInput(
            key: const ValueKey('item-description'),
            label: 'Description (optional)',
            controller: _description,
            optional: true,
            maxLines: 4,
            validator: (v) => _fieldErrors['description'] ??
                ((v ?? '').trim().length > 1000 ? 'At most 1000 characters' : null),
          ),
          SwivtInput(
            key: const ValueKey('item-allergens'),
            label: 'Allergen information (optional)',
            hint: 'e.g. Contains peanuts and gluten',
            controller: _allergens,
            optional: true,
            validator: (v) => _fieldErrors['allergen_info'] ??
                ((v ?? '').trim().length > 500 ? 'At most 500 characters' : null),
          ),
          FieldLabel(
            label: 'Portions and prices',
            child: PriceRowsEditor(
              rows: _variants,
              currency: widget.currency,
              namePlaceholder: 'e.g. Regular, Large',
              addLabel: 'Add a portion',
              withDefault: true,
              errors: _fieldErrors,
            ),
          ),
          _modifierGroups(),
          if (item != null)
            _ImageSection(
              restaurantId: _rid,
              item: item,
              onChanged: (updated) => setState(() {
                _item = updated;
                _saved = true;
              }),
            )
          else
            Text('You can add a photo after the item is created.',
                style: sans(12, color: SwivtColors.text3)),
          if (_stale) ConflictNotice(onReload: _reload, busy: _busy),
          if (_error != null) InlineError(_error!),
          if (_notice != null) InlineSuccess(_notice!),
          FormSubmit(
            key: const ValueKey('item-save'),
            label: item == null ? 'Create draft' : 'Save changes',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }

  Widget _statusBar(MenuItem item) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: SwivtColors.surface,
          borderRadius: BorderRadius.circular(SwivtRadius.control),
        ),
        child: Row(
          children: [
            StatusBadge(
                switch (item.status) {
                  'published' => 'Published',
                  'archived' => 'Archived',
                  _ => 'Draft',
                },
                key: const ValueKey('item-status'),
                tone: menuItemTone(item.status)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                  switch (item.status) {
                    'published' => 'Customers can see and order this item.',
                    'archived' => 'Hidden from customers. Publish to restore it.',
                    _ => 'Not on the menu yet. Publish it when it is ready.',
                  },
                  style: sans(12, color: SwivtColors.text3)),
            ),
            if (!item.isPublished)
              OutlineAction(
                key: const ValueKey('item-publish'),
                label: 'Publish',
                icon: LucideIcons.send,
                onTap: () => _busy ? null : _status('publish'),
              ),
            if (item.isPublished)
              OutlineAction(
                key: const ValueKey('item-archive'),
                label: 'Archive',
                icon: LucideIcons.archive,
                onTap: () => _busy ? null : _status('archive'),
              ),
            if (item.isDraft) ...[
              const SizedBox(width: 8),
              OutlineAction(
                key: const ValueKey('item-delete'),
                label: 'Delete',
                icon: LucideIcons.trash2,
                onTap: () => _busy ? null : _delete(),
              ),
            ],
          ],
        ),
      );

  Widget _modifierGroups() {
    final all = ref.watch(modifierGroupsProvider(_rid));
    final selected = _groupIds;
    return FieldLabel(
      label: 'Extras (modifier groups)',
      child: switch (all) {
        AsyncData(:final value) when value.isEmpty => Text(
            'No modifier groups yet. Create them in the Modifier groups tab.',
            style: sans(12, color: SwivtColors.text3)),
        AsyncData(:final value) when selected != null => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in value)
                FilterChip(
                  key: ValueKey('item-group-${g.id}'),
                  selected: selected.contains(g.id),
                  showCheckmark: true,
                  label: Text('${g.name} · ${g.rule}', style: sans(12)),
                  backgroundColor: Colors.white,
                  selectedColor: SwivtColors.raised,
                  side: const BorderSide(color: SwivtColors.lineStrong),
                  onSelected: _busy
                      ? null
                      : (on) => setState(() => on
                          ? selected.add(g.id)
                          : selected.remove(g.id)),
                ),
            ],
          ),
        AsyncError(:final error) => Text(describeError(error),
            style: sans(12, color: SwivtColors.negative)),
        _ => const Align(
            alignment: Alignment.centerLeft, child: InkSpinner(size: 14)),
      },
    );
  }
}

/// Photo preview with upload (progress), replace and remove. Each change
/// is saved immediately and hands back the item with its new version.
class _ImageSection extends ConsumerStatefulWidget {
  const _ImageSection({
    required this.restaurantId,
    required this.item,
    required this.onChanged,
  });

  final int restaurantId;
  final MenuItem item;
  final ValueChanged<MenuItem> onChanged;

  @override
  ConsumerState<_ImageSection> createState() => _ImageSectionState();
}

class _ImageSectionState extends ConsumerState<_ImageSection> {
  double? _progress;
  String? _error;
  bool _stale = false;

  Future<void> _upload() async {
    setState(() {
      _error = null;
      _stale = false;
    });
    final PickedImage? picked;
    try {
      picked = await ref.read(imagePickerProvider)();
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    } on Object {
      setState(() => _error = 'Could not open that file.');
      return;
    }
    if (picked == null || !mounted) return;
    if (picked.bytes.length > maxImageBytes) {
      setState(() => _error = 'That image is larger than 5 MB. Choose a smaller one.');
      return;
    }
    setState(() => _progress = 0);
    try {
      final updated = await ref.read(menuRepositoryProvider).uploadImage(
            widget.restaurantId,
            widget.item,
            bytes: picked.bytes,
            filename: picked.name,
            mimeType: picked.mimeType,
            onProgress: (sent, total) {
              if (mounted && total > 0) {
                setState(() => _progress = sent / total);
              }
            },
          );
      widget.onChanged(updated);
      ref.invalidate(menuProvider(widget.restaurantId));
      if (mounted) showToast(context, 'Photo saved', tone: ToastTone.success);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _stale = e is ApiException && e.isStaleResource;
          _error = _stale
              ? 'Someone else changed this item. Close and reopen it, then '
                  'upload again.'
              : fieldErrorsOf(e)['image'] ?? describeError(e);
        });
      }
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _remove() async {
    final removed = await showConfirmDialog(
      context,
      title: 'Remove the photo?',
      message: 'Customers will see this item without a photo.',
      confirmLabel: 'Remove photo',
      destructive: true,
      describeError: describeError,
      onConfirm: () async {
        final updated = await ref
            .read(menuRepositoryProvider)
            .removeImage(widget.restaurantId, widget.item);
        widget.onChanged(updated);
      },
    );
    if (removed) ref.invalidate(menuProvider(widget.restaurantId));
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.item.image;
    final uploading = _progress != null;
    return FieldLabel(
      label: 'Photo',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 120,
            height: 90,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: SwivtColors.raised,
              borderRadius: BorderRadius.circular(SwivtRadius.control),
            ),
            child: image == null
                ? const Icon(LucideIcons.image, color: SwivtColors.text3)
                : _Preview(image: image, version: widget.item.version),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('JPEG, PNG or WebP, up to 5 MB.',
                    style: sans(12, color: SwivtColors.text3)),
                const SizedBox(height: 10),
                if (uploading) ...[
                  LinearProgressIndicator(
                    key: const ValueKey('image-progress'),
                    value: _progress,
                    minHeight: 4,
                    color: SwivtColors.action,
                    backgroundColor: SwivtColors.raised,
                  ),
                  const SizedBox(height: 6),
                  Text('Uploading ${(_progress! * 100).round()}%',
                      style: sans(12, color: SwivtColors.text3)),
                ] else
                  Row(
                    children: [
                      OutlineAction(
                        key: const ValueKey('image-upload'),
                        label: image == null ? 'Add photo' : 'Replace photo',
                        icon: LucideIcons.imagePlus,
                        onTap: _upload,
                      ),
                      if (image != null) ...[
                        const SizedBox(width: 8),
                        OutlineAction(
                          key: const ValueKey('image-remove'),
                          label: 'Remove',
                          onTap: _remove,
                        ),
                      ],
                    ],
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  InlineError(_error!),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The protected image, fetched with the bearer token.
class _Preview extends ConsumerWidget {
  const _Preview({required this.image, required this.version});
  final MenuImage image;
  final int version;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(menuImageProvider((image.path, version)))) {
        AsyncData(:final value) => Image.memory(Uint8List.fromList(value),
            fit: BoxFit.cover, gaplessPlayback: true,
            errorBuilder: (_, _, _) => const Icon(LucideIcons.imageOff,
                color: SwivtColors.text3)),
        AsyncError() =>
          const Icon(LucideIcons.imageOff, color: SwivtColors.text3),
        _ => const Center(child: InkSpinner(size: 14)),
      };
}
