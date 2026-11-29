import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karots_suite_onboard/data/db.dart';
import 'package:karots_suite_onboard/data/models.dart';
import 'package:karots_suite_onboard/flavor.dart';
import 'package:karots_suite_onboard/main.dart';
import 'package:karots_suite_onboard/screens/shop_actions.dart';
import 'package:karots_suite_onboard/screens/shop_screen.dart';
import 'package:karots_suite_onboard/settings/secure.dart';
import 'package:karots_suite_onboard/shelf/weigh_link.dart';
import 'package:karots_suite_onboard/state.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('weighUrl: the shop address + /weigh, a trailing slash or not', () {
    expect(weighUrl('http://192.168.1.10:3000').toString(), 'http://192.168.1.10:3000/weigh');
    expect(weighUrl('http://192.168.1.10:3000/').toString(), 'http://192.168.1.10:3000/weigh');
  });

  testWidgets('Weigh & print shows in Karots Shelf only, never in Onboard', (t) async {
    registerShopActions();
    sqfliteFfiInit();
    final db = (await t.runAsync(() => Db.openWith(path: inMemoryDatabasePath, factory: databaseFactoryFfi)))!;
    final shop = Shop(name: 'Iman Pharmacy', address: 'http://192.168.1.10:3000');
    final app = AppState(db, MemoryStore());
    for (final shelf in [true, false]) {
      setShelf(shelf);
      await t.pumpWidget(buildApp(app: app, home: ShopScreen(shop: shop), fonts: false, mode: ThemeMode.light));
      await t.pump();
      expect(find.byTooltip('Weigh & print'), shelf ? findsOneWidget : findsNothing, reason: shelf ? 'Shelf' : 'Onboard');
    }
    setShelf(false);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
    await t.runAsync(() => db.close());
  });
}
