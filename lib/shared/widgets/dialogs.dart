import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/theme/swivt_theme.dart';
import 'common.dart';
import 'states.dart';

/// Opens the Duma dialog: white, 16px corners, 24px padding, title and a
/// close button in the top right. Escape and the backdrop close it.
Future<T?> showDumaDialog<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  double width = 512,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: const Color(0x521C1A17),
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => _DumaDialog(title: title, builder: builder, width: width),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(begin: 0.95, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _DumaDialog extends StatelessWidget {
  const _DumaDialog(
      {required this.title, required this.builder, required this.width});
  final String title;
  final WidgetBuilder builder;
  final double width;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height - 32;
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: width,
          constraints: BoxConstraints(maxHeight: maxHeight),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(SwivtRadius.dialog),
            border: Border.all(color: const Color(0x1A1C1A17)),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x141C1A17),
                  blurRadius: 24,
                  offset: Offset(0, 8)),
            ],
          ),
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 32),
                      child: Text(title,
                          style: sans(18, weight: FontWeight.w500)),
                    ),
                    const SizedBox(height: 20),
                    builder(context),
                  ],
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Tooltip(
                  message: 'Close',
                  child: Tap(
                    onTap: () => Navigator.of(context).pop(),
                    radius: SwivtRadius.control,
                    hoverColor: SwivtColors.raised,
                    child: const SizedBox(
                      width: 32,
                      height: 32,
                      child: Icon(LucideIcons.x,
                          size: 16, color: SwivtColors.text2),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks the user to confirm an action. Resolves true only when they press
/// [confirmLabel]; Escape, the backdrop, Cancel and the close button all
/// resolve false.
///
/// With [onConfirm], the dialog stays open and shows a spinner while it
/// runs, closes on success and shows the error inline on failure, so a
/// failed request is never silent.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
  Future<void> Function()? onConfirm,
  String Function(Object error)? describeError,
}) async {
  final result = await showDumaDialog<bool>(
    context,
    title: title,
    builder: (_) => _ConfirmBody(
      message: message,
      confirmLabel: confirmLabel,
      destructive: destructive,
      onConfirm: onConfirm,
      describeError: describeError,
    ),
  );
  return result ?? false;
}

class _ConfirmBody extends StatefulWidget {
  const _ConfirmBody({
    required this.message,
    required this.confirmLabel,
    required this.destructive,
    this.onConfirm,
    this.describeError,
  });

  final String message;
  final String confirmLabel;
  final bool destructive;
  final Future<void> Function()? onConfirm;
  final String Function(Object error)? describeError;

  @override
  State<_ConfirmBody> createState() => _ConfirmBodyState();
}

class _ConfirmBodyState extends State<_ConfirmBody> {
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    final action = widget.onConfirm;
    if (action == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = widget.describeError?.call(e) ??
            'That did not work. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final color =
        widget.destructive ? SwivtColors.negative : SwivtColors.action;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.message,
            style: sans(13, color: SwivtColors.text2, height: 1.6)),
        if (_error != null) ...[
          const SizedBox(height: 16),
          InlineError(_error!),
        ],
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            OutlineAction(
              key: const ValueKey('confirm-cancel'),
              label: 'Cancel',
              onTap: () {
                if (!_busy) Navigator.of(context).pop(false);
              },
            ),
            const SizedBox(width: 8),
            Tap(
              key: const ValueKey('confirm-ok'),
              onTap: _busy ? null : _confirm,
              pressScale: true,
              radius: SwivtRadius.control,
              color: color,
              hoverColor: color.withValues(alpha: 0.88),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox(
                height: 36,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_busy) ...[
                      const InkSpinner(size: 14, color: Colors.white),
                      const SizedBox(width: 8),
                    ] else if (widget.destructive) ...[
                      const Icon(LucideIcons.triangleAlert,
                          size: 14, color: Colors.white),
                      const SizedBox(width: 8),
                    ],
                    Text(widget.confirmLabel,
                        style: sans(13,
                            weight: FontWeight.w500, color: Colors.white)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
