import 'package:flutter/material.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

/// Small stat tile used in a `.mini-stat-grid`.
class MiniStat extends StatelessWidget {
  const MiniStat(
      {super.key, required this.label, required this.value, this.note});
  final String label;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: sans(12, color: SwivtColors.text3)),
            const SizedBox(height: 8),
            Text(value,
                style: sans(20, weight: FontWeight.w500, tabular: true)),
            if (note != null) ...[
              const SizedBox(height: 12),
              Text(note!, style: sans(12, color: SwivtColors.positive)),
            ],
          ],
        ),
      );
}

class AnalyticsPage extends StatelessWidget {
  const AnalyticsPage({super.key});

  static const _stats = [
    ('Repeat customers', '64.2%', '+8.4% vs last month'),
    ('Average order value', 'MWK 17,540', '+5.2% vs last month'),
    ('Orders completed', '1,284', '+18.6% vs last month'),
  ];
  static const _dishes = [
    ('Harvest bowl', 86),
    ('Flame-grilled chicken', 72),
    ('Mushroom flatbread', 54),
    ('Butter masala', 38),
  ];
  static const _peaks = [
    ('Lunch · 12–2 PM', 78),
    ('Dinner · 6–8 PM', 94),
    ('Afternoon · 2–5 PM', 35),
    ('Morning · 8–11 AM', 26),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionKicker('This month'),
        Text('Know what’s working',
            style: sans(28, weight: FontWeight.w500, height: 1.3)),
        const SizedBox(height: 8),
        Text('Your customers love fresh flavours and fast preparation',
            style: sans(14, color: SwivtColors.text3)),
        const SizedBox(height: 24),
        Row(
          children: [
            for (var i = 0; i < _stats.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(
                child: MiniStat(
                    label: _stats[i].$1,
                    value: _stats[i].$2,
                    note: _stats[i].$3),
              ),
            ],
          ],
        ),
        const SizedBox(height: 20),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Your most-loved dishes',
                          style: sans(16, weight: FontWeight.w500)),
                      const SizedBox(height: 8),
                      for (var i = 0; i < _dishes.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Row(
                            children: [
                              Text('0${i + 1}',
                                  style: mono(12, color: SwivtColors.text3)),
                              const SizedBox(width: 15),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(_dishes[i].$1,
                                        style: sans(13, weight: FontWeight.w500)),
                                    const SizedBox(height: 10),
                                    InkProgress(
                                        value: _dishes[i].$2 / 100),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 15),
                              Text('${_dishes[i].$2} orders',
                                  style: sans(12,
                                      color: SwivtColors.text3,
                                      tabular: true)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Panel(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('When your kitchen is busiest',
                          style: sans(16, weight: FontWeight.w500)),
                      const SizedBox(height: 8),
                      for (final (label, value) in _peaks)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(label,
                                  style: sans(13, color: SwivtColors.text2)),
                              const SizedBox(height: 10),
                              InkProgress(value: value / 100),
                            ],
                          ),
                        ),
                      const DemoCaption(
                          'Illustrative analytics for the SWIVT demo.'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
