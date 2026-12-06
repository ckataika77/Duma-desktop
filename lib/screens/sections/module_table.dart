import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

const _orders = [
  ['#SW-2841', 'Tadala Banda', 'MWK 18,400', 'Preparing'],
  ['#SW-2840', 'James Phiri', 'MWK 32,800', 'Ready'],
  ['#SW-2839', 'Mwayi Group', 'MWK 146,000', 'Confirmed'],
  ['#SW-2838', 'Linda Zulu', 'MWK 12,500', 'Delivered'],
];

const _menu = [
  ['Harvest bowl', 'Bowls', 'MWK 9,800', 'Available'],
  ['Flame-grilled chicken', 'Grills', 'MWK 12,500', 'Available'],
  ['Mushroom flatbread', 'Mains', 'MWK 11,200', 'Low stock'],
  ['Fresh ginger juice', 'Drinks', 'MWK 3,500', 'Available'],
];

const _pendingStatuses = {
  'Preparing',
  'Confirmed',
  'Invited',
  'Processing',
  'Low stock',
};
const _inactiveStatuses = {'Delivered', 'Completed', 'Offline', 'Invited'};
const _amberStatuses = {'processing', 'preparing', 'pending', 'invited'};
const _statusOptions = [
  'Active',
  'Pending',
  'Preparing',
  'Ready',
  'Delivered',
  'Available',
  'Unavailable',
  'Completed',
  'Suspended',
];
const _pageSize = 4;

/// Searchable, filterable, paged record table used for Orders and Menu
/// (`DashboardModule` in the design).
class ModuleTable extends StatefulWidget {
  const ModuleTable({super.key, required this.active});
  final String active;

  @override
  State<ModuleTable> createState() => _ModuleTableState();
}

class _ModuleTableState extends State<ModuleTable> {
  final _search = TextEditingController();
  String _filter = 'All';
  int _page = 1;
  final List<List<String>> _extra = [];
  final Map<String, List<String>> _edits = {};

  bool get _isMenu => widget.active == 'Menu';

  List<List<String>> get _rows => [
        ...(_isMenu ? _menu : _orders),
        ..._extra,
      ].map((r) => _edits[r[0]] ?? r).toList();

