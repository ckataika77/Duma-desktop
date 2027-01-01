import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'institutions.dart';

/// What is on DumaBuy, and what is waiting for an administrator.
/// Riders and deliveries that wait for a person.
class _DeliveryFigures extends StatelessWidget {
  const _DeliveryFigures(this.onNavigate);
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PartHeading('Deliveries that need you'),
        ApiView(
          skeleton: const [SkeletonFigures(4)],
          load: () => Future.wait([
            session.count('admin/riders?status=pending'),
            session.count('admin/deliveries?state=active'),
            session.count('admin/delivery-alerts'),
            session.count('admin/rider-cases?status=open'),
            session.count('admin/rider-cases?status=proposed'),
          ]),
          builder: (context, counts, _) {
            final [riders, active, alerts, open, proposed] = counts;
            return Figures([
              Figure('New riders', '$riders', 'to review',
                  () => onNavigate('Riders'), icon: LucideIcons.userPlus),
              Figure('Deliveries', '$active', 'under way',
                  () => onNavigate('Deliveries'), icon: LucideIcons.route),
              Figure('Delivery alerts', '$alerts', 'still open',
                  () => onNavigate('Delivery alerts'), icon: LucideIcons.siren),
              Figure('Rider cases', '${open + proposed}',
                  'to decide or approve', () => onNavigate('Rider cases'), icon: LucideIcons.scale),
            ]);
          },
        ),
      ],
    );
  }
}

class OperationsOverview extends StatelessWidget {
  const OperationsOverview({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      skeleton: const [
        SkeletonFigures(3),
        SizedBox(height: 28),
        PartHeading('Money that needs you'),
        SkeletonFigures(4),
      ],
      load: () => Future.wait([
        session.count('admin/restaurants?status=active'),
        session.count('admin/restaurants'),
        session.count('admin/restaurant-applications?status=submitted'),
        session.count('admin/restaurant-applications?status=changes_requested'),
        session.count('admin/payment-alerts'),
        session.count('admin/payments?status=verifying'),
        session.count('admin/refund-cases'),
        session.count('admin/suspense-items'),
      ]),
      builder: (context, counts, _) {
        final [
          active, all, waiting, sentBack, //
          alerts, payments, refunds, unmatched,
        ] = counts;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Figures([
              Figure('Restaurants', '$active', 'active, out of $all',
                  () => onNavigate('Restaurants'), icon: LucideIcons.store),
              Figure('Applications', '$waiting', 'waiting for you',
                  () => onNavigate('Applications'), icon: LucideIcons.badgeCheck),
              Figure('Sent back', '$sentBack', 'waiting for the applicant',
                  () => onNavigate('Applications'), icon: LucideIcons.undo2),
            ]),
            const SizedBox(height: 28),
            const PartHeading('Money that needs you'),
            Figures([
              Figure('Alerts', '$alerts', 'still open',
                  () => onNavigate('Alerts'), icon: LucideIcons.bell),
              Figure('Payments', '$payments', 'to check',
                  () => onNavigate('Payments'), icon: LucideIcons.walletCards),
              Figure('Refunds', '$refunds', 'to decide or approve',
                  () => onNavigate('Refunds'), icon: LucideIcons.undo2),
              Figure('Unmatched money', '$unmatched', 'to settle',
                  () => onNavigate('Unmatched money'), icon: LucideIcons.circleQuestionMark),
            ]),
            const SizedBox(height: 28),
            _DeliveryFigures(onNavigate),
          ],
        );
      },
    );
  }
}

/// Every restaurant on DumaBuy.
class OperationsRestaurants extends StatelessWidget {
  const OperationsRestaurants({super.key});

  @override
  Widget build(BuildContext context) => SearchList(
        path: 'admin/restaurants',
        hint: 'Name or number',
        statuses: const {
          'All': null,
          'Active': 'active',
          'Suspended': 'suspended',
          'Closed': 'closed',
        },
        empty: 'No restaurants match.',
        row: (r, open) {
          final branches = r['branch_count'] as int? ?? 0;
          final unplaced = r['branches_without_coordinates_count'] as int? ?? 0;
          return LiveRow(
            leading: const Icon(LucideIcons.store,
                size: 22, color: SwivtColors.text3),
            title: r['name'] as String,
            subtitle: [
              '$branches ${branches == 1 ? 'branch' : 'branches'}',
              for (final c in r['cuisines'] as List? ?? const [])
                c['name'] as String,
              if (unplaced > 0) '$unplaced without a map position',
            ].join(' · '),
            trailing: [_status(r)],
            onTap: open,
          );
        },
        detail: (id, back) => _Restaurant(id, back),
        top: (open) => OpsToolbar(title: 'All restaurants', actions: [
          PrimaryAction(
            label: 'Add restaurant',
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final made = await showSwivtDialog<Json>(context,
                  title: 'Add a restaurant',
                  builder: (_) => const _NewRestaurant());
              if (made == null) return;
              showToast(messenger, '${made['name']} added');
              open(made['id'] as int);
            },
          ),
        ]),
      );
}

