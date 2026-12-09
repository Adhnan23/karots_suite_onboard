import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../shelf/weigh_link.dart';
import '../data/backup.dart';
import '../data/models.dart';
import '../flavor.dart';
import '../state.dart';
import '../sync/pull.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';
import 'connect_sheet.dart';
import 'shops_screen.dart';

/// Extra actions on a shop (the product list, new product, Alternatives, export…),
/// added by the screens that do them.
typedef ShopAction = ({IconData icon, String label, bool needsConnection, void Function(BuildContext, Shop) open});
final shopActions = <ShopAction>[];

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, required this.shop});
  final Shop shop;
  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final pullStep = ValueNotifier<SyncStep?>(null);
  bool pulling = false;

  @override
  void dispose() {
    pullStep.dispose();
    super.dispose();
  }

  Shop get s => widget.shop;

  Future<void> doPull() async {
    final app = AppScope.of(context);
    final c = app.session(s);
    if (c == null || app.puller(s)?.running == true) return; // a background pull is on it
    setState(() => pulling = true);
    final r = await guard(context, () => pull(app.db, c, s, step: pullStep));
    pullStep.value = null;
    if (mounted) setState(() => pulling = false);
    app.changed();
    if (r != null && mounted) {
      toast(
        context,
        isShelf
            ? 'Up to date: ${r.known + r.toReview} products'
            : '${r.known + r.toReview} products: ${r.toReview} new for Review · ${r.suppliersToReview} new suppliers',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = KsTokens.of(context);
    final on = app.connected(s);
    final snap = s.snapshot;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.name),
        actions: [
          if (s.places.length > 1) _PlaceChip(shop: s, onChanged: () => setState(() {})),
          if (isShelf) ...[
            if (app.person case final p?)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(p.name, style: TextStyle(color: c.mutedForeground)),
                ),
              ),
            IconButton(tooltip: 'Weigh & print', icon: const Icon(Icons.scale_outlined), onPressed: () => openWeigh(context, s.address)),
            IconButton(tooltip: 'Lock', icon: const Icon(Icons.lock_outline_rounded), onPressed: app.lockNow),
          ] else ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async => (await editShop(context, s)) != null ? setState(() {}) : null,
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final yes = await showDialog<bool>(
                  context: context,
                  builder: (d) => AlertDialog(
                    title: Text('Delete ${s.name}?'),
                    content: const Text('Only this profile goes. The catalogue keeps everything it took from the shop.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
                    ],
                  ),
                );
                if (yes == true) {
                  await app.db.deleteShop(s.uid);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          ],
        ],
      ),
      body: Narrow(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Section(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(s.address, style: TextStyle(color: c.mutedForeground)),
                    ),
                    on ? Tag('Connected', tone: c.success) : Tag('Not connected'),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  [
                    if (s.kind.isNotEmpty) s.kind,
                    if (s.installId.isNotEmpty && !isShelf) 'install ${s.installId}',
                    s.lastPull == null ? 'never pulled' : 'pulled ${DateFormat('d MMM, HH:mm').format(s.lastPull!)}',
                  ].join(' · '),
                  style: TextStyle(color: c.faint, fontSize: 13),
                ),
                if (s.plugins.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [for (final p in s.plugins) Tag(p)]),
                ],
                if (app.puller(s) case final auto?) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        auto.error.isNotEmpty ? Icons.sync_problem_rounded : Icons.sync_rounded,
                        size: 16,
                        color: auto.error.isNotEmpty ? c.danger : c.success,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: auto.running && auto.error.isEmpty
                            ? StepLine(
                                auto.step,
                                idle: Text('Pulling…', style: TextStyle(fontSize: 13, color: c.mutedForeground)),
                              )
                            : Text(
                                auto.error.isNotEmpty
                                    ? 'Auto-pull failed: ${auto.error}'
                                    : auto.running
                                    ? 'Pulling…'
                                    : 'Pulls by itself every 2 minutes${auto.last == null ? '' : ' · updated ${DateFormat('HH:mm').format(auto.last!)}'}',
                                style: TextStyle(fontSize: 13, color: auto.error.isNotEmpty ? c.danger : c.mutedForeground),
                              ),
                      ),
                    ],
                  ),
                ],
                if (isShelf && app.connectProblem.isNotEmpty) ...[const SizedBox(height: 10), Tag(app.connectProblem, tone: c.danger)],
                if (snap['stockTake'] == false) ...[const SizedBox(height: 10), Tag('Stock-take is off: old stock can\'t be added', tone: c.warning)],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: on
                          ? OutlinedButton.icon(
                              onPressed: () {
                                app.disconnect(s);
                                setState(() {});
                              },
                              icon: const Icon(Icons.link_off_rounded),
                              label: const Text('Disconnect'),
                            )
                          : FilledButton.icon(
                              onPressed: () async {
                                if (isShelf) {
                                  if (await guard(context, () => app.connectPerson(s)) != null) app.connectProblem = '';
                                } else if (await connectShop(context, s)) {
                                  setState(() {});
                                }
                              },
                              icon: const Icon(Icons.link_rounded),
                              label: const Text('Connect'),
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: on && !pulling ? doPull : null,
                        icon: !pulling
                            ? const Icon(Icons.download_rounded)
                            : const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        label: Text(pulling ? 'Pulling…' : 'Pull'),
                      ),
                    ),
                  ],
                ),
                Padding(padding: const EdgeInsets.only(top: 10), child: StepLine(pullStep)),
              ],
            ),
            const SizedBox(height: 12),
            for (final a in shopActions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: Icon(a.icon, color: c.foreground),
                    title: Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: a.needsConnection && !on ? const Text('Connect first') : null,
                    trailing: const Icon(Icons.chevron_right_rounded),
                    enabled: !a.needsConnection || on,
                    onTap: () => a.open(context, s),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The place this phone works in, with two or more places in the shop: counts,
/// put-aways and new stock land there (Suite LOC-25). Kept on the phone.
class _PlaceChip extends StatelessWidget {
  const _PlaceChip({required this.shop, required this.onChanged});
  final Shop shop;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final places = shop.places;
    final here = places.firstWhere((p) => p['id'] == shop.place, orElse: () => places.firstWhere((p) => p['receiving'] == true, orElse: () => places.first));
    return TextButton.icon(
      icon: const Icon(Icons.place_outlined, size: 18),
      label: Text('${here['name']}'),
      onPressed: () async {
        final id = await showModalBottomSheet<int>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ListTile(title: Text('Working in', style: TextStyle(fontWeight: FontWeight.w700))),
                for (final p in places)
                  ListTile(
                    title: Text('${p['name']}'),
                    subtitle: Text('${p['kind']}'),
                    trailing: p['id'] == here['id'] ? const Icon(Icons.check) : null,
                    onTap: () => Navigator.pop(ctx, (p['id'] as num).toInt()),
                  ),
              ],
            ),
          ),
        );
        if (id == null) return;
        shop.snapshot['place'] = id;
        await app.db.saveShop(shop);
        app.session(shop)?.place = id;
        onChanged();
      },
    );
  }
}
