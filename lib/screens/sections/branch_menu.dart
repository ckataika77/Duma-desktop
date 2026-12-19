import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';

/// What one branch offers: which items, what is sold out, and its own prices.
/// It is the branch chosen in the sidebar, which can be changed here too.
class BranchMenu extends StatelessWidget {
  const BranchMenu(this.restaurant, {super.key});
  final MyRestaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'restaurants/${restaurant.id}/branches';
    return ApiView(
      key: const ValueKey('branch-menu'),
      skeleton: const [
        Align(
            alignment: Alignment.centerLeft,
            child: Bone(width: 320, height: 64)),
        SizedBox(height: 20),
        PartHeading('Items'),
        SkeletonRows(),
      ],
      load: session.fetchBranches,
      builder: (context, branches, _) {
        final id = session.branch?['id'] as int?;
        if (id == null) return const FormIntro('Add a branch first.');
        final names = {
          for (final b in branches) b['id'] as int: b['name'] as String,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 320,
                child: SwivtSelect(
                  // The field keeps its first value, so a choice made in the
                  // sidebar needs a new one.
                  key: ValueKey(id),
                  label: 'Branch',
                  value: names[id] ?? '',
                  options: names.values.toList(),
                  onChanged: (v) => session.chooseBranch(
                      names.entries.firstWhere((e) => e.value == v).key),
                ),
              ),
            ),
            const SizedBox(height: 20),
            _Stock(
                key: ValueKey(id),
                path: '$path/$id/menu',
                restaurant: restaurant),
          ],
        );
      },
    );
  }
}

class _Stock extends StatelessWidget {
  const _Stock({super.key, required this.path, required this.restaurant});
  final String path;
  final MyRestaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final canStock = restaurant.can(Can.stock);
    final canOffer = restaurant.can(Can.manageMenu);
    return ApiView(
      skeleton: const [
        PartHeading('Items'),
        SkeletonRows(),
        SizedBox(height: 28),
        PartHeading('Extras'),
        SkeletonRows(count: 2),
      ],
      load: () => Future.wait([
        session.list('$path/items?status=published&per_page=100'),
        session.list('$path/modifier-groups?per_page=100'),
      ]),
      builder: (context, data, reload) {
        final [items, groups] = data;
        Future<void> patch(String rest, Json body) async {
          await act(context, () => session.call('PATCH', '$path/$rest', body));
          reload();
        }

        Widget stock(Json row, String rest) => _StockSelect(
            state: row['branch'] as Json,
            onChanged: canStock ? (body) => patch(rest, body) : null);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PartHeading('Items'),
            RowsPanel(
              empty: 'Nothing is on the menu yet.',
              rows: [
                for (final i in items)
                  LiveRow(
                    title: i['name'] as String,
                    subtitle: (i['variants'] as List).map((v) {
                      final own = v['branch']['price_minor'] as int?;
                      return '${v['name']} '
                          '${moneyText(own ?? v['price_minor'] as int)}'
                          '${own == null ? '' : ' (this branch)'}';
                    }).join(' · '),
                    trailing: [
                      SwivtSwitch(
                          'Offered',
                          i['branch']['is_offered'] == true,
                          canOffer
                              ? (v) => patch(
                                  'items/${i['id']}', {'is_offered': v})
                              : null),
                      stock(i, 'items/${i['id']}'),
                      OutlineAction(
                        label: 'Sizes',
                        onTap: () async {
                          await showSwivtDialog<void>(context,
                              title: i['name'] as String,
                              builder: (_) => _BranchSizes(
                                  '$path/items/${i['id']}',
                                  i,
                                  canStock,
                                  canOffer));
                          reload();
                        },
                      ),
                    ],
                  ),
              ],
            ),
            for (final g in groups) ...[
              const SizedBox(height: 28),
              PartHeading(g['name'] as String),
              RowsPanel(rows: [
                for (final o in (g['options'] as List).cast<Json>())
                  LiveRow(
                    title: o['name'] as String,
                    subtitle: moneyText(o['price_minor'] as int),
                    trailing: [stock(o, 'modifier-options/${o['id']}')],
                  ),
              ]),
            ],
          ],
        );
      },
    );
  }
}

