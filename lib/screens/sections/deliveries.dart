import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../widgets/ask.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';
import 'orders.dart' show failureTexts;
import 'rider_money.dart';
import 'riders.dart';

const _statuses = {
  'offered': 'Asked',
  'accepted': 'Taken',
  'to_restaurant': 'To the restaurant',
  'picked_up': 'Picked up',
  'in_transit': 'To the customer',
  'returning': 'Coming back',
  'delivered': 'Delivered',
  'returned': 'Came back',
  'failed': 'Failed',
  'interrupted': 'Stopped',
  'released': 'Given back',
  'unassigned': 'Taken away',
  'declined': 'Declined',
  'expired': 'Not answered',
  'withdrawn': 'Withdrawn',
};

const _doubts = {
  'mocked': 'The phone sent a made-up position',
  'impossible_speed': 'Moved faster than anyone rides',
  'far_from_place': 'Said they had arrived while far away',
};

String deliveryStatusText(Object? status) =>
    _statuses[status] ?? words(status as String);

String _doubt(Json f) => [
      _doubts[f['kind']] ?? words(f['kind'] as String),
      switch ((f['kind'], f['value'])) {
        ('impossible_speed', final num v) => '$v km/h',
        ('far_from_place', final num v) => distanceText(v),
        _ => null,
      },
    ].nonNulls.join(', ');

/// Metres for reading, such as `850 m` or `3.2 km`.
String distanceText(num metres) => metres < 1000
    ? '${metres.round()} m'
    : '${(metres / 1000).toStringAsFixed(1)} km';

/// How long ago something was measured.
String agoText(int seconds) => seconds < 60
    ? 'just now'
    : seconds < 3600
        ? '${seconds ~/ 60} min ago'
        : '${seconds ~/ 3600} h ago';

class DeliveryRow extends StatelessWidget {
  const DeliveryRow(this.delivery, {super.key, required this.onTap});
  final Json delivery;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = delivery;
    final shop = d['restaurant'] as Map;
    return LiveRow(
      title: '${shop['name']}, ${shop['branch']}',
      subtitle: [
        (d['rider'] as Map)['display_name'],
        'taken ${whenText(d['accepted_at'])}',
        if (d['failure_code'] case final String code)
          failureTexts[code] ?? words(code),
      ].join(' · '),
      trailing: [
        StatusLabel(deliveryStatusText(d['status']),
            good: d['status'] == 'delivered'),
      ],
      onTap: onTap,
    );
  }
}

/// Orders riders took, under way and past.
class OperationsDeliveries extends StatelessWidget {
  const OperationsDeliveries({super.key});

  @override
  Widget build(BuildContext context) => QueryList(
        tabs: const {
          'Under way': 'admin/deliveries?state=active',
          'Coming back': 'admin/deliveries?state=returning',
          'Failed': 'admin/deliveries?state=failed',
          'Doubtful': 'admin/deliveries?state=flagged',
          'Delivered': 'admin/deliveries?state=delivered',
          'All': 'admin/deliveries',
        },
        empty: 'No deliveries here.',
        row: (d, open, _) => DeliveryRow(d, onTap: open),
        detail: (d, back) => DeliveryDetail(d['reference'] as String, back),
      );
}

