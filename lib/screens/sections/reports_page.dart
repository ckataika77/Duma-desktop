import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../theme/swivt_theme.dart';

const _datasets = <String, List<List<String>>>{
  'Orders & delivery': [
    ['Orders', '2,841'],
    ['Completed deliveries', '2,752'],
    ['Cancellation rate', '3.1%'],
    ['On-time rate', '96.8%'],
  ],
  'Financial summary': [
    ['Gross sales', 'MWK 48,200,000'],
    ['Restaurant payouts', 'MWK 39,524,000'],
    ['Platform commission', 'MWK 6,748,000'],
    ['Rider payouts', 'MWK 1,928,000'],
  ],
  'Partner performance': [
    ['Active restaurants', '128'],
    ['Active riders', '264'],
    ['Average partner rating', '4.8'],
    ['Average preparation', '22 min'],
  ],
  'Customer retention': [
    ['Active customers', '8,412'],
    ['Repeat order rate', '64.2%'],
    ['New customers', '1,284'],
    ['Average orders per customer', '3.4'],
  ],
};

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  final _key = GlobalKey<FormState>();
  String _report = 'Orders & delivery';
  String _region = 'All Malawi';
  bool _generated = false;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ProductForm(
            formKey: _key,
            panel: true,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionKicker('Make informed decisions'),
                  const FormHeading('Build your report'),
                ],
              ),
              const FormIntro(
                  'Choose a dataset and reporting window. Exports contain sample data only'),
              SwivtSelect(
                label: 'Report type',
                value: _report,
                options: _datasets.keys.toList(),
                onChanged: (v) => setState(() {
                  _report = v;
                  _generated = false;
                }),
              ),
              FormTwo(
                SwivtDateInput(label: 'From', initial: DateTime(2025, 6, 1)),
                SwivtDateInput(label: 'To', initial: DateTime(2025, 6, 18)),
              ),
              SwivtSelect(
                label: 'Region',
                value: _region,
                options: const ['All Malawi', 'Lilongwe', 'Blantyre', 'Mzuzu'],
                onChanged: (v) => setState(() => _region = v),
              ),
              FormSubmit(
                label: 'Generate demo report',
                icon: LucideIcons.chartColumn,
                onPressed: () {
                  if (_key.currentState!.validate()) {
                    setState(() => _generated = true);
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(width: 24),
        Expanded(child: _preview()),
      ],
    );
  }

  Widget _preview() {
    final data = _datasets[_report]!;
    return Container(
      constraints: const BoxConstraints(minHeight: 440),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: const Color(0xFFF2EFE9),
        borderRadius: BorderRadius.circular(SwivtRadius.card),
      ),
      child: _generated
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionKicker('Report ready'),
                const SizedBox(height: 12),
                Text(_report, style: sans(24, weight: FontWeight.w500)),
                const SizedBox(height: 12),
                Text('SWIVT sample dataset · Not live analytics',
                    style: sans(12, color: SwivtColors.text3)),
                const SizedBox(height: 30),
                for (final row in data)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    decoration: const BoxDecoration(
                        border: Border(
                            bottom: BorderSide(color: Color(0xFFE1DACF)))),
                    child: Row(
                      children: [
                        Text(row[0],
                            style: sans(13, color: const Color(0xFF8B7E6C))),
                        const Spacer(),
                        Text(row[1],
                            style: sans(14,
                                weight: FontWeight.w500,
                                color: const Color(0xFF5C5246),
                                tabular: true)),
                      ],
                    ),
                  ),
                const SizedBox(height: 30),
                ExportButton(
                    title: _report, rows: [
                  ['Metric', 'Value'],
                  ...data,
                ]),
              ],
            )
          : SizedBox(
              height: 380,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.fileText,
                        size: 45, color: Color(0xFFAF9D87)),
                    const SizedBox(height: 25),
                    Text('A clearer view starts here',
                        style: sans(20,
                            weight: FontWeight.w500,
                            color: const Color(0xFF655B4E))),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: 260,
                      child: Text(
                        'Your report preview will appear once you generate it',
                        textAlign: TextAlign.center,
                        style: sans(12,
                            color: const Color(0xFFAAA092), height: 1.8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