/// Closes with what the API made.
class _NewRestaurant extends StatefulWidget {
  const _NewRestaurant();

  @override
  State<_NewRestaurant> createState() => _NewRestaurantState();
}

class _NewRestaurantState extends State<_NewRestaurant> with ApiForm {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _owner = TextEditingController();
  Json? _made;

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _owner]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          const FormIntro(
              'This skips the application. The owner adds its branches and menu.'),
          SwivtInput(
              label: 'Restaurant name',
              controller: _name,
              autofocus: true,
              validator: maxLength(150)),
          FormTwo(
            SwivtInput(
                label: 'Phone (optional)',
                controller: _phone,
                optional: true,
                validator: maxLength(32)),
            SwivtInput(
                label: 'Email (optional)',
                controller: _email,
                optional: true,
                validator: (v) => v!.trim().isEmpty ? null : validEmail(v)),
          ),
          SwivtInput(
              label: 'Owner’s account number',
              controller: _owner,
              numeric: true),
          const FormIntro(accountNumberHelp),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Add restaurant',
            busy: busy,
            onPressed: () => send(
              () async {
                final phone = textOrNull(_phone);
                final reply = await SessionScope.read(context)
                    .call('POST', 'admin/restaurants', {
                  'name': _name.text.trim(),
                  'phone': phone,
                  if (phone != null) 'phone_country': 'MW',
                  'email': textOrNull(_email),
                  'owner_user_id': int.parse(_owner.text),
                });
                _made = reply['data'] as Json;
              },
              then: () => Navigator.of(context).pop(_made),
            ),
          ),
        ],
      );
}

/// Picks which kind of business a restaurant is.
class _BusinessTypeForm extends StatefulWidget {
  const _BusinessTypeForm(this.path, this.types, this.now);
  final String path;
  final Map<int, String> types;
  final int? now;

  @override
  State<_BusinessTypeForm> createState() => _BusinessTypeFormState();
}

class _BusinessTypeFormState extends State<_BusinessTypeForm> with ApiForm {
  late int _type = widget.types.containsKey(widget.now)
      ? widget.now!
      : widget.types.keys.first;

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtSelect(
            label: 'Business type',
            value: widget.types[_type]!,
            options: widget.types.values.toList(),
            onChanged: (v) => setState(() => _type =
                widget.types.keys.firstWhere((k) => widget.types[k] == v)),
          ),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Save',
            busy: busy,
            onPressed: () => send(() => SessionScope.read(context).call('PATCH',
                '${widget.path}/business-structure',
                {'business_structure_id': _type})),
          ),
        ],
      );
}

StatusLabel _status(Json r) => StatusLabel(words(r['status'] as String),
    good: r['status'] == 'active');

