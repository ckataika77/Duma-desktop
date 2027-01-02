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
import '../../widgets/skeleton.dart';
import 'order_rider.dart';

/// How often open orders are read again. The API can't tell us about new ones.
const ordersEvery = Duration(seconds: 15);

const _open = ['pending', 'accepted', 'preparing', 'ready'];
const _past = [
  'delivered',
  'picked_up',
  'delivery_failed',
  'rejected',
  'cancelled',
];

String ordersPath(MyRestaurant restaurant, Object branchId) =>
    'restaurants/${restaurant.id}/branches/$branchId/orders';

String _statuses(List<String> all) => all.map((s) => 'status[]=$s').join('&');

bool _delivery(Json o) => o['channel'] == 'delivery';

/// Sent out, but not there yet. A pickup order is finished when collected.
bool _onTheWay(Json o) => o['status'] == 'picked_up' && _delivery(o);

bool _completed(Json o) =>
    o['status'] == 'delivered' || (o['status'] == 'picked_up' && !_delivery(o));

String orderStatusText(Json o) => switch (o['status']) {
      'pending' => 'New',
      'preparing' => 'Being prepared',
      'picked_up' => _delivery(o) ? 'On the way' : 'Collected',
      final other => words(other as String),
    };

Widget _status(Json o) => StatusLabel(orderStatusText(o),
    good: _completed(o) || o['status'] == 'ready',
    icon: switch (o['status']) {
      'pending' => LucideIcons.bellRing,
      'accepted' => LucideIcons.clipboardCheck,
      'preparing' => LucideIcons.cookingPot,
      'ready' => LucideIcons.packageCheck,
      'picked_up' when _delivery(o) => LucideIcons.bike,
      'rejected' || 'cancelled' || 'delivery_failed' => LucideIcons.circleX,
      _ => LucideIcons.circleCheck,
    });

const _affected = {
  'branch_unavailable': 'the branch is off',
  'platform_hold': 'DumaBuy has put the branch on hold',
  'closed': 'the branch is closed then',
  'opens_too_late': 'the branch opens too late to prepare it',
  'channel_not_offered': 'the branch no longer offers that',
};

/// Why a scheduled order can't be served as things are now, if so.
String? _trouble(Json o) => switch ((o['schedule'] as Map?)?['affected']) {
      final String cause => _affected[cause] ?? words(cause).toLowerCase(),
      _ => null,
    };

/// What moves an order on: its button, the API's name for it, and what is said
/// afterwards. Null when this member can't, or there is nothing next.
(String, String, String)? _next(Json o, MyRestaurant r) => switch (o['status']) {
      'pending' when r.can(Can.manageOrders) => (
          'Accept order',
          'accept',
          'Order accepted'
        ),
      'accepted' when r.can(Can.prepareOrders) => (
          'Start preparing',
          'start-preparing',
          'Being prepared'
        ),
      'preparing' when r.can(Can.prepareOrders) => (
          'Mark ready',
          'ready',
          'Order ready'
        ),
      'ready' when _delivery(o) && r.can(Can.dispatchOrders) => (
          'Deliver it ourselves',
          'hand-over',
          'Order on its way'
        ),
      'ready' when !_delivery(o) && r.can(Can.manageOrders) => (
          'Mark collected',
          'hand-over',
          'Order collected'
        ),
      'picked_up' when _delivery(o) && r.can(Can.dispatchOrders) => (
          'Mark delivered',
          'deliver',
          'Order delivered'
        ),
      _ => null,
    };

/// Asks before a step that finishes the order, which can't be taken back. The
/// steps before that are done all day, so they don't ask.
Future<bool> _sure(
    BuildContext context, Json o, (String, String, String) next) async {
  final delivery = _delivery(o);
  if (next.$2 == 'hand-over' && delivery) {
    // The one that surprised people: no rider can be asked for after it.
    return confirm(context,
        title: 'Deliver this order yourselves?',
        text:
            'Your own staff take it to the customer. No DumaBuy rider will come, and you can’t ask for one afterwards.',
        action: 'Yes, we deliver it',
        keep: 'Go back');
  }
  if (next.$2 == 'deliver' || next.$2 == 'hand-over') {
    return confirm(context,
        title:
            'Was order ${o['display_code']} ${delivery ? 'delivered' : 'collected'}?',
        text: 'This finishes the order and can’t be undone.',
        action: next.$1,
        keep: 'Not yet');
  }
  return true;
}

