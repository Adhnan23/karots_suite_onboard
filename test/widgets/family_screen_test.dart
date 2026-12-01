import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karots_suite_onboard/data/db.dart';
import 'package:karots_suite_onboard/data/models.dart';
import 'package:karots_suite_onboard/main.dart';
import 'package:karots_suite_onboard/screens/family_screen.dart';
import 'package:karots_suite_onboard/screens/shop_product_editor.dart';
import 'package:karots_suite_onboard/screens/shop_products_screen.dart';
import 'package:karots_suite_onboard/settings/secure.dart';
import 'package:karots_suite_onboard/state.dart';
import 'package:karots_suite_onboard/suite/client.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../families_test.dart' show phoneCase;
import '../fake_shop.dart';

// VAR-24: a family made, seen and its variants opened on the phone.
void main() {
  sqfliteFfiInit();

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  Shop shopWith({List<Map> families = const []}) => Shop(
    name: 'Phones',
    address: 'x',
    snapshot: {
      'categories': [
        {'id': 3, 'name': 'Cases', 'path': []},
      ],
      'units': [
        {'id': 1, 'name': 'Pieces', 'abbreviation': 'pcs', 'isDefault': true},
      ],
      'families': families,
    },
  );

  testWidgets('New family: levels typed on the phone make every variant in the shop at once', (t) async {
    HttpOverrides.global = null; // the fake shop answers for real
    final db = (await t.runAsync(() => Db.openWith(path: inMemoryDatabasePath, factory: databaseFactoryFfi)))!;
    final shop = FakeShop();
    await t.runAsync(shop.start);
    shop.routes = {
      'POST /api/v1/admin/categories/quick': (_, _) => {'id': 3},
      'POST /api/v1/admin/families': (_, _) => {'id': 9},
      'GET /api/v1/admin/families': (_, _) => [],
    };
    final app = AppState(db, MemoryStore());
    final s = shopWith();
    app.useSession(s, SuiteClient(shop.url));
    await t.binding.setSurfaceSize(const Size(420, 1800));
    await t.pumpWidget(
      buildApp(
        app: app,
        home: FamilyScreen(shop: s),
        fonts: false, // no font download: the fake shop is the only network here
      ),
    );
    await settle(t);

    await t.enterText(find.widgetWithText(TextField, 'Family name'), 'Shirt');
    await t.enterText(find.widgetWithText(TextField, 'Selling price'), '800');
    await t.enterText(find.widgetWithText(TextFormField, 'Level 1 name'), 'Size');
    await t.pump();
    for (final v in ['S', 'M']) {
      await t.enterText(find.widgetWithText(TextField, 'Add a size'), v);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
    }
    await t.tap(find.text('Add another level'));
    await t.pump();
    await t.enterText(find.widgetWithText(TextFormField, 'Level 2 name'), 'Colour');
    await t.pump();
    for (final v in ['Red', 'Blue']) {
      await t.enterText(find.widgetWithText(TextField, 'Add a colour'), v);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pump();
    }
    expect(find.text('4 VARIANTS'), findsOneWidget); // a Section's title shows in capitals
    expect(find.text('Shirt M Blue'), findsOneWidget);
    // No price: it says so, nothing is sent.
    await t.enterText(find.widgetWithText(TextField, 'Selling price'), '');
    await t.tap(find.text('Make 4 variants in Phones'));
    await settle(t);
    expect(shop.calls.where((c) => c.$1 == 'POST' && c.$2 == '/api/v1/admin/families'), isEmpty);
    await t.enterText(find.widgetWithText(TextField, 'Selling price'), '800');
    await t.tap(find.text('Make 4 variants in Phones'));
    // The save is done when the shop's families are read back (a busy machine is slow).
    for (var i = 0; i < 50 && !shop.calls.any((c) => c.$1 == 'GET' && c.$2 == '/api/v1/admin/families'); i++) {
      await settle(t);
    }
    await settle(t);

    final sent = jsonDecode(shop.calls.firstWhere((c) => c.$1 == 'POST' && c.$2 == '/api/v1/admin/families').$4) as Map;
    expect(sent['name'], 'Shirt');
    expect(sent['sellingPrice'], '800');
    expect(sent['unitId'], 1);
    expect(sent['levels'], [
      {
        'name': 'Size',
        'values': ['S', 'M'],
        'own': [],
      },
      {
        'name': 'Colour',
        'values': ['Red', 'Blue'],
        'own': [],
      },
    ]);
    await t.pumpWidget(const SizedBox());
    await t.pump(SuiteClient.timeout + const Duration(seconds: 1)); // each call's timeout runs on the test's clock
    await t.runAsync(() async {
      await shop.server.close(force: true);
      await db.close();
    });
  });

  testWidgets("the shop's list folds a family; a variant's page locks what's the family's", (t) async {
    final db = (await t.runAsync(() => Db.openWith(path: inMemoryDatabasePath, factory: databaseFactoryFfi)))!;
    final s = shopWith(families: [phoneCase()]);
    await t.runAsync(() async {
      await db.saveShop(s);
      await db.replaceShopProducts(s.uid, [
        for (final (id, name) in [(101, 'Phone case S21 Black'), (102, 'Phone case S21 Blue'), (9, 'Charger')])
          {
            'remote_id': id,
            'name': name,
            'barcode': '',
            'category': 'Cases',
            'json': jsonEncode(CatalogProduct(name: name, category: 'Cases', unit: 'pcs', selling: '1500').toJson()),
          },
      ]);
    });
    final app = AppState(db, MemoryStore());
    await t.binding.setSurfaceSize(const Size(420, 1400));
    await t.pumpWidget(
      buildApp(
        app: app,
        home: ShopProductsScreen(shop: s),
        fonts: false, // no font download: the fake shop is the only network here
      ),
    );
    await settle(t);
    expect(find.text('Phone case'), findsOneWidget);
    expect(find.text('family · 2 variants'), findsOneWidget);
    expect(find.text('Charger'), findsOneWidget);
    expect(find.text('S21 Black'), findsNothing, reason: 'folded');
    await t.tap(find.text('Phone case'));
    await settle(t);
    expect(find.text('Edit family'), findsOneWidget);
    await t.tap(find.text('S21 Black'));
    await settle(t);
    expect(find.byType(ShopProductEditor), findsOneWidget);
    expect(find.textContaining('A variant of'), findsOneWidget);
    expect(find.byTooltip('Make a copy (another flavour or size)'), findsNothing);
    final name = find.ancestor(of: find.widgetWithText(TextField, 'Name'), matching: find.byType(IgnorePointer)).first;
    expect(t.widget<IgnorePointer>(name).ignoring, isTrue);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() => db.close());
  });
}