class _Restaurant extends StatelessWidget {
  const _Restaurant(this.id, this.onBack);
  final int id;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/restaurants/$id';
    return ApiView(
      skeleton: const [
        Align(
            alignment: Alignment.centerLeft, child: Bone(width: 150)),
        SizedBox(height: 16),
        OpsToolbar(title: 'The restaurant', actions: [Bone(width: 180)]),
        SizedBox(height: 28),
        PartHeading('Owners'),
        SkeletonRows(count: 1, status: false),
        SizedBox(height: 28),
        PartHeading('Branches'),
        SkeletonRows(count: 3),
      ],
      load: () => session.one(path),
      builder: (context, r, reload) {
        Widget change(String status, String label, String text) =>
            OutlineAction(
              label: label,
              onTap: () async {
                if (await askWhy(context,
                    title: '$label ${r['name']}?',
                    text: text,
                    action: label,
                    done: '${r['name']} is now $status',
                    max: 100,
                    optional: true,
                    request: (why) => session.call('PATCH', '$path/status',
                        {'status': status, 'reason': why}))) {
                  reload();
                }
              },
            );
        final about = r['description'] as String? ?? '';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('All restaurants', onBack),
            OpsToolbar(title: r['name'] as String, actions: [
              _status(r),
              if (r['status'] == 'active')
                change('suspended', 'Suspend',
                    'Customers stop seeing it and it can’t take orders.')
              else
                change('active', 'Activate', 'Customers can see it again.'),
              if (r['status'] != 'closed')
                change('closed', 'Close',
                    'Customers stop seeing it. Use this when a restaurant has left DumaBuy.'),
            ]),
            if (about.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(about, style: sans(17, color: SwivtColors.text3)),
            ],
            const SizedBox(height: 28),
            RowsPanel(rows: [
              LiveRow(
                title: 'Business type',
                subtitle: (r['business_structure'] as Map?)?['name']
                        as String? ??
                    'Not set',
                trailing: [
                  OutlineAction(
                      label: 'Change',
                      onTap: () => _businessType(context, path, r, reload)),
                ],
              ),
            ]),
            const SizedBox(height: 28),
            PartHeading('Owners', actions: [
              OutlineAction(
                label: 'Add owner',
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  if (await showSwivtDialog<bool>(context,
                          title: 'Add an owner to ${r['name']}',
                          builder: (_) => TopRoleForm(
                              path: '$path/owners', role: 'owner')) ==
                      true) {
                    showToast(messenger, 'Owner added');
                    reload();
                  }
                },
              ),
            ]),
            RowsPanel(empty: 'No owner.', rows: [
              for (final o in r['owners'] as List? ?? const [])
                LiveRow(
                  title: o['name'] as String? ?? 'No name',
                  subtitle: o['email'] as String? ?? '',
                  trailing: [
                    OutlineAction(
                      label: 'Remove',
                      onTap: () async {
                        if (await confirm(context,
                                title: 'Remove ${o['name']}?',
                                text:
                                    'They lose access to ${r['name']}. A restaurant always keeps at least one owner.',
                                action: 'Remove') &&
                            context.mounted &&
                            await act(
                                context,
                                () => session.call('DELETE',
                                    '$path/members/${o['membership_id']}'),
                                done: '${o['name']} removed')) {
                          reload();
                        }
                      },
                    ),
                  ],
                ),
            ]),
            const SizedBox(height: 28),
            const PartHeading('Branches'),
            const FormIntro(
                'A hold stops a branch taking orders until you lift it.'),
            const SizedBox(height: 12),
            RowsPanel(empty: 'No branches yet.', rows: [
              for (final b in (r['branches'] as List? ?? const []).cast<Json>())
                _branch(context, session, path, b),
            ]),
          ],
        );
      },
    );
  }

  Future<void> _businessType(BuildContext context, String path, Json r,
      Future<void> Function() reload) async {
    final session = SessionScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    var types = <int, String>{};
    if (!await act(context, () async {
          types = {
            for (final t in await session.list('admin/business-structures'))
              if (t['is_active'] == true) t['id'] as int: t['name'] as String,
          };
        }) ||
        !context.mounted) {
      return;
    }
    if (types.isEmpty) {
      showToast(messenger, 'Add a business type under Lists first');
      return;
    }
    final now = (r['business_structure'] as Map?)?['id'] as int?;
    if (await showSwivtDialog<bool>(context,
            title: 'Change the business type',
            builder: (_) => _BusinessTypeForm(path, types, now)) ==
        true) {
      showToast(messenger, 'Business type saved');
      reload();
    }
  }

  /// The API doesn't say whether a branch is on hold, so both are offered.
  Widget _branch(
          BuildContext context, Session session, String path, Json b) =>
      LiveRow(
        title: b['name'] as String,
        subtitle: [b['address'], b['city']].nonNulls.join(', '),
        trailing: [
          StatusLabel(b['is_active'] == true ? 'Active' : 'Off',
              good: b['is_active'] == true),
          OutlineAction(
            label: 'Hold',
            onTap: () => askWhy(context,
                title: 'Put ${b['name']} on hold?',
                text:
                    'It stops taking orders at once. The restaurant sees your reason.',
                action: 'Put on hold',
                done: '${b['name']} is on hold',
                max: 100,
                request: (why) => session.call(
                    'POST', '$path/branches/${b['id']}/hold', {'reason': why})),
          ),
          OutlineAction(
            label: 'Lift hold',
            onTap: () async {
              if (!await confirm(context,
                  title: 'Lift the hold on ${b['name']}?',
                  text: 'It can take orders again at once.',
                  action: 'Lift hold',
                  keep: 'Keep as it is')) {
                return;
              }
              if (!context.mounted) return;
              await act(
                  context,
                  () =>
                      session.call('DELETE', '$path/branches/${b['id']}/hold'),
                  done: '${b['name']} is not on hold');
            },
          ),
        ],
      );
}

