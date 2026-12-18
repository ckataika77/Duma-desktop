import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:duma_desktop/core/config/app_config.dart';
import 'package:duma_desktop/providers/core_providers.dart';
import 'package:duma_desktop/features/auth/auth_gate.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/states.dart';

void main() {
  AppConfig config;
  try {
    config = AppConfig.fromEnvironment();
  } on ConfigurationException catch (e) {
    runApp(ConfigurationErrorApp(message: e.message));
    return;
  }

  runApp(
    ProviderScope(
      // Failures are shown with an explicit "Try again"; providers are not
      // retried automatically (a failed sign-in or session check must not be
      // replayed behind the user's back).
      retry: (_, _) => null,
      overrides: [appConfigProvider.overrideWithValue(config)],
      child: const SwivtDesktopApp(),
    ),
  );
}

class SwivtDesktopApp extends StatelessWidget {
  const SwivtDesktopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Duma Restaurant Hub',
      debugShowCheckedModeBanner: false,
      theme: buildSwivtTheme(),
      home: const AuthGate(),
    );
  }
}

/// Shown instead of the app when the Dart defines are missing or invalid.
class ConfigurationErrorApp extends StatelessWidget {
  const ConfigurationErrorApp({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Duma Restaurant Hub',
        debugShowCheckedModeBanner: false,
        theme: buildSwivtTheme(),
        home: Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const BrandMark(),
                    const SizedBox(height: 24),
                    ErrorState(
                      title: 'The app is not configured',
                      message: message,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
