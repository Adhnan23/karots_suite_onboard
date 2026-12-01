import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../state.dart';
import '../sync/match.dart';
import '../sync/push.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';
import 'shop_product_editor.dart';
import 'family_screen.dart';
import '../sync/families.dart';

/// The shop's own products (from its last pull): open one to change it there.
class ShopProductsScreen extends StatefulWidget {
  const ShopProductsScreen({super.key, required this.shop});
  final Shop shop;
  @override
  State<ShopProductsScreen> createState() => _ShopProductsScreenState();
}

class _ShopProductsScreenState extends State<ShopProductsScreen> {
  List<Map<String, Object?>> rows = [];
  String q = '';

  Future<void> load() async {
    final x = await AppScope.of(context).db.shopProducts(widget.shop.uid);
    if (mounted) setState(() => rows = x);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    load();
  }

  Widget _tile(KsColors c, Map<String, Object?> r, {String? family}) {
    final p = CatalogProduct.fromJson(jsonDecode('${r['json']}') as Map);
    final short = family != null && p.name.startsWith('$family ') ? p.name.substring(family.length + 1) : p.name;
    return ListTile(
      title: Text(short, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        [
          if (family == null) p.category,
          if (p.barcode.isNotEmpty) p.barcode,
          if (r['catalog_uid'] == null) 'not in the catalogue',
        ].where((x) => x.isNotEmpty).join(' · '),
      ),
      trailing: Text(
        'Rs ${p.selling}',
        style: TextStyle(fontWeight: FontWeight.w700, color: c.foreground),
      ),
      onTap: () async {
        final ok = await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => ShopProductEditor(
              shop: widget.shop,
              draft: Draft(product: p, remoteId: r['remote_id'] as int),
            ),
          ),
        );
        if (ok == true) load();
      },
    );
  }

  Future<void> _editFamily(Map f) async {
    if (!AppScope.of(context).connected(widget.shop)) return toast(context, 'Connect to ${widget.shop.name} first', error: true);
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FamilyScreen(shop: widget.shop, family: f),
      ),
    );
    if (ok == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = KsTokens.of(context);
    final n = normName(q);
    final list = [
      for (final r in rows)
        if (n.isEmpty || normName('${r['name']}').contains(n) || '${r['barcode']}'.contains(q.trim())) r,
    ];
    // A family's variants fold into one card (VAR-20), where its first one was.
    final items = <({Map? family, List<Map<String, Object?>> rows})>[];
    final at = <int, int>{};
    for (final r in list) {
      final f = variantOf(widget.shop, r['remote_id'] as int)?.family;
      if (f == null) {
        items.add((family: null, rows: [r]));
        continue;
      }
      final id = (f['id'] as num).toInt();
      if (at[id] == null) {
        at[id] = items.length;
        items.add((family: f, rows: []));
      }
      items[at[id]!].rows.add(r);
    }
    return Scaffold(
      appBar: AppBar(title: Text('${widget.shop.name} · products')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: 'Search ${rows.length} products'),
              onChanged: (v) => setState(() => q = v),
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? const Empty(icon: Icons.download_rounded, title: 'Pull this shop first', sub: 'Its products show here after a pull.')
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final it = items[i];
                      if (it.family == null) return Card(child: _tile(c, it.rows.single));
                      final f = it.family!;
                      return Card(
                        child: ExpansionTile(
                          key: PageStorageKey('f${f['id']}'),
                          initiallyExpanded: q.trim().isNotEmpty,
                          title: Text('${f['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('family · ${it.rows.length} variants'),
                          trailing: Text(
                            'Rs ${f['sellingPrice']}',
                            style: TextStyle(fontWeight: FontWeight.w700, color: c.foreground),
                          ),
                          childrenPadding: const EdgeInsets.only(left: 12, bottom: 8),
                          children: [
                            for (final r in it.rows) _tile(c, r, family: '${f['name']}'),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(icon: const Icon(Icons.edit_rounded), label: const Text('Edit family'), onPressed: () => _editFamily(f)),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Work saved while the shop was out of reach; Push now sends it.
class PendingScreen extends StatefulWidget {
  const PendingScreen({super.key, required this.shop});
  final Shop shop;
  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  List<PendingOp> rows = [];
  bool busy = false;

  Future<void> load() async {
    final x = await AppScope.of(context).db.pending(widget.shop.uid);
    if (mounted) setState(() => rows = x);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    load();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = KsTokens.of(context);
    final client = app.session(widget.shop);
    return Scaffold(
      appBar: AppBar(title: Text('${widget.shop.name} · waiting to push')),
      floatingActionButton: rows.isEmpty
          ? null
          : FloatingActionButton.extended(
              backgroundColor: c.brand,
              foregroundColor: c.brandForeground,
              onPressed: client == null || busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      final left = await guard(context, () => flushPending(app.db, client, widget.shop, who: app.who));
                      app.pushed(widget.shop);
                      setState(() => busy = false);
                      await load();
                      if (left != null && context.mounted) toast(context, left == 0 ? 'All pushed' : '$left still waiting: see why on each');
                    },
              icon: const Icon(Icons.cloud_upload_rounded),
              label: Text(client == null ? 'Connect to push' : 'Push ${rows.where((o) => o.who == app.who).length} now'),
            ),
      body: rows.isEmpty
          ? const Empty(icon: Icons.cloud_done_rounded, title: 'Nothing waiting')
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final o in rows)
                  Card(
                    child: ListTile(
                      enabled: o.who == app.who, // another Shelf person's: theirs to send
                      title: Text('${((o.data['product'] as Map?) ?? {})['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        [
                          switch (o.op) {
                            'create' => 'New product',
                            'update' => 'Change',
                            'batches' => 'Refused stock to retry',
                            _ => o.op,
                          },
                          if (o.who != app.who) 'waiting for ${o.who} to sign in',
                          if (o.error.isNotEmpty) o.error,
                        ].join(' · '),
                        style: TextStyle(color: o.error.isEmpty ? null : c.danger),
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          await app.db.donePending(o.uid);
                          load();
                        },
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
