import 'dart:ui';

import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';

/// The name and description as they are being typed.
typedef Typed = ({String name, String about});

/// The restaurant's page as the customer app shows it, for the branch being
/// worked at. A copy of `RestaurantScreen` in Duma-android: what changes there
/// is changed here too.
class PhoneView extends StatelessWidget {
  const PhoneView(
      {super.key, required this.restaurant, required this.typed});

  /// As the API gave it, for the pictures and cuisines.
  final Json restaurant;
  final ValueNotifier<Typed> typed;

  static const width = 376.0;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final branches = session.branches ?? const <Json>[];
    final id = session.branch?['id'] as int?;
    final names = {
      for (final b in branches) b['id'] as int: b['name'] as String,
    };
    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (names.length > 1) ...[
            SwivtSelect(
              // Keeps its first value, so another choice needs a new one.
              key: ValueKey(id),
              label: 'Branch on the phone',
              value: names[id] ?? '',
              options: names.values.toList(),
              onChanged: (v) => session.chooseBranch(
                  names.entries.firstWhere((e) => e.value == v).key),
            ),
            const SizedBox(height: 16),
          ],
          Container(
            // All of it fits in the window.
            height:
                (MediaQuery.sizeOf(context).height - 240).clamp(420.0, 740.0),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF16150F),
              borderRadius: BorderRadius.circular(44),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: ColoredBox(
                color: _bg,
                child: id == null
                    ? SingleChildScrollView(
                        child: _Page(restaurant, typed, null))
                    : _Menu(
                        key: ValueKey(id),
                        restaurant: restaurant,
                        typed: typed,
                        branch: id),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const FormIntro(
              'How customers see it. The delivery fee and distance depend on where they are.'),
        ],
      ),
    );
  }
}

/// Moves [child] down with the page, so that it stays in the window while what
/// is beside it scrolls.
class StaysInView extends StatelessWidget {
  const StaysInView({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Flow(
        delegate: _StayInView(Scrollable.of(context), context),
        children: [child],
      );
}

class _StayInView extends FlowDelegate {
  _StayInView(this.page, this.at) : super(repaint: page.position);
  final ScrollableState page;
  final BuildContext at;

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) =>
      constraints.loosen();

  @override
  void paintChildren(FlowPaintingContext context) {
    final top = (at.findRenderObject()! as RenderBox)
        .localToGlobal(Offset.zero,
            ancestor: page.context.findRenderObject())
        .dy;
    final room = context.size.height - context.getChildSize(0)!.height;
    context.paintChild(0,
        transform: Matrix4.translationValues(
            0, (24 - top).clamp(0.0, room < 0 ? 0.0 : room), 0));
  }

  @override
  bool shouldRepaint(_StayInView old) => page != old.page || at != old.at;
}

/// Reads the branch's menu the way the customer app does.
class _Menu extends StatelessWidget {
  const _Menu(
      {super.key,
      required this.restaurant,
      required this.typed,
      required this.branch});
  final Json restaurant;
  final ValueNotifier<Typed> typed;
  final int branch;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.read(context);
    return SingleChildScrollView(
      child: ApiView<Json?>(
        skeleton: const [
          Bone(height: 300),
          SizedBox(height: 24),
          SkeletonRows(),
        ],
        load: () async {
          try {
            return await session.one(
                'catalog/restaurants/${restaurant['slug']}/branches/$branch/menu');
          } on ApiException catch (e) {
            // Customers don't see this branch.
            if (e.status == 404) return const {};
            rethrow;
          }
        },
        builder: (context, menu, _) => _Page(restaurant, typed, menu),
      ),
    );
  }
}

// The customer app's light colours and type: `Palette.light`, `Sw` and `T`.
const _bg = Color(0xFFF5F4F0);
const _photo = Color(0xFFE3E1D9);
const _text = Color(0xFF16150F);
const _text2 = Color(0xFF5E5D55);
const _text3 = Color(0xFF8D8C83);
const _danger = Color(0xFFD63F2E);
const _accent = Color(0xFFF58020);
const _line = Color(0x14000000);
const _pad = 20.0;

TextStyle _type(double size,
        {FontWeight weight = FontWeight.w400,
        Color color = _text2,
        double? height}) =>
    TextStyle(
        fontFamily: 'Poppins',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: size > 20 ? -0.7 : 0);

const _cover = 300.0;
const _overlap = 72.0;
const _logo = 76.0;
const _dip = 14.0;

class _Page extends StatelessWidget {
  const _Page(this.restaurant, this.typed, this.menu);
  final Json restaurant;
  final ValueNotifier<Typed> typed;

