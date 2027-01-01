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
import 'money.dart';

const _evidence = [
  Ask('evidence', 'What you found, and where', max: 1000),
  Ask('reason', 'Reason'),
];

const _detailSkeleton = [
  Align(alignment: Alignment.centerLeft, child: Bone(width: 130)),
  SizedBox(height: 16),
  OpsToolbar(title: 'MWK 00,000', actions: [Bone(width: 80)]),
  SizedBox(height: 24),
  SkeletonRows(count: 3, status: false),
];

const _paymentStatuses = {
  'pending': 'Waiting for the customer',
  'verifying': 'Being checked',
  'paid': 'Paid',
  'closed': 'Closed',
};

Widget _paymentStatus(Json p) => StatusLabel(
    _paymentStatuses[p['status']] ?? words(p['status'] as String),
    good: p['status'] == 'paid');

/// Online payments. The first tab is the ones an administrator must look at.
class OperationsPayments extends StatelessWidget {
  const OperationsPayments({super.key});

  @override
  Widget build(BuildContext context) => QueryList(
        tabs: const {
          'To check': 'admin/payments?status=verifying',
          'Waiting': 'admin/payments?status=pending',
          'Paid': 'admin/payments?status=paid',
          'Closed': 'admin/payments?status=closed',
        },
        intro:
            'Payments are confirmed by the provider. They come to you only when the provider doesn’t answer, or the time of payment isn’t certain.',
        empty: 'No payments here.',
        row: (p, open, _) => LiveRow(
          title: moneyText(p['amount_minor'] as int),
          subtitle: [
            'Order ${(p['order'] as Map)['reference']}',
            'started ${whenText(p['window_started_at'])}',
          ].join(' · '),
          trailing: [_paymentStatus(p)],
          onTap: open,
        ),
        detail: (p, back) => PaymentDetail(p['reference'] as String, back),
      );
}

