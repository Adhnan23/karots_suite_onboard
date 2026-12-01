// Families from Karots Shelf against a running Suite (a throwaway one: it makes a family there):
//   LIVE_SUITE=http://localhost:3250 flutter test test/families_live_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:karots_suite_onboard/data/db.dart';
import 'package:karots_suite_onboard/data/models.dart';
import 'package:karots_suite_onboard/flavor.dart';
import 'package:karots_suite_onboard/suite/client.dart';
import 'package:karots_suite_onboard/sync/families.dart';
import 'package:karots_suite_onboard/sync/pull.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final url = Platform.environment['LIVE_SUITE'];
  test('VAR-24: a ticked cashier makes a family from Shelf, pulls it, and adds to it', () async {
    sqfliteFfiInit();
    final db = await Db.openWith(path: inMemoryDatabasePath, factory: databaseFactoryFfi);
    final admin = SuiteClient(url!);
    await admin.signIn('no-secret-in-dev', (await admin.loginInfo()).installId);
    final tag = DateTime.now().millisecondsSinceEpoch % 100000000;
    final phone = '07${(tag % 100000000).toString().padLeft(8, '0')}';
    final who = await admin.post('/admin/users', {'name': 'Shelf F$tag', 'phone': phone, 'role': 'cashier', 'pin': '4321', 'canUseShelf': true}) as Map;
    addTearDown(() => admin.delete('/admin/users/${who['id']}'));
    setShelf(true);
    addTearDown(() => setShelf(false));
    final c = SuiteClient(url, app: 'shelf', device: 'live-f');
    await c.signInPerson(phone, '4321');
    final s = Shop(name: 'Live', address: url);
    await db.saveShop(s);
    await pull(db, c, s);

    final model = LevelDraft(name: 'Model')
      ..add('S21')
      ..add('iPhone 14');
    final colour = LevelDraft(name: 'Colour')
      ..add('Black')
      ..add('Blue')
      ..add('Gold', parent: 'iPhone 14');
    colour.own['iPhone 14']!.skip.add('Blue');
    final name = 'Case $tag';
    final id = await createFamily(
      c,
      {
        'name': name,
        'categoryId': await c.categoryPath('Cases $tag'),
        'unitId': ((s.snapshot['units'] as List).first as Map)['id'],
        'taxRate': '',
        'supplierId': 0,
        'picture': '',
        'sellingPrice': '1500',
        'wholesalePrice': '',
        'costPrice': '900',
        'barcode': 'F$tag',
      },
      [model, colour],
    );

    await pull(db, c, s);
    final f = familiesOf(s).firstWhere((x) => x['id'] == id);
    expect([for (final v in f['variants'] as List) (v as Map)['name']]..sort(), [
      '$name S21 Black',
      '$name S21 Blue',
      '$name iPhone 14 Black',
      '$name iPhone 14 Gold',
    ]);
    final gold = (f['variants'] as List).cast<Map>().firstWhere((v) => v['name'] == '$name iPhone 14 Gold');
    expect(variantOf(s, gold['productId'] as int)?.family['id'], id);
    expect(familyByBarcode(s, 'F$tag')?['id'], id);
    expect((await db.shopProducts(s.uid)).where((r) => '${r['name']}'.startsWith(name)).length, 4);

    final levels = levelsOf(f);
    levels[0].add('S22');
    levels[1].add('Pink', parent: 'iPhone 14');
    levels.add(
      LevelDraft(name: 'Material')
        ..add('Silicone')
        ..add('Leather'),
    );
    final after = await saveFamily(c, f, {'sellingPrice': '1600'}, levels);
    final names = [for (final v in after['variants'] as List) '${(v as Map)['name']}'];
    // S21 and S22: Black, Blue; iPhone 14: Black, Gold, Pink — each in Silicone and Leather.
    expect(names.length, 14);
    expect(names, contains('$name iPhone 14 Pink Leather'));
    expect(names, contains('$name S21 Black Silicone'), reason: 'the variants there take the new level\'s first value');
    expect(after['sellingPrice'], '1600.00');

    await c.put('/admin/products/${gold['productId']}/family-own', {'price': true});
    await c.put('/admin/products/${gold['productId']}/family-own', {'price': false});
    await db.close();
  }, skip: url == null);
}
