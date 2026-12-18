import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/theme/swivt_theme.dart';
import 'common.dart';

/// Small ink spinner used in loading states and busy buttons.
class InkSpinner extends StatelessWidget {
  const InkSpinner({super.key, this.size = 18, this.color = SwivtColors.ink});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CircularProgressIndicator(strokeWidth: 2, color: color),
      );
}

/// Centred spinner with a short caption.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const InkSpinner(size: 22),
            const SizedBox(height: 16),
            Text(message, style: sans(13, color: SwivtColors.text3)),
          ],
        ),
      );
}

/// A failure with a retry action, in a white panel.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(LucideIcons.cloudOff, size: 24, color: SwivtColors.text3),
            const SizedBox(height: 16),
            Text(title, style: sans(20, weight: FontWeight.w500)),
            const SizedBox(height: 8),
            Text(message,
                style: sans(13, color: SwivtColors.text2, height: 1.6)),
            const SizedBox(height: 24),
            Row(
              children: [
                if (onRetry != null)
                  PrimaryAction(
                      label: 'Try again',
                      icon: LucideIcons.rotateCw,
                      onTap: onRetry!),
                if (secondaryLabel != null && onSecondary != null) ...[
                  const SizedBox(width: 12),
                  OutlineAction(label: secondaryLabel!, onTap: onSecondary!),
                ],
              ],
            ),
          ],
        ),
      );
}

/// Nothing to show yet: icon, title and a muted explanation.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: SwivtColors.text3),
            const SizedBox(height: 12),
            Text(title, style: sans(14, weight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(message,
                textAlign: TextAlign.center,
                style: sans(12, color: SwivtColors.text3, height: 1.6)),
          ],
        ),
      );
}

/// Red note for a failed form submission (counterpart of `InlineSuccess`).
class InlineError extends StatelessWidget {
  const InlineError(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF0F0),
            borderRadius: BorderRadius.circular(SwivtRadius.control),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.circleAlert,
                    size: 16, color: SwivtColors.negative),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text,
                    style:
                        sans(13, color: SwivtColors.negative, height: 1.6)),
              ),
            ],
          ),
        ),
      );
}

/// Muted note (e.g. why the user was signed out).
class InlineNotice extends StatelessWidget {
  const InlineNotice(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: SwivtColors.waitingBg,
          borderRadius: BorderRadius.circular(SwivtRadius.control),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.info,
                  size: 16, color: SwivtColors.waitingText),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text,
                  style: sans(13, color: SwivtColors.waitingText, height: 1.6)),
            ),
          ],
        ),
      );
}