/// Moves the order on. When that finishes a cash order, asks for the cash. When
/// a DumaBuy rider has the order, asks why the restaurant does their step.
Future<void> _moveOn(BuildContext context, MyRestaurant restaurant,
    String path, Json order, (String, String, String) next) async {
  final session = SessionScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  Json? changed;
  var riders = false;
  final (_, step, done) = next;
  Future<void> send([String? why]) async {
    final reply = await session.call('POST',
        '$path/${order['reference']}/$step', why == null ? null : {'reason': why});
    changed = reply['data'] as Json?;
  }

  await act(context, () async {
    try {
      await send();
      showToast(messenger, done);
    } on ApiException catch (e) {
      if (e.code != 'override_reason_required') rethrow;
      riders = true;
    }
  });
  if (riders) {
    if (!context.mounted) return;
    await askWhy(context,
        title: 'A DumaBuy rider has this order',
        text:
            'The rider records this step, with a code as proof. If you do it yourself, say why. DumaBuy sees how often that happens.',
        action: 'Do it myself',
        done: done,
        max: 500,
        request: send);
    // The cash, if any, is with the rider.
    return;
  }
  final now = changed;
  if (now == null || !context.mounted) return;
  if (_completed(now) &&
      now['payment_method'] == 'cash' &&
      restaurant.can(Can.recordCash)) {
    await _recordCash(context, path, now);
  }
}

Future<bool> _recordCash(BuildContext context, String path, Json order) {
  final session = SessionScope.read(context);
  final due = order['total_minor'] as int;
  return askFor(context,
      title: 'Cash received',
      text:
          'Order ${order['display_code']} comes to ${moneyText(due)}. Enter what was really received, even if it’s different.',
      action: 'Record cash',
      done: 'Cash recorded',
      fields: [
        Ask.money('amount_minor', 'Received',
            initial: due,
            valid: (v) => parseKwacha(v) == 0 ? 'Enter more than 0' : null),
      ],
      request: (a) => session.call(
          'POST', '$path/${order['reference']}/cash-collections', a));
}

