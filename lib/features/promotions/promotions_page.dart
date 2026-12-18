import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/shared/widgets/async_view.dart';

/// Promotions. Not provided by the Duma API yet.
class PromotionsPage extends StatelessWidget {
  const PromotionsPage({super.key});

  @override
  Widget build(BuildContext context) => const NotAvailableYet(
        icon: LucideIcons.zap,
        title: 'Promotions are coming soon',
        message: 'Offers and discount codes are not part of Duma yet.',
      );
}
