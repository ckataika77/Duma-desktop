import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/theme/swivt_theme.dart';
import 'common.dart';
import 'states.dart';

/// Shown when a save failed with 409 `stale_resource`: someone else changed
/// the record first. Nothing is overwritten; [onReload] fetches the latest
/// version into the form so the user can review it and save again.
class ConflictNotice extends StatelessWidget {
  const ConflictNotice({super.key, required this.onReload, this.busy = false});

  final VoidCallback onReload;
  final bool busy;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('conflict-notice'),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Someone else changed this while you were editing. '
                        'Your changes were not saved and nothing was '
                        'overwritten.',
                        style: sans(13,
                            color: SwivtColors.waitingText, height: 1.6)),
                    const SizedBox(height: 8),
                    busy
                        ? const InkSpinner(
                            size: 14, color: SwivtColors.waitingText)
                        : TextAction(
                            key: const ValueKey('conflict-reload'),
                            label: 'Reload the latest version',
                            icon: LucideIcons.rotateCw,
                            color: SwivtColors.waitingText,
                            onTap: onReload,
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
