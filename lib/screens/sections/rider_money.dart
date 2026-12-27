import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../widgets/ask.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';
import 'deliveries.dart';
import 'riders.dart';

/// [moneyText], also for money taken back.
String signedMoney(int minor) =>
    minor < 0 ? '− ${moneyText(-minor)}' : moneyText(minor);

const _earningKinds = {
  'delivery': 'Delivery',
  'failed_delivery': 'Failed delivery',
  'incentive': 'Extra pay',
  'adjustment': 'Correction',
};

const _caseKinds = {
  'earning_dispute': 'The rider questions their pay',
  'failed_delivery': 'Pay for a failed delivery',
  'incentive': 'Extra pay',
  'correction': 'Correction of pay',
  'cash_difference': 'The cash didn’t add up',
  'cash_not_handed_over': 'Cash not handed over',
  'delivery_dispute': 'Dispute about a delivery',
};

const _caseStatuses = {
  'open': 'To decide',
  'proposed': 'Needs a second person',
  'approved': 'Approved',
  'closed': 'Closed',
};

/// What a rider earned and the cash they still have.
class RiderEarnings extends StatefulWidget {
  const RiderEarnings(this.rider, this.name, this.onOpen, {super.key});
  final String rider;
  final String name;
  final void Function(Widget Function(VoidCallback back)) onOpen;

  @override
  State<RiderEarnings> createState() => _RiderEarningsState();
}

class _RiderEarningsState extends State<RiderEarnings> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      key: ValueKey(_page),
      load: () => session.call('GET',
          'admin/riders/${widget.rider}/earnings?per_page=10&page=${_page + 1}'),
      builder: (context, reply, _) {
        final summary = reply['summary'] as Map? ?? const {};
        final cash =
            (summary['cash_to_hand_over'] as List? ?? const []).cast<Json>();
        return Parts([
          for (final e in (summary['earned'] as List? ?? const []).cast<Json>())
            Facts({
              'Earned this week': signedMoney(e['this_week_minor'] as int),
              'Earned this month': signedMoney(e['this_month_minor'] as int),
              'Earned in all': signedMoney(e['total_minor'] as int),
            }),
          if (cash.isNotEmpty)
            part(
                summary['may_take_cash_orders'] == false
                    ? 'Cash to hand over: no more cash orders until they do'
                    : 'Cash to hand over',
                '',
                [
                  for (final c in cash)
                    LiveRow(
                      title: moneyText(c['amount_minor'] as int),
                      subtitle: [
                        c['restaurant'],
                        'since ${whenText(c['delivered_at'])}',
                        if (c['declared_minor'] case final int said
                            when said != c['amount_minor'])
                          'the rider said ${moneyText(said)}',
                      ].join(' · '),
                      onTap: () => widget.onOpen((back) => DeliveryDetail(
                          c['delivery_reference'] as String, back)),
                    ),
                ]),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              part('Earnings', 'Nothing earned yet.', [
                for (final e in (reply['data'] as List).cast<Json>())
                  LiveRow(
                    title: signedMoney(e['amount_minor'] as int),
                    subtitle: [
                      _earningKinds[e['kind']] ?? words(e['kind'] as String),
                      whenText(e['earned_at']),
                    ].join(' · '),
                    onTap: switch ((
                      e['delivery_reference'],
                      e['case_reference']
                    )) {
                      (_, final String found) => () =>
                          widget.onOpen((back) => CaseDetail(found, back)),
                      (final String job, _) => () =>
                          widget.onOpen((back) => DeliveryDetail(job, back)),
                      _ => null,
                    },
                  ),
              ], actions: [
                OutlineAction(
                    label: 'Give extra pay',
                    icon: LucideIcons.plus,
                    onTap: () => openCase(context, widget.rider)),
              ]),
              Pager(
                  page: _page,
                  pages: (reply['meta'] as Map?)?['last_page'] as int? ?? 1,
                  onPage: (p) => setState(() => _page = p)),
            ],
          ),
        ]);
      },
    );
  }
}

/// Opens a case about a rider's money: for [delivery], or extra pay without one.
Future<void> openCase(BuildContext context, String rider,
    {Json? delivery}) async {
  final session = SessionScope.read(context);
  final cash = delivery?['status'] == 'delivered' &&
      (delivery?['order'] as Map?)?['payment_method'] == 'cash';
  await askFor(context,
      title: delivery == null ? 'Give extra pay' : 'Open a case',
      text:
          'This only opens the case. Under Rider cases one administrator proposes an amount and another approves it.',
      action: 'Open the case',
      done: 'Case opened. It’s under Rider cases',
      fields: [
        if (delivery != null)
          Ask.choice('kind', 'What about?', {
            'correction': _caseKinds['correction']!,
            'delivery_dispute': _caseKinds['delivery_dispute']!,
            'incentive': _caseKinds['incentive']!,
            if (cash)
              'cash_not_handed_over': _caseKinds['cash_not_handed_over']!,
          }),
        const Ask('reason', 'What happened, or what it’s for'),
      ],
      request: (a) => strongly(
          context,
          () => session.call('POST', 'admin/riders/$rider/cases', {
                'kind': 'incentive',
                ...a,
                'delivery_reference': delivery?['reference'],
              })));
}

