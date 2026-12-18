import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/shared/widgets/async_view.dart';

/// Reports. Needs orders, which the Duma API does not have yet.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context) => const NotAvailableYet(
        icon: LucideIcons.packageCheck,
        title: 'Reports are coming soon',
        message: 'Sales and order reports can be exported once ordering is live on Duma.',
      );
}
