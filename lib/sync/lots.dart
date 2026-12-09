import '../suite/client.dart';

/// One lot (batch) of a product in the shop.
class Lot {
  Lot({required this.id, required this.qty, this.expiry = '', this.cost = '', this.price = '', this.source = '', this.place = 0});
  final int id, place; // place: where it is (Suite LOC-2; 0 from an older Suite)
  final String qty, expiry, cost, price, source; // price "" = follows the product
}

class ProductStock {
  ProductStock(this.total, this.lots, {this.place = 0});
  final String total;
  final int place; // the place these lots are in (0 = every place)
  final List<Lot> lots;
}

/// The product's live lots, as the Suite's Stock page shows them. With [place] (the place the phone works in, Suite
/// LOC-25) only that place's lots, and the total is theirs.
Future<ProductStock> productStock(SuiteClient c, int productId, {int place = 0}) async {
  final m = await c.get('/admin/stock/lots/$productId') as Map;
  final all = [
    for (final l in (m['lots'] as List? ?? []))
      Lot(
        id: ((l as Map)['id'] as num).toInt(),
        qty: '${l['qtyRemaining'] ?? '0'}',
        expiry: '${l['expiryDate'] ?? ''}',
        cost: '${l['costPrice'] ?? ''}',
        price: '${l['sellingPrice'] ?? ''}',
        source: '${l['source'] ?? ''}',
        place: (l['placeId'] as num?)?.toInt() ?? 0,
      ),
  ];
  if (place <= 0) return ProductStock('${m['stockQty'] ?? '0'}', all);
  final here = all.where((l) => l.place == place).toList();
  return ProductStock(_s(here.fold(BigInt.zero, (t, l) => t + _q(l.qty))), here, place: place);
}

// Quantities to 3 places, exactly (no doubles).
BigInt _q(String s) {
  final t = s.trim().isEmpty ? '0' : s.trim();
  final neg = t.startsWith('-');
  final parts = (neg ? t.substring(1) : t).split('.');
  final frac = (parts.length > 1 ? parts[1] : '').padRight(3, '0').substring(0, 3);
  final v = BigInt.parse(parts[0].isEmpty ? '0' : parts[0]) * BigInt.from(1000) + BigInt.parse(frac);
  return neg ? -v : v;
}

String _s(BigInt v) {
  final neg = v.isNegative;
  final a = v.abs();
  final whole = a ~/ BigInt.from(1000), frac = (a % BigInt.from(1000)).toString().padLeft(3, '0').replaceAll(RegExp(r'0+$'), '');
  return '${neg ? '-' : ''}$whole${frac.isEmpty ? '' : '.$frac'}';
}

/// Changes one lot: its count (booked as a stock correction on that lot, like
/// the Suite's Set count), its expiry and its price. Only what changed is sent.
Future<void> editLot(SuiteClient c, int productId, ProductStock s, Lot lot, {String? count, String? expiry, String? price}) async {
  if (count != null && _q(count) != _q(lot.qty)) {
    // The stock as it is now (a sale since the page opened changes it).
    final now = await productStock(c, productId, place: s.place);
    final live = now.lots.where((l) => l.id == lot.id).firstOrNull ?? lot;
    final total = _q(now.total) - _q(live.qty) + _q(count);
    // lotCount: the lot's own count, the Suite works out the total (its place's, STK-5); newQuantity for an older Suite.
    await c.post('/admin/stock/adjust', {
      'productId': productId,
      'newQuantity': _s(total),
      'lotCount': _s(_q(count)),
      'batchId': lot.id,
      'note': 'Set in Karots Onboard',
    });
  }
  if (expiry != null && expiry.trim() != lot.expiry) {
    await c.post('/admin/stock/batches/${lot.id}/expiry', {'expiry': expiry.trim()});
  }
  if (price != null && price.trim() != lot.price) {
    await c.post('/admin/stock/batches/${lot.id}/price', {'sellingPrice': price.trim()});
  }
}
