import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/api.dart';
import '../data/open_file.dart';
import '../data/session.dart';
import '../theme/swivt_theme.dart';
import 'common.dart';
import 'forms.dart';
import 'skeleton.dart';

/// Loads from the API: a skeleton of the page, an error with a retry, or [builder].
/// What is on screen stays while it reloads.
class ApiView<T> extends StatefulWidget {
  const ApiView(
      {super.key,
      required this.load,
      required this.builder,
      this.every,
      this.skeleton = const [SkeletonRows()]});

  /// Loads again this often, for what changes by itself.
  final Duration? every;

  /// The shape of what [builder] makes, shown until the first load is done.
  final List<Widget> skeleton;
  final Future<T> Function() load;
  final Widget Function(
      BuildContext context, T data, Future<void> Function() reload) builder;

  @override
  State<ApiView<T>> createState() => _ApiViewState<T>();
}

class _ApiViewState<T> extends State<ApiView<T>> {
  T? _data;
  String? _error;
  int _latest = 0;
  Timer? _timer;
  bool _polling = false;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.every case final every?) {
      _timer = Timer.periodic(every, (_) => _poll());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Waits for the last one, so a slow connection doesn't pile them up.
  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    await _load();
    _polling = false;
  }

  Future<void> _load() async {
    final mine = ++_latest;
    T? data;
    String? error;
    try {
      data = await widget.load();
    } catch (e) {
      error = apiErrorText(e);
    }
    if (!mounted || mine != _latest) return;
    setState(() {
      _data = data ?? _data;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) ...[
          Row(
            children: [
              Expanded(child: InlineError(_error!)),
              const SizedBox(width: 12),
              OutlineAction(label: 'Try again', onTap: _load),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (data != null)
          widget.builder(context, data, _load)
        else if (_error == null)
          Skeleton(widget.skeleton),
      ],
    );
  }
}

/// What a form's dialog closes with to be opened again on the latest version.
const _reopen = 'reopen';

/// Edits [record] in a dialog, or makes a new one when it is null. If someone
/// else changed it first, the dialog can open again on what is at [path] now.
Future<void> editRecord(BuildContext context,
    {required String title,
    required Widget Function(Json? record) form,
    Json? record,
    String? path}) async {
  final session = SessionScope.read(context);
  var latest = record;
  while (true) {
    if (!context.mounted) return;
    final result = await showSwivtDialog<Object>(context,
        title: title, builder: (_) => form(latest));
    if (result != _reopen || path == null || !context.mounted) return;
    if (!await act(context, () async => latest = await session.one(path))) {
      return;
    }
  }
}

/// A form that sends to the API: [busy] while it runs, [error] if it fails.
mixin ApiForm<W extends StatefulWidget> on State<W> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  bool _stale = false;

  /// The last try failed because another account has that number or email.
  bool taken = false;

  /// Says why the last try failed. After someone else's change it offers the
  /// latest version: through [onLatest], or by opening the dialog again.
  Widget failure([VoidCallback? onLatest]) => _stale
      ? InlineNotice(
          'Someone else changed this while you were editing. Your changes '
          'weren’t saved, and theirs are safe.',
          action: 'Load the latest version',
          onAction: onLatest ?? () => Navigator.of(context).pop(_reopen))
      : InlineError(error!);

  /// Checks the form and runs [request]. Afterwards closes the dialog with
  /// true, or runs [then] instead when it is given.
  Future<void> send(Future<void> Function() request,
      {VoidCallback? then}) async {
    if (busy || !(formKey.currentState?.validate() ?? true)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await request();
      if (!mounted) return;
      then == null ? Navigator.of(context).pop(true) : then();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = apiErrorText(e);
          _stale = e is ApiException && e.stale;
          taken = e is ApiException && e.contactTaken;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

bool _acting = false;

/// Runs a one-click action, saying [done] or why it failed. Ignores clicks
/// while another is running. Gives whether it worked.
Future<bool> act(BuildContext context, Future<void> Function() request,
    {String? done}) async {
  if (_acting) return false;
  _acting = true;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await request();
    if (done != null) showToast(messenger, done);
    return true;
  } catch (e) {
    showToast(messenger, apiErrorText(e));
    return false;
  } finally {
    _acting = false;
  }
}

/// Asks before something that is hard to put right. [action] and [keep] say
/// what each button does, so nobody has to work out what "yes" means.
Future<bool> confirm(BuildContext context,
        {required String title,
        required String text,
        required String action,
        String keep = 'Cancel'}) async =>
    await showSwivtDialog<bool>(
      context,
      title: title,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: sans(17, color: SwivtColors.text2, height: 1.5)),
          const SizedBox(height: 24),
          // Long labels go under each other.
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              PrimaryAction(
                  label: action,
                  icon: null,
                  onTap: () => Navigator.of(context).pop(true)),
              OutlineAction(
                  label: keep, onTap: () => Navigator.of(context).pop()),
            ],
          ),
        ],
      ),
    ) ??
    false;