/// In stock, or sold out until a time or until someone says otherwise.
class _StockSelect extends StatelessWidget {
  const _StockSelect({required this.state, required this.onChanged});
  final Json state;

  /// Gives the settings to send.
  final ValueChanged<Json>? onChanged;

  @override
  Widget build(BuildContext context) {
    final until = state['sold_out_until'] as String?;
    final timed =
        until != null && DateTime.parse(until).isAfter(DateTime.now());
    final off = state['is_available'] != true;
    final label = off
        ? 'Sold out'
        : timed
            ? 'Sold out until ${whenText(until)}'
            : 'In stock';
    final status = StatusLabel(label, good: !off && !timed);
    if (onChanged == null) return status;
    final now = DateTime.now();
    Json soldOutUntil(DateTime d) =>
        {'is_available': true, 'sold_out_until': isoInstant(d)};
    return PopupMenuButton<Json>(
      tooltip: 'Change stock',
      color: Colors.white,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final (text, body) in [
          ('In stock', {'is_available': true, 'sold_out_until': null}),
          (
            'Sold out for 1 hour',
            soldOutUntil(now.add(const Duration(hours: 1)))
          ),
          (
            'Sold out for today',
            soldOutUntil(DateTime(now.year, now.month, now.day + 1))
          ),
          (
            'Sold out until I change it',
            {'is_available': false, 'sold_out_until': null}
          ),
        ])
          PopupMenuItem(value: body, child: Text(text, style: sans(13))),
      ],
      child: MouseRegion(cursor: SystemMouseCursors.click, child: status),
    );
  }
}

/// The stock and own price of each size of an item at one branch.
class _BranchSizes extends StatefulWidget {
  const _BranchSizes(this.path, this.item, this.canStock, this.canPrice);
  final String path;
  final Json item;
  final bool canStock;
  final bool canPrice;

  @override
  State<_BranchSizes> createState() => _BranchSizesState();
}

class _BranchSizesState extends State<_BranchSizes> with ApiForm {
  late List<Json> _sizes = (widget.item['variants'] as List).cast<Json>();
  late final _prices = {
    for (final v in _sizes)
      v['id'] as int: TextEditingController(
          text: v['branch']['price_minor'] == null
              ? ''
              : kwachaText(v['branch']['price_minor'] as int)),
  };

  @override
  void dispose() {
    for (final c in _prices.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<Json> _patch(int id, Json body) async {
    final reply = await SessionScope.read(context)
        .call('PATCH', '${widget.path}/variants/$id', body);
    return reply['data'] as Json;
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          const FormIntro(
              'Leave a price empty to use the restaurant’s price.'),
          for (final v in _sizes)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: widget.canPrice
                      ? MoneyInput(
                          label: '${v['name']} (MWK)',
                          controller: _prices[v['id']]!,
                          hint: kwachaText(v['price_minor'] as int),
                          optional: true,
                          allowZero: false)
                      : Text(v['name'] as String, style: sans(14)),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _StockSelect(
                    state: v['branch'] as Json,
                    onChanged: widget.canStock
                        ? (body) => act(context, () async {
                              final item = await _patch(v['id'] as int, body);
                              if (mounted) {
                                setState(() => _sizes =
                                    (item['variants'] as List).cast<Json>());
                              }
                            })
                        : null,
                  ),
                ),
              ],
            ),
          if (error != null) InlineError(error!),
          if (widget.canPrice)
            FormSubmit(
              label: 'Save prices',
              busy: busy,
              onPressed: () => send(() async {
                for (final v in _sizes) {
                  final price = parseKwacha(_prices[v['id']]!.text);
                  if (price != v['branch']['price_minor']) {
                    await _patch(v['id'] as int, {'price_minor': price});
                  }
                }
              }),
            ),
        ],
      );
}