class PaymentDetail extends StatelessWidget {
  const PaymentDetail(this.reference, this.onBack, {super.key});
  final String reference;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/payments/$reference';
    return ApiView(
      skeleton: _detailSkeleton,
      load: () => session.one(path),
      builder: (context, p, reload) {
        final charges = (p['charges'] as List).cast<Json>();
        final reviews = (p['reviews'] as List? ?? const []).cast<Json>();
        final history = (p['history'] as List? ?? const []).cast<Json>();
        final order = p['order'] as Map;
        final checking = p['status'] == 'verifying';
        final closable =
            !DateTime.now().isBefore(DateTime.parse(p['closable_at'] as String));
        // Money that arrived at an uncertain time.
        final untimed = [
          for (final c in charges)
            if (c['timing'] == 'unverified' && c['applied_as'] == null) c,
        ];

        Future<void> review(String decision,
            {required String title,
            required String text,
            required String action,
            List<Ask> fields = const []}) async {
          await askFor(context,
              title: title,
              text: text,
              action: action,
              done: 'Decision recorded',
              fields: [...fields, ..._evidence],
              request: (a) => strongly(
                  context,
                  () => session.call('POST', '$path/reviews',
                      {...a, 'decision': decision})));
          await reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('Back', onBack),
            OpsToolbar(
                kicker: 'Payment',
                title: moneyText(p['amount_minor'] as int),
                actions: [_paymentStatus(p)]),
            const SizedBox(height: 16),
            if (checking || p['status'] == 'paid') ...[
              Buttons([
                if (checking && untimed.isNotEmpty)
                  PrimaryAction(
                    label: 'Confirm the time of payment',
                    icon: null,
                    onTap: () => review('confirm_time',
                        title: 'When was it paid?',
                        text:
                            'Use the time in the provider’s own record, never what the customer says. Paid in time, the order goes to the restaurant. Paid late, the money goes back.',
                        action: 'Confirm the time',
                        fields: [
                          Ask.choice('charge_reference', 'Charge', {
                            for (final c in untimed)
                              c['reference'] as String:
                                  '${networks[c['network']] ?? c['network']} ending ${c['phone_last4']}, ${whenText(c['created_at'])}',
                          }),
                          const Ask.moment('paid_at',
                              'Time of payment, in this computer’s time'),
                        ]),
                  ),
                if (checking)
                  OutlineAction(
                    label: 'Keep waiting',
                    onTap: () => review('keep_waiting',
                        title: 'Keep waiting?',
                        text:
                            'The order stays open while DumaBuy keeps asking the provider.',
                        action: 'Keep waiting'),
                  ),
                if (checking && closable)
                  OutlineAction(
                    label: 'Close the order',
                    onTap: () => review('close',
                        title: 'Close this order?',
                        text:
                            'The order is cancelled and the customer is told. Money that was paid, or arrives later, goes back in full. This can’t be undone.',
                        action: 'Close the order'),
                  ),
                if (p['status'] == 'paid')
                  OutlineAction(
                    label: 'Propose a refund',
                    onTap: () async {
                      final amount = p['amount_minor'] as int;
                      await askFor(context,
                          title: 'Propose a refund',
                          text:
                              'Another administrator must approve exactly this amount.',
                          action: 'Propose',
                          done: 'Refund proposed',
                          fields: [
                            Ask.money('amount_minor', 'Give back', valid: (v) {
                              final minor = parseKwacha(v)!;
                              return minor < 1 || minor > amount
                                  ? 'Enter more than 0 and at most ${moneyText(amount)}'
                                  : null;
                            }),
                            const Ask('reason', 'Reason'),
                          ],
                          request: (a) => strongly(
                              context,
                              () => session.call(
                                  'POST', '$path/adjustments', a)));
                      await reload();
                    },
                  ),
              ]),
              const SizedBox(height: 16),
            ],
            if (checking && !closable) ...[
              InlineNotice(
                  'If this isn’t settled, you can close the order from ${whenText(p['closable_at'])}.'),
              const SizedBox(height: 16),
            ],
            Parts([
              Facts({
                'Payment': p['reference'] as String,
                'Order': order['reference'] as String,
                'Order is': words(order['status'] as String),
                'Closed because': p['close_reason'] == null
                    ? null
                    : words(p['close_reason'] as String),
                'Started': whenText(p['window_started_at']),
                'Had to be paid by': whenText(p['expires_at']),
              }, code: const {
                'Payment',
                'Order',
              }),
              _part('Charges', 'The customer hasn’t tried to pay.', [
                for (final c in charges)
                  NoteRow(
                    '${networks[c['network']] ?? c['network']} ending ${c['phone_last4']}',
                    [
                      '${moneyText(c['amount_minor'] as int)}, started ${whenText(c['created_at'])}',
                      'Charge ${c['reference']}',
                      if (c['provider_reference'] != null)
                        '${words(c['provider'] as String)} calls it ${c['provider_reference']}',
                      if (c['paid_at'] != null)
                        'Paid ${whenText(c['paid_at'])}${c['timing'] == null ? '' : ', ${c['timing']}'}',
                      if (c['provider_time'] != null)
                        'The provider’s time: ${c['provider_time']}',
                      if (c['timing_problem'] != null)
                        'Time not certain: ${words(c['timing_problem'] as String).toLowerCase()}',
                      if (c['failure_code'] != null)
                        'Failed: ${words(c['failure_code'] as String).toLowerCase()}',
                      if (c['provider_mode'] == 'test') 'Test money',
                    ],
                    trailing: [
                      StatusLabel(words(c['status'] as String),
                          good: c['status'] == 'succeeded'),
                    ],
                  ),
              ]),
              if (reviews.isNotEmpty)
                _part('Decisions', '', [
                  for (final r in reviews)
                    NoteRow(words(r['decision'] as String), [
                      '${r['administrator']}, ${whenText(r['decided_at'])}',
                      r['evidence'] as String?,
                      r['reason'] as String?,
                    ]),
                ]),
              _part('What happened', 'Nothing recorded yet.', [
                for (final e in history)
                  NoteRow(words(e['event'] as String), [
                    [
                      whenText(e['occurred_at']),
                      if (e['to'] != null)
                        'now ${words(e['to'] as String).toLowerCase()}',
                      'by ${words(e['source'] as String).toLowerCase()}',
                    ].join(', '),
                  ]),
              ]),
            ]),
          ],
        );
      },
    );
  }
}

Widget _part(String title, String empty, List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [PartHeading(title), RowsPanel(empty: empty, rows: rows)],
    );

