import 'dart:io';

/// The `device_name` sent with `POST /auth/login`. It labels the token in
/// `GET /me/tokens`, so it is stable for this computer: the app name plus the
/// Windows computer name. The API accepts at most 255 characters.
String desktopDeviceName({String? hostname}) {
  String host;
  try {
    host = (hostname ?? Platform.localHostname).trim();
  } on Object {
    host = '';
  }
  final name = host.isEmpty
      ? 'Duma Desktop (Windows)'
      : 'Duma Desktop (Windows) - $host';
  return name.length <= 255 ? name : name.substring(0, 255);
}
