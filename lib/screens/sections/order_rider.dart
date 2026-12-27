import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/ask.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';
import 'deliveries.dart';
import 'orders.dart' show failureTexts;
import 'riders.dart' show vehicleNames;

/// Whether a DumaBuy rider has this order now. Their steps are theirs to
/// record; the restaurant can, but must say why.
bool riderHasIt(Json? delivery) => const {
      'rider_assigned',
      'on_the_way',
      'returning',
    }.contains(delivery?['status']);

bool riderComesBack(Json? delivery) => delivery?['status'] == 'returning';

String _said(Json d) {
  final rider = d['rider'] as Map?;
  return switch (d['status']) {
    'searching' when rider != null => 'Asking ${rider['display_name']}',
    'searching' => 'Looking for a rider',
    'rider_assigned' when rider?['arrived_at_restaurant_at'] != null =>
      '${rider!['display_name']} is at the restaurant',
    'rider_assigned' => '${rider!['display_name']} is coming to collect it',
    'on_the_way' when rider?['arrived_at_customer_at'] != null =>
      '${rider!['display_name']} is at the customer’s',
    'on_the_way' => '${rider!['display_name']} is taking it to the customer',
    'returning' => '${rider!['display_name']} is bringing it back',
    'delivered' => 'A DumaBuy rider delivered it',
    'returned' => 'The rider brought it back',
    'failed' => 'The rider couldn’t deliver it',
    'interrupted' => 'The rider was stopped, so finish this order yourself',
    'no_rider_found' => 'No rider was free. Try again, or send it yourself',
    _ => 'No DumaBuy rider has it. You can ask for one, or send it yourself',
  };
}

/// Riders asked before, such as `2 declined, 1 not answered`.
String? _asked(Json d) {
  final counts = <String, int>{};
  for (final o in (d['earlier_offers'] as List).cast<Json>()) {
    counts.update(deliveryStatusText(o['status']).toLowerCase(), (n) => n + 1,
        ifAbsent: () => 1);
  }
  return counts.isEmpty
      ? null
      : counts.entries.map((e) => '${e.value} ${e.key}').join(', ');
}

/// Metres between two points, close enough for a town.
double _metres(num lat1, num lng1, num lat2, num lng2) {
  const perDegree = 111320;
  final x = (lng2 - lng1) * perDegree * cos(lat1 * pi / 180);
  final y = (lat2 - lat1) * perDegree;
  return sqrt(x * x + y * y);
}

String? _where(Map? position, Map? to) {
  if (position == null) return null;
  final lat = position['latitude'] as num;
  final lng = position['longitude'] as num;
  final ago = agoText(position['age_seconds'] as int);
  return switch ((to?['latitude'], to?['longitude'])) {
    (final num a, final num b) =>
      '${distanceText(_metres(lat, lng, a, b))} from the customer, $ago',
    _ => '$lat, $lng, $ago',
  };
}

/// The DumaBuy rider for an order: asking for one, who comes, and the code to
/// read out to them.
class OrderRider extends StatelessWidget {
  const OrderRider(
      {super.key,
      required this.restaurant,
      required this.path,
      required this.order,
      required this.delivery,
      required this.reload});
  final MyRestaurant restaurant;

  /// The order's own path.
  final String path;
  final Json order;
  final Json delivery;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final d = delivery;
    final rider = d['rider'] as Map?;
    final status = d['status'];
    final vehicle = rider?['vehicle'] as Map?;
    final failure = rider?['failure'] as Map?;
    final schedule = order['schedule'] as Map?;
    final waiting =
        const ['accepted', 'preparing', 'ready'].contains(order['status']);
    final early = schedule?['timing'] == 'upcoming';
    final may = restaurant.can(Can.dispatchOrders);

    Future<void> step(String name, String done) async {
      await act(context, () => session.call('POST', '$path/$name'), done: done);
      await reload();
    }

    Future<void> search() async {
      await act(context, () async {
        try {
          await session.call('POST', '$path/rider-search');
        } on ApiException catch (e) {
          if (e.code != 'rider_pay_not_configured') rethrow;
          // Only DumaBuy can set the pay, so say what the restaurant can do.
          throw ApiException(
              e.status,
              'DumaBuy riders aren’t available yet. ${order['status'] == 'ready' ? 'Use' : 'Once it’s ready, use'} Send out to deliver it yourself',
              code: e.code);
        }
      }, done: 'Looking for a rider');
      await reload();
    }

    Future<void> because(String name,
        {required String title,
        required String text,
        required String action,
        required String done}) async {
      await askWhy(context,
          title: title,
          text: text,
          action: action,
          done: done,
          max: 500,
          request: (why) =>
              session.call('POST', '$path/$name', {'reason': why}));
      await reload();
    }

