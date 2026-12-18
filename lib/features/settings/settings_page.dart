import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/providers/session_provider.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'package:duma_desktop/shared/widgets/async_view.dart';
import 'package:duma_desktop/shared/widgets/common.dart';

/// The current restaurant's profile (`GET /restaurants`) and the signed-in
/// account (`GET /me`).
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurant = ref.watch(currentRestaurantProvider);
    final user = ref.watch(currentUserProvider);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 14,
          child: restaurant == null
              ? const NoRestaurantPanel()
              : _Card(
                  title: 'Restaurant details',
                  rows: [
                    ('Name', restaurant.name),
                    ('Status', statusLabel(restaurant.status)),
                    ('Your role',
                        roleLabel(restaurant.membership?.role ?? '')),
                    ('Phone', restaurant.phone),
                    ('Email', restaurant.email),
                    ('Currency', restaurant.currency),
                    ('Cuisines',
                        restaurant.cuisines.isEmpty
                            ? null
                            : restaurant.cuisines.join(', ')),
                    ('Description', restaurant.description),
                  ],
                ),
        ),
        const SizedBox(width: 24),
        Expanded(
          flex: 8,
          child: _Card(
            title: 'Your account',
            rows: [
              ('Name', user?.name),
              ('Email', user?.email),
              ('Phone', user?.phone),
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.rows});
  final String title;
  final List<(String, String?)> rows;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: sans(20, weight: FontWeight.w500)),
            const SizedBox(height: 20),
            for (final (label, value) in rows)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: SwivtColors.line))),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(label,
                          style: sans(13, color: SwivtColors.text3)),
                    ),
                    Expanded(
                      child: Text(
                        (value == null || value.trim().isEmpty)
                            ? 'Not set'
                            : value,
                        style: sans(13,
                            color: (value == null || value.trim().isEmpty)
                                ? SwivtColors.text3
                                : SwivtColors.ink),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}
