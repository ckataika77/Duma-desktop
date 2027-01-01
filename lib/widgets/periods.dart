import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/api.dart';
import '../theme/swivt_theme.dart';
import 'common.dart';
import 'forms.dart';
import 'live.dart';

const weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// A start and end time being edited, as `HH:MM`.
class PeriodFields {
  PeriodFields([String opens = '', String closes = ''])
      : opens = TextEditingController(text: opens),
        closes = TextEditingController(text: closes);

  PeriodFields.of(Json j)
      : this(j['opens_at'] as String, j['closes_at'] as String);

  final TextEditingController opens;
  final TextEditingController closes;

  Json get json => {
        'opens_at': _tidy(opens.text),
        'closes_at': _tidy(closes.text),
      };

  void dispose() {
    opens.dispose();
    closes.dispose();
  }
}

/// `8:30` as `08:30`.
String _tidy(String time) => time.trim().padLeft(5, '0');

/// The API's times: five-minute steps, and 24:00 only as an end.
String? _time(String? v, {required bool end}) {
  final t = _tidy(v ?? '');
  return RegExp(r'^([01]\d|2[0-3]):[0-5][05]$').hasMatch(t) ||
          (end && t == '24:00')
      ? null
      : 'Such as 08:30';
}

/// Edits the periods of one day. An end at or before the start is the next day.
class PeriodsEditor extends StatelessWidget {
  const PeriodsEditor(
      {super.key,
      required this.periods,
      required this.onChanged,
      this.day,
      this.closedLabel = 'Closed',
      this.enabled = true});
  final List<PeriodFields> periods;

  /// Which day this is, for the question before hours are removed.
  final String? day;
  final VoidCallback onChanged;
  final String closedLabel;
  final bool enabled;

  Future<void> _remove(BuildContext context, PeriodFields p) async {
    final opens = p.opens.text.trim();
    final closes = p.closes.text.trim();
    // Nothing is lost with a row nobody filled in.
    if (opens.isNotEmpty || closes.isNotEmpty) {
      final hours = [opens, closes].where((t) => t.isNotEmpty).join(' to ');
      if (!await confirm(context,
          title: 'Remove $hours${day == null ? '' : ' from $day'}?',
          text: 'Customers won’t see this change until you save.',
          action: 'Remove hours',
          keep: 'Keep hours')) {
        return;
      }
      if (!context.mounted) return;
    }
    periods.remove(p);
    onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final p in periods)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 140, child: _field(p.opens, end: false)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                    child: Text('to',
                        style: sans(16, color: SwivtColors.text3)),
                  ),
                  SizedBox(width: 140, child: _field(p.closes, end: true)),
                  if (enabled) ...[
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: IconAction(LucideIcons.x, 'Remove',
                          () => _remove(context, p)),
                    ),
                  ],
                ],
              ),
            ),
          Row(
            children: [
              if (periods.isEmpty) ...[
                Text(closedLabel, style: sans(16, color: SwivtColors.text3)),
                const SizedBox(width: 16),
              ],
              if (enabled && periods.length < 4)
                TextAction(
                  label: 'Add hours',
                  icon: LucideIcons.plus,
                  size: 16,
                  onTap: () {
                    periods.add(periods.isEmpty
                        ? PeriodFields('08:00', '21:00')
                        : PeriodFields());
                    onChanged();
                  },
                ),
            ],
          ),
        ],
      );

  Widget _field(TextEditingController controller, {required bool end}) =>
      PlainInput(
        controller: controller,
        hint: end ? '21:00' : '08:00',
        enabled: enabled,
        validator: (v) => _time(v, end: end),
      );
}

/// Edits weekly periods and saves them together.
class WeekEditor extends StatefulWidget {
  const WeekEditor({
    super.key,
    required this.periods,
    required this.onSave,
    this.closedLabel = 'Closed',
    this.enabled = true,
    this.then,
  });

  /// Each with `day_of_week` (1 is Monday), `opens_at` and `closes_at`.
  final List<Json> periods;
  final Future<void> Function(List<Json> periods) onSave;
  final String closedLabel;
  final bool enabled;

  /// Runs after saving; without it the dialog this is in closes.
  final VoidCallback? then;

  @override
  State<WeekEditor> createState() => _WeekEditorState();
}

class _WeekEditorState extends State<WeekEditor> with ApiForm {
  late final _days = [
    for (var day = 1; day <= 7; day++)
      [
        for (final p in widget.periods)
          if (p['day_of_week'] == day) PeriodFields.of(p),
      ],
  ];

  @override
  void dispose() {
    for (final p in _days.expand((d) => d)) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _copyMonday() async {
    if (_days.skip(1).any((day) => day.isNotEmpty) &&
        !await confirm(context,
            title: 'Copy Monday to every day?',
            text: 'This replaces the hours of the other six days. '
                'Customers won’t see this change until you save.',
            action: 'Copy Monday',
            keep: 'Keep the hours')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      for (final day in _days.skip(1)) {
        day
          ..clear()
          ..addAll([
            for (final p in _days.first)
              PeriodFields(p.opens.text, p.closes.text),
          ]);
      }
    });
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          for (final (i, day) in _days.indexed)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 110,
                  child: Text(weekdays[i],
                      style: sans(16, weight: FontWeight.w500)),
                ),
                Expanded(
                  child: PeriodsEditor(
                    periods: day,
                    day: weekdays[i],
                    closedLabel: widget.closedLabel,
                    enabled: widget.enabled,
                    onChanged: () => setState(() {}),
                  ),
                ),
              ],
            ),
          if (widget.enabled) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: OutlineAction(
                  label: 'Copy Monday to every day', onTap: _copyMonday),
            ),
            const FormIntro(
                'An end time earlier than the start means the next morning.'),
            if (error != null) failure(),
            FormSubmit(
              label: 'Save hours',
              busy: busy,
              onPressed: () => send(
                  () => widget.onSave([
                        for (final (i, day) in _days.indexed)
                          for (final p in day) {'day_of_week': i + 1, ...p.json},
                      ]),
                  then: widget.then),
            ),
          ],
        ],
      );
}
