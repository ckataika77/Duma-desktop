import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/periods.dart';

/// One branch: taking orders, opening hours, special days and delivery.
class BranchDetail extends StatefulWidget {
  const BranchDetail({super.key, required this.path, required this.canManage});

  /// The branch in the API, such as `restaurants/1/branches/2`.
  final String path;
  final bool canManage;

  @override
  State<BranchDetail> createState() => _BranchDetailState();
}

class _BranchDetailState extends State<BranchDetail> {
  String _tab = 'Orders';

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tabs(
            labels: const [
              'Orders',
              'Opening hours',
              'Special days',
              'Delivery'
            ],
            active: _tab,
            onSelect: (t) => setState(() => _tab = t),
          ),
          const SizedBox(height: 20),
          switch (_tab) {
            'Opening hours' => _hours(),
            'Special days' => _SpecialDays(widget.path, widget.canManage),
            'Delivery' => _Delivery(widget.path, widget.canManage),
            _ => _Intake(widget.path),
          },
        ],
      );

  Widget _hours() {
    final session = SessionScope.of(context);
    return ApiView(
      key: const ValueKey('hours'),
      skeleton: const [
        SkeletonForm(fields: 7, narrow: false),
      ],
      load: () => session.one('${widget.path}/opening-hours'),
      builder: (context, data, reload) => Panel(
        padding: const EdgeInsets.all(24),
        child: WeekEditor(
          enabled: widget.canManage,
          periods: [
            for (final day in data['days'] as List)
              for (final p in day['periods'] as List)
                {...p as Json, 'day_of_week': day['day_of_week']},
          ],
          onSave: (periods) => session.call(
              'PUT', '${widget.path}/opening-hours', {'periods': periods}),
          then: () => showToast(
              ScaffoldMessenger.of(context), 'Opening hours saved'),
        ),
      ),
    );
  }
}

/// Whether the branch takes orders now, and pausing delivery or pickup.
class _Intake extends StatelessWidget {
  const _Intake(this.path);
  final String path;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final canPause = session.restaurant?.can(Can.pause) ?? false;
    return ApiView(
      key: const ValueKey('intake'),
      skeleton: const [
        SkeletonRows(count: 3),
      ],
      load: () => session.one('$path/availability'),
      builder: (context, data, reload) {
        final open = data['open_now'] == true;
        final hold = data['hold'] as Json?;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hold != null) ...[
              InlineError('DumaBuy has put this branch on hold'
                  '${hold['reason'] == null ? '' : ': ${hold['reason']}'}'),
              const SizedBox(height: 16),
            ],
            RowsPanel(rows: [
              LiveRow(
                title: open ? 'Open now' : 'Closed now',
                subtitle: open
                    ? 'Until ${whenText(data['closes_at'])}'
                    : data['next_opens_at'] == null
                        ? 'No opening hours coming up'
                        : 'Opens ${whenText(data['next_opens_at'])}',
                trailing: [
                  StatusLabel(words('${data['status']}'),
                      good: data['status'] == 'open'),
                ],
              ),
              for (final channel in ['delivery', 'pickup'])
                _channel(context, channel, data, canPause, reload),
            ]),
          ],
        );
      },
    );
  }

  Widget _channel(BuildContext context, String channel, Json data,
      bool canPause, Future<void> Function() reload) {
    final session = SessionScope.of(context);
    final state = data['channels'][channel] as Json;
    final live = data[channel] as Json;
    final offered = state['offered'] == true;
    final paused = state['paused'] == true;
    final pause = state['pause'] as Json?;
    return LiveRow(
      title: words(channel),
      subtitle: !offered
          ? 'Not offered at this branch'
          : paused
              ? [
                  pause?['paused_until'] == null
                      ? 'Paused until you resume'
                      : 'Paused until ${whenText(pause!['paused_until'])}',
                  if (pause?['reason'] != null) '${pause!['reason']}',
                ].join(' · ')
              : live['accepting'] == true
                  ? 'Taking orders'
                  : 'Not taking orders: '
                      '${words('${live['reason'] ?? 'closed'}').toLowerCase()}',
      trailing: [
        if (offered && canPause)
          OutlineAction(
            label: paused ? 'Resume' : 'Pause',
            onTap: () async {
              final Future<bool?> change = paused
                  ? act(
                      context,
                      () => session.call('POST', '$path/resume', {
                            'channels': [channel]
                          }),
                      done: '${words(channel)} resumed')
                  : showSwivtDialog<bool>(context,
                      title: 'Pause $channel',
                      builder: (_) => _PauseForm(path, channel));
              if (await change == true) reload();
            },
          ),
      ],
    );
  }
}