    /// Ends the rider's way back. What the rider said happened counts, unless
    /// the restaurant says otherwise while the order is still open.
    Future<void> settle(String name,
        {required String title,
        required String text,
        required String action,
        required String done,
        bool why = false}) async {
      final open = order['status'] == 'picked_up';
      bool other(Answers a) => a['other'] == true;
      await askFor(context,
          title: title,
          text: [
            if (failure != null)
              'The rider said: ${failureTexts[failure['code']] ?? words(failure['code'] as String)}.',
            text,
          ].join(' '),
          action: action,
          done: done,
          fields: [
            if (why) const Ask('reason', 'Why it doesn’t come back'),
            if (open) ...[
              const Ask.toggle('other', 'Something else happened'),
              Ask.choice(
                  'failure_code',
                  'What happened?',
                  {
                    for (final MapEntry(:key, :value) in failureTexts.entries)
                      if (key != 'payment_not_collected' ||
                          order['payment_method'] == 'cash')
                        key: value,
                  },
                  when: other),
              Ask('note', 'Say what happened', when: other),
            ],
          ],
          request: (a) => session.call('POST', '$path/delivery/$name', {
                if (why) 'reason': a['reason'],
                if (other(a)) ...{
                  'failure_code': a['failure_code'],
                  'note': a['note'],
                },
              }));
      await reload();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PartHeading('DumaBuy rider', actions: [
          if (may && waiting && status == 'searching')
            OutlineAction(
                label: 'Stop looking',
                onTap: () => step('rider-search/cancel', 'Stopped looking')),
          if (may &&
              waiting &&
              !early &&
              (status == 'not_requested' || d['closed_at'] != null))
            OutlineAction(
                label: status == 'not_requested'
                    ? 'Find a rider'
                    : 'Look again',
                icon: LucideIcons.bike,
                onTap: search),
        ]),
        if (rider?['pickup_code'] case final String code) ...[
          _PickupCode(code, rider!['display_name'] as String),
          const SizedBox(height: 12),
        ],
        if (failure != null) ...[
          InlineNotice([
            'It wasn’t delivered: ${failureTexts[failure['code']] ?? words(failure['code'] as String)}.',
            if (failure['note'] case final String note) '“$note”',
            if (order['status'] == 'picked_up')
              'Answer before ${whenText(failure['answer_by'])}. After that the order ends as failed by itself.',
          ].join('\n')),
          const SizedBox(height: 12),
        ],
        Facts({
          'Now': early && status == 'not_requested'
              ? 'You can ask for a rider from ${whenText(schedule?['preparation_due_at'])}'
              : _said(d),
          'Rider': rider?['display_name'] as String?,
          'Vehicle': vehicle == null
              ? null
              : [
                  vehicleNames[vehicle['type']] ??
                      words(vehicle['type'] as String),
                  vehicle['registration'],
                ].nonNulls.join(', '),
          'Phone': rider?['phone'] as String?,
          'Where they are':
              _where(rider?['position'] as Map?, order['delivery'] as Map?),
          'Took it': whenText(rider?['accepted_at']),
          'At the restaurant': whenText(rider?['arrived_at_restaurant_at']),
          'Picked up': whenText(rider?['picked_up_at']),
          'At the customer': whenText(rider?['arrived_at_customer_at']),
          'Riders asked before': _asked(d),
        }),
        if (may && riderHasIt(d)) ...[
          const SizedBox(height: 12),
          Buttons([
            if (status == 'rider_assigned')
              OutlineAction(
                  label: 'Take it from the rider',
                  onTap: () => because('delivery/unassign',
                      title: 'Take it from ${rider!['display_name']}?',
                      text:
                          'They are told, and DumaBuy looks for another rider.',
                      action: 'Take it away',
                      done: 'Looking for another rider')),
            if (status == 'on_the_way')
              OutlineAction(
                  label: 'Stop the rider',
                  onTap: () => because('delivery/interrupt',
                      title: 'Stop ${rider!['display_name']}?',
                      text:
                          'They already have the food and nobody replaces them. You finish this order yourself.',
                      action: 'Stop them',
                      done: 'The rider was told to stop')),
            if (status == 'returning') ...[
              PrimaryAction(
                  label: 'The food is back',
                  icon: LucideIcons.check,
                  onTap: () => settle('confirm-return',
                      title: 'Is the food back?',
                      text:
                          'This ends the order as failed and lets the rider take others.',
                      action: 'It’s back',
                      done: 'Return confirmed')),
              OutlineAction(
                  label: 'It doesn’t come back',
                  onTap: () => settle('waive-return',
                      why: true,
                      title: 'End it without the food?',
                      text:
                          'This ends the order as failed and lets the rider take others.',
                      action: 'End it',
                      done: 'Closed without the food')),
            ],
          ]),
        ],
      ],
    );
  }
}

/// The code the restaurant reads out when it hands the food over.
class _PickupCode extends StatelessWidget {
  const _PickupCode(this.code, this.name);
  final String code;
  final String name;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: SwivtColors.card,
          borderRadius: BorderRadius.circular(SwivtRadius.card),
          border: Border.all(color: SwivtColors.line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                  'Read this code to $name when you hand the food over',
                  style: sans(13, color: SwivtColors.text2, height: 1.5)),
            ),
            const SizedBox(width: 16),
            SelectableText(code,
                style: sans(26,
                    weight: FontWeight.w600, tabular: true, spacing: 3)),
          ],
        ),
      );
}
