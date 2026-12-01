import '../data/models.dart';
import '../suite/client.dart';
import 'match.dart';

// Product families (sizes, colours, models — the Suite's VAR rules): a family's
// variants are ordinary products in the shop; the family adds their levels and
// values. Onboard and Karots Shelf make and change them as the back office does
// (VAR-24), and keep each shop's families in its snapshot ('families').

/// The shop's families, each in full (levels, values, variants). A Suite from
/// before families, or one that doesn't let Shelf read them yet, gives none.
Future<List<Map>> readFamilies(SuiteClient c) async {
  try {
    final list = await c.get('/admin/families') as List;
    return [for (final f in list) await c.get('/admin/families/${(f as Map)['id']}') as Map];
  } on SuiteError catch (e) {
    if (e.status == 404 || e.status == 403) return [];
    rethrow;
  }
}

/// The families from the shop's last pull.
List<Map> familiesOf(Shop s) => [for (final f in (s.snapshot['families'] as List? ?? const [])) f as Map];

/// The family a shop product is a variant of, and its entry there; null for a product on its own.
({Map family, Map variant})? variantOf(Shop s, int remoteId) {
  for (final f in familiesOf(s)) {
    for (final v in (f['variants'] as List? ?? const [])) {
      if ((v as Map)['productId'] == remoteId) return (family: f, variant: v);
    }
  }
  return null;
}

/// The family whose own barcode this is (a maker's one code for every variant).
Map? familyByBarcode(Shop s, String code) {
  final t = code.trim();
  if (t.isEmpty) return null;
  return familiesOf(s).where((f) => '${f['barcode'] ?? ''}' == t).firstOrNull;
}

/// A level being made on the phone: its name, the values every parent has, and
/// what one parent (a value of the level before) has differently — shared values
/// it leaves out, and its own extra ones (VAR-2: "the iPhone has Gold, not Blue").
class LevelDraft {
  LevelDraft({this.name = '', List<String>? values, Map<String, OwnDraft>? own, this.id = 0}) : values = values ?? [], own = own ?? {};
  String name;
  final List<String> values;
  final Map<String, OwnDraft> own; // by the parent value's text

  /// Editing a family: the level's id there (0 = a level being added), and each
  /// value already there (by its parent's text, '' = shared, and its own: the shop's value).
  final int id;
  final Map<String, Map> had = {};
  static String _k(String? parent, String text) => '${parent ?? ''}\u0000$text';
  bool isNew(String value, {String? parent}) => !had.containsKey(_k(parent, value));
  Map? hadValue(String value, {String? parent}) => had[_k(parent, value)];

  /// A value's id in the shop, under any parent (a parent for the next level).
  int? idOf(String text) {
    for (final e in had.entries) {
      if (e.key.endsWith('\u0000$text')) return (e.value['id'] as num).toInt();
    }
    return null;
  }

  /// Adds a value once (case doesn't make a new one); false when it was already there.
  bool add(String v, {String? parent}) {
    final t = v.trim();
    if (t.isEmpty) return false;
    final list = parent == null ? values : own.putIfAbsent(parent, OwnDraft.new).values;
    if (list.any((x) => normName(x) == normName(t))) return false;
    list.add(t);
    return true;
  }

  /// The values a parent ends up with: the shared ones it keeps, then its own.
  List<String> valuesFor(String? parent) {
    final o = parent == null ? null : own[parent];
    return [
      for (final v in values)
        if (o == null || !o.skip.contains(v)) v,
      ...?o?.values,
    ];
  }

  Map<String, Object?> toJson() => {
    'name': name.trim(),
    'values': values,
    'own': [
      for (final e in own.entries)
        if (e.value.skip.isNotEmpty || e.value.values.isNotEmpty) {'parent': e.key, 'skip': e.value.skip.toList(), 'values': e.value.values},
    ],
  };
}

/// A shop's family as levels to edit: its values, each parent's own ones and the
/// shared ones it leaves out, all marked as already there.
List<LevelDraft> levelsOf(Map family) {
  final out = <LevelDraft>[];
  final levels = [for (final l in (family['levels'] as List? ?? const [])) l as Map]..sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
  Map<int, String> prev = {};
  for (final l in levels) {
    final d = LevelDraft(name: '${l['name']}', id: (l['id'] as num).toInt());
    final here = <int, String>{};
    for (final v in (l['values'] as List? ?? const [])) {
      final m = v as Map;
      final text = '${m['text']}', parent = (m['parentId'] as num? ?? 0).toInt();
      here[(m['id'] as num).toInt()] = text;
      if (parent == 0) {
        d.values.add(text);
        d.had[LevelDraft._k(null, text)] = m;
      } else if (prev[parent] != null) {
        d.own.putIfAbsent(prev[parent]!, OwnDraft.new).values.add(text);
        d.had[LevelDraft._k(prev[parent], text)] = m;
      }
    }
    for (final k in (l['skips'] as List? ?? const [])) {
      final m = k as Map;
      final parent = prev[(m['parentId'] as num).toInt()], value = here[(m['valueId'] as num).toInt()];
      if (parent != null && value != null) d.own.putIfAbsent(parent, OwnDraft.new).skip.add(value);
    }
    out.add(d);
    prev = here;
  }
  return out;
}

