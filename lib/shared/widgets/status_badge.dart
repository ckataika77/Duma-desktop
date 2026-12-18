import 'package:flutter/material.dart';

import 'package:duma_desktop/theme/swivt_theme.dart';

/// Colour of a [StatusBadge].
enum BadgeTone {
  /// Working as intended: active, published, open.
  positive(SwivtColors.goodBg, SwivtColors.goodText),

  /// Needs attention or in progress: draft, invited, paused.
  waiting(SwivtColors.waitingBg, SwivtColors.waitingText),

  /// Informational, no judgement: archived, inactive, coming soon.
  neutral(SwivtColors.raised, SwivtColors.text2),

  /// Failed or blocked: suspended, rejected.
  negative(Color(0xFFFDF0F0), SwivtColors.negative);

  const BadgeTone(this.background, this.foreground);
  final Color background;
  final Color foreground;
}

/// A short status in a tinted pill (`.status-label`).
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.tone = BadgeTone.neutral});

  final String text;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Status: $text',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: tone.background,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sans(12, weight: FontWeight.w500, color: tone.foreground)),
        ),
      );
}