/// Like [confirm], but also asks why and sends it: [request] gets the reason,
/// or null when none was given. Stays open if that fails. Gives whether it
/// worked.
Future<bool> askWhy(BuildContext context,
    {required String title,
    required String text,
    required String action,
    required String done,
    required Future<void> Function(String? why) request,
    String label = 'Reason',
    int max = 1000,
    bool optional = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final worked = await showSwivtDialog<bool>(context,
      title: title,
      builder: (_) => _WhyForm(
          text: text,
          action: action,
          request: request,
          label: optional ? '$label (optional)' : label,
          max: max,
          optional: optional));
  if (worked == true) showToast(messenger, done);
  return worked == true;
}

class _WhyForm extends StatefulWidget {
  const _WhyForm(
      {required this.text,
      required this.action,
      required this.request,
      required this.label,
      required this.max,
      required this.optional});
  final String text;
  final String action;
  final Future<void> Function(String? why) request;
  final String label;
  final int max;
  final bool optional;

  @override
  State<_WhyForm> createState() => _WhyFormState();
}

class _WhyFormState extends State<_WhyForm> with ApiForm {
  final _why = TextEditingController();

  @override
  void dispose() {
    _why.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          FormIntro(widget.text),
          SwivtInput(
              label: widget.label,
              controller: _why,
              autofocus: true,
              optional: widget.optional,
              maxLines: widget.max > 100 ? 5 : 1,
              validator: maxLength(widget.max)),
          if (error != null) InlineError(error!),
          FormSubmit(
              label: widget.action,
              busy: busy,
              onPressed: () => send(() => widget.request(textOrNull(_why)))),
        ],
      );
}

/// Opens a document someone sent, which the API keeps at [path].
Future<void> viewDocument(
    BuildContext context, String path, String name) async {
  final session = SessionScope.read(context);
  await act(context, () async => openDocument(name, await session.download(path)));
}

/// Replaced in tests.
Future<void> Function(String name, List<int> bytes) openDocument =
    openDocumentFile;

/// Asks for a file to upload. Replaced in tests.
Future<UploadFile?> Function(List<String> extensions) pickFile =
    (extensions) async {
  final path = await openFilePath(extensions);
  if (path == null) return null;
  return UploadFile(path.split(r'\').last, await File(path).readAsBytes());
};

const imageExtensions = ['jpg', 'jpeg', 'png', 'webp'];
const documentExtensions = ['pdf', ...imageExtensions];

/// A row of tabs, the same as the filters in the design.
class Tabs extends StatelessWidget {
  const Tabs(
      {super.key,
      required this.labels,
      required this.active,
      required this.onSelect,
      this.counts = const {},
      this.icons = const {}});
  final List<String> labels;

  /// How many are behind a tab. Says nothing for none.
  final Map<String, int> counts;
  final Map<String, IconData> icons;
  final String active;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: SwivtColors.raised,
            borderRadius: BorderRadius.circular(SwivtRadius.control),
          ),
          // Goes on below in a narrow window.
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final label in labels)
                Semantics(
                  button: true,
                  selected: label == active,
                  child: Tap(
                    key: ValueKey('tab-$label'),
                    onTap: () => onSelect(label),
                    radius: 12,
                    color: label == active
                        ? SwivtColors.ink
                        : Colors.transparent,
                    hoverColor:
                        label == active ? SwivtColors.ink : SwivtColors.bar,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icons[label] case final icon?) ...[
                          Icon(icon,
                              size: 20,
                              color: label == active
                                  ? Colors.white
                                  : SwivtColors.text2),
                          const SizedBox(width: 8),
                        ],
                        Text(
                            (counts[label] ?? 0) == 0
                                ? label
                                : '$label (${counts[label]})',
                            style: sans(16,
                                weight: FontWeight.w500,
                                height: 1.3,
                                color: label == active
                                    ? Colors.white
                                    : SwivtColors.text2)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// A part of the hub the API has nothing for yet, said plainly.
class ComingSoon extends StatelessWidget {
  const ComingSoon(
      {super.key, required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 64),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                Icon(icon, size: 32, color: SwivtColors.text3),
                const SizedBox(height: 14),
                Text(title,
                    textAlign: TextAlign.center,
                    style: sans(18, weight: FontWeight.w500)),
                const SizedBox(height: 8),
                Text(text,
                    textAlign: TextAlign.center,
                    style: sans(16, color: SwivtColors.text3, height: 1.6)),
              ],
            ),
          ),
        ),
      );
}