const _alerts = {
  'administrator_changed': 'An administrator was added or removed',
  'charge_time_unverified': 'The time of a payment isn’t certain',
  'charge_without_answer': 'The provider doesn’t answer about a charge',
  'comparison_unavailable': 'A day couldn’t be compared with the provider',
  'customer_not_told': 'A customer couldn’t be told about a refund',
  'manual_return_problem': 'Something is wrong with money sent by hand',
  'money_unmatched': 'Money arrived that doesn’t fit an order',
  'paid_after_reported_failed': 'A charge reported as failed was paid',
  'payment_unresolved': 'A payment still isn’t settled',
  'reconciliation_differences': 'Our records differ from the provider’s',
  'refund_case_escalated': 'A refund is waiting for a decision',
  'refund_needs_approval': 'A refund needs a second person',
  'webhook_changed': 'The provider changed what it told us',
  'webhook_unknown_reference': 'The provider named a payment we don’t know',
};

/// What payments need a person for.
class PaymentAlerts extends StatelessWidget {
  const PaymentAlerts({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return QueryList(
      tabs: const {
        'Open': 'admin/payment-alerts',
        'All': 'admin/payment-alerts?resolved=1',
      },
      intro:
          'Taking or finishing an alert only says who looks after it. It decides nothing about money.',
      empty: 'No alerts.',
      row: (a, open, reload) {
        Future<void> step(String name, String done) async {
          await act(
              context,
              () =>
                  session.call('POST', 'admin/payment-alerts/${a['id']}/$name'),
              done: done);
          await reload();
        }

        final about =
            a['suspense_reference'] != null || a['payment_reference'] != null;
        return NoteRow(
          _alerts[a['kind']] ?? words(a['kind'] as String),
          [
            [
              'Raised ${whenText(a['raised_at'])}',
              if ((a['occurrences'] as int) > 1)
                '${a['occurrences']} times, last ${whenText(a['last_raised_at'])}',
              if (a['taken_by'] != null) 'taken by ${a['taken_by']}',
            ].join(' · '),
            if (a['order_reference'] != null) 'Order ${a['order_reference']}',
            if (a['refund_reference'] != null)
              'Refund ${a['refund_reference']}',
          ],
          trailing: [
            if (a['resolved_at'] != null)
              const StatusLabel('Finished', good: true)
            else if (a['urgency'] == 'urgent')
              const StatusLabel('Urgent', good: false),
            if (about) OutlineAction(label: 'Open', onTap: open),
            if (a['resolved_at'] == null) ...[
              if (a['taken_at'] == null)
                OutlineAction(
                    label: 'Take', onTap: () => step('take', 'It’s yours')),
              OutlineAction(
                  label: 'Finish',
                  onTap: () async {
                    if (!await confirm(context,
                        title: 'Finish this alert?',
                        text: 'It leaves the list of open alerts for everyone. Finish it once the problem is dealt with.',
                        action: 'Finish alert',
                        keep: 'Keep it open')) {
                      return;
                    }
                    if (!context.mounted) return;
                    await step('resolve', 'Alert finished');
                  }),
            ],
          ],
        );
      },
      detail: (a, back) => switch (a['suspense_reference']) {
        final String item => SuspenseDetail(item, back),
        _ => PaymentDetail(a['payment_reference'] as String, back),
      },
    );
  }
}

const _suspenseKinds = {
  'amount_mismatch': 'The wrong amount was paid',
  'duplicate_charge': 'An order was paid twice',
  'unmatched': 'Money we can’t place',
  'unexpected': 'Money nobody expected',
};

const _suspenseStatuses = {
  'open': 'To decide',
  'awaiting_second_approval': 'Needs a second person',
  'awaiting_return': 'To send back',
  'resolved': 'Settled',
};

const _outcomes = {
  'refund_charge': 'Refund the second payment',
  'return_to_sender': 'Send it back to the payer',
  'match_to_charge': 'It belongs to a charge',
  'provider_correction': 'The provider corrects it',
};

Widget _suspenseStatus(Json item) => StatusLabel(
    _suspenseStatuses[item['status']] ?? words(item['status'] as String),
    good: item['status'] == 'resolved');

/// Money that arrived but doesn't fit an order.
class UnmatchedMoney extends StatelessWidget {
  const UnmatchedMoney({super.key});

