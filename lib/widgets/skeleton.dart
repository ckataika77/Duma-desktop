import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart' as sk;

import '../theme/swivt_theme.dart';
import 'common.dart';
import 'live.dart';

/// Draws [children] as grey shimmering shapes while the real ones load. Built
/// from the same widgets as the page, so nothing jumps when the data lands.
class Skeleton extends StatelessWidget {
  const Skeleton(this.children, {super.key});
  final List<Widget> children;

  static const _base = Color(0xFFE9E6E0);

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: ExcludeSemantics(
          child: ExcludeFocus(
            child: sk.Skeletonizer(
              effect: MediaQuery.disableAnimationsOf(context)
                  ? const sk.SolidColorEffect(color: _base)
                  : const sk.ShimmerEffect(
                      baseColor: _base,
                      highlightColor: SwivtColors.surface,
                      duration: Duration(milliseconds: 1500),
                    ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            ),
          ),
        ),
      );
}

/// One grey block, for what isn't text: a button, a field, a photo.
class Bone extends StatelessWidget {
  const Bone({super.key, this.width, this.height = 48});
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => sk.Bone(
        // With no width it fills its row.
        width: width ?? double.infinity,
        height: height,
        borderRadius: BorderRadius.circular(SwivtRadius.control),
      );
}

/// A [RowsPanel] on its way.
class SkeletonRows extends StatelessWidget {
  const SkeletonRows(
      {super.key, this.count = 4, this.leading, this.status = true});
  final int count;
  final Widget? leading;

  /// Whether the rows end with a label or button.
  final bool status;

  @override
  Widget build(BuildContext context) => RowsPanel(rows: [
        for (var i = 0; i < count; i++)
          LiveRow(
            leading: leading,
            // Uneven, as real names are.
            title: 'A name here${' and more' * (i * 2 % 3)}',
            subtitle: 'A line about this one${' and more' * (i % 3)}',
            trailing: [if (status) const Bone(width: 56, height: 32)],
          ),
      ]);
}

/// [Figures] on their way.
class SkeletonFigures extends StatelessWidget {
  const SkeletonFigures(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) => Figures([
        for (var i = 0; i < count; i++)
          // Laid out as a [Figure], which would be drawn as one solid block.
          Container(
            color: SwivtColors.card,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Branches', style: sans(16, weight: FontWeight.w500)),
                const SizedBox(height: 8),
                Text('00',
                    style: sans(34, weight: FontWeight.w600, height: 1)),
                const SizedBox(height: 8),
                Text('shown to customers', style: sans(15)),
              ],
            ),
          ),
      ]);
}

/// A form card on its way: a heading, [fields] and a save button.
class SkeletonForm extends StatelessWidget {
  const SkeletonForm({super.key, this.fields = 4, this.narrow = true});
  final int fields;

  /// Kept to the width of a form, rather than the whole page.
  final bool narrow;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: narrow ? 680 : double.infinity),
          child: Panel(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('The details', style: sans(24, weight: FontWeight.w500)),
                for (var i = 0; i < fields; i++) ...[
                  const SizedBox(height: 20),
                  Text('A label', style: sans(16)),
                  const SizedBox(height: 8),
                  const Bone(height: 52),
                ],
                const SizedBox(height: 20),
                const Bone(width: 96),
              ],
            ),
          ),
        ),
      );
}
