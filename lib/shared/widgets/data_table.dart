import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/theme/swivt_theme.dart';
import 'common.dart';

/// One column of a [DumaTable].
class DumaColumn<T> {
  const DumaColumn({
    required this.label,
    required this.cell,
    this.flex = 10,
  });

  final String label;
  final int flex;
  final Widget Function(T row) cell;

  /// Plain text cell, ellipsised to one line.
  static Widget text(String value, {bool strong = false}) => Text(value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: sans(12,
          weight: strong ? FontWeight.w500 : FontWeight.w400, tabular: true));
}

/// A header row plus one line per row, with hairline separators. Rows are
/// clickable when [onTap] is given. Put it inside a [Panel]; pair it with
/// [Pagination] for long lists.
class DumaTable<T> extends StatelessWidget {
  const DumaTable({
    super.key,
    required this.columns,
    required this.rows,
    this.onTap,
    this.rowKey,
    this.empty,
  });

  final List<DumaColumn<T>> columns;
  final List<T> rows;
  final ValueChanged<T>? onTap;

  /// Stable key per row, e.g. the record ID, for tests and state.
  final Key Function(T row)? rowKey;

  /// Shown below the header when [rows] is empty.
  final Widget? empty;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _line([
            for (final c in columns)
              Text(c.label,
                  style: sans(12,
                      weight: FontWeight.w500, color: SwivtColors.text3)),
          ], header: true),
          for (final row in rows) _row(row),
          if (rows.isEmpty && empty != null) empty!,
        ],
      );

  Widget _row(T row) {
    final line = _line([for (final c in columns) c.cell(row)]);
    final tap = onTap;
    return Container(
      key: rowKey?.call(row),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: SwivtColors.line))),
      child: tap == null
          ? line
          : Tap(
              onTap: () => tap(row),
              color: Colors.white,
              hoverColor: SwivtColors.surface,
              child: line,
            ),
    );
  }

  Widget _line(List<Widget> cells, {bool header = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(flex: columns[i].flex, child: cells[i]),
            ],
            if (onTap != null)
              SizedBox(
                width: 28,
                child: header
                    ? null
                    : const Icon(LucideIcons.chevronRight,
                        size: 16, color: SwivtColors.text3),
              ),
          ],
        ),
      );
}