/// Moves through the pages of a list. Nothing when there is only one.
class Pager extends StatelessWidget {
  const Pager(
      {super.key,
      required this.page,
      required this.pages,
      required this.onPage});

  /// From 0.
  final int page;
  final int pages;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) => pages < 2
      ? const SizedBox()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text('Page ${page + 1} of $pages',
                  style: sans(16, color: SwivtColors.text3, tabular: true)),
              const SizedBox(width: 8),
              IconAction(LucideIcons.chevronLeft, 'Previous page',
                  page == 0 ? null : () => onPage(page - 1)),
              IconAction(LucideIcons.chevronRight, 'Next page',
                  page == pages - 1 ? null : () => onPage(page + 1)),
            ],
          ),
        );
}

/// A long list the API searches and sends a page at a time. Opening a row
/// shows [detail] in its place, and the list is read again on the way back.
class SearchList extends StatefulWidget {
  const SearchList(
      {super.key,
      required this.path,
      required this.hint,
      required this.statuses,
      required this.empty,
      required this.row,
      required this.detail,
      this.top});
  final String path;
  final String hint;

  /// The API's status for each filter; null for all of them. The first is
  /// chosen to begin with.
  final Map<String, String?> statuses;
  final String empty;
  final LiveRow Function(Json item, VoidCallback open) row;
  final Widget Function(int id, VoidCallback back) detail;

  /// Goes above the search. Gets a way to open an item, such as a new one.
  final Widget Function(ValueChanged<int> open)? top;

  @override
  State<SearchList> createState() => _SearchListState();
}

class _SearchListState extends State<SearchList> {
  final _search = TextEditingController();
  Timer? _typing;
  String _words = '';
  late String _status = widget.statuses.keys.first;
  int _page = 0;
  int? _open;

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
    if (_open case final id?) {
      return widget.detail(id, () => setState(() => _open = null));
    }
    final session = SessionScope.of(context);
    final status = widget.statuses[_status];
    final query = Uri(queryParameters: {
      'per_page': '25',
      'page': '${_page + 1}',
      if (_words.isNotEmpty) 'q': _words,
      'status': ?status,
    }).query;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.top case final top?) ...[
          top((id) => setState(() => _open = id)),
          const SizedBox(height: 24),
        ],
        SwivtInput(
            label: 'Search',
            controller: _search,
            hint: widget.hint,
            optional: true,
            onChanged: _type),
        const SizedBox(height: 16),
        Tabs(
          labels: widget.statuses.keys.toList(),
          active: _status,
          onSelect: (s) => setState(() {
            _status = s;
            _page = 0;
          }),
        ),
        const SizedBox(height: 16),
        ApiView(
          key: ValueKey(query),
          load: () => session.call('GET', '${widget.path}?$query'),
          builder: (context, reply, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RowsPanel(empty: widget.empty, rows: [
                for (final item in (reply['data'] as List).cast<Json>())
                  widget.row(
                      item, () => setState(() => _open = item['id'] as int)),
              ]),
              Pager(
                  page: _page,
                  pages: (reply['meta'] as Map?)?['last_page'] as int? ?? 1,
                  onPage: (p) => setState(() => _page = p)),
            ],
          ),
        ),
      ],
    );
  }
}

/// A count on an overview page, and the section it comes from.
class Figure extends StatelessWidget {
  const Figure(this.label, this.value, this.note, this.onTap,
      {super.key, this.icon});
  final String label;
  final String value;
  final String note;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Tap(
          onTap: onTap,
          color: SwivtColors.card,
          hoverColor: SwivtColors.hover,
          radius: SwivtRadius.ticket,
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              if (icon case final icon?) ...[
                IconBadge(icon),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: sans(16, weight: FontWeight.w500)),
                    const SizedBox(height: 8),
                    Text(value,
                        style: sans(34,
                            weight: FontWeight.w600, height: 1, tabular: true)),
                    const SizedBox(height: 8),
                    Text(note, style: sans(15, color: SwivtColors.text3)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}

/// A large icon on a soft square, to know a thing by before reading it.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon,
      {super.key,
      this.color = SwivtColors.accentInk,
      this.background = SwivtColors.accentSoft,
      this.size = 56});
  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(SwivtRadius.control),
        ),
        child: Icon(icon, size: size / 2, color: color),
      );
}

