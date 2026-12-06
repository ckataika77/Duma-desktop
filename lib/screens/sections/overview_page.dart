import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';

const _metrics = [
  ('MWK 842k', 'Revenue today', '+12.4% vs last Tuesday'),
  ('48', 'Orders today', '+8.2% vs last Tuesday'),
  ('22 min', 'Avg. prep time', '-3 min vs last week'),
  ('4.8', 'Customer rating', '+0.2 vs last month'),
];

class _Activity {
  const _Activity(this.tab, this.labels, this.values, this.current, this.note);
  final String tab;
  final List<String> labels;
  final List<int> values;

  /// Index of the bar for "now", drawn in brand orange.
  final int current;
  final String note;
}

const _activity = {
  'Today': _Activity('Today', ['8', '9', '10', '11', '12', '13', '14', '15'],
      [2, 3, 5, 9, 12, 7, 4, 6], 7, 'Orders per hour, 8 AM to now'),
  'This week': _Activity(
      '7 days',
      ['Wed', 'Thu', 'Fri', 'Sat', 'Sun', 'Mon', 'Tue'],
      [52, 47, 58, 71, 83, 64, 48],
      6,
      'Orders per day, last 7 days'),
  'This month': _Activity('Month', ['1–7 Jun', '8–14 Jun', '15–18 Jun'],
      [338, 362, 191], 2, 'Orders per week, June so far'),
};

/// Restaurant Hub overview: figure cards, the order-activity chart and the
/// orders in the kitchen now.
class OverviewPage extends StatelessWidget {
  const OverviewPage({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < _metrics.length; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(child: _MetricCard(metric: _metrics[i])),
            ],
          ],
        ),
        const SizedBox(height: 16),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(flex: 2, child: _ActivityCard()),
              const SizedBox(width: 16),
              Expanded(
                child: _KitchenCard(onOpen: () => onNavigate('Orders')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});
  final (String, String, String) metric;

  @override
  Widget build(BuildContext context) {
    final (value, label, trend) = metric;
    final signed = trend.startsWith('+') || trend.startsWith('-');
    final down = trend.startsWith('-');
    // A shorter prep time is good news.
    final good = label.startsWith('Avg.') ? down : !down;
    final trendColor = !signed
        ? SwivtColors.text3
        : good
            ? SwivtColors.positiveText
            : SwivtColors.negative;
    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: sans(13, color: SwivtColors.text3)),
          const SizedBox(height: 8),
          Text(value,
              style: sans(28, weight: FontWeight.w500, height: 1, tabular: true)),
          const SizedBox(height: 8),
          Text(trend, style: sans(12, color: trendColor, tabular: true)),
        ],
      ),
    );
  }
}