  @override
  Widget build(BuildContext context) => QueryList(
        tabs: const {
          'To settle': 'admin/suspense-items',
          'All': 'admin/suspense-items?resolved=1',
        },
        intro:
            'Money that doesn’t fit an order is held here until someone decides where it goes. Most decisions need two people.',
        empty: 'No money is waiting.',
        row: (s, open, _) => LiveRow(
          title: moneyText(s['amount_minor'] as int),
          subtitle: [
            _suspenseKinds[s['kind']] ?? words(s['kind'] as String),
            'found ${whenText(s['found_at'])}',
          ].join(' · '),
          trailing: [_suspenseStatus(s)],
          onTap: open,
        ),
        detail: (s, back) => SuspenseDetail(s['reference'] as String, back),
      );
}

class SuspenseDetail extends StatelessWidget {
  const SuspenseDetail(this.reference, this.onBack, {super.key});
  final String reference;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/suspense-items/$reference';
    return ApiView(
      skeleton: _detailSkeleton,
      load: () => session.one(path),
      builder: (context, s, reload) {
        final charge = s['charge'] as Map?;
        final decisions = (s['decisions'] as List? ?? const []).cast<Json>();
        final returns = (s['returns'] as List? ?? const []).cast<Json>();
        final proposal =
            decisions.where((d) => d['action'] == 'proposed').lastOrNull;
        final kind = s['kind'];
        final status = s['status'];
        final duplicate = kind == 'duplicate_charge';

        Future<void> ask(String rest,
            {required String title,
            required String action,
            required String done,
            String? text,
            List<Ask> fields = const [],
            Json extra = const {}}) async {
          await askFor(context,
              title: title,
              text: text,
              action: action,
              done: done,
              fields: [...fields, ..._evidence],
              request: (a) => strongly(
                  context,
                  () =>
                      session.call('POST', '$path/$rest', {...a, ...extra})));
          await reload();
        }

        Future<void> answer(bool approve) => ask(
              'decisions/${proposal!['id']}/answer',
              title: approve ? 'Approve this?' : 'Turn this down?',
              text:
                  '${proposal['administrator']} proposed: ${_outcomes[proposal['outcome']]}.',
              action: approve ? 'Approve' : 'Turn down',
              done: approve ? 'Approved' : 'Turned down',
              extra: {'approve': approve},
            );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('Back', onBack),
            OpsToolbar(
                kicker: _suspenseKinds[kind] ?? words(kind as String),
                title: moneyText(s['amount_minor'] as int),
                actions: [_suspenseStatus(s)]),
            const SizedBox(height: 16),
            if (status != 'resolved') ...[
              Buttons([
                if (status == 'open')
                  PrimaryAction(
                    label: 'Decide',
                    icon: null,
                    onTap: () => ask('decisions',
                        title: 'Where does this money go?',
                        text:
                            'You can decide alone only when you give all of it back and the provider shows that the number we charged paid it. Anything else needs a second person.',
                        action: 'Send',
                        done: 'Decision recorded',
                        fields: [
                          Ask.choice('outcome', 'Decision', {
                            if (duplicate)
                              'refund_charge': _outcomes['refund_charge']!
                            else
                              'return_to_sender':
                                  _outcomes['return_to_sender']!,
                            if (kind == 'unmatched' || kind == 'unexpected')
                              'match_to_charge': _outcomes['match_to_charge']!,
                            'provider_correction':
                                _outcomes['provider_correction']!,
                          }),
                          Ask('charge_reference', 'Charge it belongs to',
                              max: 26,
                              valid: (v) => v.trim().length == 26
                                  ? null
                                  : 'A charge has 26 letters and digits',
                              when: (a) => a['outcome'] == 'match_to_charge'),
                          if (charge != null)
                            Ask.toggle('original_payer_verified',
                                'The provider shows our customer’s number as the payer',
                                when: (a) => const [
                                      'refund_charge',
                                      'return_to_sender',
                                    ].contains(a['outcome'])),
                        ]),
                  ),
                if (status == 'awaiting_second_approval' &&
                    proposal != null) ...[
                  PrimaryAction(
                      label: 'Approve', icon: null, onTap: () => answer(true)),
                  OutlineAction(
                      label: 'Turn down', onTap: () => answer(false)),
                ],
                if (status == 'awaiting_return' &&
                    returns.every((r) => !const ['created', 'processing']
                        .contains(r['status'])))
                  PrimaryAction(
                    label: 'Send it back',
                    icon: null,
                    onTap: () => ask('returns',
                        title: 'Send the money back',
                        text: charge == null
                            ? 'We never charged this payer, so enter the number the provider shows.'
                            : 'It goes to the number that paid, ending ${charge['phone_last4']}.',
                        action: 'Send it back',
                        done: 'Return started',
                        fields: [
                          if (charge == null)
                            const Ask('phone', 'Phone number', max: 32),
                          const Ask.toggle(
                              'by_hand', 'We transfer it ourselves'),
                        ]),
                  ),
                OutlineAction(
                    label: 'Add a note',
                    onTap: () => ask('notes',
                        title: 'Add a note',
                        action: 'Add note',
                        done: 'Note added')),
              ]),
              const SizedBox(height: 16),
            ],
            Parts([
              Facts({
                'Reference': s['reference'] as String,
                'Provider': words(s['provider'] as String),
                'Provider calls it': s['provider_reference'] as String?,
                'Found': whenText(s['found_at']),
                'Settled': whenText(s['resolved_at']),
                if (charge != null) ...{
                  'Our charge': charge['reference'] as String,
                  'Payment': charge['payment_reference'] as String,
                  'We asked for': moneyText(charge['amount_minor'] as int),
                  'Number we charged': 'ending ${charge['phone_last4']}',
                },
              }, code: const {
                'Reference',
                'Provider calls it',
                'Our charge',
                'Payment',
              }),
              if (returns.isNotEmpty)
                _part('Sent back', '', [
                  for (final r in returns)
                    TransferRow('admin/suspense-returns', r, reload),
                ]),
              _part('Decisions and notes', 'Nobody has looked at it yet.', [
                for (final d in decisions)
                  NoteRow(
                      [
                        words(d['action'] as String),
                        if (d['outcome'] != null)
                          _outcomes[d['outcome']] ??
                              words(d['outcome'] as String),
                      ].join(': '),
                      [
                        '${d['administrator']}, ${whenText(d['decided_at'])}',
                        if (d['charge_reference'] != null)
                          'Charge ${d['charge_reference']}',
                        d['evidence'] as String?,
                        d['reason'] as String?,
                      ]),
              ]),
            ]),
          ],
        );
      },
    );
  }
}