  /// Null without a branch, and empty when customers don't see it.
  final Json? menu;

  @override
  Widget build(BuildContext context) {
    final branch = menu?['branch'] as Json?;
    final categories = [
      for (final c in (menu?['categories'] as List? ?? const []).cast<Json>())
        if ((c['items'] as List).isNotEmpty) c,
    ];
    final coverUrl = restaurant['cover_url'] as String?;
    final cover = _Photo(coverUrl, height: _cover);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Stack(
          children: [
            cover,
            // The photo blurs into the page under the sheet's curved edge.
            Positioned(
              top: _cover - _overlap,
              left: 0,
              right: 0,
              // Past the photos' end, or their last line shows under it.
              height: _overlap + 2,
              child: ClipPath(
                clipper: const _Dip(),
                child: Stack(
                  children: [
                    Positioned(
                      top: _overlap - _cover,
                      left: 0,
                      right: 0,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(
                            sigmaX: 22, sigmaY: 22, tileMode: TileMode.clamp),
                        child: cover,
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0, 0.55, 0.95],
                            colors: [
                              _bg.withValues(alpha: 0.45),
                              _bg.withValues(alpha: 0.8),
                              _bg,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  _pad, _cover - _overlap + _dip + _logo / 2 + 12, _pad, 8),
              child: ValueListenableBuilder(
                valueListenable: typed,
                builder: (_, t, _) => _details(t, branch),
              ),
            ),
            Positioned(
              top: _cover - _overlap + _dip - _logo / 2,
              left: 0,
              right: 0,
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: typed,
                  builder: (_, t, _) =>
                      _Logo(restaurant['logo_url'] as String?, t.name),
                ),
              ),
            ),
          ],
        ),
        if (categories.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(_pad, 24, _pad, 40),
            child: Text(
              menu == null
                  ? 'Your dishes show here once you add a branch'
                  : branch == null
                      ? 'Customers can’t see this branch yet. It needs to be open to them, with dishes on the menu'
                      : 'No dishes on the menu yet',
              textAlign: TextAlign.center,
              style: _type(14),
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(_pad, 6, 0, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  for (final (i, c) in categories.indexed)
                    _Chip(c['name'] as String, first: i == 0),
                  const SizedBox(width: _pad - 8),
                ],
              ),
            ),
          ),
          for (final c in categories)
            Padding(
              padding: const EdgeInsets.fromLTRB(_pad, 20, _pad, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${c['name']}'.toUpperCase(),
                      style: _type(12, weight: FontWeight.w500, color: _text3)
                          .copyWith(letterSpacing: 1)),
                  const SizedBox(height: 6),
                  for (final (i, d)
                      in (c['items'] as List).cast<Json>().indexed) ...[
                    if (i > 0) const Divider(height: 1, color: _line),
                    _Dish(d, inWindow: c['in_window'] == true),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 40),
        ],
      ],
    );
  }

  Widget _details(Typed t, Json? branch) {
    final cuisines = (restaurant['cuisines'] as List? ?? const []).cast<Json>();
    final availability = branch?['availability'] as Json?;
    final minutes = branch?['preparation_minutes'] as int? ?? 20;
    final closes = _clock(availability?['closes_at']);
    final opens = _clock(availability?['next_opens_at']);
    final open = availability?['status'] == 'open' && closes != null;
    final under = [
      ?cuisines.firstOrNull?['name'] as String?,
      ?branch?['name'] as String?,
    ].join('  ·  ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.name.isEmpty ? 'Your restaurant' : t.name,
            textAlign: TextAlign.center,
            style: _type(24,
                weight: FontWeight.w600, color: _text, height: 1.18)),
        const SizedBox(height: 4),
        Text(under,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _type(13.5, color: _text3)),
        const SizedBox(height: 18),
        IntrinsicHeight(
          child: Row(
            children: [
              _fact(Icons.delivery_dining_outlined, 'Fee'),
              const VerticalDivider(color: Color(0x24000000), width: 1),
              _fact(Icons.schedule_rounded, '$minutes–${minutes + 10} min'),
              const VerticalDivider(color: Color(0x24000000), width: 1),
              _fact(Icons.near_me_outlined, 'Distance'),
            ],
          ),
        ),
        if (availability != null) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(Icons.storefront_outlined, size: 16, color: _text3),
              const SizedBox(width: 6),
              Text(
                  open
                      ? 'Open · closes $closes'
                      : opens == null
                          ? 'Closed'
                          : 'Closed · opens $opens',
                  style: _type(13.5, color: open ? _text2 : _danger)),
            ],
          ),
        ],
        const SizedBox(height: 22),
        Text('About',
            style: _type(17, weight: FontWeight.w600, color: _text)),
        const SizedBox(height: 6),
        Text(t.about, style: _type(13.5, height: 1.55)),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _fact(IconData icon, String text) => Expanded(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: _text2),
            const SizedBox(width: 6),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _type(13,
                      weight: FontWeight.w500, color: _text)),
            ),
          ],
        ),
      );

  /// Malawi's time of day, whatever this computer's zone.
  static String? _clock(Object? iso) => iso == null
      ? null
      : DateTime.parse('$iso')
          .toUtc()
          .add(const Duration(hours: 2))
          .toIso8601String()
          .substring(11, 16);
}

