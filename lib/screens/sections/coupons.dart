import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';

String _offer(Json c) => c['type'] == 'percent'
    ? [
        '${c['percent']}% off',
        if (c['max_discount_minor'] case final int most)
          'up to ${moneyText(most)}',
      ].join(', ')
    : '${moneyText(c['amount_minor'] as int)} off';

/// What a coupon does now, and whether customers can use it.
(String, bool) _state(Json c) {
  final now = DateTime.now();
  final ends = c['ends_at'] as String?;
  final most = c['max_uses'] as int?;
  if (c['stopped'] != null) return ('Stopped by DumaBuy', false);
  if (c['is_active'] != true) return ('Off', false);
  if (ends != null && !DateTime.parse(ends).isAfter(now)) {
    return ('Ended', false);
  }
  if (most != null && (c['uses'] as int) >= most) return ('Used up', false);
  if (DateTime.parse(c['starts_at'] as String).isAfter(now)) {
    return ('Not started', false);
  }
  return ('On', true);
}

class _CouponRow extends StatelessWidget {
  const _CouponRow(this.c, this.actions);
  final Json c;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final least = c['minimum_order_minor'] as int;
    final most = c['max_uses'];
    final each = c['max_uses_per_customer'];
    final (state, on) = _state(c);
    return NoteRow('${c['code']} · ${_offer(c)}', [
      if (c['restaurant'] case final Map restaurant)
        restaurant['name'] as String,
      [
        if (least > 0) 'On orders from ${moneyText(least)}',
        'Used ${c['uses']}${most == null ? '' : ' of $most'} times',
        if (each != null) '$each for each customer',
      ].join(' · '),
      [
        'From ${whenText(c['starts_at'])}',
        if (c['ends_at'] != null) 'to ${whenText(c['ends_at'])}',
      ].join(' '),
      c['is_listed'] == true
          ? 'Shown to everyone'
          : 'Only for people you give the code to',
      if (c['stopped'] case final Map stopped) 'Why: ${stopped['reason']}',
    ], trailing: [
      StatusLabel(state, good: on, icon: on ? null : LucideIcons.circleMinus),
      ...actions,
    ]);
  }
}

