import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:karots_suite_onboard/data/models.dart';
import 'package:karots_suite_onboard/suite/client.dart';
import 'package:karots_suite_onboard/sync/families.dart';

import 'fake_shop.dart';

// Phone case at a shop: Model S21 (id 11), iPhone 14 (12); Colour Black (21), Blue (22),
// the iPhone's own Gold (23), and the iPhone leaves out Blue.
Map phoneCase() => {
  'id': 7,
  'name': 'Phone case',
  'categoryId': 3,
  'unitId': 1,
  'taxRate': '0',
  'supplierId': 0,
  'hasExpiry': false,
  'trackSerial': false,
  'warrantyMonths': 0,
  'picture': '',
  'sellingPrice': '1500.00',
  'wholesalePrice': '0.00',
  'costPrice': '900.0000',
  'barcode': 'FAM-7',
  'levels': [
    {
      'id': 1,
      'name': 'Model',
      'position': 1,
      'skips': [],
      'values': [
        {'id': 11, 'parentId': 0, 'text': 'S21', 'price': '', 'whole': '', 'cost': ''},
        {'id': 12, 'parentId': 0, 'text': 'iPhone 14', 'price': '1800.00', 'whole': '', 'cost': ''},
      ],
    },
    {
      'id': 2,
      'name': 'Colour',
      'position': 2,
      'skips': [
        {'parentId': 12, 'valueId': 22},
      ],
      'values': [
        {'id': 21, 'parentId': 0, 'text': 'Black', 'price': '', 'whole': '', 'cost': ''},
        {'id': 22, 'parentId': 0, 'text': 'Blue', 'price': '', 'whole': '', 'cost': ''},
        {'id': 23, 'parentId': 12, 'text': 'Gold', 'price': '', 'whole': '', 'cost': ''},
      ],
    },
  ],
  'variants': [
    {
      'productId': 101,
      'values': ['S21', 'Black'],
      'name': 'Phone case S21 Black',
      'valueIds': [11, 21],
    },
    {
      'productId': 102,
      'values': ['S21', 'Blue'],
      'name': 'Phone case S21 Blue',
      'valueIds': [11, 22],
    },
    {
      'productId': 103,
      'values': ['iPhone 14', 'Black'],
      'name': 'Phone case iPhone 14 Black',
      'valueIds': [12, 21],
    },
    {
      'productId': 104,
      'values': ['iPhone 14', 'Gold'],
      'ownPrice': true,
      'name': 'Phone case iPhone 14 Gold',
      'valueIds': [12, 23],
    },
  ],
};

void main() {
  test('New family: what the levels make, a parent leaving out a shared value and adding its own (VAR-2)', () {
    final model = LevelDraft(name: 'Model')
      ..add('S21')
      ..add('iPhone 14')
      ..add('s21');
    final colour = LevelDraft(name: 'Colour')
      ..add('Black')
      ..add('Blue')
      ..add('Gold', parent: 'iPhone 14');
    colour.own['iPhone 14']!.skip.add('Blue');
    expect(model.values, ['S21', 'iPhone 14'], reason: 'the same value twice is one');
    expect(
      [
        for (final v in expandLevels([model, colour])) variantName('Phone case', v),
      ],
      ['Phone case S21 Black', 'Phone case S21 Blue', 'Phone case iPhone 14 Black', 'Phone case iPhone 14 Gold'],
    );
    expect(colour.toJson()['own'], [
      {
        'parent': 'iPhone 14',
        'skip': ['Blue'],
        'values': ['Gold'],
      },
    ]);
    expect(expandLevels([]), isEmpty);
  });

  test("a shop's family reads back as the same levels, and finds its variants and barcode", () {
    final s = Shop(name: 'Phones', address: 'x')
      ..snapshot = {
        'families': [phoneCase()],
      };
    final levels = levelsOf(phoneCase());
    expect(expandLevels(levels).length, 4);
    expect(levels[1].own['iPhone 14']!.skip, {'Blue'});
    expect(levels[1].isNew('Gold', parent: 'iPhone 14'), isFalse);
    expect(levels[1].isNew('Gold'), isTrue, reason: 'Gold is only the iPhone\'s own');
    expect(variantOf(s, 104)?.family['name'], 'Phone case');
    expect(variantOf(s, 999), isNull);
    expect(familyByBarcode(s, ' FAM-7 ')?['id'], 7);
    expect(familyByBarcode(s, 'FAM-8'), isNull);
  });

  test('Edit family sends its fields whole, adds values (keeping the ones there with their prices) and a level', () async {
    final shop = FakeShop();
    await shop.start();
    var fam = phoneCase();
    shop.routes = {
      'PUT /api/v1/admin/families/7': (_, _) => {},
      'PUT /api/v1/admin/families/7/levels/1/values': (_, _) => {},
      'PUT /api/v1/admin/families/7/levels/2/values': (_, _) => {},
      'POST /api/v1/admin/families/7/levels': (_, _) {
        fam = {
          ...fam,
          'levels': [
            ...fam['levels'] as List,
            {
              'id': 3,
              'name': 'Material',
              'position': 3,
              'skips': [],
              'values': [
                {'id': 31, 'parentId': 0, 'text': 'Silicone', 'price': '', 'whole': '', 'cost': ''},
              ],
            },
          ],
        };
        return {};
      },
      'PUT /api/v1/admin/families/7/levels/3/values': (_, _) => {},
      'GET /api/v1/admin/families/7': (_, _) => fam,
    };
    final c = SuiteClient(shop.url);
    final levels = levelsOf(fam);
    levels[0].add('S22');
    levels[1].add('Pink', parent: 'iPhone 14');
    levels.add(
      LevelDraft(name: 'Material')
        ..add('Silicone')
        ..add('Leather'),
    );
    await saveFamily(c, fam, {'name': 'Phone cases', 'sellingPrice': '1600'}, levels);
    final sent = {for (final x in shop.calls.where((x) => x.$1 != 'GET')) '${x.$1} ${x.$2}': jsonDecode(x.$4) as Map};
    expect(sent['PUT /api/v1/admin/families/7'], containsPair('name', 'Phone cases'));
    expect(sent['PUT /api/v1/admin/families/7']!['categoryId'], 3, reason: 'the fields not changed go back as they were');
    expect(sent['PUT /api/v1/admin/families/7/levels/1/values'], {
      'parentId': 0,
      'values': [
        {'id': 11, 'text': 'S21', 'price': '', 'whole': '', 'cost': ''},
        {'id': 12, 'text': 'iPhone 14', 'price': '1800.00', 'whole': '', 'cost': ''},
        {'id': 0, 'text': 'S22', 'price': '', 'whole': '', 'cost': ''},
      ],
    });
    expect(sent['PUT /api/v1/admin/families/7/levels/2/values'], {
      'parentId': 12,
      'values': [
        {'id': 23, 'text': 'Gold', 'price': '', 'whole': '', 'cost': ''},
        {'id': 0, 'text': 'Pink', 'price': '', 'whole': '', 'cost': ''},
      ],
    });
    expect(sent['POST /api/v1/admin/families/7/levels'], {'name': 'Material', 'value': 'Silicone'});
    expect((sent['PUT /api/v1/admin/families/7/levels/3/values']!['values'] as List).map((v) => (v as Map)['text']), ['Silicone', 'Leather']);
    await shop.server.close(force: true);
  });

  test('an older Suite without families gives none, so a pull still works', () async {
    final shop = FakeShop();
    await shop.start();
    expect(await readFamilies(SuiteClient(shop.url)), isEmpty);
    await shop.server.close(force: true);
  });
}
