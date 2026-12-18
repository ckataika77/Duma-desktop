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

/// Opens the category editor; null [category] creates one. Resolves true
/// when something was saved.
Future<bool> openCategoryEditor(BuildContext context,
    {required int restaurantId, MenuCategory? category}) async {
  final saved = await showDumaDialog<bool>(
    context,
    title: category == null ? 'New category' : 'Edit category',
    builder: (_) =>
        _CategoryForm(restaurantId: restaurantId, category: category),
  );
  return saved ?? false;
}

/// The menu's categories in order, with item counts, visibility, reorder,
/// edit and delete.
class CategoriesTab extends ConsumerStatefulWidget {
  const CategoriesTab({
    super.key,
    required this.restaurantId,
    required this.menu,
    required this.canManage,
  });

  final int restaurantId;
  final RestaurantMenu menu;
  final bool canManage;

  @override
  ConsumerState<CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends ConsumerState<CategoriesTab> {
  bool _reordering = false;

  Future<void> _move(int index, int delta) async {
    final list = [...widget.menu.categories];
    final target = index + delta;
    if (target < 0 || target >= list.length) return;
    list.insert(target, list.removeAt(index));
    setState(() => _reordering = true);
    try {
      await ref
          .read(menuRepositoryProvider)
          .reorderCategories(widget.restaurantId, list);
      if (mounted) showToast(context, 'Order saved', tone: ToastTone.success);
    } on Object catch (e) {
      if (mounted) showToast(context, describeError(e), tone: ToastTone.error);
    } finally {
      // Reload either way: on a conflict this fetches the latest order.
      ref.invalidate(menuProvider(widget.restaurantId));
      if (mounted) setState(() => _reordering = false);
    }
  }

  Future<void> _delete(MenuCategory category) async {
    final deleted = await showConfirmDialog(
      context,
      title: 'Delete ${category.name}?',
      message: 'The category is removed from your menu. This cannot be '
          'undone. Categories that still hold draft or published items '
          'cannot be deleted.',
      confirmLabel: 'Delete category',
      destructive: true,
      describeError: describeError,
      onConfirm: () => ref
          .read(menuRepositoryProvider)
          .deleteCategory(widget.restaurantId, category.id),
    );
    if (!deleted) return;
    ref.invalidate(menuProvider(widget.restaurantId));
    if (mounted) {
      showToast(context, '${category.name} deleted', tone: ToastTone.success);
    }
  }

  Future<void> _edit(MenuCategory? category) async {
    final saved = await openCategoryEditor(context,
        restaurantId: widget.restaurantId, category: category);
    if (saved && mounted) {
      showToast(context, category == null ? 'Category created' : 'Category saved',
          tone: ToastTone.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.menu.categories;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                      'Categories group your items on the menu, in this order.',
                      style: sans(13, color: SwivtColors.text3)),
                ),
                if (_reordering) ...[
                  const InkSpinner(size: 14),
                  const SizedBox(width: 12),
                ],
                if (widget.canManage)
                  OutlineAction(
                    key: const ValueKey('category-new'),
                    label: 'New category',
                    icon: LucideIcons.plus,
                    onTap: () => _edit(null),
                  ),
              ],
            ),
          ),
          if (categories.isEmpty)
            Padding(
              padding: const EdgeInsets.all(40),
              child: Text('No categories yet.',
                  textAlign: TextAlign.center,
                  style: sans(13, color: SwivtColors.text3)),
            ),
          for (var i = 0; i < categories.length; i++)
            Container(
              key: ValueKey('category-${categories[i].id}'),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: SwivtColors.line))),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(categories[i].name,
                            style: sans(13, weight: FontWeight.w500)),
                        const SizedBox(height: 3),
                        Text(
                            '${widget.menu.itemCountIn(categories[i].id)} items'
                            '${categories[i].description == null ? '' : ' · ${categories[i].description}'}',
                            overflow: TextOverflow.ellipsis,
                            style: sans(12, color: SwivtColors.text3)),
                      ],
                    ),
                  ),
                  StatusBadge(categories[i].isVisible ? 'Visible' : 'Hidden',
                      tone: categories[i].isVisible
                          ? BadgeTone.positive
                          : BadgeTone.neutral),
                  if (widget.canManage) ...[
                    const SizedBox(width: 12),
                    _IconButton(
                      key: ValueKey('category-${categories[i].id}-up'),
                      icon: LucideIcons.arrowUp,
                      tooltip: 'Move up',
                      onTap: i == 0 || _reordering ? null : () => _move(i, -1),
                    ),
                    _IconButton(
                      key: ValueKey('category-${categories[i].id}-down'),
                      icon: LucideIcons.arrowDown,
                      tooltip: 'Move down',
                      onTap: i == categories.length - 1 || _reordering
                          ? null
                          : () => _move(i, 1),
                    ),
                    _IconButton(
                      key: ValueKey('category-${categories[i].id}-edit'),
                      icon: LucideIcons.pencil,
                      tooltip: 'Edit',
                      onTap: () => _edit(categories[i]),
                    ),
                    _IconButton(
                      key: ValueKey('category-${categories[i].id}-delete'),
                      icon: LucideIcons.trash2,
                      tooltip: 'Delete',
                      onTap: () => _delete(categories[i]),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton(
      {super.key, required this.icon, required this.tooltip, this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Semantics(
          button: true,
          label: tooltip,
          enabled: onTap != null,
          child: Opacity(
            opacity: onTap == null ? 0.3 : 1,
            child: Tap(
              onTap: onTap,
              radius: SwivtRadius.control,
              hoverColor: SwivtColors.raised,
              padding: const EdgeInsets.all(8),
              child: Icon(icon, size: 16, color: SwivtColors.text2),
            ),
          ),
        ),
      );
}

class _CategoryForm extends ConsumerStatefulWidget {
  const _CategoryForm({required this.restaurantId, this.category});
  final int restaurantId;
  final MenuCategory? category;

  @override
  ConsumerState<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends ConsumerState<_CategoryForm> {
  final _key = GlobalKey<FormState>();
  late MenuCategory? _category = widget.category;
  late final _name = TextEditingController(text: _category?.name);
  late final _description =
      TextEditingController(text: _category?.description);
  late bool _visible = _category?.isVisible ?? true;

  bool _busy = false;
  bool _stale = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  String? _text(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    setState(() => _fieldErrors = const {});
    if (!_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _stale = false;
    });
    final repo = ref.read(menuRepositoryProvider);
    try {
      final current = _category;
      if (current == null) {
        await repo.createCategory(widget.restaurantId,
            name: _name.text.trim(),
            description: _text(_description),
            isVisible: _visible);
      } else {
        await repo.updateCategory(widget.restaurantId, current,
            name: _name.text.trim(),
            description: _text(_description),
            isVisible: _visible);
      }
      ref.invalidate(menuProvider(widget.restaurantId));
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stale = e is ApiException && e.isStaleResource;
        _fieldErrors = fieldErrorsOf(e);
        _error = _stale || _fieldErrors.isNotEmpty ? null : describeError(e);
      });
      if (_fieldErrors.isNotEmpty) _key.currentState!.validate();
    }
  }

  /// After a conflict: load the latest version into the form.
  Future<void> _reload() async {
    setState(() => _busy = true);
    ref.invalidate(menuProvider(widget.restaurantId));
    try {
      final menu = await ref.read(menuProvider(widget.restaurantId).future);
      final latest =
          menu.categories.where((c) => c.id == _category!.id).firstOrNull;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stale = false;
        if (latest == null) {
          _error = 'This category was deleted by someone else.';
          return;
        }
        _category = latest;
        _name.text = latest.name;
        _description.text = latest.description ?? '';
        _visible = latest.isVisible;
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
    return ProductForm(
      formKey: _key,
      children: [
        SwivtInput(
          key: const ValueKey('category-name'),
          label: 'Name',
          controller: _name,
          autofocus: true,
          validator: (v) => _fieldErrors['name'] ??
              ((v ?? '').trim().length > 80 ? 'At most 80 characters' : null),
        ),
        SwivtInput(
          key: const ValueKey('category-description'),
          label: 'Description (optional)',
          controller: _description,
          optional: true,
          maxLines: 4,
          validator: (v) => _fieldErrors['description'] ??
              ((v ?? '').trim().length > 500 ? 'At most 500 characters' : null),
        ),
        Material(
          type: MaterialType.transparency,
          child: SwitchListTile.adaptive(
          key: const ValueKey('category-visible'),
          contentPadding: EdgeInsets.zero,
          value: _visible,
          onChanged: (v) => setState(() => _visible = v),
          title: Text('Visible to customers', style: sans(13)),
          subtitle: Text(
              'Hidden categories and their items do not appear on the menu.',
              style: sans(12, color: SwivtColors.text3)),
        ),
        ),
        if (_stale) ConflictNotice(onReload: _reload, busy: _busy),
        if (_error != null) InlineError(_error!),
        FormSubmit(
          key: const ValueKey('category-save'),
          label: widget.category == null ? 'Create category' : 'Save category',
          busy: _busy,
          onPressed: _save,
        ),
      ],
    );
  }
}