class _Dish extends StatelessWidget {
  const _Dish(this.dish, {required this.inWindow});
  final Json dish;
  final bool inWindow;

  @override
  Widget build(BuildContext context) {
    final all = (dish['variants'] as List).cast<Json>();
    final inStock = [
      for (final v in all)
        if (v['available'] == true) v,
    ];
    // The app shows the lowest price that can be had now.
    final prices = [
      for (final v in inStock.isEmpty ? all : inStock) v['price_minor'] as int,
    ]..sort();
    final available =
        dish['available'] == true && inStock.isNotEmpty && inWindow;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${dish['name']}',
                    style: _type(15,
                        weight: FontWeight.w600,
                        color: available ? _text : _text3)),
                if (dish['description'] case final String about) ...[
                  const SizedBox(height: 4),
                  Text(about,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _type(13.5)),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    if (prices.isNotEmpty)
                      Text('MK ${groupThousands(prices.first ~/ 100)}',
                          style: _type(13.5,
                              weight: FontWeight.w500, color: _text)),
                    if (!available)
                      Text('Sold out today', style: _type(12, color: _danger)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Opacity(
            opacity: available ? 1 : 0.45,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                width: 96,
                child: _Photo((dish['image'] as Json?)?['url'] as String?,
                    height: 96),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, {required this.first});
  final String label;
  final bool first;

  @override
  Widget build(BuildContext context) => Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: first ? _accent : null,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: first ? Colors.transparent : _line),
        ),
        child: Text(label,
            style: _type(13,
                weight: FontWeight.w500,
                color: first ? Colors.black : _text2)),
      );
}

/// A photo, or the place of one. The app fills it with a stock picture.
class _Photo extends StatelessWidget {
  const _Photo(this.url, {required this.height});
  final String? url;
  final double height;

  @override
  Widget build(BuildContext context) {
    final none = Container(
      height: height,
      color: _photo,
      alignment: const Alignment(0, -0.3),
      child: const Icon(Icons.photo_outlined, color: _text3),
    );
    return url == null
        ? none
        : Image.network(url!,
            height: height,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => none);
  }
}

class _Logo extends StatelessWidget {
  const _Logo(this.url, this.name);
  final String? url;
  final String name;

  @override
  Widget build(BuildContext context) {
    final initials = ColoredBox(
      color: _accent,
      child: Center(
        child: Text(
          name
              .split(RegExp(r'[\s&]+'))
              .where((w) => w.isNotEmpty)
              .take(2)
              .map((w) => w[0].toUpperCase())
              .join(),
          style: _type(24, weight: FontWeight.w600, color: Colors.black),
        ),
      ),
    );
    return Container(
      width: _logo,
      height: _logo,
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
              color: Color(0x38000000), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: ClipOval(
        child: url == null
            ? initials
            : Padding(
                padding: const EdgeInsets.all((_logo - 8) * 0.08),
                child: Image.network(url!,
                    fit: BoxFit.contain, errorBuilder: (_, _, _) => initials),
              ),
      ),
    );
  }
}

/// The sheet's outline: rounded shoulders, and a dip the logo sits in.
class _Dip extends CustomClipper<Path> {
  const _Dip();
  static const _r = 28.0;

  @override
  Path getClip(Size s) {
    final w = s.width;
    return Path()
      ..moveTo(0, s.height)
      ..lineTo(0, _r)
      ..quadraticBezierTo(0, 0, _r, 0)
      ..cubicTo(w * 0.3, 0, w * 0.33, _dip, w * 0.5, _dip)
      ..cubicTo(w * 0.67, _dip, w * 0.7, 0, w - _r, 0)
      ..quadraticBezierTo(w, 0, w, _r)
      ..lineTo(w, s.height)
      ..close();
  }

  @override
  bool shouldReclip(_Dip old) => false;
}
