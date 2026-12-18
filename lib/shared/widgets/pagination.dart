import 'package:flutter/material.dart';

import 'package:duma_desktop/theme/swivt_theme.dart';
import 'common.dart';

/// One page of a list, with the clamped page number and page count.
class PageSlice<T> {
  PageSlice._(this.items, this.page, this.pageCount, this.total);

  /// Cuts [all] into pages of [pageSize]; [page] (1-based) is clamped so a
  /// shrinking list never lands on an empty page.
  factory PageSlice.of(List<T> all, int page, int pageSize) {
    final count = all.isEmpty ? 1 : (all.length / pageSize).ceil();
    final p = page.clamp(1, count);
    return PageSlice._(
      all.skip((p - 1) * pageSize).take(pageSize).toList(growable: false),
      p,
      count,
      all.length,
    );
  }

  final List<T> items;
  final int page;
  final int pageCount;
  final int total;
}

/// "Page 2 of 5 · 48 items" with Previous and Next.
class Pagination extends StatelessWidget {
  const Pagination({
    super.key,
    required this.page,
    required this.pageCount,
    required this.total,
    required this.onPage,
    this.noun = 'item',
  });

  final int page;
  final int pageCount;
  final int total;
  final ValueChanged<int> onPage;

  /// Singular; an "s" is added for other counts.
  final String noun;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(
                'Page $page of $pageCount · $total ${total == 1 ? noun : '${noun}s'}',
                style: sans(12, color: SwivtColors.text3)),
          ),
          _PageButton(
            key: const ValueKey('page-previous'),
            label: 'Previous',
            onTap: page <= 1 ? null : () => onPage(page - 1),
          ),
          const SizedBox(width: 6),
          _PageButton(
            key: const ValueKey('page-next'),
            label: 'Next',
            onTap: page >= pageCount ? null : () => onPage(page + 1),
          ),
        ],
      );
}

class _PageButton extends StatelessWidget {
  const _PageButton({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        child: Opacity(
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
        ),
      );
}