/// [Figure]s joined side by side, all as tall as the tallest. They go on below
/// when there is no room for them.
class Figures extends StatelessWidget {
  const Figures(this.figures, {super.key});
  final List<Widget> figures;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final fit = ((box.maxWidth + 3) / 235).floor();
          final all = figures.length;
          // Four go two by two rather than three and one.
          final across = fit < 2 ? 1 : (fit >= all ? all : (all == 4 ? 2 : fit));
          return ClipRRect(
            borderRadius: BorderRadius.circular(SwivtRadius.pane),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var from = 0; from < all; from += across) ...[
                  if (from > 0) const SizedBox(height: 3),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = from; i < from + across; i++) ...[
                          if (i > from) const SizedBox(width: 3),
                          Expanded(
                              child: i < all ? figures[i] : const SizedBox()),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      );
}

/// Goes back from one thing to the list it is in.
class BackLink extends StatelessWidget {
  const BackLink(this.label, this.onTap, {super.key});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: OutlineAction(
              label: label, icon: LucideIcons.arrowLeft, onTap: onTap),
        ),
      );
}

/// A card of rows with lines between them, or [empty] when there are none.
class RowsPanel extends StatelessWidget {
  const RowsPanel({super.key, required this.rows, this.empty = 'Nothing yet.'});
  final List<Widget> rows;
  final String empty;

  @override
  Widget build(BuildContext context) => Panel(
        child: rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child:
                    Text(empty, style: sans(16, color: SwivtColors.text3)),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, row) in rows.indexed) ...[
                    if (i > 0)
                      const Divider(height: 1, color: SwivtColors.line),
                    row,
                  ],
                ],
              ),
      );
}

/// Rows as separate pieces of one rounded group, for an overview.
class JoinedRows extends StatelessWidget {
  const JoinedRows(this.rows, {super.key});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(SwivtRadius.pane),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const SizedBox(height: 3),
              ClipRRect(
                borderRadius: BorderRadius.circular(SwivtRadius.ticket),
                child: ColoredBox(color: SwivtColors.card, child: row),
              ),
            ],
          ],
        ),
      );
}

/// A title with a line under it, and things on the right.
class LiveRow extends StatelessWidget {
  const LiveRow({
    super.key,
    required this.title,
    this.subtitle = '',
    this.leading,
    this.trailing = const [],
    this.onTap,
  });

  final String title;
  final String subtitle;
  final Widget? leading;
  final List<Widget> trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        child: Tap(
          onTap: onTap,
          hoverColor: SwivtColors.hover,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(17, weight: FontWeight.w500)),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: sans(16, color: SwivtColors.text3)),
                    ],
                  ],
                ),
              ),
              for (final w in trailing) ...[const SizedBox(width: 12), w],
              if (onTap != null) ...[
                const SizedBox(width: 12),
                const Icon(LucideIcons.chevronRight,
                    size: 20, color: SwivtColors.text3),
              ],
            ],
          ),
        ),
      );
}

/// A small icon button with a tooltip.
class IconAction extends StatelessWidget {
  const IconAction(this.icon, this.label, this.onTap, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        child: Tap(
          onTap: onTap,
          radius: SwivtRadius.control,
          hoverColor: SwivtColors.raised,
          child: SizedBox.square(
            dimension: 44,
            child: Icon(icon,
                size: 20,
                color: onTap == null ? SwivtColors.bar : SwivtColors.text2),
          ),
        ),
      );
}

/// A heading over a part of a page, with actions on the right.
class PartHeading extends StatelessWidget {
  const PartHeading(this.text, {super.key, this.actions = const []});
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Expanded(
                child: Text(text, style: sans(22, weight: FontWeight.w500))),
            for (final a in actions) ...[const SizedBox(width: 8), a],
          ],
        ),
      );
}

/// A labelled switch.
class SwivtSwitch extends StatelessWidget {
  const SwivtSwitch(this.label, this.value, this.onChanged, {super.key});
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: Colors.white,
              activeTrackColor: SwivtColors.ink,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: sans(16))),
          ],
        ),
      );
}

/// Checkboxes for picking any of [options].
class CheckList extends StatelessWidget {
  const CheckList(
      {super.key,
      required this.options,
      required this.selected,
      required this.onChanged});
  final Map<int, String> options;
  final List<int> selected;

