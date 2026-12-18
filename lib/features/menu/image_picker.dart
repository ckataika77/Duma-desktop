import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// An image file the user chose.
class PickedImage {
  const PickedImage({
    required this.bytes,
    required this.name,
    required this.mimeType,
  });

  final List<int> bytes;
  final String name;
  final String mimeType;
}

/// The backend's limit (`RestaurantImageRequest::MAX_KILOBYTES`).
const maxImageBytes = 5120 * 1024;

const _types = {
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
};

/// MIME type for an accepted file name, or null.
String? imageMimeType(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? null : _types[name.substring(dot + 1).toLowerCase()];
}

/// Opens the system file dialog for a JPEG, PNG or WebP. Null when
/// cancelled.
Future<PickedImage?> pickImageFile() async {
  final file = await openFile(acceptedTypeGroups: [
    XTypeGroup(label: 'Images', extensions: _types.keys.toList()),
  ]);
  if (file == null) return null;
  final mime = imageMimeType(file.name);
  if (mime == null) throw const FormatException('Choose a JPEG, PNG or WebP image.');
  return PickedImage(
      bytes: await file.readAsBytes(), name: file.name, mimeType: mime);
}

/// Replaced in tests, where no file dialog can open.
final imagePickerProvider =
    Provider<Future<PickedImage?> Function()>((ref) => pickImageFile);
