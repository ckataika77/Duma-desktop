import 'package:duma_desktop/data/models/menu.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseMinor', () {
    test('reads whole and decimal amounts as minor units', () {
      expect(parseMinor('12500'), 1250000);
      expect(parseMinor('12500.5'), 1250050);
      expect(parseMinor('12,500.50'), 1250050);
      expect(parseMinor(' 0 '), 0);
    });

    test('rejects anything that is not a plain amount', () {
      for (final bad in ['', '-5', '1.234', 'abc', '1e3', '12.']) {
        expect(parseMinor(bad), isNull, reason: bad);
      }
    });

    test('round-trips with minorToInput', () {
      for (final minor in [0, 1, 50, 1250000, 1250050]) {
        expect(parseMinor(minorToInput(minor)), minor);
      }
    });
  });

  test('a menu item keeps its versioned fields and protected image path', () {
    final item = MenuItem.fromJson({
      'id': 9,
      'category_id': 2,
      'name': 'Chambo',
      'status': 'published',
      'version': 4,
      'image': {
        'url': 'https://api.duma.test/api/v1/restaurants/3/menu/items/9/image',
        'width': 800,
        'height': 600,
      },
      'variants': [
        {'id': 1, 'name': 'Small', 'price_minor': 500000, 'is_default': false},
        {'id': 2, 'name': 'Large', 'price_minor': 900000, 'is_default': true},
      ],
    });

    expect(item.version, 4);
    expect(item.isPublished, isTrue);
    expect(item.image!.path, 'restaurants/3/menu/items/9/image');
    expect(item.priceRange, (500000, 900000));
    expect(item.withVersion(5).version, 5);
    expect(item.withVersion(5).variants, hasLength(2));
  });
}
