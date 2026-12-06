import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

class _Branch {
  const _Branch(this.name, this.address, this.radius, this.open);
  final String name;
  final String address;
  final String radius;
  final bool open;

  _Branch copyWith({String? name, String? address, String? radius, bool? open}) =>
      _Branch(name ?? this.name, address ?? this.address,
          radius ?? this.radius, open ?? this.open);
}

/// Restaurant branches (`Locations` in restaurant mode).
class BranchesPage extends StatefulWidget {
  const BranchesPage({super.key});

  @override
  State<BranchesPage> createState() => _BranchesPageState();
}

class _BranchesPageState extends State<BranchesPage> {
  final _branches = <_Branch>[
    const _Branch('Area 10 flagship', 'Mwayi Avenue, Area 10', '5', true),
    const _Branch(
        'City Centre kitchen', 'Presidential Way, City Centre', '8', true),
  ];

  Future<void> _edit(int? index) async {
    final result = await showSwivtDialog<_Branch>(
      context,
      title: index == null ? 'Add a location' : 'Location details',
      builder: (_) =>
          _BranchForm(branch: index == null ? null : _branches[index]),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _branches.add(result);
      } else {
        _branches[index] = _branches[index].copyWith(
            name: result.name, address: result.address, radius: result.radius);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < _branches.length; i += 2) {
      rows.add(IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _card(i)),
            const SizedBox(width: 20),
            Expanded(
                child: i + 1 < _branches.length
                    ? _card(i + 1)
                    : const SizedBox()),
          ],
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(
          title: 'Make yourself local.',
          actions: [
            PrimaryAction(
                label: 'Add location', onTap: () => _edit(null)),
          ],
        ),
        const SizedBox(height: 25),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 20),
          rows[i],
        ],
      ],
    );
  }

  Widget _card(int i) {
    final b = _branches[i];
    final facts = sans(12, color: const Color(0xFF8C847A));
    final action =
        sans(12, weight: FontWeight.w500, color: SwivtColors.ink);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _MiniMap(),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusLabel(b.open ? 'Accepting orders' : 'Paused',
                    good: b.open),
                const SizedBox(height: 14),
                Text(b.name, style: sans(22, weight: FontWeight.w500)),
                const SizedBox(height: 9),
                Text(b.address,
                    style: sans(12, color: SwivtColors.text3)),
                const SizedBox(height: 23),
                Row(
                  children: [
                    const Icon(LucideIcons.clock3,
                        size: 14, color: Color(0xFF8C847A)),
                    const SizedBox(width: 6),
                    Text('08:00–21:00', style: facts),
                    const SizedBox(width: 18),
                    const Icon(LucideIcons.mapPin,
                        size: 14, color: Color(0xFF8C847A)),
                    const SizedBox(width: 6),
                    Text('${b.radius} km radius', style: facts),
                  ],
                ),
                const SizedBox(height: 23),
                Container(
                  padding: const EdgeInsets.only(top: 20),
                  decoration: const BoxDecoration(
                      border:
                          Border(top: BorderSide(color: SwivtColors.line))),
                  child: Row(
                    children: [
                      Tap(
                        onTap: () => _edit(i),
                        child: Row(
                          children: [
                            Text('Edit details', style: action),
                            const SizedBox(width: 4),
                            const Icon(LucideIcons.chevronRight,
                                size: 15, color: SwivtColors.ink),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Tap(
                        onTap: () => setState(() =>
                            _branches[i] = b.copyWith(open: !b.open)),
                        child: Text(b.open ? 'Pause' : 'Reopen',
                            style: action),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Stylised map tile with a pin (`.location-mini-map`). Decorative only.
class _MiniMap extends StatelessWidget {
  const _MiniMap();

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
            Text('Lilongwe',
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

class _BranchForm extends StatefulWidget {
  const _BranchForm({this.branch});
  final _Branch? branch;

  @override
  State<_BranchForm> createState() => _BranchFormState();
}

class _BranchFormState extends State<_BranchForm> {
  final _key = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.branch?.name ?? '');
  late final _address =
      TextEditingController(text: widget.branch?.address ?? '');
  late final _radius = TextEditingController(text: widget.branch?.radius ?? '5');

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _radius.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProductForm(
      formKey: _key,
      children: [
        SwivtInput(label: 'Location name', controller: _name),
        SwivtInput(label: 'Street address', controller: _address),
        SwivtInput(
          label: 'Delivery radius (km)',
          controller: _radius,
          numeric: true,
          validator: (v) {
            final n = int.tryParse(v ?? '');
            return n == null || n < 1 || n > 30
                ? 'Enter a radius between 1 and 30 km'
                : null;
          },
        ),
        FormSubmit(
          label: 'Save demo location',
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.of(context).pop(_Branch(
                _name.text.trim(), _address.text.trim(), _radius.text, true));
          },
        ),
      ],
    );
  }
}
