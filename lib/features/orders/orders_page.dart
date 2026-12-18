import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/shared/widgets/async_view.dart';

/// Orders. The Duma API takes no orders yet (Phase 5), so nothing is shown.
class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});

  @override
  Widget build(BuildContext context) => const NotAvailableYet(
        icon: LucideIcons.shoppingBag,
        title: 'Orders are coming soon',
        message: 'Customer ordering is not live on Duma yet. When it is, new and past orders for your branches will appear here.',
      );
}
