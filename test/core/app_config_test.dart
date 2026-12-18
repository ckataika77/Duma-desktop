import 'package:duma_desktop/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig.parse', () {
    test('accepts the production configuration', () {
      final config = AppConfig.parse(
        environment: 'production',
        apiBaseUrl: 'https://duma-api-production-hxg1l5.laravel.cloud/api/v1',
      );
      expect(config.environment, AppEnvironment.production);
      expect(config.isProduction, isTrue);
      expect(config.apiBaseUrl,
          'https://duma-api-production-hxg1l5.laravel.cloud/api/v1');
      expect(config.dioBaseUrl,
          'https://duma-api-production-hxg1l5.laravel.cloud/api/v1/');
      expect(config.apiHost, 'duma-api-production-hxg1l5.laravel.cloud');
    });

    test('accepts a local http URL and trims trailing slashes', () {
      final config = AppConfig.parse(
          environment: 'local', apiBaseUrl: ' http://127.0.0.1:8000/api/v1// ');
      expect(config.environment, AppEnvironment.local);
      expect(config.apiBaseUrl, 'http://127.0.0.1:8000/api/v1');
    });

    test('has explicit timeouts', () {
      final config =
          AppConfig.parse(environment: 'local', apiBaseUrl: 'http://x.test');
      expect(config.connectTimeout, const Duration(seconds: 15));
      expect(config.receiveTimeout, const Duration(seconds: 30));
    });

    for (final (name, env, url) in [
      ('missing APP_ENV', '', 'https://x.test/api/v1'),
      ('unknown APP_ENV', 'staging', 'https://x.test/api/v1'),
      ('missing API_BASE_URL', 'production', ''),
      ('relative URL', 'local', '/api/v1'),
      ('non-http scheme', 'local', 'ftp://x.test/api/v1'),
      ('plain http in production', 'production', 'http://x.test/api/v1'),
      ('query string', 'local', 'http://x.test/api/v1?debug=1'),
    ]) {
      test('rejects $name', () {
        expect(() => AppConfig.parse(environment: env, apiBaseUrl: url),
            throwsA(isA<ConfigurationException>()));
      });
    }

    test('fromEnvironment fails clearly when no defines were given', () {
      // `flutter test` runs without --dart-define-from-file.
      expect(
        () => AppConfig.fromEnvironment(),
        throwsA(isA<ConfigurationException>().having(
            (e) => e.message, 'message', contains('--dart-define-from-file'))),
      );
    });
  });
}
