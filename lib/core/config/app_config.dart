/// Where the app is running and which Duma API it talks to.
///
/// Values come from Dart defines, normally supplied with
/// `--dart-define-from-file=env/prod.json` (or `env/local.json`). Nothing in
/// here is a secret: the API base URL is public, and credentials are entered
/// by the user at sign-in.
library;

enum AppEnvironment {
  local,
  production;

  static AppEnvironment? tryParse(String value) => switch (value.trim()) {
        'local' => AppEnvironment.local,
        'production' => AppEnvironment.production,
        _ => null,
      };
}

/// Thrown when the Dart defines are missing or invalid.
class ConfigurationException implements Exception {
  const ConfigurationException(this.message);
  final String message;

  @override
  String toString() => 'ConfigurationException: $message';
}

class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    this.connectTimeout = const Duration(seconds: 15),
    this.receiveTimeout = const Duration(seconds: 30),
    this.sendTimeout = const Duration(seconds: 30),
  });

  /// Raw values compiled in by `--dart-define(-from-file)`.
  static const _envDefine = String.fromEnvironment('APP_ENV');
  static const _apiBaseUrlDefine = String.fromEnvironment('API_BASE_URL');

  /// Reads the compiled-in Dart defines.
  ///
  /// Throws [ConfigurationException] when they are missing or invalid, for
  /// example when the app is started without `--dart-define-from-file`.
  factory AppConfig.fromEnvironment() =>
      AppConfig.parse(environment: _envDefine, apiBaseUrl: _apiBaseUrlDefine);

  /// Validates raw values. Kept separate from [AppConfig.fromEnvironment] so
  /// that it can be tested.
  factory AppConfig.parse({
    required String environment,
    required String apiBaseUrl,
  }) {
    final env = AppEnvironment.tryParse(environment);
    if (env == null) {
      throw ConfigurationException(
        environment.trim().isEmpty
            ? 'APP_ENV is not set. Start the app with '
                '--dart-define-from-file=env/prod.json or env/local.json.'
            : 'APP_ENV must be "local" or "production", not "$environment".',
      );
    }

    final raw = apiBaseUrl.trim();
    if (raw.isEmpty) {
      throw const ConfigurationException(
        'API_BASE_URL is not set. Start the app with '
        '--dart-define-from-file=env/prod.json or env/local.json.',
      );
    }
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        !uri.hasAuthority ||
        !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw ConfigurationException(
          'API_BASE_URL must be an absolute http(s) URL, not "$raw".');
    }
    if (env == AppEnvironment.production && uri.scheme != 'https') {
      throw const ConfigurationException(
          'The production API_BASE_URL must use https.');
    }
    if (uri.hasQuery || uri.hasFragment) {
      throw const ConfigurationException(
          'API_BASE_URL must not contain a query or fragment.');
    }

    final withoutTrailingSlash = raw.replaceFirst(RegExp(r'/+$'), '');
    return AppConfig(environment: env, apiBaseUrl: withoutTrailingSlash);
  }

  final AppEnvironment environment;

  /// The API root including the version prefix, without a trailing slash,
  /// e.g. `https://example.test/api/v1`.
  final String apiBaseUrl;

  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sendTimeout;

  bool get isProduction => environment == AppEnvironment.production;

  /// [apiBaseUrl] with a trailing slash, for Dio: Dio appends request paths
  /// to the base URL as plain text, so request paths are relative
  /// (`auth/login`, not `/auth/login`).
  String get dioBaseUrl => '$apiBaseUrl/';

  /// The API host, shown on the sign-in screen so staff can tell local and
  /// production apart.
  String get apiHost => Uri.parse(apiBaseUrl).host;
}
