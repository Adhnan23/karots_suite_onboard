import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:karots_suite_onboard/suite/client.dart';
import 'package:karots_suite_onboard/sync/lots.dart';

import 'fake_shop.dart';

void main() {
  late FakeShop shop;
  setUp(() async {
    shop = FakeShop();
    await shop.start();
    shop.routes = {
      'GET /api/v1/admin/stock/lots/70': (_, _) => {
        'productId': 70,
        'name': 'Amoxil',
        'stockQty': '50',
        'sellingPrice': '25.00',
        'lots': [
          {'id': 1, 'qtyRemaining': '30', 'expiryDate': '2027-12-31', 'costPrice': '20.00', 'sellingPrice': '', 'source': 'adjust'},
          {'id': 2, 'qtyRemaining': '20', 'expiryDate': '', 'costPrice': '21.00', 'sellingPrice': '26.00', 'source': 'purchase'},
        ],
      },
      'POST /api/v1/admin/stock/adjust': (r, _) {
        r.response.statusCode = 204;
        return '';
      },
      'POST /api/v1/admin/stock/batches/2/price': (r, _) {
        r.response.statusCode = 204;
        return '';
      },
      'POST /api/v1/admin/stock/batches/2/expiry': (r, _) {
        r.response.statusCode = 204;
        return '';
      },
    };
  });
  tearDown(() => shop.server.close(force: true));
  List<Map> sent(String path) => [
    for (final c in shop.calls)
      if (c.$2 == path) jsonDecode(c.$4) as Map,
  ];

  test('a product\'s lots come back with count, expiry and prices', () async {
    final s = await productStock(SuiteClient(shop.url), 70);
    expect(s.total, '50');
    expect(s.lots.map((l) => (l.id, l.qty, l.expiry, l.cost, l.price)), [(1, '30', '2027-12-31', '20.00', ''), (2, '20', '', '21.00', '26.00')]);
  });

  test('editing a lot sends only what changed; a count is set on that lot', () async {
    final s = await productStock(SuiteClient(shop.url), 70);
    await editLot(SuiteClient(shop.url), 70, s, s.lots[1], count: '12', expiry: '2028-03-31', price: '26.00');
    expect(sent('/api/v1/admin/stock/adjust'), [
      {'productId': 70, 'newQuantity': '42', 'lotCount': '12', 'batchId': 2, 'note': 'Set in Karots Onboard'},
    ], reason: 'the lot\'s own count, and for an older Suite the product total that leaves this lot at 12');
    expect(sent('/api/v1/admin/stock/batches/2/expiry'), [
      {'expiry': '2028-03-31'},
    ]);
    expect(sent('/api/v1/admin/stock/batches/2/price'), isEmpty, reason: 'unchanged');
  });

  test('a count is set from the stock as it is now, not as the page first read it', () async {
    final s = await productStock(SuiteClient(shop.url), 70); // total 50 then
    var calls = 0;
    shop.routes['GET /api/v1/admin/stock/lots/70'] = (_, _) {
      calls++;
      return {
        'stockQty': '45', // 5 sold since, from lot 1
        'lots': [
          {'id': 1, 'qtyRemaining': '25', 'expiryDate': '', 'costPrice': '20.00', 'sellingPrice': ''},
          {'id': 2, 'qtyRemaining': '20', 'expiryDate': '', 'costPrice': '21.00', 'sellingPrice': ''},
        ],
      };
    };
    await editLot(SuiteClient(shop.url), 70, s, s.lots[1], count: '12');
    expect(calls, 1);
    expect(sent('/api/v1/admin/stock/adjust').single['newQuantity'], '37', reason: '45 now, less 20 in this lot, plus 12');
  });

  test('LOC-25 every place\'s lots, place by place, the working place first, each with its total', () async {
    shop.routes['GET /api/v1/admin/stock/lots/70'] = (_, _) => {
      'stockQty': '30', // the phone's place only
      'lots': [
        {'id': 1, 'qtyRemaining': '30', 'expiryDate': '2027-12-31', 'placeId': 1, 'place': 'Shop floor'},
        {'id': 2, 'qtyRemaining': '20', 'expiryDate': '', 'placeId': 2, 'place': 'Back room'},
        {'id': 3, 'qtyRemaining': '4.5', 'expiryDate': '2028-01-31', 'placeId': 2, 'place': 'Back room'},
      ],
    };
    final s = await productStock(SuiteClient(shop.url), 70);
    expect(s.total, '54.5', reason: 'every place');
    final g = s.byPlace(first: 2);
    expect(g.map((p) => (p.place, p.name, p.total)), [(2, 'Back room', '24.5'), (1, 'Shop floor', '30')]);
    expect(g.first.lots.map((l) => l.id), [2, 3]);
    expect(s.byPlace(first: 1).first.name, 'Shop floor');
  });

  test('LOC-25 a batch goes to its own place: the call names it, one without names none', () async {
    shop.routes['POST /api/v1/admin/inventory/intake/restock'] = (_, _) => {'productId': 70};
    shop.routes['POST /api/v1/admin/inventory/intake/create'] = (_, _) => {'productId': 71};
    final c = SuiteClient(shop.url);
    await c.intakeRestock(70, quantity: '5', place: 2);
    await c.intakeRestock(70, quantity: '6');
    await c.intakeCreate({'name': 'Cola'}, quantity: '3', place: 7);
    final sentTo = [
      for (final x in shop.calls)
        if (x.$2.contains('/intake/')) x.$3['x-ks-place'],
    ];
    expect(sentTo, ['2', null, '7']);
  });
}

