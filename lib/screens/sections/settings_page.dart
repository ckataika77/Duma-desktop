import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'account.dart';
import 'phone_view.dart';
import 'restaurants_page.dart';
import 'work.dart';

/// The restaurant's or institution's profile, the user's account, and their
/// devices. Outside the Restaurant Hub, also joining or adding a restaurant.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? _tab;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final hub = session.workspace == Workspace.restaurant;
    final restaurant = hub ? session.restaurant : null;
    final institution =
        session.workspace == Workspace.work ? session.institution : null;
    final tabs = [
      if (restaurant != null) 'Restaurant',
      if (institution != null) 'Organisation',
      'Account',
      'Devices',
      if (!hub) 'Restaurants',
    ];
    final tab = tabs.contains(_tab) ? _tab! : tabs.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tabs(
            labels: tabs,
            active: tab,
            onSelect: (t) => setState(() => _tab = t)),
        const SizedBox(height: 24),
        switch (tab) {
          'Restaurant' =>
            _Restaurant(key: ValueKey(restaurant!.id), restaurant: restaurant),
          'Organisation' => Align(
              alignment: Alignment.topLeft,
              child: InstitutionForm(
                  key: ValueKey(institution!.id), institution: institution),
            ),
          'Devices' => const DevicesTab(),
          'Restaurants' => const RestaurantsPage(),
          _ => const AccountTab(),
        },
      ],
    );
  }
}

