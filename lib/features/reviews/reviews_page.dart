import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/shared/widgets/async_view.dart';

/// Customer reviews. Not provided by the Duma API yet.
class ReviewsPage extends StatelessWidget {
  const ReviewsPage({super.key});

  @override
  Widget build(BuildContext context) => const NotAvailableYet(
        icon: LucideIcons.star,
        title: 'Reviews are coming soon',
        message: 'Customers can leave reviews once ordering is live. Their ratings and comments will appear here.',
      );
}