/// What riders are paid. A rule is never changed, only followed by a new one.
class RiderPay extends StatelessWidget {
  const RiderPay({super.key});

  Future<void> _publish(BuildContext context, List<Json> rules) async {
    final session = SessionScope.read(context);
    // The rule seen last, so that two people never overwrite each other.
    final last =
        rules.where((r) => r['currency'] == 'MWK').firstOrNull;
    await askFor(context,
        title: 'New pay rule',
        text:
            'It counts for orders offered from then on. What riders were already promised stays the same.',
        action: 'Publish',
        done: 'Pay rule published',
        fields: [
          Ask.money('minimum_minor', 'Least they earn for a delivery',
              initial: last?['minimum_minor'],
              valid: (v) => parseKwacha(v) == 0 ? 'Enter more than 0' : null),
          Ask('included_distance_m', 'Distance included, in metres',
              max: 6,
              initial: '${last?['included_distance_m'] ?? ''}',
              valid: between(0, 100000)),
          Ask.money('per_km_minor', 'For every kilometre after that',
              initial: last?['per_km_minor']),
          const Ask.toggle('later', 'Start later'),
          Ask.moment('effective_from', 'Starts, in this computer’s time',
              when: (a) => a['later'] == true),
          const Ask('note', 'Why it changes'),
        ],
        request: (a) => strongly(
            context,
            () => session.call('POST', 'admin/rider-pay-policies', {
                  'currency': 'MWK',
                  'minimum_minor': a['minimum_minor'],
                  'included_distance_m':
                      int.parse(a['included_distance_m']! as String),
                  'per_km_minor': a['per_km_minor'],
                  'note': a['note'],
                  'effective_from': a['effective_from'],
                  'expected_reference': last?['reference'],
                })));
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      load: () => session.list('admin/rider-pay-policies'),
      builder: (context, rules, reload) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rules.isEmpty) ...[
            const InlineNotice(
                'There is no pay rule yet, so restaurants can’t ask for a rider. Publish the first one.'),
            const SizedBox(height: 16),
          ],
          part('Pay rules', 'None yet.', [
            for (final r in rules)
              NoteRow(
                'At least ${moneyText(r['minimum_minor'] as int)}',
                [
                  '${distanceText(r['included_distance_m'] as int)} included, then ${moneyText(r['per_km_minor'] as int)} for every kilometre',
                  'From ${whenText(r['effective_from'])}, by ${r['created_by']}',
                  r['note'] as String?,
                ],
                trailing: [
                  if (r['is_current'] == true)
                    const StatusLabel('Now', good: true)
                  else if (DateTime.parse(r['effective_from'] as String)
                      .isAfter(DateTime.now()))
                    const StatusLabel('Later', good: false),
                ],
              ),
          ], actions: [
            OutlineAction(
                label: 'New rule',
                icon: LucideIcons.plus,
                onTap: () async {
                  await _publish(context, rules);
                  await reload();
                }),
          ]),
        ],
      ),
    );
  }
}

Widget _caseStatus(Json c) => StatusLabel(
    _caseStatuses[c['status']] ?? words(c['status'] as String),
    good: c['status'] == 'approved' || c['status'] == 'closed');

/// Money of riders that people must decide about.
class RiderCases extends StatelessWidget {
  const RiderCases({super.key});

  @override
  Widget build(BuildContext context) => QueryList(
        tabs: const {
          'To decide': 'admin/rider-cases?status=open',
          'To approve': 'admin/rider-cases?status=proposed',
          'Approved': 'admin/rider-cases?status=approved',
          'Closed': 'admin/rider-cases?status=closed',
          'All': 'admin/rider-cases',
        },
        intro:
            'One administrator proposes an amount and another approves it. Nobody decides about themselves.',
        empty: 'No cases here.',
        row: (c, open, _) => LiveRow(
          title: _caseKinds[c['kind']] ?? words(c['kind'] as String),
          subtitle: [
            (c['rider'] as Map)['name'],
            'opened ${whenText(c['opened_at'])}',
            c['reason'],
          ].nonNulls.join(' · '),
          trailing: [_caseStatus(c)],
          onTap: open,
        ),
        detail: (c, back) => CaseDetail(c['reference'] as String, back),
      );
}

