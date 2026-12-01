import 'package:flutter/material.dart';

import '../data/models.dart';
import '../input/category_field.dart';
import '../input/field_kind.dart';
import '../input/ks_field.dart';
import '../input/shown_fields.dart';
import '../state.dart';
import '../sync/families.dart';
import '../sync/push.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';
import 'family_levels.dart';

/// New family (family null) or Edit family, for a connected shop (VAR-24): one
/// product in sizes / colours / models, each variant a product of its own there.
/// The variants are made at once, so the shop has to be in reach.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({super.key, required this.shop, this.family});
  final Shop shop;
  final Map? family;
  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

String _path(List cats, Map n) {
  final byId = {for (final c in cats) (c as Map)['id']: c};
  final parts = [for (final id in (n['path'] as List? ?? [])) '${byId[id]?['name'] ?? ''}', '${n['name']}'];
  return parts.where((p) => p.isNotEmpty).join(' > ');
}

class _FamilyScreenState extends State<FamilyScreen> {
  Shop get s => widget.shop;
  Map? get f => widget.family;
  bool get editing => f != null;
  late final name = TextEditingController(text: '${f?['name'] ?? ''}');
  late final category = TextEditingController();
  late String unit = shopDefaultUnit(s);
  late final selling = TextEditingController(text: _money(f?['sellingPrice']));
  late final wholesale = TextEditingController(text: _money(f?['wholesalePrice']));
  late final cost = TextEditingController(text: _money(f?['costPrice']));
  late final barcode = TextEditingController(text: '${f?['barcode'] ?? ''}');
  late final List<LevelDraft> levels = f == null ? [LevelDraft()] : levelsOf(f!);
  bool busy = false;

  static String _money(Object? v) {
    final n = double.tryParse('${v ?? ''}') ?? 0;
    return n == 0 ? '' : (n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toStringAsFixed(2));
  }

  List get _cats => s.snapshot['categories'] as List? ?? const [];
  List<Map> get _units => [for (final u in (s.snapshot['units'] as List? ?? const [])) u as Map];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    loadHiddenFields(AppScope.of(context).store).then((_) => mounted ? setState(() {}) : null);
  }

  /// What's missing before the shop can make it; '' when it's ready.
  String get _missing {
    if (name.text.trim().isEmpty) return 'Give the family a name';
    if ((double.tryParse(selling.text.trim()) ?? 0) <= 0) return 'Type its selling price';
    if (levels.isEmpty) return 'Add a level (Size, Colour…)';
    for (final l in levels) {
      if (l.name.trim().isEmpty) return 'Name every level';
      if (l.values.isEmpty) return 'Give ${l.name.trim()} a value';
    }
    return '';
  }

  Future<void> save() async {
    final why = _missing;
    if (why.isNotEmpty) return toast(context, why, error: true);
    final app = AppScope.of(context);
    final c = app.session(s);
    if (c == null) return toast(context, 'Connect to ${s.name} first: its variants are made there at once', error: true);
    setState(() => busy = true);
    final fields = <String, Object?>{
      'name': name.text.trim(),
      'sellingPrice': selling.text.trim(),
      'wholesalePrice': wholesale.text.trim(),
      'costPrice': cost.text.trim(),
      'barcode': barcode.text.trim(),
    };
    final ok = await guard(context, () async {
      if (editing) {
        await saveFamily(c, f!, fields, levels);
      } else {
        await createFamily(c, {
          ...fields,
          'categoryId': await c.categoryPath(category.text.trim().isEmpty ? 'Uncategorized' : category.text), // as a product's push
          'unitId': await unitIdFor(c, app.db, s, unit),
          'taxRate': '',
          'supplierId': 0,
          'picture': '',
        }, levels);
      }
      s.snapshot['families'] = await readFamilies(c);
      await app.db.saveShop(s);
      return true;
    });
    if (!mounted) return;
    setState(() => busy = false);
    if (ok != true) return;
    app.pushed(s); // the new variants come in with the pull
    toast(context, editing ? '${fields['name']} saved in ${s.name}' : '${fields['name']}: ${expandLevels(levels).length} variants made in ${s.name}');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = KsTokens.of(context);
    final made = expandLevels(levels.where((l) => l.values.isNotEmpty).toList());
    final had = editing ? (f!['variants'] as List? ?? const []).length : 0;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit ${f!['name']}' : 'New family')),
      body: Narrow(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
          children: [
            Text(
              editing
                  ? 'A change here reaches every variant. Add values or a level; to remove one, use Edit family on the PC.'
                  : 'One product in sizes, colours or models: each one is its own product in ${s.name}, with its own stock and barcode.',
              style: TextStyle(fontSize: 13, color: c.mutedForeground),
            ),
            const SizedBox(height: 12),
            Section(
              title: 'Family',
              children: [
                KsField(label: 'Family name', controller: name, onChanged: (_) => setState(() {})),
                const SizedBox(height: 10),
                if (!editing) ...[
                  CategoryField(controller: category, paths: [for (final n in _cats) _path(_cats, n as Map)]),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _units.any((u) => '${u['abbreviation']}' == unit) ? unit : null,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: [for (final u in _units) DropdownMenuItem(value: '${u['abbreviation']}', child: Text('${u['name']} (${u['abbreviation']})'))],
                    onChanged: (v) => setState(() => unit = v ?? unit),
                  ),
                  const SizedBox(height: 10),
                ],
                KsField(
                  label: 'Family barcode (optional)',
                  controller: barcode,
                  kind: FieldKind.barcode,
                  helper: "Only when the maker prints one code for every variant",
                ),
              ],
            ),
            const SizedBox(height: 12),
            Section(
              title: 'Prices',
              children: [
                Text('Every variant sells at this; give one its own price on its page.', style: TextStyle(fontSize: 12.5, color: c.mutedForeground)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: KsField(label: 'Cost', controller: cost, kind: FieldKind.number),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: KsField(label: 'Selling price', controller: selling, kind: FieldKind.number, onChanged: (_) => setState(() {})),
                    ),
                  ],
                ),
                if (!hiddenFields.value.contains('Wholesale price')) ...[
                  const SizedBox(height: 10),
                  KsField(label: 'Wholesale price', controller: wholesale, kind: FieldKind.number),
                ],
              ],
            ),
            const SizedBox(height: 12),
            LevelsEditor(levels: levels, editing: editing, onChanged: () => setState(() {})),
            const SizedBox(height: 12),
            if (made.isNotEmpty)
              Section(
                title: editing && made.length > had ? '${made.length} variants (${made.length - had} new)' : '${made.length} variants',
                children: [
                  for (final v in made.take(30)) Text(variantName(name.text, v), style: const TextStyle(fontSize: 13.5)),
                  if (made.length > 30) Text('and ${made.length - 30} more', style: TextStyle(fontSize: 13, color: c.mutedForeground)),
                ],
              ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: busy ? null : save,
        backgroundColor: c.brand,
        foregroundColor: c.brandForeground,
        icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.cloud_upload_rounded),
        label: Text(editing ? 'Save in ${s.name}' : 'Make ${made.length} variants in ${s.name}'),
      ),
    );
  }
}
