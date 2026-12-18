import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/shared/widgets/async_view.dart';

/// Sales analytics. Needs orders, which the Duma API does not have yet.
class AnalyticsPage extends StatelessWidget {
  const AnalyticsPage({super.key});

  @override
  Widget build(BuildContext context) => const NotAvailableYet(
        icon: LucideIcons.chartColumn,
        title: 'Analytics are coming soon',
        message: 'Sales, order volume and preparation times are calculated from orders, which are not live on Duma yet.',
      );
}