/// The restaurant's own coupons. It pays for what they take off.
class RestaurantCoupons extends StatefulWidget {
  const RestaurantCoupons({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  State<RestaurantCoupons> createState() => _RestaurantCouponsState();
}

class _RestaurantCouponsState extends State<RestaurantCoupons> {
  /// Reads the list again after one is added, from its first page.
  int _added = 0;

  @override
  Widget build(BuildContext context) {
    final restaurant = widget.restaurant;
    if (!restaurant.canManageCoupons) {
      return const InlineNotice(
          'A coupon works at every branch, so only people who cover all branches can manage them.');
    }
    final path = 'restaurants/${restaurant.id}/coupons';
    return QueryList(
      key: ValueKey(_added),
      tabs: {'Coupons': path},
      intro:
          'A coupon takes money off the food, not the delivery fee. Your restaurant pays for the discount.',
      empty: 'No coupons yet.',
      actions: [
        PrimaryAction(
          label: 'Add coupon',
          onTap: () async {
            await editRecord(context,
                title: 'New coupon', form: (_) => _CouponForm(path, null));
            if (mounted) setState(() => _added++);
          },
        ),
      ],
      row: (c, open, reload) => _CouponRow(c, [
        OutlineAction(
          label: 'Edit',
          onTap: () async {
            await editRecord(context,
                title: 'Coupon ${c['code']}',
                record: c,
                form: (record) => _CouponForm(path, record));
            await reload();
          },
        ),
      ]),
    );
  }
}

class _CouponForm extends StatefulWidget {
  const _CouponForm(this.path, this.coupon);
  final String path;

  /// Null for a new one.
  final Json? coupon;

  @override
  State<_CouponForm> createState() => _CouponFormState();
}

class _CouponFormState extends State<_CouponForm> with ApiForm {
  static const _percentOff = 'A percentage off';
  static const _amountOff = 'An amount off';

  late final _c = widget.coupon;
  final _code = TextEditingController();
  late final _percent = _number('percent');
  late final _amount = _money('amount_minor');
  late final _most = _money('max_discount_minor');
  late final _least = _money('minimum_order_minor');
  late final _uses = _number('max_uses');
  late final _each = _number('max_uses_per_customer');
  final _scroll = ScrollController();
  late bool _isPercent = _c?['type'] != 'fixed';
  late bool _listed = _c?['is_listed'] as bool? ?? true;
  late bool _active = _c?['is_active'] as bool? ?? true;

  /// Kept to the second unless another day is chosen.
  late DateTime _starts = _time('starts_at') ?? DateTime.now();
  late DateTime? _ends = _time('ends_at');

  TextEditingController _number(String field) =>
      TextEditingController(text: '${_c?[field] ?? ''}');

  TextEditingController _money(String field) {
    final minor = _c?[field] as int?;
    return TextEditingController(
        text: minor == null || minor == 0 ? '' : kwachaText(minor));
  }

  DateTime? _time(String field) {
    final at = _c?[field] as String?;
    return at == null ? null : DateTime.parse(at).toLocal();
  }

  @override
  void dispose() {
    for (final c in [_code, _percent, _amount, _most, _least, _uses, _each]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  static String? _whole(String? v) {
    if (v!.trim().isEmpty) return null;
    final minor = parseKwacha(v);
    return minor == null || minor % 100 != 0 || minor == 0
        ? 'Enter whole kwacha such as 2000'
        : null;
  }

  Widget _kwacha(String label, TextEditingController controller,
          {bool optional = false, String? Function(String?)? validator}) =>
      SwivtInput(
        label: '$label (MWK)${optional ? ' (optional)' : ''}',
        controller: controller,
        optional: optional,
        keyboardType: TextInputType.number,
        formatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        validator: (v) => _whole(v) ?? validator?.call(v),
      );

  Widget _count(String label, TextEditingController controller, int high) =>
      SwivtInput(
        label: '$label (optional)',
        controller: controller,
        optional: true,
        numeric: true,
        validator: (v) =>
            v!.trim().isEmpty ? null : between(1, high)(v.trim()),
      );

  Json get _body => {
        if (_c == null)
          'code': _code.text.trim().toUpperCase()
        else
          'version': _c['version'],
        'type': _isPercent ? 'percent' : 'fixed',
        if (_isPercent) ...{
          'percent': int.parse(_percent.text.trim()),
          'max_discount_minor': parseKwacha(_most.text),
        } else
          'amount_minor': parseKwacha(_amount.text),
        'minimum_order_minor': parseKwacha(_least.text) ?? 0,
        'starts_at': isoInstant(_starts),
        'ends_at': _ends == null ? null : isoInstant(_ends!),
        'max_uses': int.tryParse(_uses.text.trim()),
        'max_uses_per_customer': int.tryParse(_each.text.trim()),
        'is_listed': _listed,
        'is_active': _active,
      };

  /// Brings the first mistake into view, as it may be scrolled away.
  void _save(Session session) {
    final wrong = formKey.currentState!.validateGranularly();
    if (wrong.isNotEmpty) {
      Scrollable.ensureVisible(wrong.first.context,
          alignment: 0.3, duration: const Duration(milliseconds: 200));
      return;
    }
    send(() => _c == null
        ? session.call('POST', widget.path, _body)
        : session.call('PUT', '${widget.path}/${_c['id']}', _body));
  }

  /// The last second of a day.
  static DateTime _endOf(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59);

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.read(context);
    final fields = [
      if (_c == null)
        SwivtInput(
          label: 'Code',
          hint: 'CHAMBO20',
          controller: _code,
          autofocus: true,
          validator: (v) =>
              RegExp(r'^[A-Za-z0-9]{3,20}$').hasMatch(v!.trim())
                  ? null
                  : 'Use 3 to 20 letters and digits, without spaces',
        ),
      SwivtSelect(
        label: 'Discount',
        value: _isPercent ? _percentOff : _amountOff,
        options: const [_percentOff, _amountOff],
        onChanged: (v) => setState(() => _isPercent = v == _percentOff),
      ),
      if (_isPercent)
        FormTwo(
          SwivtInput(
              key: const ValueKey('percent'),
              label: 'Percent off',
              controller: _percent,
              numeric: true,
              validator: between(1, 90)),
          _kwacha('At most', _most, optional: true),
        )
      else
        _kwacha('Amount off', _amount),
      _kwacha(
        'Smallest food total',
        _least,
        optional: _isPercent,
        validator: (v) => !_isPercent &&
                (parseKwacha(v!) ?? 0) <= (parseKwacha(_amount.text) ?? 0)
            ? 'This must be more than the amount off'
            : null,
      ),
      SwivtDateInput(
        label: 'First day',
        initial: _starts,
        onChanged: (d) => setState(() => _starts = d),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: SwivtSwitch(
          'It ends on a day',
          _ends != null,
          (on) => setState(() => _ends = on
              ? _endOf(_starts.add(const Duration(days: 30)))
              : null),
        ),
      ),
      if (_ends case final ends?)
        SwivtDateInput(
          label: 'Last day',
          initial: ends,
          onChanged: (d) => setState(() => _ends = _endOf(d)),
        ),
      FormTwo(
        _count('Uses in total', _uses, 1000000),
        _count('Uses for each customer', _each, 1000),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: SwivtSwitch('Show it to everyone in the apps', _listed,
            (v) => setState(() => _listed = v)),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: SwivtSwitch('Customers can use it', _active,
            (v) => setState(() => _active = v)),
      ),
    ];
    // Only the fields scroll, so the title and the button stay in view.
    final height = min(440.0, MediaQuery.sizeOf(context).height - 260);
    return ProductForm(formKey: formKey, children: [
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: max(height, 160)),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(right: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, field) in fields.indexed) ...[
                  if (i > 0) const SizedBox(height: 20),
                  field,
                ],
              ],
            ),
          ),
        ),
      ),
      if (error != null) failure(),
      FormSubmit(
        label: _c == null ? 'Add coupon' : 'Save coupon',
        busy: busy,
        onPressed: () => _save(session),
      ),
    ]);
  }
}

