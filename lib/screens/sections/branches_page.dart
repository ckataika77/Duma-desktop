import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'branch_detail.dart';

/// The restaurant's branches, and one branch when it is opened.
class BranchesPage extends StatefulWidget {
  const BranchesPage({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  State<BranchesPage> createState() => _BranchesPageState();
}

class _BranchesPageState extends State<BranchesPage> {
  int? _open;

  String get _path => 'restaurants/${widget.restaurant.id}/branches';

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final canManage = widget.restaurant.can(Can.manageBranches);
    final canAdd = canManage && widget.restaurant.allBranches;
    return ApiView(
      skeleton: const [
        OpsToolbar(title: 'Your branches', actions: [Bone(width: 120)]),
        SizedBox(height: 25),
        SkeletonRows(
            leading: Icon(LucideIcons.mapPin, size: 18)),
      ],
      load: session.fetchBranches,
      builder: (context, branches, reload) {
        Future<void> edit([Json? branch]) async {
          if (await showSwivtDialog<bool>(context,
                  title: branch == null ? 'Add a branch' : 'Branch details',
                  builder: (_) => _BranchForm(_path, branch)) ==
              true) {
            reload();
          }
        }

        final open = branches.where((b) => b['id'] == _open).firstOrNull;
        if (open == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OpsToolbar(title: 'Your branches', actions: [
                if (canAdd) PrimaryAction(label: 'Add branch', onTap: edit),
              ]),
              const SizedBox(height: 25),
              RowsPanel(
                empty: 'No branches yet.',
                rows: [
                  for (final b in branches)
                    LiveRow(
                      leading: const Icon(LucideIcons.mapPin,
                          size: 18, color: SwivtColors.text3),
                      title: b['name'] as String,
                      subtitle: _where(b),
                      trailing: [
                        if (branches.length > 1 &&
                            b['id'] == session.branch?['id'])
                          Text('Working here',
                              style: sans(12, color: SwivtColors.text3)),
                        StatusLabel(b['is_active'] == true ? 'Active' : 'Off',
                            good: b['is_active'] == true),
                      ],
                      onTap: () => setState(() => _open = b['id'] as int),
                    ),
                ],
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextAction(
                  label: 'All branches',
                  icon: LucideIcons.cornerUpLeft,
                  size: 13,
                  onTap: () => setState(() => _open = null)),
            ),
            const SizedBox(height: 14),
            OpsToolbar(
              kicker: _where(open),
              title: open['name'] as String,
              actions: [
                if (open['id'] != session.branch?['id'])
                  OutlineAction(
                      label: 'Work at this branch',
                      onTap: () => session.chooseBranch(open['id'] as int)),
                if (canManage)
                  OutlineAction(
                      label: 'Edit details', onTap: () => edit(open)),
                if (canAdd)
                  OutlineAction(
                    label: 'Delete',
                    onTap: () async {
                      if (!await confirm(context,
                          title: 'Delete ${open['name']}?',
                          text:
                              'Customers will no longer see this branch. This can’t be undone here.',
                          action: 'Delete branch')) {
                        return;
                      }
                      if (!context.mounted) return;
                      if (await act(
                          context,
                          () =>
                              session.call('DELETE', '$_path/${open['id']}'),
                          done: 'Branch deleted')) {
                        if (mounted) setState(() => _open = null);
                        reload();
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 24),
            if (open['has_coordinates'] != true) ...[
              const FormIntro(
                  'This branch has no map position yet, so it can’t deliver. Add its latitude and longitude under Edit details.'),
              const SizedBox(height: 16),
            ],
            BranchDetail(
              key: ValueKey(open['id']),
              path: '$_path/${open['id']}',
              canManage: canManage,
            ),
          ],
        );
      },
    );
  }
}

String _where(Json branch) => [branch['address'], branch['city']]
    .where((x) => x != null && x != '')
    .join(', ');

class _BranchForm extends StatefulWidget {
  const _BranchForm(this.path, this.branch);
  final String path;
  final Json? branch;

  @override
  State<_BranchForm> createState() => _BranchFormState();
}

class _BranchFormState extends State<_BranchForm> with ApiForm {
  late final _name = _text('name');
  late final _address = _text('address');
  late final _city = _text('city');
  late final _phone = _text('phone');
  late final _latitude = _text('latitude');
  late final _longitude = _text('longitude');
  late bool _active = widget.branch?['is_active'] as bool? ?? true;

  TextEditingController _text(String field) =>
      TextEditingController(text: '${widget.branch?[field] ?? ''}');

  @override
  void dispose() {
    for (final c in [_name, _address, _city, _phone, _latitude, _longitude]) {
      c.dispose();
    }
    super.dispose();
  }

  SwivtInput _degrees(String label, TextEditingController mine,
          TextEditingController other, double limit, String hint) =>
      SwivtInput(
        label: label,
        controller: mine,
        hint: hint,
        optional: true,
        validator: (v) {
          if (v!.trim().isEmpty) {
            return other.text.trim().isEmpty ? null : 'Add both, or neither';
          }
          final n = double.tryParse(v.trim());
          return n == null || n.abs() > limit
              ? 'Enter a number such as $hint'
              : null;
        },
      );

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Branch name',
              controller: _name,
              validator: maxLength(150)),
          SwivtInput(
              label: 'Street address',
              controller: _address,
              optional: true,
              validator: maxLength(500)),
          FormTwo(
            SwivtInput(
                label: 'City',
                controller: _city,
                optional: true,
                validator: maxLength(100)),
            SwivtInput(
                label: 'Phone',
                controller: _phone,
                hint: '+265',
                optional: true,
                validator: maxLength(32)),
          ),
          FormTwo(
            _degrees('Latitude', _latitude, _longitude, 90, '-13.9626'),
            _degrees('Longitude', _longitude, _latitude, 180, '33.7741'),
          ),
          const FormIntro(
              'Delivery needs the map position. In Google Maps, right-click the branch to copy it.'),
          if (widget.branch != null)
            SwivtSwitch('Show this branch to customers', _active,
                (v) => setState(() => _active = v)),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: widget.branch == null ? 'Add branch' : 'Save',
            busy: busy,
            onPressed: () => send(() {
              final branch = widget.branch;
              return SessionScope.read(context).call(
                  branch == null ? 'POST' : 'PATCH',
                  branch == null
                      ? widget.path
                      : '${widget.path}/${branch['id']}',
                  {
                    'name': _name.text.trim(),
                    'address': textOrNull(_address),
                    'city': textOrNull(_city),
                    'phone': textOrNull(_phone),
                    'latitude': double.tryParse(_latitude.text.trim()),
                    'longitude': double.tryParse(_longitude.text.trim()),
                    if (branch != null) 'is_active': _active,
                  });
            }),
          ),
        ],
      );
}