class _ActivityCard extends StatefulWidget {
  const _ActivityCard();

  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard> {
  String _period = 'This week';
  int? _hover;

  @override
  Widget build(BuildContext context) {
    final data = _activity[_period]!;
    final values = data.values;
    final maxValue = values.reduce(math.max);
    final step = math.pow(10, (math.log(maxValue) / math.ln10).floor()).toDouble();
    final top = ((maxValue / step / 2).ceil() * step * 2).toDouble();
    final axis = mono(12, color: SwivtColors.text3);

    return Panel(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Order activity',
                        style: sans(16, weight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    Text(data.note,
                        style: sans(14, color: SwivtColors.text3)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              _PeriodTabs(
                value: _period,
                onChanged: (p) => setState(() {
                  _period = p;
                  _hover = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 224 + 28,
            child: LayoutBuilder(builder: (context, c) {
              // Bars share the width with 6% gaps, as in the web chart.
              final plot = c.maxWidth - 44;
              final n = values.length;
              final barWidth = (plot * 0.94 - (n - 1) * plot * 0.06) / n;
              return BarChart(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                BarChartData(
                  minY: 0,
                  maxY: top,
                  alignment: BarChartAlignment.spaceAround,
                  barGroups: [
                    for (var i = 0; i < n; i++)
                      BarChartGroupData(x: i, barRods: [
                        BarChartRodData(
                          toY: values[i].toDouble(),
                          width: barWidth.clamp(6, 120),
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3)),
                          color: i == data.current
                              ? SwivtColors.accent
                              : i == _hover
                                  ? SwivtColors.barHover
                                  : SwivtColors.bar,
                        ),
                      ]),
                  ],
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    horizontalInterval: top / 2,
                    checkToShowHorizontalLine: (v) => v > 0,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: SwivtColors.line,
                      strokeWidth: 1,
                      dashArray: [3, 3],
                    ),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: const Border(
                        bottom: BorderSide(color: SwivtColors.line)),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: top / 2,
                        reservedSize: 44,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          space: 12,
                          child: Text(groupThousands(value.round()),
                              style: axis),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          return SideTitleWidget(
                            meta: meta,
                            space: 8,
                            child: Text(data.labels[i],
                                style: i == data.current
                                    ? mono(12)
                                    : axis),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    handleBuiltInTouches: true,
                    touchCallback: (event, response) {
                      final i = event.isInterestedForInteractions
                          ? response?.spot?.touchedBarGroupIndex
                          : null;
                      if (i != _hover) setState(() => _hover = i);
                    },
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => Colors.transparent,
                      tooltipPadding: EdgeInsets.zero,
                      tooltipMargin: 6,
                      getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                        groupThousands(rod.toY.round()),
                        mono(12),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Segmented tabs (shadcn TabsList): muted track, white active tab.
class _PeriodTabs extends StatelessWidget {
  const _PeriodTabs({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: SwivtColors.raised,
        borderRadius: BorderRadius.circular(SwivtRadius.control),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in _activity.entries)
            _Tab(
              label: entry.value.tab,
              active: value == entry.key,
              onTap: () => onChanged(entry.key),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            boxShadow: active
                ? const [
                    BoxShadow(
                        color: Color(0x0D1C1A17),
                        blurRadius: 2,
                        offset: Offset(0, 1)),
                  ]
                : null,
          ),
          child: Text(label,
              style: sans(12,
                  weight: FontWeight.w500,
                  color: active ? SwivtColors.ink : SwivtColors.text3)),
        ),
      ),
    );
  }
}

class _KitchenCard extends StatelessWidget {
  const _KitchenCard({required this.onOpen});
  final VoidCallback onOpen;

  static const _rows = [
    ('12:30', 'SW-2841', 'Out for delivery'),
    ('13:15', 'SW-2840', 'Preparing'),
    ('13:20', 'SW-2839', 'Ready for pickup'),
  ];

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('In the kitchen now',
                          style: sans(16, weight: FontWeight.w500)),
                      const SizedBox(height: 4),
                      Text('8 orders in progress',
                          style: sans(14, color: SwivtColors.text3)),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                          color: SwivtColors.positive,
                          shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text('Live', style: sans(12, color: SwivtColors.text3)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (time, ref, status) in _rows)
                  Tap(
                    onTap: onOpen,
                    radius: SwivtRadius.control,
                    hoverColor: SwivtColors.raised,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      height: 56,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Ticket(ref),
                                const SizedBox(height: 2),
                                Text(status,
                                    style:
                                        sans(12, color: SwivtColors.text3)),
                              ],
                            ),
                          ),
                          Text(time,
                              style: mono(12, color: SwivtColors.text3)),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Tap(
                  onTap: onOpen,
                  radius: SwivtRadius.control,
                  hoverColor: SwivtColors.raised,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        Text('View all orders',
                            style: sans(14,
                                weight: FontWeight.w500,
                                color: SwivtColors.text3)),
                        const SizedBox(width: 6),
                        const Icon(LucideIcons.arrowRight,
                            size: 16, color: SwivtColors.text3),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