class CaseDetail extends StatelessWidget {
  const CaseDetail(this.reference, this.onBack, {super.key});
  final String reference;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/rider-cases/$reference';
    return ApiView(
      skeleton: riderSkeleton,
      load: () => session.one(path),
      builder: (context, c, reload) {
        final status = c['status'];
        final kind = c['kind'];
        final cash = c['cash'] as Map?;
        final proposed = c['proposed_amount_minor'] as int?;
        final promised = c['promised_minor'] as int?;
        // Extra pay and pay for a failure are never taken from a rider.
        final takes = kind != 'incentive' && kind != 'failed_delivery';

        Future<void> decide(String step, String done,
            {required String title,
            required String text,
            required String action,
            required List<Ask> fields,
            Json Function(Answers)? body}) async {
          await askFor(context,
              title: title,
              text: text,
              action: action,
              done: done,
              fields: fields,
              request: (a) => strongly(context,
                  () => session.call('POST', '$path/$step', body?.call(a) ?? a)));
          await reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('Back', onBack),
            OpsToolbar(
                kicker: 'Rider case',
                title: _caseKinds[kind] ?? words(kind as String),
                actions: [_caseStatus(c)]),
            const SizedBox(height: 16),
            Buttons([
              if (status == 'open') ...[
                if (cash == null)
                  PrimaryAction(
                    label: 'Propose an amount',
                    icon: null,
                    onTap: () => decide('propose', 'Amount proposed',
                        title: 'Propose an amount',
                        text:
                            'Another administrator must approve exactly this amount.',
                        action: 'Propose',
                        fields: [
                          if (takes)
                            const Ask.choice('way', 'Which way?', {
                              'give': 'Add to what the rider earned',
                              'take': 'Take from what the rider earned',
                            }),
                          Ask.money('amount_minor', 'Amount',
                              initial: kind == 'failed_delivery' ? promised : null,
                              valid: (v) {
                            final minor = parseKwacha(v)!;
                            if (minor == 0) return 'Enter more than 0';
                            return kind == 'failed_delivery' &&
                                    promised != null &&
                                    minor > promised
                                ? 'At most what was promised, ${moneyText(promised)}'
                                : null;
                          }),
                          const Ask('reason', 'Reason'),
                        ],
                        body: (a) => {
                              'amount_minor': (a['way'] == 'take' ? -1 : 1) *
                                  (a['amount_minor']! as int),
                              'reason': a['reason'],
                            }),
                  ),
                OutlineAction(
                  label: 'Close without money',
                  onTap: () => decide('close', 'Case closed',
                      title: 'Close this case?',
                      text: cash == null
                          ? 'It ends without money.'
                          : 'Close it when the cash is settled, and say how.',
                      action: 'Close the case',
                      fields: const [Ask('reason', 'Reason', max: 1000)]),
                ),
              ],
              if (status == 'proposed' && proposed != null) ...[
                PrimaryAction(
                  label: 'Approve ${signedMoney(proposed)}',
                  icon: LucideIcons.check,
                  onTap: () async {
                    if (await confirm(context,
                            title: 'Approve ${signedMoney(proposed)}?',
                            text: proposed < 0
                                ? 'It’s taken from what the rider earned.'
                                : 'It’s added to what the rider earned.',
                            action: 'Approve') &&
                        context.mounted) {
                      await act(
                          context,
                          () => strongly(
                              context,
                              () => session.call('POST', '$path/approve',
                                  {'amount_minor': proposed})),
                          done: 'Approved');
                      await reload();
                    }
                  },
                ),
                OutlineAction(
                  label: 'Refuse',
                  onTap: () => decide('refuse', 'Sent back to be decided',
                      title: 'Refuse this amount?',
                      text: 'The case opens again, for another proposal.',
                      action: 'Refuse',
                      fields: const [Ask('reason', 'Reason', max: 1000)]),
                ),
              ],
              if (c['closed_at'] == null)
                OutlineAction(
                  label: 'Add a note',
                  onTap: () => decide('notes', 'Note added',
                      title: 'Add a note',
                      text: 'Only administrators see it.',
                      action: 'Add',
                      fields: const [Ask('reason', 'Note', max: 1000)]),
                ),
            ]),
            const SizedBox(height: 24),
            Parts([
              Facts({
                'Rider': (c['rider'] as Map)['name'] as String,
                'Said': c['reason'] as String?,
                'Opened':
                    '${whenText(c['opened_at'])}, by the ${words(c['opened_by'] as String).toLowerCase()}',
                'Closed': whenText(c['closed_at']),
                'Promised for the delivery':
                    promised == null ? null : moneyText(promised),
                'Proposed': proposed == null ? null : signedMoney(proposed),
                if (cash != null) ...{
                  'Cash expected': _money(cash['expected_minor']),
                  'The rider said': _money(cash['declared_minor']),
                  'The restaurant received': _money(cash['received_minor']),
                },
                'Delivery': c['delivery_reference'] as String?,
                'Order': c['order_reference'] as String?,
              }, code: const {
                'Delivery',
                'Order',
              }),
              part('What happened', 'Nothing recorded yet.', [
                for (final e in (c['events'] as List? ?? const []).cast<Json>())
                  NoteRow(
                      [
                        words(e['event'] as String),
                        if (e['amount_minor'] case final int minor)
                          signedMoney(minor),
                      ].join(', '),
                      [
                        [e['by'], whenText(e['occurred_at'])]
                            .nonNulls
                            .join(', '),
                        e['note'] as String?,
                      ]),
              ]),
            ]),
          ],
        );
      },
    );
  }
}

String? _money(Object? minor) => minor is int ? moneyText(minor) : null;
