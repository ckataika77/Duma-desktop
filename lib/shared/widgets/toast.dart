import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/theme/swivt_theme.dart';

enum ToastTone { info, success, error }

/// A short floating notification at the bottom of the window, replacing any
/// toast already showing. Use for the outcome of an action ("Branch
/// saved", "Could not save: …"); never as the only place an error appears
/// in a form.
void showToast(
  BuildContext context,
  String text, {
  ToastTone tone = ToastTone.info,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final icon = switch (tone) {
    ToastTone.info => LucideIcons.info,
    ToastTone.success => LucideIcons.circleCheck,
    ToastTone.error => LucideIcons.circleAlert,
  };
  final iconColor = switch (tone) {
    ToastTone.info => Colors.white70,
    ToastTone.success => const Color(0xFF86EFAC),
    ToastTone.error => const Color(0xFFFCA5A5),
  };
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 460,
      duration: Duration(seconds: tone == ToastTone.error ? 6 : 3),
      backgroundColor: SwivtColors.ink,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SwivtRadius.control)),
      content: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
                child: Text(text, style: sans(13, color: Colors.white))),
          ],
        ),
      ),
    ));
}
