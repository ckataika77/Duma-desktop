import 'dart:async';

import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/session.dart';
import '../theme/swivt_theme.dart';
import 'common.dart';
import 'forms.dart';
import 'live.dart';

/// A list in the API, a page at a time, with a tab for each way of asking for
/// it. Opening a row shows [detail] in its place, and the list is read again on
/// the way back.
class QueryList extends StatefulWidget {
  const QueryList(
      {super.key,
      required this.tabs,
      required this.empty,
      required this.row,
      this.detail,
      this.intro,
      this.search,
      this.actions = const []});

  /// Each tab's path and query in the API.
  final Map<String, String> tabs;
  final String empty;

  /// A line over the list.
  final String? intro;
  final List<Widget> actions;

  /// What can be searched for. There is no search without it.
  final String? search;

  /// Gets a way to open the item, and one to read the list again.
  final Widget Function(
      Json item, VoidCallback open, Future<void> Function() reload) row;
  final Widget Function(Json item, VoidCallback back)? detail;

  @override
  State<QueryList> createState() => _QueryListState();
}

class _QueryListState extends State<QueryList> {
  late String _tab = widget.tabs.keys.first;
  int _page = 0;
  Json? _open;
  final _search = TextEditingController();
  Timer? _typing;
  String _words = '';

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Searches once typing stops, so the API isn't asked for every letter.
  void _type(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 400), () {
      if (!mounted) return;
      setState(() {
        _words = text.trim();
        _page = 0;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_open case final item?) {
      return widget.detail!(item, () => setState(() => _open = null));
    }
    final session = SessionScope.of(context);
    final path = widget.tabs[_tab]!;
    final query =
        '$path${path.contains('?') ? '&' : '?'}per_page=25&page=${_page + 1}'
        '${_words.isEmpty ? '' : '&q=${Uri.encodeQueryComponent(_words)}'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.intro case final intro?) ...[
          Text(intro, style: sans(16, color: SwivtColors.text3, height: 1.5)),
          const SizedBox(height: 16),
        ],
        if (widget.search case final hint?) ...[
          SwivtInput(
              label: 'Search',
              controller: _search,
              hint: hint,
              optional: true,
              onChanged: _type),
          const SizedBox(height: 16),
        ],
        if (widget.tabs.length > 1 || widget.actions.isNotEmpty) ...[
          Row(children: [
            Expanded(
              child: widget.tabs.length > 1
                  ? Tabs(
                      labels: widget.tabs.keys.toList(),
                      active: _tab,
                      onSelect: (t) => setState(() {
                        _tab = t;
                        _page = 0;
                      }),
                    )
                  : const SizedBox(),
            ),
            for (final a in widget.actions) ...[const SizedBox(width: 8), a],
          ]),
          const SizedBox(height: 16),
        ],
        ApiView(
          key: ValueKey(query),
          load: () => session.call('GET', query),
          builder: (context, reply, reload) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RowsPanel(empty: widget.empty, rows: [
                for (final item in (reply['data'] as List).cast<Json>())
                  widget.row(
                      item, () => setState(() => _open = item), reload),
              ]),
              Pager(
                  page: _page,
                  // The reconciliations come with the page beside the data.
                  pages: ((reply['meta'] as Map?)?['last_page'] ??
                      reply['last_page'] ??
                      1) as int,
                  onPage: (p) => setState(() => _page = p)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Names and values under each other in a card. Leaves out what is empty.
class Facts extends StatelessWidget {
  const Facts(this.facts, {super.key, this.code = const {}});
  final Map<String, String?> facts;

  /// The ones that are references, to be read letter by letter.
  final Set<String> code;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Column(children: [
          for (final MapEntry(key: name, :value) in facts.entries)
            if (value != null && value.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                        width: 160,
                        child: Text(name,
                            style: sans(16, color: SwivtColors.text3))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: SelectableText(value,
                            style: code.contains(name)
                                ? mono(16)
                                : sans(16, height: 1.4))),
                  ],
                ),
              ),
        ]),
      );
}

/// A row that only says something, with room for a whole paragraph.
class NoteRow extends StatelessWidget {
  const NoteRow(this.title, this.lines,
      {super.key, this.trailing = const []});
  final String title;
  final List<String?> lines;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: sans(17, weight: FontWeight.w500)),
                  for (final line in lines)
                    if (line != null && line.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(line,
                          style: sans(16,
                              color: SwivtColors.text3, height: 1.5)),
                    ],
                ],
              ),
            ),
            for (final w in trailing) ...[const SizedBox(width: 12), w],
          ],
        ),
      );
}

/// The parts of a page under each other, as far apart as everywhere else.
class Parts extends StatelessWidget {
  const Parts(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 28),
            child,
          ],
        ],
      );
}

/// Buttons side by side that move to the next line when there is no room.
class Buttons extends StatelessWidget {
  const Buttons(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: children);
}
