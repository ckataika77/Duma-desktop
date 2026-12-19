import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import 'account.dart';

/// The restaurant's public profile, the user's account, and their devices.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? _tab;

  @override
  Widget build(BuildContext context) {
    final restaurant = SessionScope.of(context).restaurant;
    final tabs = [if (restaurant != null) 'Restaurant', 'Account', 'Devices'];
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
          'Devices' => const DevicesTab(),
          _ => const AccountTab(),
        },
      ],
    );
  }
}

class _Restaurant extends StatelessWidget {
  const _Restaurant({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'restaurants/${restaurant.id}';
    final canEdit = restaurant.can(Can.editProfile);
    return ApiView(
      load: () => session.one(path),
      builder: (context, r, reload) {
        Future<void> run(Future<void> Function() request, String done) async {
          if (await act(context, request, done: done)) reload();
        }

        Widget image(String kind, String label, String size) => _ImageRow(
              label: label,
              size: size,
              url: r['${kind}_url'] as String?,
              onPick: canEdit
                  ? () async {
                      final file = await pickFile(imageExtensions);
                      if (file == null || !context.mounted) return;
                      await run(
                          () => session.upload('$path/$kind', 'image', file),
                          '$label saved');
                    }
                  : null,
              onRemove: () => run(
                  () => session.call('DELETE', '$path/$kind'),
                  '$label removed'),
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!canEdit) ...[
              const FormIntro('Only an owner can change these details.'),
              const SizedBox(height: 16),
            ],
            RowsPanel(rows: [
              image('logo', 'Logo', '200 × 200'),
              image('cover', 'Cover photo', '800 × 400'),
            ]),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.topLeft,
              child: _ProfileForm(path, r, canEdit),
            ),
          ],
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
  const _ProfileForm(this.path, this.restaurant, this.canEdit);
  final String path;
  final Json restaurant;
  final bool canEdit;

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
  void dispose() {
    for (final c in [_name, _phone, _email, _about]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final cuisines = (widget.restaurant['cuisines'] as List? ?? const [])
        .map((c) => c['name'])
        .join(', ');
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
        FormIntro('Cuisines: ${cuisines.isEmpty ? 'none' : cuisines}. '
            'These can’t be changed in this app yet.'),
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