/// The limits every restaurant's own delivery zones must stay inside.
class DeliveryLimits extends StatelessWidget {
  const DeliveryLimits({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      skeleton: const [
        SkeletonForm(),
        SizedBox(height: 28),
        PartHeading('History'),
        SkeletonRows(count: 2),
      ],
      load: () => session.list('admin/delivery-policies'),
      builder: (context, all, reload) {
        final now = all.where((p) => p['is_current'] == true).firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: _LimitsForm(now, reload, key: ValueKey(now?['id'])),
            ),
            const SizedBox(height: 28),
            const PartHeading('History'),
            RowsPanel(empty: 'No limits set yet.', rows: [
              for (final p in all)
                LiveRow(
                  title: '${moneyText(p['min_fee_minor'] as int)} to '
                      '${moneyText(p['max_fee_minor'] as int)}, up to '
                      '${_km(p['max_distance_m'] as int)} km',
                  subtitle: [whenText(p['created_at']), p['note']]
                      .nonNulls
                      .join(' · '),
                  trailing: [
                    if (p['is_current'] == true)
                      const StatusLabel('In use', good: true),
                  ],
                ),
            ]),
          ],
        );
      },
    );
  }
}

/// Metres as `5` or `7.5`.
String _km(int metres) =>
    (metres / 1000).toString().replaceFirst(RegExp(r'\.0$'), '');

class _LimitsForm extends StatefulWidget {
  const _LimitsForm(this.now, this.onSaved, {super.key});
  final Json? now;
  final VoidCallback onSaved;

  @override
  State<_LimitsForm> createState() => _LimitsFormState();
}

class _LimitsFormState extends State<_LimitsForm> with ApiForm {
  late final _low = _text('min_fee_minor', kwachaText);
  late final _high = _text('max_fee_minor', kwachaText);
  late final _distance = _text('max_distance_m', _km);
  late final _zones = _text('max_zones_per_branch', (n) => '$n');
  final _note = TextEditingController();

  TextEditingController _text(String field, String Function(int) show) {
    final value = widget.now?[field] as int?;
    return TextEditingController(text: value == null ? '' : show(value));
  }

