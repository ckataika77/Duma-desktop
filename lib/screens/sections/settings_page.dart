import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/forms.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _key = GlobalKey<FormState>();
  bool _saved = false;
  String _timezone = 'Africa/Blantyre (CAT)';

  String? _email(String? v) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v ?? '')
          ? null
          : 'Enter a valid email address';

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 14,
          child: Align(
            alignment: Alignment.topLeft,
            child: ProductForm(
              formKey: _key,
              panel: true,
              children: [
                const FormHeading('Workspace details'),
                const FormIntro(
                    'Your public information and operational preferences.'),
                const SwivtInput(
                    label: 'Workspace name', initialValue: 'Basil & Bloom'),
                SwivtInput(
                    label: 'Contact email',
                    initialValue: 'hello@example.com',
                    keyboardType: TextInputType.emailAddress,
                    validator: _email),
                const SwivtInput(
                    label: 'Address',
                    initialValue: 'Area 10, Lilongwe, Malawi'),
                const FormTwo(
                  SwivtTimeInput(
                      label: 'Opening time',
                      initial: TimeOfDay(hour: 8, minute: 0)),
                  SwivtTimeInput(
                      label: 'Closing time',
                      initial: TimeOfDay(hour: 21, minute: 0)),
                ),
                SwivtSelect(
                  label: 'Timezone',
                  value: _timezone,
                  options: const ['Africa/Blantyre (CAT)'],
                  onChanged: (v) => setState(() => _timezone = v),
                ),
                FormSubmit(
                  label: 'Save demo preferences',
                  onPressed: () {
                    if (_key.currentState!.validate()) {
                      setState(() => _saved = true);
                    }
                  },
                ),
                if (_saved)
                  const InlineSuccess(
                      'Workspace preferences updated for this session.'),
              ],
            ),
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          flex: 8,
          child: Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: SwivtColors.raised,
              borderRadius: BorderRadius.circular(SwivtRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(LucideIcons.shieldCheck,
                    size: 28, color: SwivtColors.ink),
                const SizedBox(height: 20),
                Text('One workspace. Clear permissions',
                    style: sans(20, weight: FontWeight.w500, height: 1.4)),
                const SizedBox(height: 16),
                Text(
                  'Keep billing and account administration restricted to authorised team members. Role assignments in this prototype do not grant real access.',
                  style: sans(12, color: const Color(0xFF8C857B), height: 1.9),
                ),
                const SizedBox(height: 28),
                Text('Demo workspace',
                    style: sans(12,
                        weight: FontWeight.w500, color: SwivtColors.text3)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