/// The orders of the branch being worked at.
class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, required this.restaurant, this.tab = 'New'});
  final MyRestaurant restaurant;

  /// The tab to begin on.
  final String tab;

  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  late String _tab = widget.tab;
  String? _reference;

  Future<List<Json>> _load(Session session, String path) async {
    final sees = widget.restaurant.can(Can.manageOrders) ||
        widget.restaurant.can(Can.dispatchOrders);
    final [waiting, out] = await Future.wait([
      session.list('$path?${_statuses(_open)}&per_page=50'),
      if (sees) _out(session, path) else Future.value(const <Json>[]),
    ]);
    return [...waiting, ...out];
  }

  /// Deliveries on the way. The API lists them together with every pickup ever
  /// collected, oldest first, so only the end of that list is read. An older
  /// one is still under Past.
  static Future<List<Json>> _out(Session session, String path) async {
    final query = '$path?${_statuses(const ['picked_up'])}&per_page=50';
    var reply = await session.call('GET', query);
    final last = (reply['meta'] as Map?)?['last_page'] as int? ?? 1;
    final found = <Json>[];
    for (var page = last > 2 ? last - 1 : 1; page <= last; page++) {
      if (page > 1) reply = await session.call('GET', '$query&page=$page');
      found.addAll((reply['data'] as List).cast<Json>());
    }
    return found.where(_onTheWay).toList();
  }

  static String _tabOf(Json o) => switch (o['status']) {
        'pending' => 'New',
        'accepted' when (o['schedule'] as Map?)?['timing'] == 'upcoming' =>
          'Later',
        'accepted' || 'preparing' => 'Kitchen',
        'ready' => 'Ready',
        _ => 'On the way',
      };

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final branch = session.branch;
    if (branch == null) {
      if (session.branches == null && session.branchesError == null) {
        return const Skeleton([SkeletonRows()]);
      }
      return RowsPanel(
          rows: const [],
          empty: session.branchesError ??
              'Add a branch first. Its orders will show here.');
    }
    final path = ordersPath(widget.restaurant, branch['id'] as int);
    if (_reference case final reference?) {
      return _OrderDetail(
        key: ValueKey(reference),
        restaurant: widget.restaurant,
        path: path,
        reference: reference,
        onBack: () => setState(() => _reference = null),
      );
    }
    final kitchen = !widget.restaurant.can(Can.manageOrders) &&
        !widget.restaurant.can(Can.dispatchOrders);
    void open(Json o) =>
        setState(() => _reference = o['reference'] as String);

    return ApiView(
      key: ValueKey(path),
      every: ordersEvery,
      load: () => _load(session, path),
      builder: (context, orders, reload) {
        final counts = <String, int>{};
        for (final o in orders) {
          counts.update(_tabOf(o), (n) => n + 1, ifAbsent: () => 1);
        }
        final affected = orders.where((o) => _trouble(o) != null).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (affected.isNotEmpty) ...[
              InlineNotice([
                'Some scheduled orders can’t be served as things are now:',
                for (final o in affected)
                  '${o['display_code']} for ${_time(o)}, because ${_trouble(o)}.',
              ].join('\n')),
              const SizedBox(height: 16),
            ],
            Tabs(
              labels: [
                'New',
                'Kitchen',
                'Ready',
                if (!kitchen) 'On the way',
                'Later',
                'Past',
              ],
              icons: const {
                'New': LucideIcons.bellRing,
                'Kitchen': LucideIcons.cookingPot,
                'Ready': LucideIcons.packageCheck,
                'On the way': LucideIcons.bike,
                'Later': LucideIcons.calendarClock,
                'Past': LucideIcons.history,
              },
              counts: counts,
              active: _tab,
              onSelect: (t) => setState(() => _tab = t),
            ),
            const SizedBox(height: 16),
            if (_tab == 'Past')
              _PastOrders(path, open)
            else
              _Cards(
                empty: switch (_tab) {
                  'New' =>
                    'No new orders. They show here by themselves when they come in.',
                  'Kitchen' => 'Nothing to prepare right now.',
                  'Ready' => 'Nothing is waiting to leave.',
                  'On the way' => 'No deliveries are out.',
                  _ => 'No accepted orders for later.',
                },
                rows: [
                  for (final o in orders)
                    if (_tabOf(o) == _tab)
                      _OrderRow(
                        o,
                        onTap: () => open(o),
                        action: switch (_next(o, widget.restaurant)) {
                          // Who delivers it is chosen on its own page, where
                          // it shows whether a rider is coming.
                          final next? when next.$2 == 'hand-over' &&
                                _delivery(o) =>
                            PrimaryAction(
                                label: 'Arrange delivery',
                                icon: LucideIcons.arrowRight,
                                trailingIcon: true,
                                onTap: () => open(o)),
                          // Preparing days early is a slip, so it takes
                          // opening the order.
                          final next? when _tab != 'Later' => _StepButton(
                              key: ValueKey((o['reference'], next.$2)),
                              label: next.$1,
                              sure: () => _sure(context, o, next),
                              onTap: () async {
                                await _moveOn(context, widget.restaurant, path,
                                    o, next);
                                // Someone else may have moved it first.
                                await reload();
                              }),
                          _ => null,
                        },
                      ),
                ],
              ),
          ],
        );
      },
    );
  }
}

String _time(Json o) => switch (o['schedule'] as Map?) {
      final s? => whenShort(s['scheduled_for']),
      _ => whenShort(o['placed_at']),
    };