const _transferStatuses = {
  'created': 'To send',
  'processing': 'On its way',
  'succeeded': 'Arrived',
  'failed': 'Failed',
  'returned': 'Came back',
  'cancelled': 'Cancelled',
};

/// Money going back to someone. When an administrator transfers it by hand, one
/// person sends it and another checks that it arrived.
class TransferRow extends StatelessWidget {
  const TransferRow(this.path, this.money, this.reload,
      {super.key, this.lines = const [], this.canReplace = false});

  /// Where these are in the API.
  final String path;
  final Json money;
  final Future<void> Function() reload;
  final List<String?> lines;
  final bool canReplace;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final status = money['status'];
    final byHand = money['method'] == 'manual';
    final at = '$path/${money['reference']}';

    Future<void> number() async {
      Json? found;
      await act(
          context,
          () async => found = (await strongly(
                  context, () => session.call('POST', '$at/recipient')))['data']
              as Json);
      if (found == null || !context.mounted) return;
      await showSwivtDialog<void>(context,
          title: 'Number to pay',
          builder: (_) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(found!['phone'] as String, style: mono(24)),
                  const SizedBox(height: 12),
                  const FormIntro('It is recorded that you looked at this.'),
                ],
              ));
    }

    Future<void> check(bool arrived) async {
      if (!await confirm(context,
          title: arrived ? 'Did it arrive?' : 'Did it fail?',
          text: arrived
              ? 'Confirm only if you see the transfer in the provider’s own records. Someone other than the sender must do this.'
              : 'Say this only if the provider’s own records show no such transfer.',
          action: arrived ? 'It arrived' : 'It isn’t there')) {
        return;
      }
      if (!context.mounted) return;
      await act(
          context,
          () => strongly(context,
              () => session.call('POST', '$at/check', {'found': arrived})),
          done: 'Recorded');
      await reload();
    }

    return NoteRow(
      moneyText(money['amount_minor'] as int),
      [
        '${byHand ? 'Transferred by hand' : 'Through the provider'}, to the number ending ${money['recipient_last4']}',
        ...lines,
      ],
      trailing: [
        StatusLabel(
            _transferStatuses[status] ?? words(status as String),
            good: status == 'succeeded'),
        if (byHand && const ['created', 'processing'].contains(status))
          OutlineAction(label: 'Show number', onTap: number),
        if (byHand && status == 'created')
          OutlineAction(
              label: 'I sent it',
              onTap: () async {
                await askFor(context,
                    title: 'Record the transfer',
                    text:
                        'Another administrator then checks that it arrived.',
                    action: 'Record',
                    done: 'Transfer recorded',
                    fields: [
                      Ask('transfer_reference', 'Reference of the transfer',
                          max: 128,
                          valid: (v) => RegExp(
                                      r'^[A-Za-z0-9][A-Za-z0-9._/-]*$')
                                  .hasMatch(v.trim())
                              ? null
                              : 'Use letters, digits and . _ / - only'),
                    ],
                    request: (a) => strongly(
                        context, () => session.call('POST', '$at/sent', a)));
                await reload();
              }),
        if (byHand && status == 'processing') ...[
          OutlineAction(label: 'It arrived', onTap: () => check(true)),
          OutlineAction(label: 'Not there', onTap: () => check(false)),
        ],
        if (canReplace && const ['failed', 'returned'].contains(status))
          OutlineAction(
              label: 'Try again',
              onTap: () async {
                await askFor(context,
                    title: 'Send this refund again',
                    action: 'Send again',
                    done: 'New refund started',
                    fields: const [
                      Ask.choice('method', 'How', {
                        'provider': 'Through the provider',
                        'manual': 'We transfer it ourselves',
                      }),
                    ],
                    request: (a) => strongly(context,
                        () => session.call('POST', '$at/replace', a)));
                await reload();
              }),
      ],
    );
  }
}

