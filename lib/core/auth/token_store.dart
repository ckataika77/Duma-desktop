import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/models/auth_token.dart';

/// Keeps the bearer token between launches.
abstract interface class TokenStore {
  /// The saved token, or null. May throw if the storage cannot be read.
  ///
  /// Throws [SessionRestoreBlockedException] (once) when a token is saved
  /// but cannot be confirmed as one that was never signed out; that token is
  /// then not used, and later reads return null.
  Future<AuthToken?> read();

  /// Saves [token]. Throws (e.g. `PlatformException`, `WindowsException`) if
  /// it cannot be saved; the previous value is then left as it was.
  Future<void> write(AuthToken token);

  /// Forgets the saved token. After this returns or throws, [read] in this
  /// process returns null. Throws [TokenStorageException] if the saved copy
  /// could not be deleted; [TokenStorageException.restorePrevented] says
  /// whether it was at least blocked from being restored at the next launch.
  Future<void> clear();
}

/// The saved sign-in could not be removed from this computer.
class TokenStorageException implements Exception {
  const TokenStorageException({required this.restorePrevented, this.cause});

  /// True when the leftover copy can never be restored (a "do not restore"
  /// record covers it); false when even that could not be ensured.
  final bool restorePrevented;

  /// The underlying storage error. Never contains the token.
  final Object? cause;

  @override
  String toString() =>
      'TokenStorageException(restorePrevented: $restorePrevented, cause: ${cause.runtimeType})';
}

/// A saved token was found but not restored, because the record of
/// signed-out tokens could not be read: it might be a token that was signed
/// out. It has been deleted where possible; the user must sign in again.
class SessionRestoreBlockedException implements Exception {
  const SessionRestoreBlockedException(this.token);

  /// The token that was not restored, so that it can be revoked on the
  /// server. Never included in [toString].
  final AuthToken token;

  @override
  String toString() => 'SessionRestoreBlockedException()';
}

/// Minimal key/value secret storage, so that failures can be simulated in
/// tests. [FlutterSecretStore] is the real implementation.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// [SecretStore] backed by flutter_secure_storage.
///
/// On Windows (flutter_secure_storage_windows 4.x) values are kept in one
/// file, `flutter_secure_storage.dat`, in the app's support directory:
/// `%APPDATA%\com.swivt\duma_desktop\` (the roaming AppData folder; the
/// names come from `CompanyName` and `ProductName` in
/// `windows/runner/Runner.rc`). It is NOT stored in the Windows Credential
/// Manager: with the default options used here the plugin's legacy
/// Credential Manager path is switched off.
///
/// The file is encrypted with DPAPI (`CryptProtectData`) in the scope of the
/// current Windows user, with no extra entropy and no prompt. What that
/// does and does not protect against:
///
/// * Decryption uses that Windows user's DPAPI master key, which is
///   protected by the user's logon credentials. Other ordinary users of the
///   computer cannot decrypt the file, and a copy of the file alone, without
///   that user's keys, is unreadable.
/// * It is not bound to this computer. With roaming profiles, or a domain
///   account whose DPAPI keys are backed up by the domain, the file and the
///   keys can follow the user, so the same user can decrypt it on another
///   computer. A domain administrator, or anyone with the user's password
///   and profile, may be able to recover the keys.
/// * It gives no protection inside the user's own session: any program
///   running as the same Windows user can call DPAPI and read the token in
///   clear text, without any prompt.
class FlutterSecretStore implements SecretStore {
  const FlutterSecretStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// The record of signed-out tokens exists but cannot be read.
class RevokedMarkerUnreadable implements Exception {
  const RevokedMarkerUnreadable(this.cause);

  /// The read or parse error.
  final Object cause;

  /// True when the record is damaged and can never be read again; false for
  /// an I/O failure that may be temporary (e.g. the file is locked).
  bool get corrupt => cause is FormatException;

  @override
  String toString() => 'RevokedMarkerUnreadable(${cause.runtimeType})';
}

/// Remembers tokens that were signed out but could not be deleted, so they
/// are never restored. Holds only SHA-256 fingerprints, never tokens.
///
/// Entries only matter for the token currently saved: there is one saved
/// token at a time, and every sign-in issues a new one, so once the saved
/// token is deleted or replaced, older entries can never match again.
abstract interface class RevokedTokenMarker {
  /// Whether [fingerprint] is recorded. Throws [RevokedMarkerUnreadable] when
  /// the record exists but cannot be read; callers must then assume the
  /// saved token may be a signed-out one.
  Future<bool> contains(String fingerprint);

  /// Records [fingerprint]. Throws [RevokedMarkerUnreadable] instead of
  /// overwriting a record it cannot read, so earlier entries are never lost.
  Future<void> add(String fingerprint);

  /// Moves an unreadable record aside (kept for diagnosis, not deleted) so
  /// that new entries can be recorded again. Does nothing when the record is
  /// readable or absent. Only call this when no signed-out token can still be
  /// saved: nothing is saved, or the saved token was issued after every entry.
  Future<void> setAsideIfUnreadable();
}

/// [RevokedTokenMarker] kept in a small JSON file, separate from the secure
/// storage file so that it still works when that file cannot be changed.
/// Written to a temporary file and renamed, so an interrupted write leaves
/// the previous record intact.
class FileRevokedTokenMarker implements RevokedTokenMarker {
  FileRevokedTokenMarker({Future<Directory> Function()? directory})
      : _directory = directory ?? getApplicationSupportDirectory;

  static const fileName = 'revoked_sessions.json';

  /// Where an unreadable record is moved by [setAsideIfUnreadable].
  static const setAsideFileName = '$fileName.unreadable';
  static const maxEntries = 20;