/// An order as a card: what it is, what is in it, and the one next step.
class _OrderRow extends StatelessWidget {
  const _OrderRow(this.order, {required this.onTap, this.action});
  final Json order;
  final VoidCallback onTap;
  final Widget? action;

  /// How many different things are named before the rest are only counted.
  static const _named = 4;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final schedule = o['schedule'] as Map?;
    final name = (o['contact'] as Map?)?['display_name'] as String?;
    final timing = schedule?['timing'];
    final lines = (o['lines'] as List).cast<Json>();
    final rest = lines
        .skip(_named)
        .fold(0, (n, l) => n + (l['quantity'] as int));
    return Panel(
      child: Semantics(
        button: true,
        child: Tap(
          onTap: onTap,
          hoverColor: SwivtColors.hover,
          padding: const EdgeInsets.all(24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBadge(
                  _delivery(o) ? LucideIcons.bike : LucideIcons.shoppingBag),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text([o['display_code'], name].nonNulls.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(22, weight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                        [
                          _delivery(o) ? 'Delivery' : 'Pickup',
                          schedule == null
                              ? 'placed ${_time(o)}'
                              : 'for ${_time(o)}, start by ${whenShort(schedule['preparation_due_at'])}',
                        ].join(', '),
                        style: sans(16, color: SwivtColors.text3)),
                    const SizedBox(height: 14),
                    for (final l in lines.take(_named))
                      Text('${l['quantity']} × ${(l['item'] as Map)['name']}',
                          style: sans(18, height: 1.5)),
                    if (rest > 0)
                      Text('and $rest more',
                          style: sans(16, color: SwivtColors.text3)),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (o['total_minor'] case final int total) ...[
                    Text(moneyText(total),
                        style:
                            sans(22, weight: FontWeight.w600, tabular: true)),
                    const SizedBox(height: 10),
                  ],
                  if (timing == 'overdue') ...[
                    const StatusLabel('Late',
                        good: false, icon: LucideIcons.triangleAlert),
                    const SizedBox(height: 8),
                  ] else if (timing == 'due' && o['status'] == 'accepted') ...[
                    const StatusLabel('Start now',
                        good: false, icon: LucideIcons.clockAlert),
                    const SizedBox(height: 8),
                  ],
                  _status(o),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlineAction(label: 'See details', onTap: onTap),
                      if (action != null) ...[
                        const SizedBox(width: 12),
                        action!,
                      ],
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Orders under each other, or [empty] when there are none.
class _Cards extends StatelessWidget {
  const _Cards({required this.rows, required this.empty});
  final List<Widget> rows;
  final String empty;

  @override
  Widget build(BuildContext context) => rows.isEmpty
      ? Panel(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
          child: Column(children: [
            const IconBadge(LucideIcons.circleCheck,
                color: SwivtColors.goodText,
                background: SwivtColors.goodBg,
                size: 72),
            const SizedBox(height: 16),
            Text(empty, textAlign: TextAlign.center, style: sans(18)),
          ]),
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const SizedBox(height: 16),
              row,
            ],
          ],
        );
}

/// The button that moves an order on. Says it is saving until that is done.
class _StepButton extends StatefulWidget {
  const _StepButton(
      {super.key,
      required this.label,
      required this.sure,
      required this.onTap});
  final String label;

  /// Asks first, when the step needs it.
  final Future<bool> Function() sure;
  final Future<void> Function() onTap;

  @override
  State<_StepButton> createState() => _StepButtonState();
}

class _StepButtonState extends State<_StepButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy || !await widget.sure() || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.onTap();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PrimaryAction(
      label: _busy ? 'Saving…' : widget.label,
      icon: _busy ? LucideIcons.hourglass : LucideIcons.check,
      onTap: _run);
}

/// Finished orders, the latest first. The API gives the oldest first, so this
/// pages from the end.
class _PastOrders extends StatefulWidget {
  const _PastOrders(this.path, this.onOpen);
  final String path;
  final ValueChanged<Json> onOpen;

  @override
  State<_PastOrders> createState() => _PastOrdersState();
}

class _PastOrdersState extends State<_PastOrders> {
  int _page = 0;

  Future<(List<Json>, int)> _load(Session session) async {
    final query = '${widget.path}?${_statuses(_past)}&per_page=25';
    var reply = await session.call('GET', query);
    final last = (reply['meta'] as Map?)?['last_page'] as int? ?? 1;
    final page = (last - _page).clamp(1, last);
    if (page > 1) reply = await session.call('GET', '$query&page=$page');
    return ((reply['data'] as List).cast<Json>().reversed.toList(), last);
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      key: ValueKey(_page),
      load: () => _load(session),
      builder: (context, data, _) {
        final (orders, pages) = data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Cards(empty: 'No finished orders yet.', rows: [
              for (final o in orders)
                _OrderRow(o, onTap: () => widget.onOpen(o)),
            ]),
            Pager(
                page: _page,
                pages: pages,
                onPage: (p) => setState(() => _page = p)),
          ],
        );
      },
    );
  }
}

