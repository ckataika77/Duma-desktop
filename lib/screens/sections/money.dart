import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/ask.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'orders.dart';

const networks = {
  'airtel_money': 'Airtel Money',
  'tnm_mpamba': 'TNM Mpamba',
};

/// Replaced in tests.
DateTime Function() clockNow = DateTime.now;

int _sum(List<Json> rows, String field) =>
    rows.fold(0, (n, r) => n + (r[field] as int? ?? 0));

/// Chooses the days a report is about, and whether it is of test money. Test
/// payments are offered only against a local API, where there are no others.
class ReportPeriod extends StatefulWidget {
  const ReportPeriod(
      {super.key, required this.builder, this.groups = const {}});

  /// How the API may group it, with what to call each. Nothing to choose when
  /// empty.
  final Map<String, String> groups;
  final Widget Function(BuildContext context, String query, String group)
      builder;

  @override
  State<ReportPeriod> createState() => _ReportPeriodState();
}

class _ReportPeriodState extends State<ReportPeriod> {
  static const _spans = {'7 days': 7, '30 days': 30, '90 days': 90};
  String _span = '30 days';

  /// The days chosen under Other days.
  late DateTime _to = _back(1);
  late DateTime _from = _back(30);
  late String _group = widget.groups.keys.firstOrNull ?? 'day';
  bool _test = false;

  /// The first of the last [days] days. The app may stay open past midnight,
  /// so today is asked for each time.
  static DateTime _back(int days) {
    final now = clockNow();
    return DateTime(now.year, now.month, now.day - days + 1);
  }

  @override
  Widget build(BuildContext context) {
    final local = SessionScope.of(context).api.localHost != null;
    final days = _spans[_span];
    final from = days == null ? _from : _back(days);
    final to = days == null ? _to : _back(1);
    // The API takes at most 366 days.
    final wrong = to.isBefore(from)
        ? 'The last day is before the first.'
        : to.difference(from).inDays > 364
            ? 'Choose a year or less.'
            : null;
    final query = Uri(queryParameters: {
      'from': isoDay(from),
      'to': isoDay(to),
      if (widget.groups.isNotEmpty) 'group_by': _group,
      if (_test) 'mode': 'test',
    }).query;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IntrinsicWidth(
              child: Tabs(
                labels: [..._spans.keys, 'Other days'],
                active: _span,
                onSelect: (s) => setState(() {
                  // Other days start from the ones on screen.
                  _from = from;
                  _to = to;
                  _span = s;
                }),
              ),
            ),
            if (widget.groups.isNotEmpty)
              IntrinsicWidth(
                child: Tabs(
                  labels: widget.groups.values.toList(),
                  active: widget.groups[_group]!,
                  onSelect: (s) => setState(() => _group = widget
                      .groups.entries
                      .firstWhere((g) => g.value == s)
                      .key),
                ),
              ),
            if (local)
              SwivtSwitch('Test payments', _test,
                  (v) => setState(() => _test = v)),
          ],
        ),
        if (_span == 'Other days') ...[
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: FormTwo(
              SwivtDateInput(
                  label: 'From',
                  initial: _from,
                  onChanged: (d) => setState(() => _from = d)),
              SwivtDateInput(
                  label: 'To',
                  initial: _to,
                  onChanged: (d) => setState(() => _to = d)),
            ),
          ),
        ],
        const SizedBox(height: 24),
        if (wrong != null)
          InlineError(wrong)
        else
          KeyedSubtree(
              key: ValueKey(query),
              child: widget.builder(context, query, _group)),
      ],
    );
  }
}

/// A total that opens nothing, among [Figures].
class Total extends StatelessWidget {
  const Total(this.label, this.value, this.note, {super.key});
  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: SwivtColors.card,
          borderRadius: BorderRadius.circular(SwivtRadius.ticket),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: sans(16, color: SwivtColors.text3)),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: sans(30,
                      weight: FontWeight.w500, height: 1.15, tabular: true)),
            ),
            const SizedBox(height: 10),
            Text(note, style: sans(15, color: SwivtColors.text3)),
          ],
        ),
      );
}

/// Payments and refunds side by side for each day, status, network or
/// restaurant in a report.
class ReportTable extends StatelessWidget {
  const ReportTable(this.report, this.nameOf, {super.key, this.fees = false});
  final Json report;
  final String Function(Json row) nameOf;
  final bool fees;

  @override
  Widget build(BuildContext context) {
    final paid = (report['payments'] as List).cast<Json>();
    final back = (report['refunds'] as List).cast<Json>();
    final rows = <String, (Json?, Json?)>{};
    for (final p in paid) {
      rows['${p['key']}'] = (p, null);
    }
    for (final r in back) {
      rows['${r['key']}'] = (rows['${r['key']}']?.$1, r);
    }
    final keys = rows.keys.toList();
    if (report['group_by'] == 'day') keys.sort((a, b) => b.compareTo(a));
    Widget cell(String text, {bool head = false, bool first = false}) =>
        Expanded(
          flex: first ? 3 : 2,
          child: Text(text,
              textAlign: first ? TextAlign.left : TextAlign.right,
              style: sans(16,
                  color: head ? SwivtColors.text3 : SwivtColors.ink,
                  tabular: true)),
        );
    Widget line(List<Widget> cells) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(children: cells));
    String amount(Json? row, String field) =>
        row == null ? '–' : moneyText(row[field] as int? ?? 0);
    return RowsPanel(empty: 'No payments in these days.', rows: [
      if (rows.isNotEmpty)
        line([
          cell('', head: true, first: true),
          cell('Payments', head: true),
          cell('Paid', head: true),
          cell('Refunded', head: true),
          if (fees) cell('Provider fees', head: true),
        ]),
      for (final key in keys)
        line([
          cell(nameOf((rows[key]!.$1 ?? rows[key]!.$2)!), first: true),
          cell('${rows[key]!.$1?['count'] ?? 0}'),
          cell(amount(rows[key]!.$1, 'amount_minor')),
          cell(amount(rows[key]!.$2, 'amount_minor')),
          if (fees)
            cell(moneyText((rows[key]!.$1?['fee_minor'] as int? ?? 0) +
                (rows[key]!.$2?['fee_minor'] as int? ?? 0))),
        ]),
    ]);
  }
}

