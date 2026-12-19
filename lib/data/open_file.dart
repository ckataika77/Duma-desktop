import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// Asks for a file with the Windows file dialog, and gives its path, or null if
/// it was closed. The usual plugins for this need Windows' Developer Mode to
/// build.
Future<String?> openFilePath(List<String> extensions) {
  final owner = DynamicLibrary.open('user32.dll')
      .lookupFunction<IntPtr Function(), int Function()>('GetActiveWindow')();
  // The dialog blocks its thread until it is closed.
  return Isolate.run(() => _show(extensions, owner));
}

/// Saves [bytes] as a temporary file and opens it in the program Windows uses
/// for it. Only the kinds of document the API accepts are ever opened, since
/// they come from other people.
Future<void> openDocumentFile(String name, List<int> bytes) async {
  final kind = name.split('.').last.toLowerCase();
  if (!const {'pdf', 'jpg', 'jpeg', 'png', 'webp'}.contains(kind)) {
    throw FileSystemException('Not a document: $kind');
  }
  final folder = await Directory.systemTemp.createTemp('dumabuy-');
  final file = File('${folder.path}\\document.$kind');
  await file.writeAsBytes(bytes);
  await Process.start('explorer.exe', [file.path]);
}

/// OPENFILENAMEW.
final class _OpenFileName extends Struct {
  @Uint32()
  external int structSize;
  @IntPtr()
  external int owner;
  @IntPtr()
  external int instance;
  external Pointer<Utf16> filter;
  external Pointer<Utf16> customFilter;
  @Uint32()
  external int maxCustomFilter;
  @Uint32()
  external int filterIndex;
  external Pointer<Utf16> file;
  @Uint32()
  external int maxFile;
  external Pointer<Utf16> fileTitle;
  @Uint32()
  external int maxFileTitle;
  external Pointer<Utf16> initialDir;
  external Pointer<Utf16> title;
  @Uint32()
  external int flags;
  @Uint16()
  external int fileOffset;
  @Uint16()
  external int fileExtension;
  external Pointer<Utf16> defaultExtension;
  @IntPtr()
  external int customData;
  external Pointer<Void> hook;
  external Pointer<Utf16> templateName;
  external Pointer<Void> reserved;
  @Uint32()
  external int reserved2;
  @Uint32()
  external int flagsEx;
}

String? _show(List<String> extensions, int owner) {
  final dialogs = DynamicLibrary.open('comdlg32.dll');
  final open = dialogs.lookupFunction<Int32 Function(Pointer<_OpenFileName>),
      int Function(Pointer<_OpenFileName>)>('GetOpenFileNameW');
  final lastError = dialogs.lookupFunction<Uint32 Function(), int Function()>(
      'CommDlgExtendedError');
  const explorer = 0x80000, fileMustExist = 0x1000, pathMustExist = 0x800;
  const hideReadOnly = 0x4, keepCurrentFolder = 0x8;
  const maxPath = 32768;
  return using((arena) {
    final path = arena<Uint16>(maxPath);
    path.asTypedList(maxPath).fillRange(0, maxPath, 0);
    final patterns = extensions.map((e) => '*.$e').join(';');
    final request = arena<_OpenFileName>();
    request.ref
      ..structSize = sizeOf<_OpenFileName>()
      ..owner = owner
      // Pairs of a label and its patterns, ended by an empty one.
      ..filter = 'Files ($patterns)\x00$patterns\x00'
          .toNativeUtf16(allocator: arena)
      ..file = path.cast()
      ..maxFile = maxPath
      ..title = 'Choose a file'.toNativeUtf16(allocator: arena)
      ..flags = explorer |
          fileMustExist |
          pathMustExist |
          hideReadOnly |
          keepCurrentFolder;
    if (open(request) != 0) return path.cast<Utf16>().toDartString();
    final error = lastError();
    if (error != 0) throw FileSystemException('The file dialog failed: $error');
    return null;
  });
}
