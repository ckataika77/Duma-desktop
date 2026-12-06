import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

class _Campaign {
  const _Campaign(this.name, this.code, this.discount, this.paused);
  final String name;
  final String code;
  final String discount;
  final bool paused;
}

class PromotionsPage extends StatefulWidget {
  const PromotionsPage({super.key});

  @override
  State<PromotionsPage> createState() => _PromotionsPageState();
}

class _PromotionsPageState extends State<PromotionsPage> {
  final _campaigns = <_Campaign>[
    const _Campaign('Lunch worth looking forward to', 'BLOOM20', '20', false),
    const _Campaign('Friday feast', 'FRIDAY15', '15', true),
  ];

  Future<void> _create() async {
    final result = await showSwivtDialog<_Campaign>(
      context,
      title: 'Create a promotion',
      builder: (_) => const _CampaignForm(),
    );
    if (result != null) setState(() => _campaigns.add(result));
  }

  @override
  Widget build(BuildContext context) {
    const metrics = [
      ('Redemptions', '186', '+24 this week'),
      ('Attributed sales', 'MWK 2,840,000', 'From active campaigns'),
      ('Repeat customers', '42%', 'Ordered again within 30 days'),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < _campaigns.length; i += 2) {
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _card(i)),
            const SizedBox(width: 18),
            Expanded(
                child: i + 1 < _campaigns.length
                    ? _card(i + 1)
                    : const SizedBox()),
          ],
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(
          kicker: 'Give them a reason to return',
          title: 'A little offer. A lot of love',
          actions: [
            PrimaryAction(
                label: 'Create promotion', onTap: _create),
          ],
        ),
        const SizedBox(height: 25),
        Row(
          children: [
            for (var i = 0; i < metrics.length; i++) ...[
              if (i > 0) const SizedBox(width: 14),
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(metrics[i].$1,
                          style: sans(12, color: SwivtColors.text3)),
                      const SizedBox(height: 12),
                      Text(metrics[i].$2,
                          style: sans(26, weight: FontWeight.w500)),
                      const SizedBox(height: 10),
                      Text(metrics[i].$3,
                          style: sans(12, color: const Color(0xFF5E9D7D))),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 25),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 18),
          rows[i],
        ],
      ],
    );
  }

  Widget _card(int i) {
    final c = _campaigns[i];
    return Panel(
      color: const Color(0xFFFFFBF5),
      borderColor: SwivtColors.line,
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.megaphone,
                  size: 25, color: SwivtColors.ink),
              const Spacer(),
              StatusLabel(c.paused ? 'Paused' : 'Active', good: !c.paused),
            ],
          ),
          const SizedBox(height: 30),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(c.discount,
                  style: sans(70,
                      weight: FontWeight.w500, height: 1.1)),
              const SizedBox(width: 7),
              Text('% OFF', style: sans(15, weight: FontWeight.w500)),
            ],
          ),
          const SizedBox(height: 12),
          Text(c.name, style: sans(22, weight: FontWeight.w500)),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Code '),
              TextSpan(
                  text: c.code,
                  style: sans(12,
                      weight: FontWeight.w500,
                      color: SwivtColors.text3)),
              const TextSpan(text: ' · Selected menu items'),
            ]),
            style: sans(12, color: SwivtColors.text3),
          ),
          const Spacer(),
          const SizedBox(height: 28),
          const DashedLine(color: Color(0xFFE1D1BD)),
          const SizedBox(height: 20),
          Row(
            children: [
              Text('${i == 0 ? '186' : '0'} uses',
                  style: sans(12, color: const Color(0xFFAD9982))),
              const Spacer(),
              Tap(
                onTap: () => setState(() => _campaigns[i] =
                    _Campaign(c.name, c.code, c.discount, !c.paused)),
                child: Text(c.paused ? 'Resume campaign' : 'Pause campaign',
                    style: sans(12,
                        weight: FontWeight.w500,
                        color: SwivtColors.ink)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CampaignForm extends StatefulWidget {
  const _CampaignForm();

  @override
  State<_CampaignForm> createState() => _CampaignFormState();
}

class _CampaignFormState extends State<_CampaignForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _discount = TextEditingController(text: '10');

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProductForm(
      formKey: _key,
      children: [
        const FormIntro(
            'Build a sample campaign for your restaurant. Offers do not go live outside this demo'),
        SwivtInput(
            label: 'Campaign name',
            controller: _name,
            hint: 'e.g. A fresh start to the week'),
        FormTwo(
          SwivtInput(
            label: 'Promo code',
            controller: _code,
            hint: 'BLOOM10',
            validator: (v) => RegExp(r'^[A-Za-z0-9]{3,20}$').hasMatch(v ?? '')
                ? null
                : '3–20 letters or numbers',
          ),
          SwivtInput(
            label: 'Discount (%)',
            controller: _discount,
            numeric: true,
            validator: (v) {
              final n = int.tryParse(v ?? '');
              return n == null || n < 1 || n > 80 ? 'Between 1 and 80' : null;
            },
          ),
        ),
        const FormTwo(
          SwivtDateInput(label: 'Starts'),
          SwivtDateInput(label: 'Ends'),
        ),
        FormSubmit(
          label: 'Create demo promotion',
          icon: LucideIcons.arrowRight,
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.of(context).pop(_Campaign(_name.text.trim(),
                _code.text.trim().toUpperCase(), _discount.text, false));
          },
        ),
      ],
    );
  }
}
