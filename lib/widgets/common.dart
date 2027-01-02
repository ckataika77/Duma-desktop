import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/swivt_theme.dart';

/// A flat clickable area with an optional hover fill, matching the plain
/// buttons in the design (no ripple).
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.color,
    this.hoverColor,
    this.padding,
    this.border,
    this.radius = 0,
    this.pressScale = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final Color? hoverColor;
  final EdgeInsetsGeometry? padding;
  final BoxBorder? border;
  final double radius;

  /// Shrink to 98% while pressed, like the web's `:active` buttons.
  final bool pressScale;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    Widget box = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: _hover && enabled && widget.hoverColor != null
            ? widget.hoverColor
            : widget.color,
        border: widget.border,
        borderRadius: widget.radius > 0
            ? BorderRadius.circular(widget.radius)
            : null,
      ),
      child: widget.child,
    );
    if (widget.pressScale) {
      box = AnimatedScale(
        scale: _down ? 0.98 : 1,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: box,
      );
    }
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        child: box,
      ),
    );
  }
}

/// The DumaBuy logo.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.height = 34});
  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/brand/dumabuy.png',
        height: height,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'DumaBuy',
      );
}

/// Small muted line above a heading (`.section-kicker`): sentence case.
class SectionKicker extends StatelessWidget {
  const SectionKicker(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: sans(16, color: SwivtColors.text3)),
      );
}

/// Ink primary button (`.primary-action`).
class PrimaryAction extends StatelessWidget {
  const PrimaryAction({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = LucideIcons.plus,
    this.trailingIcon = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool trailingIcon;

  @override
  Widget build(BuildContext context) {
    final iconWidget = icon == null
        ? null
        : Icon(icon, size: 20, color: const Color(0xFFFBFAF8));
    return Tap(
      onTap: onTap,
      pressScale: true,
      radius: SwivtRadius.control,
      color: SwivtColors.action,
      hoverColor: SwivtColors.actionHover,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: SizedBox(
        height: 52,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (iconWidget != null && !trailingIcon) ...[
              iconWidget,
              const SizedBox(width: 8),
            ],
            Text(label,
                style: sans(17,
                    weight: FontWeight.w500, color: const Color(0xFFFBFAF8))),
            if (iconWidget != null && trailingIcon) ...[
              const SizedBox(width: 8),
              iconWidget,
            ],
          ],
        ),
      ),
    );
  }
}

/// White outlined button (`.outline-action`).
class OutlineAction extends StatelessWidget {
  const OutlineAction(
      {super.key, required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      pressScale: true,
      radius: SwivtRadius.control,
      color: SwivtColors.card,
      hoverColor: SwivtColors.raised,
      border: Border.all(color: SwivtColors.lineStrong),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: SizedBox(
        height: 52,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: SwivtColors.ink),
              const SizedBox(width: 8),
            ],
            Text(label, style: sans(16, weight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

/// Text-only button with a trailing arrow (ghost / `.text-action`).
class TextAction extends StatelessWidget {
  const TextAction({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = LucideIcons.arrowRight,
    this.color = SwivtColors.ink,
    this.size = 16,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Tap(
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(label,
                  style: sans(size, weight: FontWeight.w500, color: color)),
            ),
            if (icon != null) ...[
              const SizedBox(width: 6),
              Icon(icon, size: 18, color: color),
            ],
          ],
        ),
      );
}

/// Status label with "good" / "waiting" tones (`.status-label`).
class StatusLabel extends StatelessWidget {
  const StatusLabel(this.text, {super.key, required this.good, this.icon});
  final String text;
  final bool good;

  /// Says the same as the colour, for those who can't tell colours apart.
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: good ? SwivtColors.goodBg : SwivtColors.waitingBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon ?? (good ? LucideIcons.circleCheck : LucideIcons.clock3),
                size: 18,
                color: good ? SwivtColors.goodText : SwivtColors.waitingText),
            const SizedBox(width: 6),
            Flexible(
              child: Text(text,
                  style: sans(15,
                      weight: FontWeight.w600,
                      color: good
                          ? SwivtColors.goodText
                          : SwivtColors.waitingText)),
            ),
          ],
        ),
      );
}

/// Toolbar at the top of an operations page: optional kicker + heading on
/// the left, actions on the right (`.ops-toolbar`).
class OpsToolbar extends StatelessWidget {
  const OpsToolbar(
      {super.key, this.kicker, required this.title, this.actions = const []});

  final String? kicker;
  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (kicker != null) SectionKicker(kicker!),
              Text(title,
                  style: sans(34, weight: FontWeight.w500, height: 1.3)),
            ],
          ),
        ),
        const SizedBox(width: 20),
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          actions[i],
        ],
      ],
    );
  }
}

/// What is inside sits on white, as in a dialog, so cards step back to the
/// colour of the page to be seen.
class OnWhite extends InheritedWidget {
  const OnWhite({super.key, required super.child});

  /// The colour of a card here.
  static Color card(BuildContext context) =>
      context.getInheritedWidgetOfExactType<OnWhite>() == null
          ? SwivtColors.card
          : SwivtColors.surface;

  @override
  bool updateShouldNotify(OnWhite oldWidget) => false;
}

/// A card without an outline, told from the page by its colour.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: OnWhite.card(context),
          borderRadius: BorderRadius.circular(SwivtRadius.pane),
        ),
        child: child,
      );
}

/// Opens a dialog: white, 28px corners, 24px padding, title and a
/// close button in the top right. Escape and the backdrop close it.
Future<T?> showSwivtDialog<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: title,
    barrierColor: const Color(0x521C1A17),
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => _SwivtDialog(title: title, builder: builder),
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

class _SwivtDialog extends StatelessWidget {
  const _SwivtDialog({required this.title, required this.builder});
  final String title;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height - 32;
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: 600,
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
                      padding: const EdgeInsets.only(right: 48),
                      child: Text(title,
                          style: sans(22, weight: FontWeight.w500)),
                    ),
                    const SizedBox(height: 20),
                    OnWhite(child: Builder(builder: builder)),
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
                      width: 44,
                      height: 44,
                      child: Icon(LucideIcons.x,
                          size: 20, color: SwivtColors.text2),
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

/// Replaces any message still showing, so an error never waits behind one.
void showToast(ScaffoldMessengerState messenger, String text) {
  messenger.clearSnackBars();
  messenger.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    width: 560,
    duration: const Duration(seconds: 7),
    backgroundColor: SwivtColors.ink,
    shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SwivtRadius.control)),
    content: Text(text, style: sans(16, color: Colors.white)),
  ));
}

String money(int amount) => 'MWK ${groupThousands(amount)}';

String groupThousands(int value) {
  final s = value.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}
