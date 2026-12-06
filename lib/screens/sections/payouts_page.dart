import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

const _transactions = [
  ['PAY-2841', 'Weekly settlement', '18 Jun 2025', '842,000', 'Pending'],
  ['PAY-2830', 'Weekly settlement', '11 Jun 2025', '928,400', 'Paid'],
  ['PAY-2810', 'Weekly settlement', '4 Jun 2025', '784,600', 'Paid'],
  ['PAY-2790', 'Monthly adjustment', '31 May 2025', '24,000', 'Paid'],
];
const _csvHeader = ['Reference', 'Description', 'Date', 'MWK', 'Status'];

/// Restaurant payouts (`Finance` in restaurant mode).
class PayoutsPage extends StatefulWidget {
  const PayoutsPage({super.key});

  @override
  State<PayoutsPage> createState() => _PayoutsPageState();
}

class _PayoutsPageState extends State<PayoutsPage> {
  String _period = 'This month';

  void _openStatement(List<String> row) => showSwivtDialog<void>(
        context,
        title: row[0],
        builder: (_) => _Statement(row: row),
      );

  void _requestPayout() => showSwivtDialog<void>(
        context,
        title: 'Request payout',
        builder: (_) => const _PayoutForm(),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(
          title: 'Your money, at a glance.',
          actions: [
            _PeriodSelect(
              value: _period,
              onChanged: (v) => setState(() => _period = v),
            ),
            ExportButton(
              title: 'Financial statement',
              rows: [_csvHeader, ..._transactions],
            ),
          ],
        ),
        const SizedBox(height: 24),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 135,
                child: _BalanceCard(
                  amount: _period == 'This month' ? 842000 : 784600,
                  onRequest: _requestPayout,
                ),
              ),
              const SizedBox(width: 16),
              const Expanded(
                flex: 100,
                child: _SummaryCard(
                  icon: LucideIcons.chartColumn,
                  label: 'Gross sales',
                  value: 'MWK 924,000',
                  note: 'Across all locations this period',
                ),
              ),
              const SizedBox(width: 16),
              const Expanded(
                flex: 100,
                child: _SummaryCard(
                  icon: LucideIcons.creditCard,
                  label: 'Platform commission',
                  value: 'MWK 82,000',
                  note: 'Clearly itemised in your statement',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Settlement history',
                              style: sans(18, weight: FontWeight.w500)),
                          const SizedBox(height: 6),
                          Text('$_period · Sample financial activity',
                              style:
                                  sans(12, color: SwivtColors.text3)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: SwivtColors.raised,
                        borderRadius:
                            BorderRadius.circular(SwivtRadius.control),
                      ),
                      child: Text('${_transactions.length} records',
                          style: sans(12, color: SwivtColors.text2)),
                    ),
                  ],
                ),
              ),
              OpsTableRow(
                header: true,
                cells: const ['Reference', 'Description', 'Date', 'Amount', 'Status'],
              ),
              for (final row in _transactions)
                OpsTableRow(
                  cells: [row[0], row[1], row[2], 'MWK ${row[3]}', row[4]],
                  good: row[4] == 'Paid',
                  onTap: () => _openStatement(row),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PeriodSelect extends StatelessWidget {
  const _PeriodSelect({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(SwivtRadius.control),
        border: Border.all(color: SwivtColors.lineStrong),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          style: sans(13, weight: FontWeight.w500),
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(SwivtRadius.control),
          focusColor: Colors.transparent,
          icon: const Padding(
            padding: EdgeInsets.only(left: 6),
            child: Icon(LucideIcons.chevronDown, size: 14),
          ),
          items: [
            for (final p in ['This month', 'Last month'])
              DropdownMenuItem(value: p, child: Text(p, style: sans(13))),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.amount, required this.onRequest});
  final int amount;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: SwivtColors.ink,
        borderRadius: BorderRadius.circular(SwivtRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: Icon(LucideIcons.walletCards,
                size: 24, color: Color(0xFFD6D2CB)),
          ),
          const SizedBox(height: 22),
          Text('Available for payout',
              style: sans(12, color: const Color(0xFFAAA398))),
          const SizedBox(height: 12),
          Text(money(amount),
              style: sans((width * 0.02).clamp(22.0, 32.0), weight: FontWeight.w500,
                  color: Colors.white, tabular: true)),
          const SizedBox(height: 12),
          Text('Bank settlement · National Bank ••2841',
              style: sans(12, color: const Color(0xFFAAA398), height: 1.8)),
          const SizedBox(height: 24),
          Tap(
            onTap: onRequest,
            padding: const EdgeInsets.only(top: 12),
            border: const Border(top: BorderSide(color: Color(0x26FFFFFF))),
            child: Row(
              children: [
                Expanded(
                  child: Text('Request demo payout',
                      style: sans(12,
                          weight: FontWeight.w500,
                          color: const Color(0xFFD6D2CB))),
                ),
                const Icon(LucideIcons.arrowRight,
                    size: 16, color: Color(0xFFD6D2CB)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
  });

  final IconData icon;
  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Panel(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: const BoxDecoration(
                color: SwivtColors.raised, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: SwivtColors.text2),
          ),
          const SizedBox(height: 24),
          Text(label,
              style: sans(12, color: SwivtColors.text3)),
          const SizedBox(height: 12),
          Text(value,
              style: sans((width * 0.02).clamp(22.0, 32.0),
                  weight: FontWeight.w500, tabular: true)),
          const SizedBox(height: 12),
          Text(note,
              style:
                  sans(12, color: SwivtColors.text3, height: 1.8)),
        ],
      ),
    );
  }
}