const _refundReasons = {
  'order_rejected': 'The restaurant rejected the order',
  'customer_cancelled': 'The customer cancelled',
  'restaurant_cancelled': 'The restaurant cancelled',
  'delivery_failed': 'The delivery failed',
  'late_payment': 'Paid too late',
  'time_unverified': 'The time of payment wasn’t certain',
  'order_already_ended': 'The order had already ended',
  'duplicate_payment': 'Paid twice',
  'adjustment': 'Adjustment',
};

/// Refunds someone must decide, and the money on its way back.
class OperationsRefunds extends StatefulWidget {
  const OperationsRefunds({super.key});

  @override
  State<OperationsRefunds> createState() => _OperationsRefundsState();
}

class _OperationsRefundsState extends State<OperationsRefunds> {
  static const _cases = 'Decisions';
  static const _money = 'Money going back';
  String _tab = _cases;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tabs(
              labels: const [_cases, _money],
              active: _tab,
              onSelect: (t) => setState(() => _tab = t)),
          const SizedBox(height: 24),
          if (_tab == _cases)
            QueryList(
              key: const ValueKey(_cases),
              tabs: const {
                'To decide': 'admin/refund-cases?status=escalated',
                'Second person':
                    'admin/refund-cases?status=awaiting_second_approval',
                'With the restaurant':
                    'admin/refund-cases?status=awaiting_owner',
                'Refunded': 'admin/refund-cases?status=approved',
                'No refund': 'admin/refund-cases?status=declined',
              },
              empty: 'Nothing here.',
              row: (c, open, _) => LiveRow(
                title: caseKinds[c['kind']] ?? words(c['kind'] as String),
                subtitle: [
                  'Paid ${moneyText(c['charged_minor'] as int)}',
                  'opened ${whenText(c['created_at'])}',
                ].join(' · '),
                trailing: [
                  StatusLabel(
                      caseStatuses[c['status']] ??
                          words(c['status'] as String),
                      good: const ['approved', 'declined']
                          .contains(c['status'])),
                ],
                onTap: open,
              ),
              detail: (c, back) => _CaseDetail(c['id'] as int, back),
            )
          else
            QueryList(
              key: const ValueKey(_money),
              tabs: const {
                'To send': 'admin/refunds?status=created',
                'On its way': 'admin/refunds?status=processing',
                'Failed': 'admin/refunds?status=failed',
                'Came back': 'admin/refunds?status=returned',
                'Arrived': 'admin/refunds?status=succeeded',
              },
              empty: 'Nothing here.',
              row: (r, _, reload) => TransferRow(
                'admin/refunds',
                r,
                reload,
                canReplace: r['is_excess'] != true,
                lines: [
                  '${_refundReasons[r['reason']] ?? words(r['reason'] as String)} · ${whenText(r['created_at'])}',
                  'Order ${r['order_reference']}',
                  if (r['provider_reference'] != null)
                    'Transfer ${r['provider_reference']}',
                ],
              ),
            ),
        ],
      );
}