String reportDay(Json row) => dayText(DateTime.parse(row['key'] as String));

/// What customers paid the restaurant, online and in cash.
class RestaurantPayments extends StatelessWidget {
  const RestaurantPayments({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ReportPeriod(
      builder: (context, query, _) => ApiView(
        skeleton: const [
          SkeletonFigures(3),
          SizedBox(height: 28),
          SkeletonRows(status: false),
        ],
        load: () => session
            .one('restaurants/${restaurant.id}/payment-summary?$query'),
        builder: (context, report, _) {
          final paid = (report['payments'] as List).cast<Json>();
          final back = (report['refunds'] as List).cast<Json>();
          final cash = (report['cash_collected'] as List).cast<Json>();
          final off = _sum(cash, 'difference_minor');
          return Parts([
            Figures([
              Total('Paid online', moneyText(_sum(paid, 'amount_minor')),
                  '${_sum(paid, 'count')} payments'),
              Total('Refunded', moneyText(_sum(back, 'amount_minor')),
                  '${_sum(back, 'count')} refunds'),
              Total(
                  'Cash recorded',
                  moneyText(_sum(cash, 'amount_minor')),
                  off == 0
                      ? '${_sum(cash, 'count')} orders'
                      : '${moneyText(off.abs())} ${off < 0 ? 'less' : 'more'} than the orders came to'),
            ]),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PartHeading('Online payments by day'),
                ReportTable(report, reportDay),
              ],
            ),
          ]);
        },
      ),
    );
  }
}

const caseKinds = {
  'failed_delivery': 'Failed delivery',
  'dispute': 'Customer’s dispute',
  'adjustment': 'Adjustment',
};

const caseStatuses = {
  'awaiting_owner': 'Waiting for the restaurant',
  'escalated': 'Waiting for DumaBuy',
  'awaiting_second_approval': 'Needs a second person',
  'approved': 'Refunded',
  'declined': 'No refund',
};

/// Who decided what about a refund, oldest first.
class CaseDecisions extends StatelessWidget {
  const CaseDecisions(this.refundCase, {super.key});
  final Json refundCase;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PartHeading('Decisions'),
          RowsPanel(empty: 'Nobody has decided yet.', rows: [
            for (final d in (refundCase['decisions'] as List).cast<Json>())
              NoteRow(
                '${words(d['action'] as String)}: ${moneyText(d['amount_minor'] as int)}',
                [
                  '${d['name']} (${d['by'] == 'owner' ? 'restaurant' : 'DumaBuy'}), ${whenText(d['decided_at'])}',
                  d['reason'] as String?,
                ],
              ),
          ]),
        ],
      );
}

/// Failed deliveries that were paid online, whose refund the owner decides.
class RestaurantRefunds extends StatelessWidget {
  const RestaurantRefunds({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'restaurants/${restaurant.id}/refund-cases';
    return QueryList(
      tabs: {'To decide': path, 'All': '$path?decided=1'},
      intro:
          'When a paid order can’t be delivered because the customer was unreachable or refused it, you decide how much they get back. After 48 hours DumaBuy decides instead. Other refunds happen by themselves.',
      empty: 'No refunds to decide.',
      row: (c, open, reload) {
        final order = c['order'] as Map;
        final refundable = c['refundable_minor'] as int;
        final waiting = c['status'] == 'awaiting_owner';
        return NoteRow(
          failureTexts[order['delivery_failure_code']] ?? 'Failed delivery',
          [
            'Paid ${moneyText(c['charged_minor'] as int)} · order ${order['reference']}',
            if (waiting) 'Decide by ${whenText(c['owner_deadline_at'])}',
            if (c['amount_minor'] case final int given)
              given == 0 ? 'No refund' : 'Refunded ${moneyText(given)}',
          ],
          trailing: [
            if (waiting)
              OutlineAction(
                label: 'Decide',
                onTap: () async {
                  await askFor(context,
                      title: 'Decide the refund',
                      text:
                          'You can give back anything from 0 to ${moneyText(refundable)}. This can’t be changed afterwards. If you give nothing, the customer may ask DumaBuy to look at it.',
                      action: 'Decide',
                      done: 'Refund decided',
                      fields: [
                        Ask.money('amount_minor', 'Give back',
                            initial: refundable,
                            valid: (v) => parseKwacha(v)! > refundable
                                ? 'At most ${moneyText(refundable)}'
                                : null),
                        const Ask('reason', 'Reason'),
                      ],
                      request: (a) => session.call(
                          'POST',
                          '${ordersPath(restaurant, order['branch_id'] as int)}/${order['reference']}/refund-decision',
                          a));
                  await reload();
                },
              )
            else
              StatusLabel(caseStatuses[c['status']] ?? words('${c['status']}'),
                  good: const ['approved', 'declined'].contains(c['status'])),
          ],
        );
      },
    );
  }
}