  final Future<Directory> Function() _directory;

  Future<File> _file([String name = fileName]) async =>
      File('${(await _directory()).path}${Platform.pathSeparator}$name');

  /// The recorded fingerprints, or null when there is no record.
  Future<List<String>?> _entries() async {
    final file = await _file();
    if (!await file.exists()) return null;
    final String text;
    try {
      text = await file.readAsString();
    } on FileSystemException catch (e) {
      throw RevokedMarkerUnreadable(e);
    } on FormatException catch (e) {
      throw RevokedMarkerUnreadable(e); // not UTF-8
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is List && decoded.every((e) => e is String)) {
        return decoded.cast<String>().toList();
      }
      throw const FormatException('Not a list of fingerprints');
    } on FormatException catch (e) {
      throw RevokedMarkerUnreadable(e);
    }
  }

  @override
  Future<bool> contains(String fingerprint) async =>
      (await _entries())?.contains(fingerprint) ?? false;

  @override
  Future<void> add(String fingerprint) async {
    var entries = await _entries() ?? <String>[];
    if (entries.contains(fingerprint)) return;
    entries.add(fingerprint);
    if (entries.length > maxEntries) {
      entries = entries.sublist(entries.length - maxEntries);
    }
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(entries), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> setAsideIfUnreadable() async {
    try {
      await _entries();
    } on RevokedMarkerUnreadable {
      await (await _file()).rename((await _file(setAsideFileName)).path);
    }
  }
}

/// One-way fingerprint of a token for [RevokedTokenMarker]. Sanctum tokens
/// are long random strings, so the hash reveals nothing usable.
String tokenFingerprint(AuthToken token) =>
    sha256.convert(utf8.encode(token.accessToken)).toString();

/// The [TokenStore] used by the app: the token in secure storage, cached in
/// memory after the first read so that each request does not decrypt it.
class SecureTokenStore implements TokenStore {
  SecureTokenStore({SecretStore? secrets, RevokedTokenMarker? marker})
      : _secrets = secrets ?? const FlutterSecretStore(),
        _marker = marker ?? FileRevokedTokenMarker();

  static const key = 'duma.session.token';

  final SecretStore _secrets;
  final RevokedTokenMarker _marker;
  AuthToken? _cached;
  bool _loaded = false;

  @override
  Future<AuthToken?> read() async {
    if (_loaded) return _cached;
    try {
      final token = await _readStored();
      _cached = token;
      _loaded = true;
      return token;
    } on SessionRestoreBlockedException {
      // Never used in this process; later reads return null.
      _cached = null;
      _loaded = true;
      rethrow;
    }
  }

  Future<AuthToken?> _readStored() async {
    final raw = await _secrets.read(key);
    if (raw == null) return null;

    AuthToken token;
    try {
      token = AuthToken.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // Unreadable (corrupted or from an incompatible version): discard it
      // so the user is simply asked to sign in.
      await _deleteQuietly();
      return null;
    }

    final bool revoked;
    try {
      revoked = await _marker.contains(tokenFingerprint(token));
    } on Object {
      // Fail closed: without a readable record this may be a token that
      // was signed out, so it is not restored. Once it is deleted, nothing
      // the old record could refer to is left, so the record can be set
      // aside; if deleting fails, the record stays and keeps blocking.
      if (await _deleteQuietly()) await _setMarkerAside();
      throw SessionRestoreBlockedException(token);
    }

    if (revoked) {
      // Signed out earlier but not deleted then: try again, never restore it.
      await _deleteQuietly();
      return null;
    }
    return token;
  }

  /// Whether the saved token is gone.
  Future<bool> _deleteQuietly() async {
    try {
      await _secrets.delete(key);
      return true;
    } on Object {
      // Reported by clear(); a failed clean-up here changes nothing.
      return false;
    }
  }

  Future<void> _setMarkerAside() async {
    try {
      await _marker.setAsideIfUnreadable();
    } on Object {
      // Stays unreadable: restores keep failing closed until it can be moved.
    }
  }

  @override
  Future<void> write(AuthToken token) async {
    await _secrets.write(key, jsonEncode(token.toJson()));
    _cached = token;
    _loaded = true;
    // The saved token is now a fresh one that no old entry can match.
    await _setMarkerAside();
  }

  @override
  Future<void> clear() async {
    // Which token is being forgotten, so it can be blocked if deleting fails.
    AuthToken? previous = _cached;
    var knownEmpty = _loaded && _cached == null;
    if (!_loaded) {
      try {
        previous = await _readStored();
        knownEmpty = previous == null;
      } on SessionRestoreBlockedException catch (e) {
        previous = e.token;
      } on Object {
        previous = null;
      }
    }
    // From here on this process never uses the old token, whatever happens.
    _cached = null;
    _loaded = true;

    try {
      await _secrets.delete(key);
    } on Object catch (deleteError) {
      // Nothing was saved, so nothing can be restored.
      var prevented = knownEmpty;
      if (previous != null) {
        try {
          await _marker.add(tokenFingerprint(previous));
          prevented = true;
        } on RevokedMarkerUnreadable catch (e) {
          // A damaged record is never overwritten, and while it exists every
          // restore fails closed; it is only set aside once this token can
          // no longer be saved. A temporary read failure guarantees nothing.
          prevented = e.corrupt;
        } on Object {
          prevented = false;
        }
      }
      if (knownEmpty) return;
      throw TokenStorageException(
          restorePrevented: prevented, cause: deleteError);
    }
    // Nothing is saved any more.
    await _setMarkerAside();
  }
}