const failureTexts = {
  'customer_unreachable': 'Couldn’t reach the customer',
  'address_not_found': 'Couldn’t find the address',
  'customer_refused': 'The customer refused the order',
  'payment_not_collected': 'The customer didn’t pay',
  'other': 'Something else',
};

class _OrderDetail extends StatelessWidget {
  const _OrderDetail(
      {super.key,
      required this.restaurant,
      required this.path,
      required this.reference,
      required this.onBack});
  final MyRestaurant restaurant;
  final String path;
  final String reference;
  final VoidCallback onBack;

  Future<(Json, List<Json>?, Json?)> _load(Session session) async {
    final o = await session.one('$path/$reference');
    final cash = o['payment_method'] == 'cash' && _completed(o);
    final ridden = _delivery(o) &&
        !const ['pending', 'rejected', 'cancelled'].contains(o['status']);
    final (records, delivery) = await (
      cash
          ? session.list('$path/$reference/cash-collections')
          : Future<List<Json>?>.value(),
      ridden
          ? session.one('$path/$reference/delivery')
          : Future<Json?>.value(),
    ).wait;
    return (o, records, delivery);
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final r = restaurant;
    return ApiView(
      every: ordersEvery,
      skeleton: const [
        Align(alignment: Alignment.centerLeft, child: Bone(width: 110)),
        SizedBox(height: 16),
        OpsToolbar(title: 'An order', actions: [Bone(width: 90)]),
        SizedBox(height: 24),
        SkeletonRows(count: 3, status: false),
      ],
      load: () => _load(session),
      builder: (context, data, reload) {
        final (o, cash, delivery) = data;
        final next = _next(o, r);
        final status = o['status'];
        final riders = riderHasIt(delivery);
        final comesBack = riderComesBack(delivery);
        final riderStep =
            riders && (status == 'ready' || status == 'picked_up');

        Future<void> because(String step,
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
              request: (why) => session
                  .call('POST', '$path/$reference/$step', {'reason': why}));
          await reload();
        }

        Future<void> failed() async {
          await askFor(context,
              title: 'Delivery failed',
              text:
                  'This ends the order. The customer sees the reason, but not your note.',
              action: 'End the order',
              done: 'Marked as failed',
              fields: [
                Ask.choice('failure_code', 'What happened?', {
                  for (final MapEntry(:key, :value) in failureTexts.entries)
                    if (key != 'payment_not_collected' ||
                        o['payment_method'] == 'cash')
                      key: value,
                }),
                Ask('note', 'Note',
                    optional: true, when: (a) => a['failure_code'] != 'other'),
                Ask('other_note', 'Say what happened',
                    when: (a) => a['failure_code'] == 'other'),
                if (riders && !comesBack)
                  const Ask('reason', 'Why you say it, and not the rider'),
              ],
              request: (a) =>
                  session.call('POST', '$path/$reference/delivery-failed', {
                    'failure_code': a['failure_code'],
                    'note': a['note'] ?? a['other_note'],
                    'reason': ?a['reason'],
                  }));
          await reload();
        }

        // Beside asking for a rider, not among the other buttons.
        final choosing = next?.$2 == 'hand-over' && _delivery(o) && !riderStep;
        Widget stepButton((String, String, String) next) => _StepButton(
            label: next.$1,
            sure: () => _sure(context, o, next),
            onTap: () async {
              await _moveOn(context, r, path, o, next);
              await reload();
            });

        final schedule = o['schedule'] as Map?;
        final contact = o['contact'] as Map? ?? const {};
        final to = o['delivery'] as Map?;
        final collect = o['amount_to_collect_minor'] as int?;
        final left = Parts([
          _Lines(o),
          if (cash != null)
            _Cash(r, path, o, cash, reload,
                byRider: delivery?['status'] == 'delivered'),
          _Timeline(o),
        ]);
        final right = Parts([
          if (delivery != null)
            OrderRider(
                restaurant: r,
                path: '$path/$reference',
                order: o,
                delivery: delivery,
                reload: reload),
          Facts({
            'Customer': (contact['name'] ?? contact['display_name'])
                as String?,
            'Phone': contact['phone'] as String?,
            'Placed': whenText(o['placed_at']),
            'Wanted for': whenText(schedule?['scheduled_for']),
            'Start preparing by': whenText(schedule?['preparation_due_at']),
            'Payment': switch (o['payment_method']) {
              'cash' => 'Cash, ${moneyText(collect ?? 0)} to collect',
              'online' => 'Paid online. Don’t collect anything',
              _ => null,
            },
          }),
          if (to != null)
            Facts({
              'Deliver to': [to['address_line'], to['area'], to['city']]
                  .nonNulls
                  .join(', '),
              'Landmark': to['landmark'] as String?,
              'Instructions': to['instructions'] as String?,
              'Map position': to['latitude'] == null
                  ? null
                  : '${to['latitude']}, ${to['longitude']}',
            }),
        ]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('All orders', onBack),
            OpsToolbar(
                kicker: _delivery(o) ? 'Delivery' : 'Pickup',
                title: 'Order ${o['display_code']}',
                actions: [_status(o)]),
            const SizedBox(height: 16),
            if (_trouble(o) case final why?) ...[
              InlineNotice(
                  'This order can’t be served as things are now, because $why. Change that, or cancel the order.'),
              const SizedBox(height: 16),
            ],
            if (o['note'] case final String note) ...[
              InlineNotice('The customer says: $note'),
              const SizedBox(height: 16),
            ],
            if (delivery != null && r.can(Can.dispatchOrders))
              DeliveryGuide(
                  path: '$path/$reference',
                  order: o,
                  delivery: delivery,
                  reload: reload,
                  ourselves: choosing ? stepButton(next!) : null),
            Buttons([
              if (next != null && riderStep && !comesBack)
                OutlineAction(
                    label: status == 'ready'
                        ? 'Send out without the code'
                        : 'Delivered, without the code',
                    onTap: () async {
                      await _moveOn(context, r, path, o, next);
                      await reload();
                    })
              else if (next != null && !riderStep && !choosing)
                stepButton(next),
              if (status == 'pending' && r.can(Can.manageOrders))
                OutlineAction(
                    label: 'Reject',
                    onTap: () => because('reject',
                        title: 'Reject this order?',
                        text:
                            'The customer sees your reason. Anything paid online is refunded in full.',
                        action: 'Reject order',
                        done: 'Order rejected')),
              if (const ['accepted', 'preparing', 'ready'].contains(status) &&
                  r.can(Can.manageOrders))
                OutlineAction(
                    label: 'Cancel order',
                    onTap: () => because('cancel',
                        title: 'Cancel this order?',
                        text:
                            'The customer sees your reason. Anything paid online is refunded in full.',
                        action: 'Cancel order',
                        done: 'Order cancelled')),
              if (_onTheWay(o) && r.can(Can.dispatchOrders))
                OutlineAction(label: 'Delivery failed', onTap: failed),
            ]),
            const SizedBox(height: 24),
            LayoutBuilder(
              builder: (context, box) => box.maxWidth < 860
                  ? Parts([left, right])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: left),
                        const SizedBox(width: 24),
                        Expanded(flex: 2, child: right),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// What was ordered, with the prices for those who may see them.
class _Lines extends StatelessWidget {
  const _Lines(this.order);
  final Json order;

  @override
  Widget build(BuildContext context) {
    Widget amount(String label, int minor, {bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(children: [
            Expanded(
                child: Text(label,
                    style: sans(16,
                        color: strong ? SwivtColors.ink : SwivtColors.text3))),
            Text(minor < 0 ? '-${moneyText(-minor)}' : moneyText(minor),
                style: sans(strong ? 20 : 16,
                    weight: strong ? FontWeight.w500 : FontWeight.w400,
                    tabular: true)),
          ]),
        );
    return RowsPanel(rows: [
      for (final l in (order['lines'] as List).cast<Json>())
        NoteRow(
          [
            '${l['quantity']} × ${(l['item'] as Map)['name']}',
            (l['variant'] as Map?)?['name'],
          ].nonNulls.join(' · '),
          [
            for (final g in (l['modifiers'] as List).cast<Json>())
              '${(g['group'] as Map)['name']}: ${[
                for (final x in g['options'] as List) (x as Map)['name'],
              ].join(', ')}',
            if (l['instructions'] case final String said) '“$said”',
          ],
          trailing: [
            if (l['line_total_minor'] case final int total)
              Text(moneyText(total), style: sans(16, tabular: true)),
          ],
        ),
      if (order['total_minor'] case final int total)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            if (order['subtotal_minor'] case final int food)
              amount('Food', food),
            if (order['delivery_fee_minor'] case final int fee when _delivery(order))
              amount('Delivery', fee),
            if (order['discount'] case final Map discount)
              amount('Coupon ${discount['code']}',
                  -(discount['amount_minor'] as int)),
            amount('Total', total, strong: true),
          ]),
        ),
    ]);
  }
}

