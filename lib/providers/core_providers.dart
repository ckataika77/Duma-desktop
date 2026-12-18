import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/auth/device_name.dart';
import '../core/auth/token_store.dart';
import '../core/config/app_config.dart';
import '../core/network/api_client.dart';
import '../data/repositories/auth_repository.dart';
import 'session_provider.dart';

/// The validated configuration. Overridden in `main()` with the value read
/// from the Dart defines; tests override it directly.
final appConfigProvider = Provider<AppConfig>(
  (ref) => throw StateError('appConfigProvider must be overridden in main().'),
);

/// Current time; overridden in tests to check token expiry.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// `device_name` for sign-in.
final deviceNameProvider = Provider<String>((ref) => desktopDeviceName());

/// The saved bearer token: a DPAPI-encrypted file for the current Windows
/// user (see [FlutterSecretStore]), plus a fingerprint-only "do not restore"
/// marker for tokens that were signed out but could not be deleted.
final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

/// Lets tests replace the network with mocked responses. Null uses Dio's
/// real adapter.
final httpClientAdapterProvider = Provider<HttpClientAdapter?>((ref) => null);

final apiClientProvider = Provider<ApiClient>((ref) {
  final tokens = ref.watch(tokenStoreProvider);
  return ApiClient(
    config: ref.watch(appConfigProvider),
    adapter: ref.watch(httpClientAdapterProvider),
    readToken: () async => (await tokens.read())?.accessToken,
    // Read lazily when a request fails, not while building: the session
    // controller itself depends on this client.
    onSessionInvalid: (code, rejectedToken) => ref
        .read(sessionProvider.notifier)
        .sessionInvalidated(code, rejectedToken),
  );
});

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider)),
);