class _Restaurant extends StatefulWidget {
  const _Restaurant({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  State<_Restaurant> createState() => _RestaurantState();
}

class _RestaurantState extends State<_Restaurant> {
  final _typed = ValueNotifier<Typed>((name: '', about: ''));
  final _form = GlobalKey();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = widget.restaurant;
    final session = SessionScope.of(context);
    final path = 'restaurants/${restaurant.id}';
    final canEdit = restaurant.can(Can.editProfile);
    final canEditImages = restaurant.canEditImages;
    return ApiView(
      skeleton: const [
        SkeletonRows(count: 2, leading: Bone(width: 72, height: 48)),
        SizedBox(height: 24),
        SkeletonForm(),
      ],
      load: () async {
        final r = await session.one(path);
        // What is typed but not saved stays in the form, so here too.
        if (mounted && _typed.value.name.isEmpty) {
          _typed.value =
              (name: '${r['name']}', about: '${r['description'] ?? ''}');
        }
        return r;
      },
      builder: (context, r, reload) {
        Future<void> run(Future<void> Function() request, String done) async {
          if (await act(context, request, done: done)) reload();
        }

        Widget image(String kind, String label, String size) => _ImageRow(
              label: label,
              size: size,
              url: r['${kind}_url'] as String?,
              onPick: canEditImages
                  ? () async {
                      final file = await pickFile(imageExtensions);
                      if (file == null || !context.mounted) return;
                      await run(
                          () => session.upload('$path/$kind', 'image', file),
                          '$label saved');
                    }
                  : null,
              onRemove: () async {
                if (!await confirm(context,
                    title: 'Remove the ${label.toLowerCase()}?',
                    text: 'Customers no longer see it. To have it back you need to add it again.',
                    action: 'Remove',
                    keep: 'Keep it')) {
                  return;
                }
                if (!context.mounted) return;
                await run(() => session.call('DELETE', '$path/$kind'),
                    '$label removed');
              },
            );
        final form = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!canEdit) ...[
              FormIntro(canEditImages
                  ? 'You can change the logo and cover photo. Only an owner can change the other details.'
                  : 'Only an owner can change these details.'),
              const SizedBox(height: 16),
            ],
            RowsPanel(rows: [
              image('logo', 'Logo', '200 × 200'),
              image('cover', 'Cover photo', '800 × 400'),
            ]),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.topLeft,
              child: _ProfileForm(path, r, canEdit, _typed),
            ),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.topLeft,
              child: _Cuisines(path, r, canEdit, reload,
                  key: ValueKey('${r['cuisines']}')),
            ),
          ],
        );
        // Keeps what is typed when the window is made wider or narrower.
        final kept = KeyedSubtree(key: _form, child: form);
        return LayoutBuilder(
          builder: (context, box) {
            final room = box.maxWidth - PhoneView.width - 48;
            if (room < 440) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlineAction(
                      label: 'Phone view',
                      onTap: () => showSwivtDialog<void>(
                        context,
                        title: 'Phone view',
                        builder: (_) => Center(
                            child: PhoneView(restaurant: r, typed: _typed)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  kept,
                ],
              );
            }
            final width = room < 680 ? room : 680.0;
            return Stack(
              children: [
                ConstrainedBox(
                  // At least as tall as the phone beside it.
                  constraints: const BoxConstraints(minHeight: 920),
                  child: SizedBox(width: width, child: kept),
                ),
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: width + 48,
                  width: PhoneView.width,
                  child: StaysInView(
                      child: PhoneView(restaurant: r, typed: _typed)),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ImageRow extends StatelessWidget {
  const _ImageRow(
      {required this.label,
      required this.size,
      required this.url,
      required this.onPick,
      required this.onRemove});
  final String label;

  /// The smallest the API takes, in pixels.
  final String size;
  final String? url;
  final VoidCallback? onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => LiveRow(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(SwivtRadius.control),
          child: Container(
            width: 72,
            height: 48,
            color: SwivtColors.raised,
            child: url == null
                ? null
                : Image.network(url!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox()),
          ),
        ),
        title: label,
        subtitle: url == null
            ? 'None yet. JPG, PNG or WebP, at least $size, up to 5 MB'
            : '',
        trailing: [
          if (onPick != null) ...[
            OutlineAction(
                label: url == null ? 'Add' : 'Replace', onTap: onPick!),
            if (url != null) OutlineAction(label: 'Remove', onTap: onRemove),
          ],
        ],
      );
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm(this.path, this.restaurant, this.canEdit, this.typed);
  final String path;
  final Json restaurant;
  final bool canEdit;

  /// Told of every change, for the phone view.
  final ValueNotifier<Typed> typed;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> with ApiForm {
  late final _name = _text('name');
  late final _phone = _text('phone');
  late final _email = _text('email');
  late final _about = _text('description');

  TextEditingController _text(String f) =>
      TextEditingController(text: '${widget.restaurant[f] ?? ''}');

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _about]) {
      c.addListener(() =>
          widget.typed.value = (name: _name.text, about: _about.text));
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ProductForm(
      formKey: formKey,
      panel: true,
      children: [
        const FormHeading('Restaurant details'),
        SwivtInput(label: 'Name', controller: _name, validator: maxLength(150)),
        FormTwo(
          SwivtInput(
              label: 'Phone',
              controller: _phone,
              optional: true,
              validator: maxLength(32)),
          SwivtInput(
              label: 'Email',
              controller: _email,
              optional: true,
              validator: validEmail),
        ),
        SwivtInput(
            label: 'About',
            controller: _about,
            optional: true,
            maxLines: 5,
            validator: maxLength(2000)),
        if (error != null) InlineError(error!),
        if (widget.canEdit)
          FormSubmit(
            label: 'Save',
            busy: busy,
            onPressed: () => send(
              () => session.call('PATCH', widget.path, {
                'name': _name.text.trim(),
                'phone': textOrNull(_phone),
                'email': textOrNull(_email),
                'description': textOrNull(_about),
              }),
              then: () {
                showToast(ScaffoldMessenger.of(context), 'Details saved');
                session.refresh();
              },
            ),
          ),
      ],
    );
  }
}

/// The API's public list of cuisines has no ids, and saving needs them. Only
/// the ones already here come with one, so they can be taken off but others
/// can't be added.
class _Cuisines extends StatefulWidget {
  const _Cuisines(this.path, this.restaurant, this.canEdit, this.onSaved,
      {super.key});
  final String path;
  final Json restaurant;
  final bool canEdit;
  final VoidCallback onSaved;

  @override
  State<_Cuisines> createState() => _CuisinesState();
}

class _CuisinesState extends State<_Cuisines> with ApiForm {
  late final _all = {
    for (final c in widget.restaurant['cuisines'] as List? ?? const [])
      c['id'] as int: c['name'] as String,
  };
  late List<int> _kept = _all.keys.toList();

  @override
  Widget build(BuildContext context) {
    final editable = widget.canEdit && _all.isNotEmpty;
    return ProductForm(
      formKey: formKey,
      panel: true,
      children: [
        const FormHeading('Cuisines'),
        if (editable)
          CheckList(
              options: _all,
              selected: _kept,
              onChanged: (v) => setState(() => _kept = v))
        else
          FormIntro(_all.isEmpty ? 'None yet.' : _all.values.join(', ')),
        FormIntro(editable
            ? 'Untick one to remove it. To add another, ask DumaBuy.'
            : 'To add a cuisine, ask DumaBuy.'),
        if (error != null) InlineError(error!),
        if (editable && _kept.length != _all.length)
          FormSubmit(
            label: 'Save cuisines',
            busy: busy,
            onPressed: () => send(
              () => SessionScope.read(context).call(
                  'PUT', '${widget.path}/cuisines', {'cuisine_ids': _kept}),
              then: () {
                showToast(ScaffoldMessenger.of(context), 'Cuisines saved');
                widget.onSaved();
              },
            ),
          ),
      ],
    );
  }
}
