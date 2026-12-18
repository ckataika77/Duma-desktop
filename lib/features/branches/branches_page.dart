import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:duma_desktop/shared/widgets/status_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:duma_desktop/data/models/restaurant.dart';
import 'package:duma_desktop/providers/restaurant_providers.dart';
import 'package:duma_desktop/theme/swivt_theme.dart';
import 'package:duma_desktop/shared/widgets/async_view.dart';
import 'package:duma_desktop/shared/widgets/common.dart';
import 'package:duma_desktop/shared/widgets/toast.dart';

/// The branches this member may work at, from
/// `GET /restaurants/{id}/branches` (see `accessibleBranchesProvider`). The
/// selected branch is marked; any other can be selected from its card.
class BranchesPage extends ConsumerWidget {
  const BranchesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restaurant = ref.watch(currentRestaurantProvider);
    if (restaurant == null) return const NoRestaurantPanel();
    final currentId = ref.watch(currentBranchProvider)?.id;
    Widget card(Branch b) => _BranchCard(b,
        selected: b.id == currentId,
        onSelect: () {
          ref
              .read(workspaceSelectionProvider.notifier)
              .selectBranch(restaurant.id, b.id);
          showToast(context, 'Now working at ${b.name}',
              tone: ToastTone.success);
        });
    return AsyncView<List<Branch>>(
      value: ref.watch(accessibleBranchesProvider),
      loading: 'Loading branches',
      onRetry: () => ref.invalidate(branchesProvider(restaurant.id)),
      data: (branches) {
        if (branches.isEmpty) {
          return const EmptyPanel(
            icon: LucideIcons.store,
            title: 'No branches you can work at',
            message: 'This restaurant has no branches yet, or none are assigned to you.',
          );
        }
        final rows = <Widget>[];
        for (var i = 0; i < branches.length; i += 2) {
          rows.add(IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: card(branches[i])),
                const SizedBox(width: 20),
                Expanded(
                    child: i + 1 < branches.length
                        ? card(branches[i + 1])
                        : const SizedBox()),
              ],
            ),
          ));
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: 20),
              rows[i],
            ],
          ],
        );
      },
    );
  }
}

class _BranchCard extends StatelessWidget {
  const _BranchCard(this.branch,
      {required this.selected, required this.onSelect});
  final Branch branch;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final b = branch;
    final facts = sans(12, color: const Color(0xFF8C847A));
    final location = b.location;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MiniMap(city: b.city ?? ''),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusBadge(b.isActive ? 'Active' : 'Inactive',
                        tone: b.isActive
                            ? BadgeTone.positive
                            : BadgeTone.neutral),
                    const Spacer(),
                    if (selected)
                      StatusBadge('Selected',
                          key: ValueKey('branch-selected-${b.id}'))
                    else
                      TextAction(
                        key: ValueKey('branch-select-${b.id}'),
                        label: 'Work at this branch',
                        onTap: onSelect,
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(b.name, style: sans(22, weight: FontWeight.w500)),
                const SizedBox(height: 9),
                Text(location.isEmpty ? 'No address yet' : location,
                    style: sans(12, color: SwivtColors.text3)),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  children: [
                    if (b.phone != null)
                      _Fact(LucideIcons.phone, b.phone!, facts),
                    if (b.timezone != null)
                      _Fact(LucideIcons.clock3, b.timezone!, facts),
                    _Fact(
                        LucideIcons.mapPin,
                        b.hasCoordinates
                            ? 'On the map'
                            : 'No map location yet',
                        facts),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text, this.style);
  final IconData icon;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFF8C847A)),
          const SizedBox(width: 6),
          Text(text, style: style),
        ],
      );
}

/// Stylised map tile with a pin (`.location-mini-map`). Decorative only.
class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.city});
  final String city;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 165,
      child: CustomPaint(
        painter: _RoadsPainter(),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 41,
              height: 41,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: Color(0x11000000),
                      blurRadius: 15,
                      offset: Offset(0, 8)),
                ],
              ),
              child: const Icon(Icons.location_on,
                  size: 23, color: SwivtColors.text2),
            ),
            const SizedBox(height: 9),
            Text(city,
                style: sans(12, color: const Color(0xFF9C9A8A))),
          ],
        ),
      ),
    );
  }
}

/// Two light "roads" crossing a beige tile, approximating the CSS gradients.
class _RoadsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFEDECE4));
    void road(double angleDeg, double start, double end, Color color) {
      // CSS linear-gradient angle: 0deg points up, clockwise.
      final rad = (angleDeg - 90) * math.pi / 180;
      final dir = Offset(math.cos(rad), math.sin(rad));
      final len =
          (size.width * dir.dx).abs() + (size.height * dir.dy).abs();
      final center = size.center(Offset.zero);
      final normal = Offset(-dir.dy, dir.dx);
      final p0 = center + dir * (len * (start - 0.5));
      final p1 = center + dir * (len * (end - 0.5));
      final big = size.longestSide * 2;
      final path = Path()
        ..moveTo(p0.dx + normal.dx * big, p0.dy + normal.dy * big)
        ..lineTo(p0.dx - normal.dx * big, p0.dy - normal.dy * big)
        ..lineTo(p1.dx - normal.dx * big, p1.dy - normal.dy * big)
        ..lineTo(p1.dx + normal.dx * big, p1.dy + normal.dy * big)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
    }

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    road(110, 0.46, 0.51, const Color(0xFFFAFAF8));
    road(25, 0.41, 0.47, Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