class _CaseDetail extends StatelessWidget {
  const _CaseDetail(this.id, this.onBack);
  final int id;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/refund-cases/$id';
    return ApiView(
      skeleton: _detailSkeleton,
      load: () => session.one(path),
      builder: (context, c, reload) {
        final order = c['order'] as Map;
        final left = c['refundable_minor'] as int;
        final status = c['status'];
        final deadline = c['owner_deadline_at'] as String?;
        // The clock decides, even if the API hasn't moved the case yet.
        final ours = status == 'escalated' ||
            (status == 'awaiting_owner' &&
                deadline != null &&
                !DateTime.now().isBefore(DateTime.parse(deadline)));
        final proposal = (c['decisions'] as List).cast<Json>().lastOrNull;

        Future<void> answer(bool approve) async {
          await askWhy(context,
              title: approve ? 'Approve this refund?' : 'Turn this down?',
              text:
                  '${proposal!['name']} proposed ${moneyText(proposal['amount_minor'] as int)}: ${proposal['reason']}',
              action: approve ? 'Approve' : 'Turn down',
              done: approve ? 'Refund approved' : 'Turned down',
              max: 500,
              optional: approve,
              request: (why) => strongly(
                  context,
                  () => session.call(
                      'POST',
                      '$path/decisions/${proposal['id']}/answer',
                      {'approve': approve, 'reason': why})));
          await reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('All refunds', onBack),
            OpsToolbar(
                title: caseKinds[c['kind']] ?? words(c['kind'] as String),
                actions: [
                  StatusLabel(caseStatuses[status] ?? words(status as String),
                      good: const ['approved', 'declined'].contains(status)),
                ]),
            const SizedBox(height: 16),
            if (ours) ...[
              Buttons([
                PrimaryAction(
                  label: 'Decide',
                  icon: null,
                  onTap: () async {
                    await askFor(context,
                        title: 'Decide the refund',
                        text:
                            'Giving back all that is left, ${moneyText(left)}, happens at once. Any other amount needs a second administrator.',
                        action: 'Decide',
                        done: 'Decision recorded',
                        fields: [
                          Ask.money('amount_minor', 'Give back',
                              initial: left,
                              valid: (v) => parseKwacha(v)! > left
                                  ? 'At most ${moneyText(left)}'
                                  : null),
                          const Ask('reason', 'Reason'),
                        ],
                        request: (a) => strongly(
                            context,
                            () =>
                                session.call('POST', '$path/decisions', a)));
                    await reload();
                  },
                ),
              ]),
              const SizedBox(height: 16),
            ],
            if (status == 'awaiting_second_approval' && proposal != null) ...[
              Buttons([
                PrimaryAction(
                    label:
                        'Approve ${moneyText(proposal['amount_minor'] as int)}',
                    icon: null,
                    onTap: () => answer(true)),
                OutlineAction(label: 'Turn down', onTap: () => answer(false)),
              ]),
              const SizedBox(height: 16),
            ],
            Parts([
              Facts({
                'Order': order['reference'] as String,
                'Payment': c['payment_reference'] as String,
                'Why it was opened': c['opening_reason'] as String?,
                'Paid': moneyText(c['charged_minor'] as int),
                'Left to refund': moneyText(left),
                'Decided': switch (c['amount_minor']) {
                  final int given => moneyText(given),
                  _ => null,
                },
                'Restaurant decides by':
                    status == 'awaiting_owner' ? whenText(deadline) : null,
                'Customer told': whenText(c['customer_told_at']),
              }, code: const {
                'Order',
                'Payment',
              }),
              CaseDecisions(c),
            ]),
          ],
        );
      },
    );
  }
}

const _accounts = {
  'provider_clearing': 'With the provider',
  'customer_funds_held': 'Held for customers’ orders',
  'suspense': 'Unmatched money',
  'provider_fee_expense': 'Provider fees paid',
  'payment_loss_expense': 'Losses',
};

const _differences = {
  'missing_at_provider': 'The provider doesn’t have it',
  'unknown_to_duma': 'We don’t have it',
  'different_amount': 'The amounts differ',
  'not_confirmed': 'The provider doesn’t confirm it',
};

/// Payments across DumaBuy, and how they compare with the provider's records.
class PaymentReports extends StatefulWidget {
  const PaymentReports({super.key});

  @override
  State<PaymentReports> createState() => _PaymentReportsState();
}

