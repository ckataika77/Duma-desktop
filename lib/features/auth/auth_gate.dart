import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:duma_desktop/core/network/api_exception.dart';
import 'package:duma_desktop/providers/session_provider.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/states.dart';
import 'package:duma_desktop/features/hub/restaurant_hub.dart';
import 'login_screen.dart';

/// Shows the Restaurant Hub only to a signed-in user: a spinner while the
/// saved session is checked, the sign-in screen when signed out, and a
/// retry screen when the check itself failed (e.g. no network).
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session.isLoading) return const _SessionLoading();

    return switch (session) {
      AsyncData(value: SignedIn()) => const RestaurantHub(),
      AsyncData(value: SignedOut(:final notice)) => LoginScreen(notice: notice),
      AsyncError(:final error) => _SessionError(
          message: error is ApiException
              ? error.message
              : 'Something went wrong. Please try again.',
          onRetry: () => ref.invalidate(sessionProvider),
          onSignOut: () => ref.read(sessionProvider.notifier).forgetLocally(),
        ),
      _ => const _SessionLoading(),
    };
  }
}

class _SessionLoading extends StatelessWidget {
  const _SessionLoading();

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandMark(),
              SizedBox(height: 28),
              LoadingState(message: 'Checking your session…'),
            ],
          ),
        ),
      );
}

class _SessionError extends StatelessWidget {
  const _SessionError({
    required this.message,
    required this.onRetry,
    required this.onSignOut,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: ErrorState(
                title: "We couldn't check your session",
                message: message,
                onRetry: onRetry,
                secondaryLabel: 'Sign out',
                onSecondary: onSignOut,
              ),
            ),
          ),
        ),
      );
}
