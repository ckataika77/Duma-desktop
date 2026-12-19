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

/// Loads from the API: a loading line, an error with a retry, or [builder].
/// What is on screen stays while it reloads.
class ApiView<T> extends StatefulWidget {
  const ApiView({super.key, required this.load, required this.builder});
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

  @override
  void initState() {
    super.initState();
    _load();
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child:
                Text('Loading…', style: sans(13, color: SwivtColors.text3)),
          ),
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

Future<bool> confirm(BuildContext context,
        {required String title,
        required String text,
        required String action}) async =>
    await showSwivtDialog<bool>(
      context,
      title: title,
      builder: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: sans(14, color: SwivtColors.text2, height: 1.5)),
          const SizedBox(height: 24),
          Row(
            children: [
              PrimaryAction(
                  label: action,
                  icon: null,
                  onTap: () => Navigator.of(context).pop(true)),
              const SizedBox(width: 8),
              OutlineAction(
                  label: 'Cancel', onTap: () => Navigator.of(context).pop()),
            ],
          ),
        ],
      ),
    ) ??
    false;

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
      required this.onSelect});
  final List<String> labels;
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final label in labels)
                Semantics(
                  button: true,
                  selected: label == active,
                  child: Tap(
                    key: ValueKey('tab-$label'),
                    onTap: () => onSelect(label),
                    radius: 6,
                    color: label == active
                        ? SwivtColors.card
                        : Colors.transparent,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    child: Text(label,
                        style: sans(13,
                            weight: FontWeight.w500,
                            color: label == active
                                ? SwivtColors.ink
                                : SwivtColors.text3)),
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
                Icon(icon, size: 24, color: SwivtColors.text3),
                const SizedBox(height: 14),
                Text(title,
                    textAlign: TextAlign.center,
                    style: sans(16, weight: FontWeight.w500)),
                const SizedBox(height: 8),
                Text(text,
                    textAlign: TextAlign.center,
                    style: sans(13, color: SwivtColors.text3, height: 1.6)),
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
                  style: sans(13, color: SwivtColors.text3, tabular: true)),
              const SizedBox(width: 8),
              IconAction(LucideIcons.chevronLeft, 'Previous page',
                  page == 0 ? null : () => onPage(page - 1)),
              IconAction(LucideIcons.chevronRight, 'Next page',
                  page == pages - 1 ? null : () => onPage(page + 1)),
            ],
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
                    Text(empty, style: sans(13, color: SwivtColors.text3)),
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
          hoverColor: SwivtColors.sidebar,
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
                        style: sans(14, weight: FontWeight.w500)),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: sans(13, color: SwivtColors.text3)),
                    ],
                  ],
                ),
              ),
              for (final w in trailing) ...[const SizedBox(width: 12), w],
              if (onTap != null) ...[
                const SizedBox(width: 12),
                const Icon(LucideIcons.chevronRight,
                    size: 16, color: SwivtColors.text3),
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
            dimension: 32,
            child: Icon(icon,
                size: 16,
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
                child: Text(text, style: sans(17, weight: FontWeight.w500))),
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
            Text(label, style: sans(13)),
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
                        size: 17,
                        color: SwivtColors.text2),
                    const SizedBox(width: 10),
                    Expanded(child: Text(name, style: sans(13))),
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