class OwnDraft {
  final Set<String> skip = {};
  final List<String> values = [];
}

/// Every variant the levels make, each as its values in level order (the Suite's
/// Expand): what New family will make, for its preview and count.
List<List<String>> expandLevels(List<LevelDraft> levels) {
  var out = <List<String>>[[]];
  for (final l in levels) {
    out = [
      for (final path in out)
        for (final v in l.valuesFor(path.isEmpty ? null : path.last)) [...path, v],
    ];
  }
  return levels.isEmpty ? [] : out;
}

/// What the Suite names a variant (VAR-1): the family's name and its values.
String variantName(String family, List<String> values) => [family.trim(), ...values].join(' ');

/// The family's own fields as the Suite takes them (FamilyRequest), from what it
/// has and what was changed here; levels only on a new one.
Map<String, Object?> familyBody(Map had, Map<String, Object?> changed) => {
  for (final k in [
    'name',
    'categoryId',
    'unitId',
    'taxRate',
    'supplierId',
    'hasExpiry',
    'trackSerial',
    'warrantyMonths',
    'picture',
    'sellingPrice',
    'wholesalePrice',
    'costPrice',
    'barcode',
  ])
    k: had[k],
  ...changed,
};

/// New family in the shop (VAR-24): its variants are made there at once. Its id.
Future<int> createFamily(SuiteClient c, Map<String, Object?> fields, List<LevelDraft> levels) async {
  final r = await c.post('/admin/families', {
    ...fields,
    'levels': [for (final l in levels) l.toJson()],
  }) as Map;
  return (r['id'] as num).toInt();
}

Map<String, Object?> _edit(Map v) => {'id': v['id'], 'text': v['text'], 'price': v['price'] ?? '', 'whole': v['whole'] ?? '', 'cost': v['cost'] ?? ''};

/// One set of values (a level's shared ones, or one parent's own): what's there
/// kept as it is (its prices too), the new ones added.
Future<void> _putValues(SuiteClient c, int family, LevelDraft l, int levelId, {String? parent, int parentId = 0}) async {
  final list = parent == null ? l.values : l.own[parent]?.values ?? const <String>[];
  if (!list.any((v) => l.isNew(v, parent: parent))) return;
  await c.put('/admin/families/$family/levels/$levelId/values', {
    'parentId': parentId,
    'values': [
      for (final v in list)
        l.hadValue(v, parent: parent) == null ? {'id': 0, 'text': v, 'price': '', 'whole': '', 'cost': ''} : _edit(l.hadValue(v, parent: parent)!),
    ],
  });
}

/// Saves Edit family: its fields, then values added to its levels (a parent's own
/// too), then levels added at the end — the first value of a new level is what the
/// variants there now take (VAR-10). Values and levels are only ever added here.
Future<Map> saveFamily(SuiteClient c, Map family, Map<String, Object?> fields, List<LevelDraft> levels) async {
  final id = (family['id'] as num).toInt();
  await c.put('/admin/families/$id', familyBody(family, fields));
  for (final (i, l) in levels.indexed) {
    var levelId = l.id;
    if (levelId == 0) {
      if (l.values.isEmpty) continue;
      await c.post('/admin/families/$id/levels', {'name': l.name.trim(), 'value': l.values.first});
      final now = await c.get('/admin/families/$id') as Map;
      levelId = ((now['levels'] as List).cast<Map>().reduce((a, b) => (a['position'] as num) > (b['position'] as num) ? a : b)['id'] as num).toInt();
      final made = levelsOf(now).last;
      l.had.addAll(made.had);
    }
    await _putValues(c, id, l, levelId);
    if (i == 0) continue;
    for (final parent in l.own.keys) {
      final pid = levels[i - 1].idOf(parent);
      if (pid != null) await _putValues(c, id, l, levelId, parent: parent, parentId: pid);
    }
  }
  return await c.get('/admin/families/$id') as Map;
}