class _Cash extends StatelessWidget {
  const _Cash(
      this.restaurant, this.path, this.order, this.records, this.reload,
      {required this.byRider});
  final MyRestaurant restaurant;
  final String path;
  final Json order;
  final List<Json> records;
  final Future<void> Function() reload;

  /// A DumaBuy rider took the cash, and brings it.
  final bool byRider;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final missing = records.every((c) => c['reversal'] != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PartHeading('Cash', actions: [
          if (missing && restaurant.can(Can.recordCash))
            OutlineAction(
                label: 'Record cash',
                icon: LucideIcons.plus,
                onTap: () async {
                  await _recordCash(context, path, order);
                  await reload();
                }),
        ]),
        RowsPanel(
            empty: byRider
                ? 'The rider still has the cash. Record it when they hand it over.'
                : 'The cash hasn’t been recorded yet.',
            rows: [
          for (final c in records)
            NoteRow(
              moneyText(c['amount_minor'] as int),
              [
                '${(c['collected_by'] as Map)['name'] ?? 'Someone'}, ${whenText(c['collected_at'])}',
                switch (c['difference_minor'] as int) {
                  0 => null,
                  final d when d < 0 => '${moneyText(-d)} too little',
                  final d => '${moneyText(d)} too much',
                },
                if (c['reversal'] case final Map undone)
                  'Taken back by ${undone['by']['name'] ?? 'someone'}: ${undone['reason']}',
              ],
              trailing: [
                if (c['reversal'] != null)
                  const StatusLabel('Taken back', good: false)
                else if (restaurant.can(Can.reverseCash))
                  OutlineAction(
                      label: 'Take back',
                      onTap: () async {
                        await askWhy(context,
                            title: 'Take back this record?',
                            text:
                                'The record stays in the history. Record the right amount afterwards.',
                            action: 'Take back',
                            done: 'Record taken back',
                            max: 500,
                            request: (why) => session.call(
                                'POST',
                                '$path/${order['reference']}/cash-collections/${c['id']}/reverse',
                                {'reason': why}));
                        await reload();
                      }),
              ],
            ),
        ]),
      ],
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline(this.order);
  final Json order;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PartHeading('What happened'),
          RowsPanel(rows: [
            for (final e in (order['events'] as List).cast<Json>())
              NoteRow(
                e['event'] == 'placed'
                    ? 'Order placed'
                    : orderStatusText({...order, 'status': e['status']}),
                [
                  [
                    switch (e['member']) {
                      final Map m =>
                        '${m['name'] ?? 'Someone'} (${words(m['role'] as String? ?? '').toLowerCase()})',
                      _ => words(e['actor'] as String),
                    },
                    whenText(e['occurred_at']),
                  ].join(', '),
                  failureTexts[e['failure_code']],
                  e['reason'] as String?,
                ],
              ),
          ]),
        ],
      );
}

