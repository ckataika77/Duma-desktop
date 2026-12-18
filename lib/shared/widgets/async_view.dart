import 'package:flutter/material.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'common.dart';
import 'states.dart';

/// Shows [value]'s data with [data], a spinner while it loads, and a retry
/// panel when it fails.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({
    super.key,
    required this.value,
    required this.data,
    required this.loading,
    required this.onRetry,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) data;

  /// Caption under the spinner, e.g. "Loading branches".
  final String loading;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => value.when(
        skipLoadingOnRefresh: false,
        data: data,
        loading: () => Padding(
          padding: const EdgeInsets.symmetric(vertical: 64),
          child: LoadingState(message: loading),
        ),
        error: (error, _) => ErrorState(
          title: 'Could not load this',
          message: error is ApiException
              ? error.message
              : 'Something went wrong. Try again.',
          onRetry: onRetry,
        ),
      );
}

/// An empty state inside a white panel.
class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 56),
        child: EmptyState(icon: icon, title: title, message: message),
      );
}

/// A section whose data the Duma API does not provide yet. Shown instead of
/// invented figures.
class NotAvailableYet extends StatelessWidget {
  const NotAvailableYet({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 56),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 24, color: SwivtColors.text3),
                const SizedBox(height: 12),
                Text(title,
                    textAlign: TextAlign.center,
                    style: sans(15, weight: FontWeight.w500)),
                const SizedBox(height: 6),
                Text(message,
                    textAlign: TextAlign.center,
                    style: sans(13, color: SwivtColors.text3, height: 1.6)),
                const SizedBox(height: 16),
                const StatusBadge('Not available yet'),
              ],
            ),
          ),
        ),
      );
}

/// The hub when the account belongs to no restaurant.
class NoRestaurantPanel extends StatelessWidget {
  const NoRestaurantPanel({super.key});

  @override
  Widget build(BuildContext context) => const EmptyPanel(
        icon: LucideIcons.store,
        title: 'You are not part of a restaurant yet',
        message:
            'When a Duma administrator adds you as an owner, or you accept a '
            'team invitation, your restaurant appears here.',
      );
}

/// A price in integer minor units, e.g. `MWK 12,500` or `MWK 12,500.50`.
String formatMinor(int minor, String currency) {
  final whole = minor ~/ 100;
  final cents = (minor % 100).abs();
  final amount = groupThousands(whole);
  final base = currency.isEmpty ? amount : '$currency $amount';
  return cents == 0 ? base : '$base.${cents.toString().padLeft(2, '0')}';
}
