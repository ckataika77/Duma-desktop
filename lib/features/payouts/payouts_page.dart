import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/shared/widgets/async_view.dart';

/// Payouts. Not provided by the Duma API yet.
class PayoutsPage extends StatelessWidget {
  const PayoutsPage({super.key});

  @override
  Widget build(BuildContext context) => const NotAvailableYet(
        icon: LucideIcons.walletCards,
        title: 'Payouts are coming soon',
        message: 'Payments and payouts start once customers can order. Your payout history and bank details will appear here.',
      );
}
