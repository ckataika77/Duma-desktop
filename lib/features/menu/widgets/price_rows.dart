import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/data/models/menu.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/forms.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';

/// One editable row of a price list: a variant (portion) or a modifier
/// option. [id] is kept for rows that already exist, so the API updates
/// them instead of replacing them.
class PriceRow {
  PriceRow({this.id, String name = '', int? priceMinor, this.isDefault = false})
      : name = TextEditingController(text: name),
        price = TextEditingController(
            text: priceMinor == null ? '' : minorToInput(priceMinor));

  final int? id;
  final TextEditingController name;
  final TextEditingController price;
  bool isDefault;

  int? get priceMinor => parseMinor(price.text);

  void dispose() {
    name.dispose();
    price.dispose();
  }
}

/// Edits a list of [PriceRow]s: name, price and, for variants, which one
/// is the default. Keeps between [min] and [max] rows.
class PriceRowsEditor extends StatefulWidget {
  const PriceRowsEditor({
    super.key,
    required this.rows,
    required this.currency,
    required this.namePlaceholder,
    required this.addLabel,
    this.withDefault = false,
    this.minPrice = 1,
    this.min = 1,
    this.max = 20,
    this.errors = const {},
    this.errorPrefix = 'variants',
    this.onChanged,
  });

  final List<PriceRow> rows;
  final String currency;
  final String namePlaceholder;
  final String addLabel;

  /// Shows a "default" choice; exactly one row is the default.
  final bool withDefault;

  /// Smallest allowed price in minor units (variants 1, options 0).
  final int minPrice;
  final int min;
  final int max;

  /// Server field errors, e.g. `variants.1.price_minor`.
  final Map<String, String> errors;
  final String errorPrefix;
  final VoidCallback? onChanged;

  @override
  State<PriceRowsEditor> createState() => _PriceRowsEditorState();
}

class _PriceRowsEditorState extends State<PriceRowsEditor> {
  void _changed() {
    setState(() {});
    widget.onChanged?.call();
  }

  void _add() {
    widget.rows.add(PriceRow(isDefault: widget.rows.isEmpty));
    _changed();
  }

  void _remove(int i) {
    final removed = widget.rows.removeAt(i);
    if (removed.isDefault && widget.rows.isNotEmpty) {
      widget.rows.first.isDefault = true;
    }
    disposeRowsLater([removed]);
    _changed();
  }

  String? _priceError(String? text) {
    final minor = parseMinor(text ?? '');
    if (minor == null) return 'Enter an amount like 12500 or 12500.50';
    if (minor < widget.minPrice) {
      return widget.minPrice == 0 ? 'Cannot be negative' : 'Must be above 0';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(
            key: ValueKey('price-row-$i'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: TextFormField(
                  key: ValueKey('price-row-$i-name'),
                  controller: rows[i].name,
                  style: sans(14),
                  decoration: fieldDecoration(hint: widget.namePlaceholder)
                      .copyWith(
                          errorText: widget
                              .errors['${widget.errorPrefix}.$i.name']),
                  onChanged: (_) => widget.onChanged?.call(),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Name it'
                      : v.trim().length > 60
                          ? 'At most 60 characters'
                          : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: TextFormField(
                  key: ValueKey('price-row-$i-price'),
                  controller: rows[i].price,
                  style: sans(14, tabular: true),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: fieldDecoration(hint: '0').copyWith(
                    prefixText: widget.currency.isEmpty
                        ? null
                        : '${widget.currency} ',
                    prefixStyle: sans(14, color: SwivtColors.text3),
                    errorText: widget
                        .errors['${widget.errorPrefix}.$i.price_minor'],
                  ),
                  onChanged: (_) => widget.onChanged?.call(),
                  validator: _priceError,
                ),
              ),
              if (widget.withDefault) ...[
                const SizedBox(width: 4),
                Tooltip(
                  message: 'Default choice',
                  child: Radio<int>(
                    key: ValueKey('price-row-$i-default'),
                    value: i,
                    // ignore: deprecated_member_use
                    groupValue: rows.indexWhere((r) => r.isDefault),
                    // ignore: deprecated_member_use
                    onChanged: (_) {
                      for (final r in rows) {
                        r.isDefault = false;
                      }
                      rows[i].isDefault = true;
                      _changed();
                    },
                  ),
                ),
              ],
              Tooltip(
                message: 'Remove',
                child: Opacity(
                  opacity: rows.length > widget.min ? 1 : 0.3,
                  child: Tap(
                    key: ValueKey('price-row-$i-remove'),
                    onTap: rows.length > widget.min ? () => _remove(i) : null,
                    radius: SwivtRadius.control,
                    hoverColor: SwivtColors.raised,
                    padding: const EdgeInsets.all(12),
                    child: const Icon(LucideIcons.trash2,
                        size: 16, color: SwivtColors.text3),
                  ),
                ),
              ),
            ],
          ),
        ],
        if (rows.length < widget.max) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextAction(
              key: const ValueKey('price-row-add'),
              label: widget.addLabel,
              icon: LucideIcons.plus,
              onTap: _add,
            ),
          ),
        ],
      ],
    );
  }
}

/// Disposes rows after the current frame, once the fields that used them
/// have been rebuilt with their replacements.
void disposeRowsLater(Iterable<PriceRow> rows) {
  final old = [...rows];
  WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final r in old) {
      r.dispose();
    }
  });
}
