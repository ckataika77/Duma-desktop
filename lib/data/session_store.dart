import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Where the signed-in session is kept between runs.
abstract class SessionStore {
  /// The saved values, or an empty map when there are none.
  Future<Map<String, String>> read();
  Future<void> write(Map<String, String> values);
  Future<void> clear();
}

/// A file encrypted by Windows for the current Windows user (DPAPI), so a copy
/// of it is no use to another user or computer. The usual plugin for this
/// needs Visual Studio's optional ATL component to build.
class WindowsSessionStore implements SessionStore {
  WindowsSessionStore([File? file])
      : _file = file ??
            File('${Platform.environment['APPDATA']}'
                r'\DumaBuy\Restaurant Hub\session.dat');

  final File _file;

  @override
  Future<Map<String, String>> read() async {
    if (!_file.existsSync()) return {};
    final bytes = _dpapi('CryptUnprotectData', await _file.readAsBytes());
    return (jsonDecode(utf8.decode(bytes)) as Map).cast<String, String>();
  }

  @override
  Future<void> write(Map<String, String> values) async {
    await _file.parent.create(recursive: true);
    await _file.writeAsBytes(
        _dpapi('CryptProtectData', utf8.encode(jsonEncode(values))),
        flush: true);
  }

  @override
  Future<void> clear() async {
    if (_file.existsSync()) await _file.delete();
  }
}

final class _Blob extends Struct {
  @Uint32()
  external int size;
  external Pointer<Uint8> data;
}

/// Runs CryptProtectData or CryptUnprotectData, which take the same arguments.
Uint8List _dpapi(String function, List<int> input) {
  final call = DynamicLibrary.open('crypt32.dll').lookupFunction<
      Int32 Function(Pointer<_Blob>, Pointer<Void>, Pointer<Void>,
          Pointer<Void>, Pointer<Void>, Uint32, Pointer<_Blob>),
      int Function(Pointer<_Blob>, Pointer<Void>, Pointer<Void>, Pointer<Void>,
          Pointer<Void>, int, Pointer<_Blob>)>(function);
  final localFree = DynamicLibrary.open('kernel32.dll').lookupFunction<
      Pointer<Void> Function(Pointer<Void>),
      Pointer<Void> Function(Pointer<Void>)>('LocalFree');
  const noPrompts = 1;
  return using((arena) {
    final from = arena<_Blob>();
    final to = arena<_Blob>();
    from.ref
      ..size = input.length
      ..data = arena<Uint8>(input.length);
    from.ref.data.asTypedList(input.length).setAll(0, input);
    final ok =
        call(from, nullptr, nullptr, nullptr, nullptr, noPrompts, to) != 0;
    if (!ok) throw FileSystemException('$function failed');
    try {
      return Uint8List.fromList(to.ref.data.asTypedList(to.ref.size));
    } finally {
      localFree(to.ref.data.cast());
    }
  });
}