/// Row of the 5-column operations table (`.ops-table-head` / `.ops-table-row`).
class OpsTableRow extends StatelessWidget {
  const OpsTableRow({
    super.key,
    required this.cells,
    this.header = false,
    this.good = false,
    this.onTap,
  });

  final List<String> cells;
  final bool header;
  final bool good;
  final VoidCallback? onTap;

  static const _flex = [100, 135, 100, 100, 70];

  @override
  Widget build(BuildContext context) {
    Widget cell(int i) {
      final text = cells[i];
      if (header) {
        return Text(text,
            style: sans(12,
                weight: FontWeight.w500,
                color: SwivtColors.text3));
      }
      if (i == 4) {
        return Align(
            alignment: Alignment.centerLeft,
            child: StatusLabel(text, good: good));
      }
      final strong = i == 0 || i == 3;
      return Text(text,
          style: sans(12,
              weight: strong ? FontWeight.w500 : FontWeight.w400,
              color: strong ? SwivtColors.ink : SwivtColors.text2));
    }

    return Tap(
      onTap: onTap,
      color: header ? const Color(0xFFFBFAF8) : Colors.white,
      hoverColor: header ? null : SwivtColors.surface,
      border: header
          ? null
          : const Border(top: BorderSide(color: SwivtColors.line)),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            Expanded(flex: _flex[i], child: cell(i)),
          ],
        ],
      ),
    );
  }
}

class _Statement extends StatelessWidget {
  const _Statement({required this.row});
  final List<String> row;

  @override
  Widget build(BuildContext context) {
    final details = [
      ('Account', 'Basil & Bloom'),
      ('Reference', row[0]),
      ('Status', row[4]),
      ('Total', 'MWK ${row[3]}'),
    ];
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 24),
            decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: SwivtColors.line))),
            child: Row(
              children: [
                const Icon(LucideIcons.fileText,
                    size: 29, color: SwivtColors.accent),
                const Spacer(),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SWIVT',
                        style: sans(20,
                            weight: FontWeight.w500,
                            color: SwivtColors.ink)),
                    const SizedBox(height: 4),
                    Text('Demo statement',
                        style: sans(12,
                            weight: FontWeight.w500,
                            color: SwivtColors.text3)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(row[1], style: sans(22, weight: FontWeight.w500)),
          const SizedBox(height: 12),
          Text('Issued ${row[2]}',
              style: sans(12, color: SwivtColors.text3, height: 1.7)),
          const SizedBox(height: 24),
          for (final (k, v) in details)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: SwivtColors.line))),
              child: Row(
                children: [
                  Text(k,
                      style: sans(12,
                          color: SwivtColors.text3, height: 1.5)),
                  const Spacer(),
                  Text(v, style: sans(12, weight: FontWeight.w500)),
                ],
              ),
            ),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: ExportButton(title: row[0], rows: [
              ['Reference', 'Description', 'Date', 'Amount', 'Status'],
              row,
            ]),
          ),
          const DemoCaption(
              'Illustrative financial document. Not a tax invoice'),
        ],
      ),
    );
  }
}

class _PayoutForm extends StatefulWidget {
  const _PayoutForm();

  @override
  State<_PayoutForm> createState() => _PayoutFormState();
}

class _PayoutFormState extends State<_PayoutForm> {
  final _key = GlobalKey<FormState>();
  bool _requested = false;

  String? _amount(String? v) {
    final n = int.tryParse(v ?? '');
    if (n == null || n < 1000 || n > 842000) {
      return 'Enter an amount between 1,000 and 842,000';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ProductForm(
      formKey: _key,
      children: [
        const FormIntro(
            'Preview a payout to your nominated settlement account. No transfer will be made'),
        const SwivtInput(
            label: 'Account name', initialValue: 'Basil & Bloom Limited'),
        const SwivtInput(
            label: 'Settlement account',
            initialValue: 'National Bank · ending 2841'),
        SwivtInput(
            label: 'Amount (MWK)',
            initialValue: '842000',
            numeric: true,
            validator: _amount),
        FormSubmit(
          label: 'Prepare payout request',
          onPressed: () {
            if (_key.currentState!.validate()) {
              setState(() => _requested = true);
            }
          },
        ),
        if (_requested)
          const InlineSuccess(
              'Demo payout request prepared. No funds have moved',
              showIcon: false),
      ],
    );
  }
}