/// One delivery, and what an administrator may do about it.
class DeliveryDetail extends StatelessWidget {
  const DeliveryDetail(this.reference, this.onBack, {super.key});
  final String reference;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/deliveries/$reference';
    return ApiView(
      every: const Duration(seconds: 20),
      skeleton: riderSkeleton,
      load: () => session.one(path),
      builder: (context, d, reload) {
        final status = d['status'];
        final order = d['order'] as Map;
        final shop = d['restaurant'] as Map;
        final rider = d['rider'] as Map;
        final working = d['closed_at'] == null;
        final flags = (d['location_flags'] as List? ?? const []).cast<Json>();
        final looks = (d['looked_at_by'] as List? ?? const []).cast<Json>();

        Future<void> because(String step,
            {required String title,
            required String text,
            required String action,
            required String done}) async {
          if (await askWhy(context,
              title: title,
              text: text,
              action: action,
              done: done,
              max: 500,
              request: (why) =>
                  session.call('POST', '$path/$step', {'reason': why}))) {
            await reload();
          }
        }

        Future<void> show(String title, Map<String, String?> facts) =>
            showSwivtDialog<void>(context,
                title: title, builder: (_) => Facts(facts));

        Future<void> position() async {
          Json? at;
          if (!await act(context, () async {
            at = (await session.call('GET', '$path/position'))['data'] as Json?;
          })) {
            return;
          }
          if (!context.mounted) return;
          await show('Where ${rider['display_name']} is', {
            'Position': at == null
                ? 'Their phone hasn’t sent one'
                : '${at!['latitude']}, ${at!['longitude']}',
            if (at != null) 'Measured': agoText(at!['age_seconds'] as int),
          });
          await reload();
        }

        Future<void> contact() async {
          Json? found;
          await askFor(context,
              title: 'See the customer’s details?',
              text:
                  'Only when the delivery can’t be put right without them. Your name and reason are recorded.',
              action: 'Show them',
              fields: const [Ask('reason', 'Why you need them')],
              request: (a) => strongly(context, () async {
                    found = (await session.call('POST', '$path/contact', a))[
                        'data'] as Json;
                  }));
          if (found == null || !context.mounted) return;
          final to = found!['address'] as Map;
          await show('The customer', {
            'Name': found!['customer_name'] as String?,
            'Phone': found!['phone'] as String?,
            'Address':
                [to['line'], to['area'], to['city']].nonNulls.join(', '),
            'Landmark': to['landmark'] as String?,
          });
          await reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('Back', onBack),
            OpsToolbar(
                kicker: 'Delivery',
                title: '${shop['name']}, ${shop['branch']}',
                actions: [
                  StatusLabel(deliveryStatusText(status),
                      good: status == 'delivered'),
                ]),
            const SizedBox(height: 16),
            if (status == 'returning' &&
                order['status'] != 'delivery_failed') ...[
              const InlineNotice(
                  'The restaurant answers first whether the food came back. You can close this if they don’t answer.'),
              const SizedBox(height: 16),
            ],
            Buttons([
              if (status == 'accepted' || status == 'to_restaurant')
                OutlineAction(
                  label: 'Take it from the rider',
                  onTap: () => because('unassign',
                      title: 'Take this delivery away?',
                      text:
                          'The rider is told, and DumaBuy looks for another one.',
                      action: 'Take it away',
                      done: 'Looking for another rider'),
                ),
              if (status == 'picked_up' || status == 'in_transit')
                OutlineAction(
                  label: 'Stop the delivery',
                  onTap: () => because('interrupt',
                      title: 'Stop this delivery?',
                      text:
                          'The rider already has the food. Nobody replaces them: the restaurant finishes the order itself.',
                      action: 'Stop it',
                      done: 'Delivery stopped'),
                ),
              if (status == 'returning' && order['status'] == 'delivery_failed')
                OutlineAction(
                  label: 'Close the return',
                  onTap: () => because('close-return',
                      title: 'Close this return?',
                      text:
                          'Use it when nobody will confirm that the food came back. The rider can then take other orders.',
                      action: 'Close it',
                      done: 'Return closed'),
                ),
              if (working)
                OutlineAction(label: 'See where they are', onTap: position),
              OutlineAction(label: 'Customer’s details', onTap: contact),
              OutlineAction(
                label: 'Open a case',
                onTap: () => openCase(context, rider['reference'] as String,
                    delivery: d),
              ),
            ]),
            const SizedBox(height: 24),
            Parts([
              Facts({
                'Rider':
                    '${rider['display_name']}, ${(vehicleNames[rider['vehicle_type']] ?? words(rider['vehicle_type'] as String)).toLowerCase()}',
                'Order': order['reference'] as String,
                'Order is': words(order['status'] as String),
                'Paid': order['payment_method'] == 'cash'
                    ? 'In cash, to the rider'
                    : 'Online',
                'Distance': switch (d['distance_m']) {
                  final num m => '${distanceText(m)} in a straight line',
                  _ => null,
                },
                'Taken': whenText(d['accepted_at']),
                'At the restaurant': whenText(d['arrived_at_restaurant_at']),
                'Picked up': whenText(d['picked_up_at']),
                'At the customer': whenText(d['arrived_at_customer_at']),
                'Turned back': whenText(d['returning_at']),
                'Ended': whenText(d['closed_at']),
                'Why it failed': switch (d['failure_code']) {
                  final String code => failureTexts[code] ?? words(code),
                  _ => null,
                },
                'Pickup proved by': _proof(d['pickup_proof']),
                'Delivery proved by': _proof(d['delivery_proof']),
                'Wrong codes': d['wrong_codes'] == 0
                    ? null
                    : '${d['wrong_codes']} typed',
              }, code: const {
                'Order',
              }),
              if (flags.isNotEmpty)
                part('Doubtful positions', '', [
                  for (final f in flags)
                    NoteRow(_doubt(f), [whenText(f['flagged_at'])]),
                ]),
              part('What happened', 'Nothing recorded yet.', [
                for (final e
                    in (d['events'] as List? ?? const []).cast<Json>())
                  NoteRow(words(e['event'] as String), [
                    [
                      e['administrator'] ?? words(e['actor'] as String),
                      whenText(e['occurred_at']),
                      if (e['distance_m'] case final num m)
                        '${distanceText(m)} from the place',
                    ].join(', '),
                    _why(e['reason'] as String?),
                  ]),
              ]),
              if (looks.isNotEmpty)
                part('Who looked', '', [
                  for (final l in looks)
                    NoteRow(
                        '${l['administrator']} saw ${l['subject'] == 'contact' ? 'the customer’s details' : 'where the rider was'}',
                        [whenText(l['occurred_at']), l['reason'] as String?]),
                ]),
            ]),
          ],
        );
      },
    );
  }
}

