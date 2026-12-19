import 'dart:io';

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

/// SWIVT logo: a small orange parallelogram plus the wordmark.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipPath(
          clipper: _ParallelogramClipper(),
          child: Container(width: 24, height: 20, color: SwivtColors.accent),
        ),
        const SizedBox(width: 8),
        Text('SWIVT', style: sans(17, weight: FontWeight.w600)),
      ],
    );
  }
}

/// clip-path: polygon(22% 0, 100% 0, 78% 100%, 0 100%)
class _ParallelogramClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width * 0.22, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width * 0.78, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Order refs, times and codes as a small mono ticket stub: dashed outline,
/// 4px corners. The redesign's signature detail.
class Ticket extends StatelessWidget {
  const Ticket(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRRectPainter(
          color: SwivtColors.lineStrong, radius: SwivtRadius.ticket),
      child: Container(
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: SwivtColors.card,
          borderRadius: BorderRadius.circular(SwivtRadius.ticket),
        ),
        child: Center(widthFactor: 1, child: Text(text, style: mono(12))),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  _DashedRRectPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5), Radius.circular(radius)));
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, d + 3), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter old) =>
      old.color != color || old.radius != radius;
}

/// Small muted line above a heading (`.section-kicker`): sentence case.
class SectionKicker extends StatelessWidget {
  const SectionKicker(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text, style: sans(13, color: SwivtColors.text3)),
      );
}

/// Ink primary button, 8px corners (`.primary-action`).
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
        : Icon(icon, size: 16, color: const Color(0xFFFBFAF8));
    return Tap(
      onTap: onTap,
      pressScale: true,
      radius: SwivtRadius.control,
      color: SwivtColors.action,
      hoverColor: SwivtColors.actionHover,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 40,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (iconWidget != null && !trailingIcon) ...[
              iconWidget,
              const SizedBox(width: 8),
            ],
            Text(label,
                style: sans(14,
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
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SizedBox(
        height: 36,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: SwivtColors.ink),
              const SizedBox(width: 8),
            ],
            Text(label, style: sans(13, weight: FontWeight.w500)),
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
    this.size = 12,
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
            Text(label,
                style: sans(size, weight: FontWeight.w500, color: color)),
            if (icon != null) ...[
              const SizedBox(width: 6),
              Icon(icon, size: 14, color: color),
            ],
          ],
        ),
      );
}

/// Status label with "good" / "waiting" tones (`.status-label`).
class StatusLabel extends StatelessWidget {
  const StatusLabel(this.text, {super.key, required this.good});
  final String text;
  final bool good;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: good ? SwivtColors.goodBg : SwivtColors.waitingBg,
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text(text,
            style: sans(12,
                weight: FontWeight.w500,
                color: good ? SwivtColors.goodText : SwivtColors.waitingText)),
      );
}

/// Thin ink progress bar on a raised track (`progress` element).
class InkProgress extends StatelessWidget {
  const InkProgress({super.key, required this.value});

  /// 0..1
  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 7,
          child: Stack(children: [
            Container(color: SwivtColors.raised),
            FractionallySizedBox(
              widthFactor: value.clamp(0, 1),
              child: Container(
                decoration: BoxDecoration(
                  color: SwivtColors.action,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ]),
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
                  style: sans(28, weight: FontWeight.w500, height: 1.3)),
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

/// White card: 12px corners and a hairline border.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding,
    this.color = SwivtColors.card,
    this.borderColor = SwivtColors.line,
    this.radius = SwivtRadius.card,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color color;
  final Color borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      );
}

/// Opens the SWIVT dialog: white, 16px corners, 24px padding, title and a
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
          width: 512,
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

void showToast(ScaffoldMessengerState messenger, String text) {
  messenger.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    width: 460,
    backgroundColor: SwivtColors.ink,
    shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SwivtRadius.control)),
    content: Text(text, style: sans(13, color: Colors.white)),
  ));
}

/// Writes rows as CSV into the user's Downloads folder and reports the path.
Future<void> exportCsv(
    BuildContext context, String title, List<List<String>> rows) async {
  final csv = rows
      .map((row) =>
          row.map((cell) => '"${cell.replaceAll('"', '""')}"').join(','))
      .join('\n');
  final home = Platform.environment['USERPROFILE'] ??
      Platform.environment['HOME'] ??
      Directory.current.path;
  final dir = Directory('$home${Platform.pathSeparator}Downloads');
  final name = '${title.toLowerCase().replaceAll(' ', '-')}-demo.csv';
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsString(csv);
    showToast(messenger, 'Saved ${file.path}');
  } on FileSystemException catch (e) {
    showToast(messenger, 'Could not save $name: ${e.message}');
  }
}

/// "Export CSV" outline button.
class ExportButton extends StatelessWidget {
  const ExportButton({super.key, required this.title, required this.rows});
  final String title;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) => OutlineAction(
        label: 'Export CSV',
        icon: LucideIcons.arrowDownToLine,
        onTap: () => exportCsv(context, title, rows),
      );
}

/// Draws a horizontal dashed line (for `border-top: 1px dashed`).
class DashedLine extends StatelessWidget {
  const DashedLine({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: const Size(double.infinity, 1),
        painter: _DashPainter(color),
      );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0.5), Offset(x + 3, 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) =>
      oldDelegate.color != color;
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