class _PauseForm extends StatefulWidget {
  const _PauseForm(this.path, this.channel);
  final String path;
  final String channel;

  @override
  State<_PauseForm> createState() => _PauseFormState();
}

class _PauseFormState extends State<_PauseForm> with ApiForm {
  static const _lengths = {
    '30 minutes': 30,
    '1 hour': 60,
    '2 hours': 120,
    '4 hours': 240,
    'Until I resume it': null,
  };
  String _length = _lengths.keys.first;
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtSelect(
            label: 'For how long',
            value: _length,
            options: _lengths.keys.toList(),
            onChanged: (v) => setState(() => _length = v),
          ),
          SwivtInput(
              label: 'Reason (optional)',
              controller: _reason,
              optional: true,
              validator: maxLength(100)),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Pause ${widget.channel}',
            busy: busy,
            onPressed: () => send(() {
              final minutes = _lengths[_length];
              return SessionScope.read(context)
                  .call('POST', '${widget.path}/pause', {
                'channels': [widget.channel],
                'until': minutes == null
                    ? null
                    : isoInstant(
                        DateTime.now().add(Duration(minutes: minutes))),
                'reason': textOrNull(_reason),
              });
            }),
          ),
        ],
      );
}

/// Dates that don't follow the weekly hours.
class _SpecialDays extends StatelessWidget {
  const _SpecialDays(this.path, this.canManage);
  final String path;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      key: const ValueKey('special'),
      skeleton: const [
        PartHeading('The next month', actions: [Bone(width: 150)]),
        SkeletonRows(count: 2),
      ],
      load: () => session.one('$path/special-hours'),
      builder: (context, data, reload) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PartHeading('The next month', actions: [
            if (canManage)
              OutlineAction(
                label: 'Add a special day',
                icon: LucideIcons.plus,
                onTap: () async {
                  if (await showSwivtDialog<bool>(context,
                          title: 'Add a special day',
                          builder: (_) => _SpecialDayForm(path)) ==
                      true) {
                    reload();
                  }
                },
              ),
          ]),
          RowsPanel(
            empty: 'No special days. Every date follows the weekly hours.',
            rows: [
              for (final d in (data['dates'] as List).cast<Json>())
                LiveRow(
                  title: dayText(DateTime.parse(d['date'] as String)),
                  subtitle: [
                    d['closed'] == true
                        ? 'Closed all day'
                        : (d['periods'] as List)
                            .map((p) => '${p['opens_at']}–${p['closes_at']}')
                            .join(', '),
                    if (d['reason'] != null) '${d['reason']}',
                  ].join(' · '),
                  trailing: [
                    if (canManage)
                      IconAction(LucideIcons.trash2,
                          'Go back to the weekly hours', () async {
                        if (!await confirm(context,
                            title: 'Remove this special day?',
                            text: 'On ${dayText(DateTime.parse(d['date'] as String))} the branch goes back to its weekly hours, and may be open.',
                            action: 'Remove special day',
                            keep: 'Keep it')) {
                          return;
                        }
                        if (!context.mounted) return;
                        if (await act(
                            context,
                            () => session.call(
                                'DELETE', '$path/special-hours/${d['date']}'),
                            done: 'Back to the weekly hours')) {
                          reload();
                        }
                      }),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SpecialDayForm extends StatefulWidget {
  const _SpecialDayForm(this.path);
  final String path;

  @override
  State<_SpecialDayForm> createState() => _SpecialDayFormState();
}

class _SpecialDayFormState extends State<_SpecialDayForm> with ApiForm {
  static const _kinds = [
    'Closed all day',
    'Closed for several days',
    'Different hours',
  ];
  String _kind = _kinds.first;
  DateTime? _from;
  DateTime? _to;
  final _periods = [PeriodFields('08:00', '14:00')];
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    for (final p in _periods) {
      p.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_kind == _kinds[2] && _periods.isEmpty) {
      return setState(() => error = 'Add the hours for this day');
    }
    await send(() {
      final session = SessionScope.read(context);
      final reason = textOrNull(_reason);
      final from = isoDay(_from!);
      return _kind == _kinds[1]
          ? session.call('PUT', '${widget.path}/special-hours', {
              'from': from,
              'to': isoDay(_to!),
              'closed': true,
              'reason': reason,
            })
          : session.call('PUT', '${widget.path}/special-hours/$from', {
              'closed': _kind == _kinds[0],
              if (_kind == _kinds[2])
                'periods': [for (final p in _periods) p.json],
              'reason': reason,
            });
    });
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtSelect(
            label: 'What changes',
            value: _kind,
            options: _kinds,
            onChanged: (v) => setState(() => _kind = v),
          ),
          if (_kind == _kinds[1])
            FormTwo(
              SwivtDateInput(
                  key: const ValueKey('from'),
                  label: 'First day',
                  initial: _from,
                  onChanged: (d) => _from = d),
              SwivtDateInput(
                  label: 'Last day',
                  initial: _to,
                  onChanged: (d) => _to = d),
            )
          else
            SwivtDateInput(
                key: const ValueKey('date'),
                label: 'Date',
                initial: _from,
                onChanged: (d) => _from = d),
          if (_kind == _kinds[2])
            PeriodsEditor(
                periods: _periods, onChanged: () => setState(() {})),
          SwivtInput(
              label: 'Reason (optional)',
              controller: _reason,
              hint: 'Public holiday',
              optional: true,
              validator: maxLength(255)),
          if (error != null) InlineError(error!),
          FormSubmit(label: 'Save', busy: busy, onPressed: _save),
        ],
      );
}

/// What the branch offers, and where it delivers.
class _Delivery extends StatelessWidget {
  const _Delivery(this.path, this.canManage);
  final String path;
  final bool canManage;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      key: const ValueKey('delivery'),
      skeleton: const [
        SkeletonForm(fields: 3, narrow: false),
        SizedBox(height: 28),
        PartHeading('Delivery areas', actions: [Bone(width: 120)]),
        SkeletonRows(count: 3),
      ],
      load: () => Future.wait([
        session.one('$path/delivery-settings'),
        session.one('$path/delivery-zones'),
      ]),
      builder: (context, data, reload) {
        final [settings, zones] = data;
        final limits = zones['limits'] as Json?;
        Future<void> edit([Json? zone]) async {
          if (await showSwivtDialog<bool>(context,
                  title: zone == null ? 'Add a delivery area' : 'Delivery area',
                  builder: (_) => _ZoneForm(path, zone)) ==
              true) {
            reload();
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Panel(
              padding: const EdgeInsets.all(24),
              child: _DeliverySettingsForm(path, settings, canManage),
            ),
            const SizedBox(height: 28),
            PartHeading('Delivery areas', actions: [
              if (canManage)
                OutlineAction(
                    label: 'Add an area',
                    icon: LucideIcons.plus,
                    onTap: edit),
            ]),
            if (limits == null)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: FormIntro(
                    'DumaBuy hasn’t set its delivery limits yet, so delivery stays off.'),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: FormIntro(
                    'DumaBuy allows up to ${limits['max_zones_per_branch']} areas, '
                    '${(limits['max_distance_m'] as int) / 1000} km away, with a fee '
                    'from ${moneyText(limits['min_fee_minor'] as int)} '
                    'to ${moneyText(limits['max_fee_minor'] as int)}.'),
              ),
            RowsPanel(
              empty: 'No delivery areas yet.',
              rows: [
                for (final z in (zones['zones'] as List).cast<Json>())
                  LiveRow(
                    title: z['name'] as String,
                    subtitle:
                        'Up to ${(z['max_distance_m'] as int) / 1000} km · '
                        '${moneyText(z['delivery_fee_minor'] as int)} · '
                        '${z['estimated_minutes']} min',
                    trailing: [
                      if (z['outside_policy'] == true)
                        const StatusLabel('Outside the limits', good: false)
                      else
                        StatusLabel(z['is_active'] == true ? 'On' : 'Off',
                            good: z['is_active'] == true),
                      if (canManage)
                        IconAction(LucideIcons.trash2, 'Delete ${z['name']}',
                            () async {
                          if (!await confirm(context,
                              title: 'Delete ${z['name']}?',
                              text:
                                  'Customers there will no longer get delivery from this branch.',
                              action: 'Delete area')) {
                            return;
                          }
                          if (!context.mounted) return;
                          if (await act(
                              context,
                              () => session.call('DELETE',
                                  '$path/delivery-zones/${z['id']}'))) {
                            reload();
                          }
                        }),
                    ],
                    onTap: canManage ? () => edit(z) : null,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _DeliverySettingsForm extends StatefulWidget {
  const _DeliverySettingsForm(this.path, this.settings, this.canManage);
  final String path;
  final Json settings;
  final bool canManage;

  @override
  State<_DeliverySettingsForm> createState() => _DeliverySettingsFormState();
}

class _DeliverySettingsFormState extends State<_DeliverySettingsForm>
    with ApiForm {
  late bool _delivery = widget.settings['offers_delivery'] == true;
  late bool _pickup = widget.settings['offers_pickup'] == true;
  late bool _scheduled = widget.settings['accepts_scheduled_orders'] == true;
  late final _minutes = TextEditingController(
      text: '${widget.settings['preparation_minutes'] ?? ''}');
  late final _minimum = TextEditingController(
      text: kwachaText(widget.settings['minimum_order_minor'] as int? ?? 0));

  @override
  void dispose() {
    _minutes.dispose();
    _minimum.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.canManage;
    return ProductForm(
      formKey: formKey,
      children: [
        Wrap(
          spacing: 32,
          runSpacing: 12,
          children: [
            SwivtSwitch('Offers delivery', _delivery,
                on ? (v) => setState(() => _delivery = v) : null),
            SwivtSwitch('Offers pickup', _pickup,
                on ? (v) => setState(() => _pickup = v) : null),
            SwivtSwitch('Takes orders for later', _scheduled,
                on ? (v) => setState(() => _scheduled = v) : null),
          ],
        ),
        const FormIntro(
            'With orders for later on, customers can choose a time up to 7 days ahead, while the branch is open.'),
        FormTwo(
          SwivtInput(
              label: 'Preparation time (minutes)',
              controller: _minutes,
              numeric: true,
              validator: between(1, 240)),
          MoneyInput(label: 'Smallest order (MWK)', controller: _minimum),
        ),
        if (error != null) InlineError(error!),
        if (on)
          FormSubmit(
            label: 'Save',
            busy: busy,
            onPressed: () => send(
              () => SessionScope.read(context)
                  .call('PATCH', '${widget.path}/delivery-settings', {
                'offers_delivery': _delivery,
                'offers_pickup': _pickup,
                'accepts_scheduled_orders': _scheduled,
                'preparation_minutes': int.parse(_minutes.text),
                'minimum_order_minor': parseKwacha(_minimum.text),
              }),
              then: () => showToast(
                  ScaffoldMessenger.of(context), 'Delivery settings saved'),
            ),
          ),
      ],
    );
  }
}

class _ZoneForm extends StatefulWidget {
  const _ZoneForm(this.path, this.zone);
  final String path;
  final Json? zone;

  @override
  State<_ZoneForm> createState() => _ZoneFormState();
}

class _ZoneFormState extends State<_ZoneForm> with ApiForm {
  late final _name =
      TextEditingController(text: widget.zone?['name'] as String? ?? '');
  late final _km = TextEditingController(
      text: widget.zone == null
          ? ''
          : '${(widget.zone!['max_distance_m'] as int) / 1000}');
  late final _fee = _money('delivery_fee_minor');
  late final _minimum = _money('minimum_order_minor');
  late final _minutes = TextEditingController(
      text: '${widget.zone?['estimated_minutes'] ?? ''}');
  late bool _active = widget.zone?['is_active'] as bool? ?? true;

  TextEditingController _money(String field) {
    final minor = widget.zone?[field] as int?;
    return TextEditingController(text: minor == null ? '' : kwachaText(minor));
  }

  @override
  void dispose() {
    for (final c in [_name, _km, _fee, _minimum, _minutes]) {
      c.dispose();
    }
    super.dispose();
  }

  int? get _metres {
    final km = double.tryParse(_km.text.trim());
    return km == null ? null : (km * 1000).round();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Name',
              controller: _name,
              hint: 'Nearby',
              validator: maxLength(80)),
          FormTwo(
            SwivtInput(
              label: 'Up to how far (km)',
              controller: _km,
              validator: (_) {
                final m = _metres;
                return m == null || m < 100 || m > 100000
                    ? 'Enter 0.1 to 100 km'
                    : null;
              },
            ),
            SwivtInput(
                label: 'Delivery time (minutes)',
                controller: _minutes,
                numeric: true,
                validator: between(5, 240)),
          ),
          FormTwo(
            MoneyInput(label: 'Delivery fee (MWK)', controller: _fee),
            MoneyInput(
                label: 'Smallest order (optional)',
                controller: _minimum,
                optional: true),
          ),
          SwivtSwitch('Deliver to this area', _active,
              (v) => setState(() => _active = v)),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Save area',
            busy: busy,
            onPressed: () => send(() {
              final zone = widget.zone;
              return SessionScope.read(context).call(
                  zone == null ? 'POST' : 'PATCH',
                  '${widget.path}/delivery-zones'
                  '${zone == null ? '' : '/${zone['id']}'}',
                  {
                    'name': _name.text.trim(),
                    'max_distance_m': _metres,
                    'delivery_fee_minor': parseKwacha(_fee.text),
                    'minimum_order_minor': parseKwacha(_minimum.text),
                    'estimated_minutes': int.parse(_minutes.text),
                    'is_active': _active,
                  });
            }),
          ),
        ],
      );
}