  /// Gives the new choice, in the order things were ticked.
  final ValueChanged<List<int>> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final MapEntry(key: id, value: name) in options.entries)
            Tap(
              onTap: () => onChanged(selected.contains(id)
                  ? [...selected.where((x) => x != id)]
                  : [...selected, id]),
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Semantics(
                checked: selected.contains(id),
                child: Row(
                  children: [
                    Icon(
                        selected.contains(id)
                            ? LucideIcons.squareCheck
                            : LucideIcons.square,
                        size: 22,
                        color: SwivtColors.text2),
                    const SizedBox(width: 10),
                    Expanded(child: Text(name, style: sans(16))),
                  ],
                ),
              ),
            ),
        ],
      );
}

/// The API's length limits.
String? Function(String?) maxLength(int length) => (v) =>
    (v ?? '').trim().length > length ? 'Use $length characters or fewer' : null;

String? Function(String?) between(int low, int high) => (v) {
      final n = int.tryParse(v ?? '');
      return n == null || n < low || n > high
          ? 'Enter a number from $low to $high'
          : null;
    };

String? validEmail(String? v) {
  final email = (v ?? '').trim();
  return email.isEmpty ||
          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
      ? null
      : 'Enter a valid email address';
}

/// The API's rule for a new password.
String? newPassword(String? v) => v!.length >= 8 &&
        v.contains(RegExp(r'\p{L}', unicode: true)) &&
        v.contains(RegExp(r'\p{N}', unicode: true))
    ? null
    : 'Use at least 8 characters, with a letter and a number';

/// The trimmed text, or null when there is none, which clears it in the API.
String? textOrNull(TextEditingController c) =>
    c.text.trim().isEmpty ? null : c.text.trim();

// Money is whole tambala in the API and kwacha on screen.

/// Reads kwacha such as `9800` or `9,800.50` as tambala; null if it isn't.
int? parseKwacha(String text) {
  final m = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$')
      .firstMatch(text.trim().replaceAll(',', ''));
  if (m == null) return null;
  return int.parse(m[1]!) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
}

/// Tambala as plain kwacha for a field, such as `9800` or `9800.50`.
String kwachaText(int minor) {
  final rest = minor % 100;
  return '${minor ~/ 100}${rest == 0 ? '' : '.${'$rest'.padLeft(2, '0')}'}';
}

/// Tambala for reading, such as `MWK 9,800`.
String moneyText(int minor) {
  final rest = minor % 100;
  return '${money(minor ~/ 100)}${rest == 0 ? '' : '.${'$rest'.padLeft(2, '0')}'}';
}

/// A price field in kwacha.
class MoneyInput extends StatelessWidget {
  const MoneyInput(
      {super.key,
      required this.label,
      required this.controller,
      this.optional = false,
      this.hint,
      this.allowZero = true});
  final String label;
  final TextEditingController controller;
  final bool optional;
  final String? hint;
  final bool allowZero;

  @override
  Widget build(BuildContext context) => SwivtInput(
        label: label,
        controller: controller,
        optional: optional,
        hint: hint,
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        validator: (v) {
          if (v!.trim().isEmpty) return null;
          final minor = parseKwacha(v);
          if (minor == null) return 'Enter an amount such as 9800';
          return minor == 0 && !allowZero ? 'Enter more than 0' : null;
        },
      );
}

// Times from the API are UTC; these are in this computer's time.

String _two(int n) => '$n'.padLeft(2, '0');

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String dayText(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// Like [whenText], but only the time when it is today.
String whenShort(Object? iso) {
  if (iso is! String) return '';
  final d = DateTime.parse(iso).toLocal();
  final now = DateTime.now();
  return d.year == now.year && d.month == now.month && d.day == now.day
      ? 'today, ${_two(d.hour)}:${_two(d.minute)}'
      : whenText(iso);
}

/// An API instant such as `18 Dec 2026, 14:05`, or nothing for null.
String whenText(Object? iso) {
  if (iso is! String) return '';
  final d = DateTime.parse(iso).toLocal();
  return '${dayText(d)}, ${_two(d.hour)}:${_two(d.minute)}';
}

/// A date as the API takes it.
String isoDay(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// An instant as the API takes it: UTC, whole seconds.
String isoInstant(DateTime d) =>
    '${d.toUtc().toIso8601String().substring(0, 19)}Z';

/// `changes_requested` as `Changes requested`.
String words(String code) {
  final s = code.replaceAll('_', ' ');
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
