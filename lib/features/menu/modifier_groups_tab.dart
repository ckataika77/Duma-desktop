import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/core/network/api_error_text.dart';
import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:duma_desktop/data/models/menu.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/shared/widgets/async_view.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/conflict_notice.dart';
import 'package:duma_desktop/shared/widgets/data_table.dart';
import 'package:duma_desktop/shared/widgets/dialogs.dart';
import 'package:duma_desktop/shared/widgets/forms.dart';
import 'package:duma_desktop/shared/widgets/states.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:duma_desktop/shared/widgets/toast.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'widgets/price_rows.dart';

/// Shared extras (e.g. "Sauces", "Extra toppings") that items can offer.
class ModifierGroupsTab extends ConsumerWidget {
  const ModifierGroupsTab({
    super.key,
    required this.restaurantId,
    required this.currency,
    required this.canManage,
  });

  final int restaurantId;
  final String currency;
  final bool canManage;

  Future<void> _edit(BuildContext context, ModifierGroup? group) async {
    final saved = await showDumaDialog<bool>(
      context,
      width: 600,
      title: group == null ? 'New modifier group' : 'Edit ${group.name}',
      builder: (_) => _GroupForm(
          restaurantId: restaurantId, currency: currency, group: group),
    );
    if ((saved ?? false) && context.mounted) {
      showToast(context, group == null ? 'Modifier group created' : 'Modifier group saved',
          tone: ToastTone.success);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView<List<ModifierGroup>>(
      value: ref.watch(modifierGroupsProvider(restaurantId)),
      loading: 'Loading modifier groups',
      onRetry: () => ref.invalidate(modifierGroupsProvider(restaurantId)),
      data: (groups) => Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                        'Extras customers can add to an item, such as sauces '
                        'or toppings. Attach groups to items in the item editor.',
                        style: sans(13, color: SwivtColors.text3)),
                  ),
                  if (canManage)
                    OutlineAction(
                      key: const ValueKey('group-new'),
                      label: 'New group',
                      icon: LucideIcons.plus,
                      onTap: () => _edit(context, null),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: DumaTable<ModifierGroup>(
                rows: groups,
                rowKey: (g) => ValueKey('group-${g.id}'),
                onTap: canManage ? (g) => _edit(context, g) : null,
                columns: [
                  DumaColumn(
                      label: 'Group',
                      flex: 10,
                      cell: (g) => DumaColumn.text(g.name, strong: true)),
                  DumaColumn(
                      label: 'Options',
                      flex: 16,
                      cell: (g) => DumaColumn.text([
                            for (final o in g.options)
                              o.priceMinor == 0
                                  ? o.name
                                  : '${o.name} +${formatMinor(o.priceMinor, currency)}'
                          ].join(', '))),
                  DumaColumn(
                      label: 'Rule',
                      flex: 9,
                      cell: (g) => Align(
                            alignment: Alignment.centerLeft,
                            child: StatusBadge(g.rule,
                                tone: g.isRequired
                                    ? BadgeTone.waiting
                                    : BadgeTone.neutral),
                          )),
                  DumaColumn(
                      label: 'Used by',
                      flex: 5,
                      cell: (g) => DumaColumn.text(g.itemCount == null
                          ? '—'
                          : '${g.itemCount} ${g.itemCount == 1 ? 'item' : 'items'}')),
                ],
                empty: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text('No modifier groups yet.',
                      textAlign: TextAlign.center,
                      style: sans(13, color: SwivtColors.text3)),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _GroupForm extends ConsumerStatefulWidget {
  const _GroupForm(
      {required this.restaurantId, required this.currency, this.group});
  final int restaurantId;
  final String currency;
  final ModifierGroup? group;

  @override
  ConsumerState<_GroupForm> createState() => _GroupFormState();
}

class _GroupFormState extends ConsumerState<_GroupForm> {
  final _key = GlobalKey<FormState>();
  ModifierGroup? _group;
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _min = TextEditingController();
  final _max = TextEditingController();
  List<PriceRow> _options = [];

  bool _busy = false;
  bool _stale = false;
  bool _saved = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  int get _rid => widget.restaurantId;

  @override
  void initState() {
    super.initState();
    final g = widget.group;
    if (g == null) {
      _min.text = '0';
      _max.text = '1';
      _options = [PriceRow(priceMinor: 0)];
    } else {
      _fill(g);
    }
  }

  void _fill(ModifierGroup g) {
    _group = g;
    _name.text = g.name;
    _description.text = g.description ?? '';
    _min.text = '${g.minSelections}';
    _max.text = '${g.maxSelections}';
    disposeRowsLater(_options);
    _options = [
      for (final o in g.options)
        PriceRow(id: o.id, name: o.name, priceMinor: o.priceMinor),
    ];
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _min, _max]) {
      c.dispose();
    }
    for (final o in _options) {
      o.dispose();
    }
    super.dispose();
  }

  List<OptionDraft> get _drafts => [
        for (final o in _options)
          OptionDraft(
              id: o.id, name: o.name.text.trim(), priceMinor: o.priceMinor ?? 0),
      ];

  bool _optionsChanged(ModifierGroup g) {
    final d = _drafts;
    if (d.length != g.options.length) return true;
    for (var i = 0; i < d.length; i++) {
      if (d[i].id != g.options[i].id ||
          d[i].name != g.options[i].name ||
          d[i].priceMinor != g.options[i].priceMinor) {
        return true;
      }
    }
    return false;
  }

  String? _selectionError(String? _) {
    final min = int.tryParse(_min.text);
    final max = int.tryParse(_max.text);
    if (min == null || max == null) return 'Enter whole numbers';
    if (max < 1 || max > 50) return 'Maximum must be 1 to 50';
    if (min > max) return 'Minimum cannot be above the maximum';
    if (max > _options.length) return 'Maximum cannot exceed the number of options';
    return null;
  }

  Future<void> _save() async {
    setState(() => _fieldErrors = const {});
    if (!_key.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _stale = false;
    });
    final repo = ref.read(menuRepositoryProvider);
    final name = _name.text.trim();
    final description =
        _description.text.trim().isEmpty ? null : _description.text.trim();
    final min = int.parse(_min.text);
    final max = int.parse(_max.text);
    try {
      final existing = _group;
      if (existing == null) {
        await repo.createModifierGroup(_rid,
            name: name,
            description: description,
            minSelections: min,
            maxSelections: max,
            options: _drafts);
      } else {
        var group = existing;
        if (_optionsChanged(group)) {
          // Options first, so a new maximum can rely on the new options.
          final version = await repo.replaceOptions(_rid, group, _drafts);
          _saved = true;
          group = ModifierGroup(
              id: group.id,
              name: group.name,
              description: group.description,
              minSelections: group.minSelections,
              maxSelections: group.maxSelections,
              version: version,
              options: group.options);
          _group = group;
        }
        if (name != group.name ||
            description != group.description ||
            min != group.minSelections ||
            max != group.maxSelections) {
          _group = await repo.updateModifierGroup(_rid, group,
              name: name,
              description: description,
              minSelections: min,
              maxSelections: max);
        }
      }
      _refresh();
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (_saved) _refresh();
      if (!mounted) return;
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
      if (_fieldErrors.isNotEmpty) _key.currentState!.validate();
    }
  }

  void _refresh() {
    ref.invalidate(modifierGroupsProvider(_rid));
    ref.invalidate(menuProvider(_rid));
  }

  Future<void> _delete() async {
    final group = _group!;
    final deleted = await showConfirmDialog(
      context,
      title: 'Delete ${group.name}?',
      message: 'The group is removed from every item that offers it. This '
          'cannot be undone.',
      confirmLabel: 'Delete group',
      destructive: true,
      describeError: describeError,
      onConfirm: () =>
          ref.read(menuRepositoryProvider).deleteModifierGroup(_rid, group.id),
    );
    if (!deleted) return;
    _refresh();
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _reload() async {
    setState(() => _busy = true);
    _refresh();
    try {
      final groups = await ref.read(modifierGroupsProvider(_rid).future);
      final latest = groups.where((g) => g.id == _group!.id).firstOrNull;
      if (!mounted) return;
      setState(() {
        _busy = false;
        _stale = false;
        if (latest == null) {
          _error = 'This group was deleted by someone else.';
        } else {
          _fill(latest);
        }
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
          key: const ValueKey('group-name'),
          label: 'Name',
          hint: 'e.g. Sauces',
          controller: _name,
          autofocus: _group == null,
          validator: (v) => _fieldErrors['name'] ??
              ((v ?? '').trim().length > 80 ? 'At most 80 characters' : null),
        ),
        SwivtInput(
          key: const ValueKey('group-description'),
          label: 'Description (optional)',
          controller: _description,
          optional: true,
          validator: (v) => _fieldErrors['description'] ??
              ((v ?? '').trim().length > 255 ? 'At most 255 characters' : null),
        ),
        FormTwo(
          SwivtInput(
            key: const ValueKey('group-min'),
            label: 'Customers must choose at least',
            controller: _min,
            numeric: true,
            validator: (v) => _fieldErrors['min_selections'] ?? _selectionError(v),
          ),
          SwivtInput(
            key: const ValueKey('group-max'),
            label: 'and at most',
            controller: _max,
            numeric: true,
            validator: (v) => _fieldErrors['max_selections'] ?? _selectionError(v),
          ),
        ),
        FieldLabel(
          label: 'Options and added prices',
          child: PriceRowsEditor(
            rows: _options,
            currency: widget.currency,
            namePlaceholder: 'e.g. Peri-peri sauce',
            addLabel: 'Add an option',
            minPrice: 0,
            max: 50,
            errors: _fieldErrors,
            errorPrefix: 'options',
          ),
        ),
        if (_stale) ConflictNotice(onReload: _reload, busy: _busy),
        if (_error != null) InlineError(_error!),
        Row(
          children: [
            if (_group != null) ...[
              OutlineAction(
                key: const ValueKey('group-delete'),
                label: 'Delete group',
                icon: LucideIcons.trash2,
                onTap: () => _busy ? null : _delete(),
              ),
              const Spacer(),
            ] else
              const Spacer(),
            FormSubmit(
              key: const ValueKey('group-save'),
              label: _group == null ? 'Create group' : 'Save group',
              busy: _busy,
              onPressed: _save,
            ),
          ],
        ),
      ],
    );
  }
}
