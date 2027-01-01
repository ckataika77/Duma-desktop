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
    'no_rider_found' => 'No rider was free. Look again, or deliver it yourselves',
    _ => 'No DumaBuy rider was asked',
  };
}

/// Whether it is before the time a scheduled order should be started. The API
/// takes no request for a rider until then.
bool tooEarlyForRider(Json order) => const ['upcoming', 'approaching']
    .contains((order['schedule'] as Map?)?['timing']);

/// Whether a DumaBuy rider can be asked for: until the food leaves, and not
/// while one is being looked for or has the order.
bool canFindRider(Json order, Json? delivery) =>
    delivery != null &&
    const ['accepted', 'preparing', 'ready'].contains(order['status']) &&
    !tooEarlyForRider(order) &&
    (delivery['status'] == 'not_requested' || delivery['closed_at'] != null);

/// Asks DumaBuy for a rider for the order at [path].
Future<void> findRider(BuildContext context, String path, Json order) async {
  final session = SessionScope.read(context);
  await act(context, () async {
    try {
      await session.call('POST', '$path/rider-search');
    } on ApiException catch (e) {
      if (e.code != 'rider_pay_not_configured') rethrow;
      // Only DumaBuy can set the pay, so say what the restaurant can do.
      throw ApiException(
          e.status,
          'DumaBuy riders aren’t available yet. ${order['status'] == 'ready' ? 'Choose' : 'Once it’s ready, choose'} “Deliver it ourselves”',
          code: e.code);
    }
  }, done: 'Looking for a rider');
}

/// What the restaurant does next about the delivery, in words, so nobody has
/// to guess when to stop pressing buttons.
class DeliveryGuide extends StatelessWidget {
  const DeliveryGuide(
      {super.key,
      required this.path,
      required this.order,
      required this.delivery,
      required this.reload,
      required this.ourselves});
  final String path;
  final Json order;
  final Json delivery;
  final Future<void> Function() reload;

  /// The button for when the restaurant delivers it. Only for a ready order.
  final Widget? ourselves;

  @override
  Widget build(BuildContext context) {
    final status = order['status'];
    final ready = status == 'ready';
    final name = (delivery['rider'] as Map?)?['display_name'] ?? 'The rider';
    final find = canFindRider(order, delivery);
    final (title, text) = switch (delivery['status']) {
      'searching' when delivery['closed_at'] == null => (
          'Looking for a DumaBuy rider',
          ready
              ? 'You don’t need to press anything. Keep the food until a rider comes.'
              : 'Carry on preparing the food, and press Mark ready when it’s done.'
        ),
      'rider_assigned' => (
          '$name is delivering this order',
          ready
              ? 'Give them the food and read out the pickup code. After that they do the rest, so there is nothing more to press.'
              : 'Carry on preparing the food, and press Mark ready when it’s done.'
        ),
      'on_the_way' => (
          '$name has the food',
          'They mark it delivered. There is nothing more to press.'
        ),
      _ when status == 'picked_up' && delivery['status'] != 'returning' => (
          'You are delivering this order yourselves',
          'Press Mark delivered once the customer has the food.'
        ),
      _
          when tooEarlyForRider(order) &&
              const ['accepted', 'preparing', 'ready'].contains(status) =>
        (
          'You can ask for a DumaBuy rider from ${whenShort((order['schedule'] as Map)['preparation_due_at'])}',
          'The customer wants this order later. That is when to start preparing it.'
        ),
      _ when find && ready => (
          'Who delivers this order?',
          delivery['status'] == 'no_rider_found'
              ? 'No rider was free. Look again, or deliver it yourselves.'
              : 'Choose one. If you deliver it yourselves, you can’t ask for a rider afterwards.'
        ),
      _ when find => (
          'Need a DumaBuy rider?',
          'You can ask for one now, or after the food is ready.'
        ),
      _ => (null, ''),
    };
    if (title == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Panel(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconBadge(LucideIcons.bike),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: sans(22, weight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(text,
                      style: sans(17, color: SwivtColors.text2, height: 1.4)),
                  if (find || ourselves != null) ...[
                    const SizedBox(height: 18),
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      if (find)
                        // Before the food is ready, the next step matters more.
                        if (ready)
                          PrimaryAction(
                              label: _findLabel,
                              icon: LucideIcons.bike,
                              onTap: () => _find(context))
                        else
                          OutlineAction(
                              label: _findLabel,
                              icon: LucideIcons.bike,
                              onTap: () => _find(context)),
                      ?ourselves,
                    ]),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _findLabel => delivery['status'] == 'not_requested'
      ? 'Find a DumaBuy rider'
      : 'Look again';

  Future<void> _find(BuildContext context) async {
    await findRider(context, path, order);
    await reload();
  }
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
    final early = tooEarlyForRider(order);
    final may = restaurant.can(Can.dispatchOrders);

    Future<void> step(String name, String done) async {
      await act(context, () => session.call('POST', '$path/$name'), done: done);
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
                onTap: () async {
                  if (!await confirm(context,
                      title: 'Stop looking for a rider?',
                      text: 'No DumaBuy rider comes for this order. You can look again later, or deliver it yourselves.',
                      action: 'Stop looking',
                      keep: 'Keep looking')) {
                    return;
                  }
                  if (!context.mounted) return;
                  await step('rider-search/cancel', 'Stopped looking');
                }),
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
                  style: sans(16, color: SwivtColors.text2, height: 1.5)),
            ),
            const SizedBox(width: 16),
            SelectableText(code,
                style: sans(32,
                    weight: FontWeight.w600, tabular: true, spacing: 3)),
          ],
        ),
      );
}