/// Every restaurant's coupons, for DumaBuy to stop one that is misused.
class OperationsCoupons extends StatelessWidget {
  const OperationsCoupons({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return QueryList(
      tabs: const {
        'On': 'admin/coupons?status=on',
        'Stopped': 'admin/coupons?status=stopped',
        'All': 'admin/coupons',
      },
      intro:
          'Restaurants make and pay for their own coupons. Stop one only when it is misused.',
      search: 'A code or a restaurant',
      empty: 'No coupons here.',
      row: (c, open, reload) {
        final one = 'admin/coupons/${c['id']}';
        return _CouponRow(c, [
          if (c['stopped'] == null)
            OutlineAction(
              label: 'Stop',
              onTap: () async {
                await askWhy(context,
                    title: 'Stop ${c['code']}',
                    text:
                        'Customers can’t use it until you allow it again. Orders that already used it stay as they are. The restaurant can read your reason.',
                    action: 'Stop coupon',
                    done: 'Coupon stopped',
                    max: 500,
                    request: (why) =>
                        session.call('POST', '$one/stop', {'reason': why}));
                await reload();
              },
            )
          else
            OutlineAction(
              label: 'Allow again',
              onTap: () async {
                await act(context, () => session.call('POST', '$one/allow'),
                    done: 'Coupon allowed again');
                await reload();
              },
            ),
        ]);
      },
    );
  }
}