/// What waits at the branch now, for the overview: new orders above all.
class OrdersAtAGlance extends StatelessWidget {
  const OrdersAtAGlance(
      {super.key, required this.restaurant, required this.onOpen});
  final MyRestaurant restaurant;

  /// Opens a tab of Orders.
  final ValueChanged<String> onOpen;

  static const skeleton = [
    Bone(height: 128),
    SizedBox(height: 16),
    SkeletonFigures(3),
  ];

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final branch = session.branch;
    if (branch == null) return const SizedBox();
    final path = ordersPath(restaurant, branch['id'] as int);
    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: ApiView(
        key: ValueKey(path),
        every: ordersEvery,
        skeleton: skeleton,
        load: () => Future.wait([
          session.count('$path?status[]=pending'),
          session.count('$path?status[]=accepted&status[]=preparing'),
          session.count('$path?status[]=ready'),
          session.call('GET', '$path/schedule-summary').then((r) =>
              switch (r['data']) {
                final Map d =>
                  (d['upcoming'] as int) + (d['approaching'] as int),
                _ => 0,
              }),
        ]),
        builder: (context, counts, _) {
          final [fresh, kitchen, ready, later] = counts;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _NewOrders(fresh, () => onOpen('New')),
              const SizedBox(height: 16),
              Figures([
                Figure('In the kitchen', '$kitchen', 'to prepare',
                    () => onOpen('Kitchen'),
                    icon: LucideIcons.cookingPot),
                Figure('Ready', '$ready', 'waiting to leave',
                    () => onOpen('Ready'),
                    icon: LucideIcons.packageCheck),
                Figure('For later', '$later', 'scheduled',
                    () => onOpen('Later'),
                    icon: LucideIcons.calendarClock),
              ]),
            ],
          );
        },
      ),
    );
  }
}