class _PaymentReportsState extends State<PaymentReports> {
  String _tab = 'Totals';

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tabs(
            labels: const [
              'Totals',
              'Balances',
              'Differences',
              'Days compared',
            ],
            active: _tab,
            onSelect: (t) => setState(() => _tab = t)),
        const SizedBox(height: 24),
        KeyedSubtree(
          key: ValueKey(_tab),
          child: switch (_tab) {
            'Totals' => ReportPeriod(
                groups: const {
                  'day': 'By day',
                  'restaurant': 'By restaurant',
                  'network': 'By network',
                  'status': 'By status',
                },
                builder: (context, query, group) => ApiView(
                  skeleton: const [SkeletonRows(status: false)],
                  load: () => session.one('admin/payment-report?$query'),
                  builder: (context, report, _) => ReportTable(
                    report,
                    fees: true,
                    switch (group) {
                      'day' => reportDay,
                      'network' => (r) =>
                          networks[r['key']] ?? words('${r['key']}'),
                      'restaurant' => (r) =>
                          r['name'] as String? ?? 'Restaurant ${r['key']}',
                      _ => (r) => words('${r['key']}'),
                    },
                  ),
                ),
              ),
            'Balances' => ApiView(
                load: () => session.list('admin/ledger-balances'),
                builder: (context, rows, _) =>
                    RowsPanel(empty: 'No money has moved yet.', rows: [
                  for (final b in rows)
                    NoteRow(
                      _accounts[b['account']] ?? words(b['account'] as String),
                      [
                        [
                          '${b['provider_account']}',
                          if (b['provider_mode'] == 'test') 'test money',
                        ].join(' · '),
                      ],
                      trailing: [
                        Text(_signed(b['balance_minor'] as int),
                            style: sans(17,
                                weight: FontWeight.w500, tabular: true)),
                      ],
                    ),
                ]),
              ),
            'Differences' => QueryList(
                tabs: const {
                  'Open': 'admin/payment-differences',
                  'All': 'admin/payment-differences?resolved=1',
                },
                intro:
                    'Every day our records are compared with the provider’s. Explaining a difference closes it, but moves no money.',
                empty: 'No differences.',
                row: (d, _, reload) => NoteRow(
                  _differences[d['kind']] ?? words(d['kind'] as String),
                  [
                    dayText(DateTime.parse(d['day'] as String)),
                    [
                      if (d['duma_amount_minor'] case final int ours)
                        'Ours ${moneyText(ours)}',
                      if (d['provider_amount_minor'] case final int theirs)
                        'theirs ${moneyText(theirs)}',
                    ].join(', '),
                    [
                      d['duma_reference'],
                      d['provider_reference'],
                    ].nonNulls.join(' · '),
                    if (d['explanation'] != null)
                      '${d['explained_by'] ?? 'Someone'}: ${d['explanation']}',
                  ],
                  trailing: [
                    if (d['resolved_at'] != null)
                      const StatusLabel('Explained', good: true)
                    else
                      OutlineAction(
                          label: 'Explain',
                          onTap: () async {
                            await askWhy(context,
                                title: 'Explain this difference',
                                text:
                                    'Say what caused it and where you saw that.',
                                label: 'Explanation',
                                action: 'Close it',
                                done: 'Difference closed',
                                max: 500,
                                request: (why) => strongly(
                                    context,
                                    () => session.call(
                                        'POST',
                                        'admin/payment-differences/${d['id']}/explain',
                                        {'explanation': why})));
                            await reload();
                          }),
                  ],
                ),
              ),
            _ => QueryList(
                tabs: const {'All': 'admin/payment-reconciliations'},
                empty: 'No day has been compared yet.',
                row: (d, _, _) {
                  final open = d['open_differences'] as int;
                  return LiveRow(
                    title: dayText(DateTime.parse(d['day'] as String)),
                    subtitle:
                        '${d['account']} · ${d['matched']} payments the same · compared ${whenText(d['compared_at'])}',
                    trailing: [
                      if (d['status'] != 'compared')
                        const StatusLabel('Provider didn’t answer',
                            good: false)
                      else
                        StatusLabel(
                            open == 0 ? 'All the same' : '$open to explain',
                            good: open == 0),
                    ],
                  );
                },
              ),
          },
        ),
      ],
    );
  }
}

String _signed(int minor) =>
    minor < 0 ? '−${moneyText(-minor)}' : moneyText(minor);