String? _proof(Object? proof) => switch (proof) {
      'code' => 'The code',
      'restaurant_override' => 'The restaurant, without the code',
      final String other => words(other),
      _ => null,
    };

/// The history holds people's own words and the API's codes in one place.
String? _why(String? reason) => switch (reason) {
      'code' => 'Proved with the code',
      null => null,
      final r when failureTexts[r] != null => failureTexts[r],
      final r when RegExp(r'^[a-z]+(_[a-z]+)+$').hasMatch(r) => words(r),
      _ => reason,
    };

const _alerts = {
  'rider_lost_while_carrying': 'A rider dropped out with food on board',
  'delivery_failure_unanswered':
      'The restaurant didn’t answer about a failed delivery',
  'rider_silent_while_carrying': 'A rider with food has gone quiet',
  'delivery_return_unconfirmed': 'Nobody confirmed that the food came back',
  'rider_cash_overdue': 'A rider still has cash to hand over',
  'rider_positions_doubtful': 'A rider’s positions look wrong',
  'restaurant_overrides_frequent':
      'A restaurant often finishes riders’ orders itself',
};

/// What deliveries need a person for, and positions that look wrong.
class DeliveryAlerts extends StatelessWidget {
  const DeliveryAlerts({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return QueryList(
      tabs: const {
        'Open': 'admin/delivery-alerts',
        'All': 'admin/delivery-alerts?resolved=1',
        'Doubtful positions': 'admin/rider-location-flags',
      },
      intro:
          'Taking or finishing an alert only says who looks after it. A doubtful position is a reason to ask, not proof.',
      empty: 'Nothing here.',
      row: (a, open, reload) {
        if (a['flagged_at'] != null) {
          return NoteRow(_doubt(a), [
            whenText(a['flagged_at']),
          ], trailing: [
            OutlineAction(label: 'Open', onTap: open),
          ]);
        }

        Future<void> step(String name, String done) async {
          await act(
              context,
              () => session.call(
                  'POST', 'admin/delivery-alerts/${a['id']}/$name'),
              done: done);
          await reload();
        }

        return NoteRow(
          _alerts[a['kind']] ?? words(a['kind'] as String),
          [
            [
              if (a['restaurant'] case final Map shop) shop['name'],
              'raised ${whenText(a['raised_at'])}',
              if ((a['occurrences'] as int) > 1)
                '${a['occurrences']} times, last ${whenText(a['last_raised_at'])}',
              if (a['taken_by'] != null) 'taken by ${a['taken_by']}',
            ].join(' · '),
          ],
          trailing: [
            if (a['resolved_at'] != null)
              const StatusLabel('Finished', good: true)
            else if (a['urgency'] == 'urgent')
              const StatusLabel('Urgent', good: false),
            if (a['delivery_reference'] != null || a['rider_reference'] != null)
              OutlineAction(label: 'Open', onTap: open),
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
      detail: (a, back) => switch (a['delivery_reference']) {
        final String delivery => DeliveryDetail(delivery, back),
        _ => RiderDetail(a['rider_reference'] as String, back),
      },
    );
  }
}
