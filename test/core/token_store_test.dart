import 'dart:convert';
import 'dart:io';

import 'package:duma_desktop/core/auth/device_name.dart';
import 'package:duma_desktop/core/auth/token_store.dart';
import 'package:duma_desktop/data/models/auth_token.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late FileRevokedTokenMarker marker;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('duma_token_store_test');
    marker = FileRevokedTokenMarker(directory: () async => dir);
  });
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  final tokenA = AuthToken(
      accessToken: '12|swivt_secret_a', expiresAt: DateTime.utc(2027, 1, 17, 9));

  group('SecureTokenStore with flutter_secure_storage', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    SecureTokenStore store() => SecureTokenStore(
        secrets: const FlutterSecretStore(), marker: marker);

    test('starts empty', () async {
      expect(await store().read(), isNull);
    });

    test('writes to secure storage and reads back after a restart', () async {
      await store().write(tokenA);

      // A new instance has no memory cache: this reads the stored value.
      final restored = await store().read();
      expect(restored!.accessToken, '12|swivt_secret_a');
      expect(restored.tokenType, 'Bearer');
      expect(restored.expiresAt, DateTime.utc(2027, 1, 17, 9));

      final raw =
          await const FlutterSecureStorage().read(key: SecureTokenStore.key);
      expect(jsonDecode(raw!), containsPair('access_token', '12|swivt_secret_a'));
    });

    test('clear removes the stored token', () async {
      final s = store();
      await s.write(tokenA);
      await s.clear();
      expect(await s.read(), isNull);
      expect(await store().read(), isNull);
      expect(await const FlutterSecureStorage().read(key: SecureTokenStore.key),
          isNull);
    });

    test('discards an unreadable stored value', () async {
      FlutterSecureStorage.setMockInitialValues(
          {SecureTokenStore.key: 'not json'});
      expect(await store().read(), isNull);
      expect(await const FlutterSecureStorage().read(key: SecureTokenStore.key),
          isNull);
    });
  });

  group('SecureTokenStore storage failures (M3)', () {
    late FakeSecretStore secrets;
    SecureTokenStore store() => SecureTokenStore(secrets: secrets, marker: marker);

    setUp(() => secrets = FakeSecretStore());

    test('a failed write throws and leaves the previous value', () async {
      final s = store();
      await s.write(tokenA);
      secrets.failWrite = true;

      await expectLater(
          s.write(const AuthToken(accessToken: '13|swivt_b')),
          throwsA(isA<PlatformException>()));

      expect((await s.read())!.accessToken, tokenA.accessToken);
      expect((await store().read())!.accessToken, tokenA.accessToken);
    });

    test('a failed delete is blocked from restoring at the next launch',
        () async {
      final s = store();
      await s.write(tokenA);
      secrets.failDelete = true;

      await expectLater(
        s.clear(),
        throwsA(isA<TokenStorageException>()
            .having((e) => e.restorePrevented, 'restorePrevented', isTrue)),
      );
      // This process forgets it at once.
      expect(await s.read(), isNull);
      // It is still in secure storage…
      expect(secrets.values, contains(SecureTokenStore.key));

      // …but the next launch does not restore it, and retries the delete.
      secrets.failDelete = false;
      expect(await store().read(), isNull);
      expect(secrets.values, isNot(contains(SecureTokenStore.key)));
    });

    test('a blocked token stays blocked while it cannot be deleted', () async {
      final s = store();
      await s.write(tokenA);
      secrets.failDelete = true;
      await expectLater(s.clear(), throwsA(isA<TokenStorageException>()));

      expect(await store().read(), isNull);
      expect(await store().read(), isNull);
    });

    test('clear works before anything was read in this process', () async {
      await store().write(tokenA);
      secrets.failDelete = true;
      final fresh = store();

      await expectLater(fresh.clear(), throwsA(isA<TokenStorageException>()));
      secrets.failDelete = false;
      expect(await store().read(), isNull);
    });

    test('reports when the marker cannot be written either', () async {
      final s = SecureTokenStore(secrets: secrets, marker: _FailingMarker());
      await s.write(tokenA);
      secrets.failDelete = true;

      await expectLater(
        s.clear(),
        throwsA(isA<TokenStorageException>()
            .having((e) => e.restorePrevented, 'restorePrevented', isFalse)),
      );
      expect(await s.read(), isNull, reason: 'never reused in this process');
    });

    test('a failed delete with nothing saved is not an error', () async {
      final s = store();
      expect(await s.read(), isNull);
      secrets.failDelete = true;
      await s.clear();
    });

    test('a new sign-in after a blocked one is restored normally', () async {
      final s = store();
      await s.write(tokenA);
      secrets.failDelete = true;
      await expectLater(s.clear(), throwsA(isA<TokenStorageException>()));
      secrets.failDelete = false;

      await s.write(const AuthToken(accessToken: '14|swivt_c'));
      expect((await store().read())!.accessToken, '14|swivt_c');
    });

    test('a read failure surfaces to the caller', () async {
      secrets.failRead = true;
      await expectLater(store().read(), throwsA(isA<PlatformException>()));
    });
  });

  group('FileRevokedTokenMarker', () {
    test('stores fingerprints, never tokens', () async {
      await marker.add(tokenFingerprint(tokenA));
      final file = File('${dir.path}/${FileRevokedTokenMarker.fileName}');
      final text = await file.readAsString();
      expect(text, isNot(contains('swivt_secret_a')));
      expect(await marker.contains(tokenFingerprint(tokenA)), isTrue);
      expect(await File('${file.path}.tmp').exists(), isFalse,
          reason: 'written via a temporary file and renamed');
    });

    test('keeps at most ${FileRevokedTokenMarker.maxEntries} entries',
        () async {
      for (var i = 0; i < FileRevokedTokenMarker.maxEntries + 5; i++) {
        await marker.add('fp$i');
      }
      expect(await marker.contains('fp0'), isFalse);
      expect(await marker.contains('fp${FileRevokedTokenMarker.maxEntries + 4}'),
          isTrue);
    });

    test('an absent record means nothing is blocked', () async {
      expect(await marker.contains('fp'), isFalse);
      await marker.setAsideIfUnreadable();
      expect(await File('${dir.path}/${FileRevokedTokenMarker.setAsideFileName}')
          .exists(), isFalse);
    });

    test('a readable record is never set aside', () async {
      await marker.add('fp');
      await marker.setAsideIfUnreadable();
      expect(await marker.contains('fp'), isTrue);
    });
  });

  group('Defect 2: the marker fails closed', () {
    late FakeSecretStore secrets;
    late File markerFile;
    SecureTokenStore store([RevokedTokenMarker? m]) =>
        SecureTokenStore(secrets: secrets, marker: m ?? marker);

    setUp(() {
      secrets = FakeSecretStore();
      markerFile = File('${dir.path}/${FileRevokedTokenMarker.fileName}');
    });

    /// Signs in with [tokenA], then signs out with a delete that fails, so
    /// tokenA is left on disk with a marker entry blocking it.
    Future<void> failedSignOut() async {
      final s = store();
      await s.write(tokenA);
      secrets.failDelete = true;
      await expectLater(
        s.clear(),
        throwsA(isA<TokenStorageException>()
            .having((e) => e.restorePrevented, 'restorePrevented', isTrue)),
      );
      expect(secrets.values, contains(SecureTokenStore.key));
      expect(await markerFile.exists(), isTrue);
    }

    Matcher blocked() => throwsA(isA<SessionRestoreBlockedException>()
        .having((e) => e.token.accessToken, 'token', tokenA.accessToken));

    test('1. failed deletion, then a corrupted marker: not restored',
        () async {
      await failedSignOut();
      await markerFile.writeAsString('{corrupt');

      final next = store();
      await expectLater(next.read(), blocked());
      expect(await next.read(), isNull, reason: 'never used afterwards');
    });

    test('2. a marker read failure blocks the saved token', () async {
      await store().write(tokenA);
      final s = store(_UnreadableMarker(FileSystemException('locked')));
      await expectLater(s.read(), blocked());
      expect(await s.read(), isNull);
    });

    for (final (name, content) in [
      ('malformed JSON', '{corrupt'),
      ('an empty file', ''),
      ('a JSON object', '{"fp": true}'),
      ('a list with non-strings', '["a", 1]'),
      ('JSON null', 'null'),
    ]) {
      test('3. a marker with $name blocks the saved token', () async {
        await store().write(tokenA);
        await markerFile.writeAsString(content);
        await expectLater(store().read(), blocked());
      });
    }

    test('3. a marker that is not UTF-8 blocks the saved token', () async {
      await store().write(tokenA);
      await markerFile.writeAsBytes([0xff, 0xfe, 0x00, 0xc3]);
      await expectLater(store().read(), blocked());
    });

    test('4. a marker write after a read failure keeps the old record',
        () async {
      await markerFile.writeAsString('{corrupt');
      final before = await markerFile.readAsBytes();

      await expectLater(
        marker.add('new-fp'),
        throwsA(isA<RevokedMarkerUnreadable>()
            .having((e) => e.corrupt, 'corrupt', isTrue)),
      );
      expect(await markerFile.readAsBytes(), before,
          reason: 'never overwritten or emptied');
    });

    test('4. a failed delete with a damaged record still blocks the token',
        () async {
      await markerFile.writeAsString('{corrupt');
      final before = await markerFile.readAsBytes();
      final s = store();
      await s.write(tokenA);
      // A sign-in sets aside a damaged record (the new token is fresh)…
      expect(await markerFile.exists(), isFalse);
      // …so damage it again after sign-in, then fail the sign-out.
      await markerFile.writeAsBytes(before);
      secrets.failDelete = true;

      await expectLater(
        s.clear(),
        throwsA(isA<TokenStorageException>()
            .having((e) => e.restorePrevented, 'restorePrevented', isTrue)),
      );
      expect(await markerFile.readAsBytes(), before);
      await expectLater(store().read(), blocked());
    });

    test('4. a temporary read failure during sign-out is not reported as '
        'blocked', () async {
      final s = store(_UnreadableMarker(FileSystemException('locked')));
      await s.write(tokenA);
      secrets.failDelete = true;
      await expectLater(
        s.clear(),
        throwsA(isA<TokenStorageException>()
            .having((e) => e.restorePrevented, 'restorePrevented', isFalse)),
      );
    });

    test('recovery: the blocked token is deleted and the damaged record set '
        'aside, then a fresh sign-in is restored normally', () async {
      await failedSignOut();
      await markerFile.writeAsString('{corrupt');
      secrets.failDelete = false;

      await expectLater(store().read(), blocked());
      expect(secrets.values, isNot(contains(SecureTokenStore.key)));
      expect(await markerFile.exists(), isFalse);
      expect(
          await File('${dir.path}/${FileRevokedTokenMarker.setAsideFileName}')
              .readAsString(),
          '{corrupt',
          reason: 'kept for diagnosis, not deleted');

      await store().write(const AuthToken(accessToken: '15|swivt_fresh'));
      expect((await store().read())!.accessToken, '15|swivt_fresh');
    });

    test('recovery: while the blocked token cannot be deleted, the damaged '
        'record stays and keeps blocking', () async {
      await failedSignOut();
      await markerFile.writeAsString('{corrupt');

      await expectLater(store().read(), blocked());
      await expectLater(store().read(), blocked());
      expect(await markerFile.readAsString(), '{corrupt');
    });

    test('no marker file: a valid session is restored, not deleted',
        () async {
      await store().write(tokenA);
      expect(await markerFile.exists(), isFalse);
      expect((await store().read())!.accessToken, tokenA.accessToken);
      expect(secrets.values, contains(SecureTokenStore.key));
    });

    test('an intact marker that does not list the token restores it',
        () async {
      await marker.add('someone-else');
      await store().write(tokenA);
      expect((await store().read())!.accessToken, tokenA.accessToken);
    });

    test('an interrupted marker write leaves the previous record working',
        () async {
      await failedSignOut();
      // A crash after writing the temporary file but before the rename.
      await File('${markerFile.path}.tmp').writeAsString('["half');
      expect(await store().read(), isNull, reason: 'still blocked');
    });

    test('the blocked exception never reveals the token', () {
      expect(const SessionRestoreBlockedException(AuthToken(accessToken: 'x|swivt_s'))
          .toString(), isNot(contains('swivt')));
    });
  });

  group('AuthToken', () {
    test('parses the login response token', () {
      final token = AuthToken.fromJson({
        'access_token': '12|swivt_abc',
        'token_type': 'Bearer',
        'expires_at': '2027-01-17T09:00:00Z',
      });
      expect(token.accessToken, '12|swivt_abc');
      expect(token.expiresAt, DateTime.utc(2027, 1, 17, 9));
    });

    test('rejects a missing access token', () {
      expect(() => AuthToken.fromJson({'token_type': 'Bearer'}),
          throwsFormatException);
    });

    test('expiry', () {
      final token = AuthToken(
          accessToken: 'x', expiresAt: DateTime.utc(2027, 1, 1));
      expect(token.isExpiredAt(DateTime.utc(2026, 12, 31)), isFalse);
      expect(token.isExpiredAt(DateTime.utc(2027, 1, 1)), isTrue);
      expect(const AuthToken(accessToken: 'x').isExpiredAt(DateTime.utc(2100)),
          isFalse);
    });

    test('toString never reveals the secret', () {
      expect(const AuthToken(accessToken: '12|swivt_secret').toString(),
          isNot(contains('swivt_secret')));
      expect(
          const TokenStorageException(restorePrevented: true).toString(),
          isNot(contains('swivt')));
    });
  });

  group('desktopDeviceName', () {
    test('is stable for the computer', () {
      expect(desktopDeviceName(hostname: 'FRONT-DESK'),
          'Duma Desktop (Windows) - FRONT-DESK');
      expect(desktopDeviceName(hostname: 'FRONT-DESK'),
          desktopDeviceName(hostname: 'FRONT-DESK'));
    });

    test('falls back without a hostname and fits the API limit', () {
      expect(desktopDeviceName(hostname: ' '), 'Duma Desktop (Windows)');
      expect(desktopDeviceName(hostname: 'x' * 400).length, 255);
    });
  });
}

class _FailingMarker implements RevokedTokenMarker {
  @override
  Future<void> add(String fingerprint) async => throw storageFailure();

  @override
  Future<bool> contains(String fingerprint) async => false;

  @override
  Future<void> setAsideIfUnreadable() async {}
}

/// A marker whose record exists but cannot be read.
class _UnreadableMarker implements RevokedTokenMarker {
  _UnreadableMarker(this.cause);
  final Object cause;

  @override
  Future<bool> contains(String fingerprint) async =>
      throw RevokedMarkerUnreadable(cause);

  @override
  Future<void> add(String fingerprint) async =>
      throw RevokedMarkerUnreadable(cause);

  @override
  Future<void> setAsideIfUnreadable() async => throw cause;
}