  List<List<String>> get _filtered {
    final q = _search.text.toLowerCase();
    return _rows.where((row) {
      if (!row.join(' ').toLowerCase().contains(q)) return false;
      return switch (_filter) {
        'Pending' => _pendingStatuses.contains(row[3]),
        'Active' => !_inactiveStatuses.contains(row[3]),
        _ => true,
      };
    }).toList();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openRecord([List<String>? row]) async {
    final result = await showSwivtDialog<List<String>>(
      context,
      title: row == null
          ? 'New ${widget.active.toLowerCase()} record'
          : 'Details · ${row[0]}',
      builder: (_) => _RecordForm(isMenu: _isMenu, row: row),
    );
    if (result == null) return;
    setState(() {
      if (row == null) {
        _extra.add(result);
      } else {
        _edits[row[0]] = result;
      }
    });
  }

  void _clear() => setState(() {
        _search.clear();
        _filter = 'All';
        _page = 1;
      });

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final visible =
        filtered.skip((_page - 1) * _pageSize).take(_pageSize).toList();
    return Panel(
      borderColor: SwivtColors.line,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                _TableLine(
                  cells: [
                    for (final h in ['Name / ID', 'Details', 'Value', 'Status'])
                      Text(h,
                          style: sans(12,
                              weight: FontWeight.w500,
                              color: SwivtColors.text3)),
                  ],
                  trailing: const SizedBox(),
                ),
                for (final row in visible)
                  Tap(
                    onTap: () => _openRecord(row),
                    color: Colors.white,
                    hoverColor: SwivtColors.surface,
                    border: const Border(
                        top: BorderSide(color: SwivtColors.line)),
                    child: _TableLine(
                      cells: [
                        Text(row[0], style: sans(12, weight: FontWeight.w500)),
                        Text(row[1], style: sans(12)),
                        Text(row[2], style: sans(12, weight: FontWeight.w500)),
                        Align(
                            alignment: Alignment.centerLeft,
                            child: _StatusPill(row[3])),
                      ],
                      trailing: const Icon(LucideIcons.chevronRight, size: 17),
                    ),
                  ),
                if (visible.isEmpty) _empty(),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: SwivtColors.line))),
            child: Row(
              children: [
                Expanded(
                  child: Text('Page $_page · ${filtered.length} results',
                      style: sans(12, color: SwivtColors.text3)),
                ),
                _PageButton(
                  label: 'Previous',
                  onTap: _page == 1 ? null : () => setState(() => _page--),
                ),
                const SizedBox(width: 5),
                _PageButton(
                  label: 'Next',
                  onTap: _page * _pageSize >= filtered.length
                      ? null
                      : () => setState(() => _page++),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolbar() {
    return Container(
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
                        controller: _search,
                        style: sans(13),
                        onChanged: (_) => setState(() => _page = 1),
                        decoration: InputDecoration.collapsed(
                          hintText:
                              'Search ${widget.active.toLowerCase()}...',
                          hintStyle:
                              sans(13, color: SwivtColors.text3),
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
                  for (final item in ['All', 'Active', 'Pending'])
                    Tap(
                      onTap: () => setState(() {
                        _filter = item;
                        _page = 1;
                      }),
                      color: _filter == item
                          ? SwivtColors.raised
                          : Colors.white,
                      hoverColor: _filter == item
                          ? SwivtColors.raised
                          : SwivtColors.surface,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Center(
                        child: Text(item,
                            style: sans(12,
                                weight: FontWeight.w500,
                                color: _filter == item
                                    ? SwivtColors.ink
                                    : SwivtColors.text2)),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Tap(
              onTap: () => _openRecord(),
              pressScale: true,
              radius: SwivtRadius.control,
              color: SwivtColors.action,
              hoverColor: SwivtColors.actionHover,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(LucideIcons.plus, size: 16, color: Colors.white),
                  const SizedBox(width: 5),
                  Text('Add new',
                      style: sans(12,
                          weight: FontWeight.w500, color: Colors.white)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          children: [
            const Icon(LucideIcons.search,
                size: 24, color: SwivtColors.text3),
            const SizedBox(height: 14),
            Text('No records match these filters',
                style: sans(12, color: SwivtColors.text3)),
            const SizedBox(height: 14),
            Tap(
              onTap: _clear,
              child: Text('Clear filters',
                  style: sans(12,
                      weight: FontWeight.w500,
                      color: SwivtColors.ink)),
            ),
          ],
        ),
      );
}

/// grid-template-columns: 1.2fr 1.3fr 1fr 0.8fr 20px; gap 12; padding 12 10
class _TableLine extends StatelessWidget {
  const _TableLine({required this.cells, required this.trailing});
  final List<Widget> cells;
  final Widget trailing;

  static const _flex = [12, 13, 10, 8];

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          children: [
            for (var i = 0; i < cells.length; i++) ...[
              Expanded(flex: _flex[i], child: cells[i]),
              const SizedBox(width: 12),
            ],
            SizedBox(width: 20, child: trailing),
          ],
        ),
      );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final amber = _amberStatuses.contains(status.toLowerCase());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: amber ? const Color(0xFFFFF5DF) : const Color(0xFFEAF7F1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(status,
          style: sans(12,
              weight: FontWeight.w500,
              color:
                  amber ? const Color(0xFF9A6413) : const Color(0xFF16734D))),
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Tap(
          onTap: onTap,
          color: Colors.white,
          hoverColor: SwivtColors.raised,
          radius: SwivtRadius.control,
          border: Border.all(color: SwivtColors.lineStrong),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(label, style: sans(12)),
        ),
      );
}

class _RecordForm extends StatefulWidget {
  const _RecordForm({required this.isMenu, this.row});
  final bool isMenu;
  final List<String>? row;

  @override
  State<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<_RecordForm> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.row?[0] ?? '');
  late final _detail = TextEditingController(text: widget.row?[1] ?? '');
  late final _value = TextEditingController(text: widget.row?[2] ?? '');
  late String _status = widget.row?[3] ?? 'Active';

  @override
  void dispose() {
    _name.dispose();
    _detail.dispose();
    _value.dispose();
    super.dispose();
  }

  void _save() {
    if (!_key.currentState!.validate()) return;
    Navigator.of(context)
        .pop([_name.text.trim(), _detail.text.trim(), _value.text.trim(), _status]);
  }

  @override
  Widget build(BuildContext context) {
    return ProductForm(
      formKey: _key,
      children: [
        const FormIntro(
            'Edit this record in the demo workspace. Changes are not sent to a server'),
        SwivtInput(label: 'Name or reference', controller: _name),
        SwivtInput(
            label: widget.isMenu ? 'Category' : 'Details',
            controller: _detail),
        SwivtInput(
            label: widget.isMenu ? 'Price (MWK)' : 'Value or summary',
            controller: _value),
        SwivtSelect(
          label: 'Status',
          value: _status,
          options: _statusOptions,
          onChanged: (v) => setState(() => _status = v),
        ),
        FormSubmit(label: 'Save demo record', onPressed: _save),
      ],
    );
  }
}