  @override
  void dispose() {
    for (final c in [_low, _high, _distance, _zones, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        panel: true,
        children: [
          const FormHeading('Current limits'),
          const FormIntro(
              'Restaurants set their own delivery zones inside these limits. Zones that fall outside stop working.'),
          FormTwo(
            MoneyInput(label: 'Lowest fee (MWK)', controller: _low),
            MoneyInput(label: 'Highest fee (MWK)', controller: _high),
          ),
          FormTwo(
            SwivtInput(
              label: 'Furthest distance (km)',
              controller: _distance,
              keyboardType: TextInputType.number,
              validator: (v) {
                final km = double.tryParse(v!.trim());
                return km == null || km < 0.1 || km > 100
                    ? 'Enter a number from 0.1 to 100'
                    : null;
              },
            ),
            SwivtInput(
                label: 'Most zones per branch',
                controller: _zones,
                numeric: true,
                validator: between(1, 20)),
          ),
          SwivtInput(
              label: 'Why you’re changing them (optional)',
              controller: _note,
              optional: true,
              validator: maxLength(1000)),
          if (error != null) failure(widget.onSaved),
          FormSubmit(
            label: 'Save limits',
            busy: busy,
            onPressed: () => send(
              () => SessionScope.read(context)
                  .call('POST', 'admin/delivery-policies', {
                'currency': 'MWK',
                'expected_policy_id': widget.now?['id'],
                'min_fee_minor': parseKwacha(_low.text),
                'max_fee_minor': parseKwacha(_high.text),
                'max_distance_m':
                    (double.parse(_distance.text.trim()) * 1000).round(),
                'max_zones_per_branch': int.parse(_zones.text),
                'note': textOrNull(_note),
              }),
              then: () {
                showToast(
                    ScaffoldMessenger.of(context), 'Delivery limits saved');
                widget.onSaved();
              },
            ),
          ),
        ],
      );
}

/// The lists restaurants and applicants choose from.
class ReferenceLists extends StatefulWidget {
  const ReferenceLists({super.key});

  @override
  State<ReferenceLists> createState() => _ReferenceListsState();
}

class _ReferenceListsState extends State<ReferenceLists> {
  static const _lists = {
    'Cuisines': 'cuisines',
    'Business types': 'business-structures',
    'Documents': 'document-types',
  };
  String _tab = _lists.keys.first;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final list = _lists[_tab]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tabs(
            labels: _lists.keys.toList(),
            active: _tab,
            onSelect: (t) => setState(() => _tab = t)),
        const SizedBox(height: 24),
        ApiView(
          key: ValueKey(list),
          skeleton: const [
            PartHeading('The list', actions: [Bone(width: 80)]),
            SkeletonRows(count: 6),
          ],
          load: () => session.list('admin/$list'),
          builder: (context, rows, reload) {
            Future<void> edit([Json? row]) async {
              if (await showSwivtDialog<bool>(context,
                      title: row == null
                          ? 'Add to ${_tab.toLowerCase()}'
                          : 'Edit ${row['name']}',
                      builder: (_) => _ReferenceForm(list, row)) ==
                  true) {
                reload();
              }
            }

            Future<void> delete(Json row) async {
              if (await confirm(context,
                      title: 'Delete ${row['name']}?',
                      text:
                          'Only something nobody uses can be deleted. Turn it off instead to hide it.',
                      action: 'Delete') &&
                  context.mounted &&
                  await act(
                      context,
                      () =>
                          session.call('DELETE', 'admin/$list/${row['id']}'),
                      done: '${row['name']} deleted')) {
                reload();
              }
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PartHeading(_tab, actions: [
                  PrimaryAction(label: 'Add', onTap: edit),
                ]),
                RowsPanel(rows: [
                  for (final r in rows)
                    LiveRow(
                      title: r['name'] as String,
                      subtitle: [
                        if (r['requirement'] case final String need)
                          _requirements[need] ?? words(need),
                        r['description'],
                      ].nonNulls.join(' · '),
                      trailing: [
                        StatusLabel(r['is_active'] == true ? 'In use' : 'Off',
                            good: r['is_active'] == true),
                        IconAction(LucideIcons.trash2, 'Delete ${r['name']}',
                            () => delete(r)),
                      ],
                      onTap: () => edit(r),
                    ),
                ]),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Who has to send a kind of document.
const _requirements = {
  'required': 'Every restaurant',
  'conditional': 'Depends on the business type',
  'optional': 'Only if they have it',
};

class _ReferenceForm extends StatefulWidget {
  const _ReferenceForm(this.list, this.row);
  final String list;
  final Json? row;

  @override
  State<_ReferenceForm> createState() => _ReferenceFormState();
}

class _ReferenceFormState extends State<_ReferenceForm> with ApiForm {
  late final _name =
      TextEditingController(text: widget.row?['name'] as String? ?? '');
  late final _about =
      TextEditingController(text: widget.row?['description'] as String? ?? '');
  late String _requirement =
      widget.row?['requirement'] as String? ?? 'optional';
  late bool _active = widget.row?['is_active'] as bool? ?? true;

  bool get _cuisine => widget.list == 'cuisines';

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  /// The name as the API's own key for a new row, such as `fast-food`.
  String _key(String name) {
    final gap = _cuisine ? '-' : '_';
    return name
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), gap)
        .replaceAll(RegExp('^$gap|$gap\$'), '');
  }

  Future<void> _save() => send(() {
        final name = _name.text.trim();
        final body = {
          'name': name,
          'is_active': _active,
          if (!_cuisine) 'description': textOrNull(_about),
          if (widget.list == 'document-types') 'requirement': _requirement,
        };
        final session = SessionScope.read(context);
        final row = widget.row;
        return row == null
            ? session.call('POST', 'admin/${widget.list}',
                {...body, _cuisine ? 'slug' : 'code': _key(name)})
            : session.call('PATCH', 'admin/${widget.list}/${row['id']}', body);
      });

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Name',
              controller: _name,
              autofocus: true,
              validator: maxLength(_cuisine ? 80 : 120)),
          if (!_cuisine)
            SwivtInput(
                label: 'Description (optional)',
                controller: _about,
                optional: true,
                maxLines: 5,
                validator: maxLength(1000)),
          if (widget.list == 'document-types')
            SwivtSelect(
              label: 'Who sends it',
              value: _requirements[_requirement] ?? words(_requirement),
              options: _requirements.values.toList(),
              onChanged: (v) => setState(() => _requirement =
                  _requirements.keys.firstWhere((k) => _requirements[k] == v)),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: SwivtSwitch(
                'In use', _active, (v) => setState(() => _active = v)),
          ),
          if (error != null) InlineError(error!),
          FormSubmit(label: 'Save', busy: busy, onPressed: _save),
        ],
      );
}