/// The first thing on the overview: whether customers wait for an answer.
class _NewOrders extends StatelessWidget {
  const _NewOrders(this.count, this.onOpen);
  final int count;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final waiting = count > 0;
    final ink = waiting ? SwivtColors.accentInk : SwivtColors.goodText;
    return Semantics(
      button: true,
      child: Tap(
        onTap: onOpen,
        color: waiting ? SwivtColors.accentSoft : SwivtColors.goodBg,
        radius: SwivtRadius.dialog,
        padding: const EdgeInsets.all(28),
        child: Row(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: ShapeDecoration(
                color: ink,
                shape: const StarBorder(
                    points: 9,
                    innerRadiusRatio: 0.84,
                    pointRounding: 0.5,
                    valleyRounding: 0.5),
              ),
              child: Icon(
                  waiting ? LucideIcons.bellRing : LucideIcons.circleCheck,
                  size: 36,
                  color: Colors.white),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: Text(
                  switch (count) {
                    0 => 'No new orders waiting',
                    1 => '1 new order waiting',
                    _ => '$count new orders waiting',
                  },
                  style: sans(34, weight: FontWeight.w600, height: 1.2)),
            ),
            if (waiting) ...[
              const SizedBox(width: 24),
              PrimaryAction(
                  label: 'Answer now',
                  icon: LucideIcons.arrowRight,
                  trailingIcon: true,
                  onTap: onOpen),
            ],
          ],
        ),
      ),
    );
  }
}
