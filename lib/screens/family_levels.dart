import 'package:flutter/material.dart';

import '../sync/families.dart';
import '../theme/tokens.dart';
import '../ui/kit.dart';

/// A family's levels on the phone (Size, Colour, Model…): each level's values as
/// chips, typed in one by one, and — from the second level on — what one value of
/// the level before has differently (VAR-2: leaves a shared one out, has its own).
/// Editing a family, what's already there stays (removing is on the PC's Edit family).
class LevelsEditor extends StatefulWidget {
  const LevelsEditor({super.key, required this.levels, required this.onChanged, this.editing = false});
  final List<LevelDraft> levels;
  final VoidCallback onChanged;
  final bool editing;
  @override
  State<LevelsEditor> createState() => _LevelsEditorState();
}

class _LevelsEditorState extends State<LevelsEditor> {
  List<LevelDraft> get levels => widget.levels;
  final _parent = <int, String?>{}; // per level: the parent whose own values show

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  /// The values a level's parents can be: every value of the level before.
  List<String> _parents(int i) {
    final seen = <String>{};
    return [
      for (final path in expandLevels(levels.sublist(0, i)))
        if (seen.add(path.last)) path.last,
    ];
  }

  Widget _chips(LevelDraft l, List<String> values, {String? parent}) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final v in values)
        InputChip(
          label: Text(v),
          onDeleted: widget.editing && !l.isNew(v, parent: parent)
              ? null
              : () {
                  (parent == null ? l.values : l.own[parent]!.values).remove(v);
                  _changed();
                },
        ),
    ],
  );

  final _boxes = <String, TextEditingController>{}; // one per add box, so a redraw keeps what's typed

  @override
  void dispose() {
    for (final c in _boxes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _adder(String key, String hint, bool Function(String) add) {
    final ctl = _boxes.putIfAbsent(key, TextEditingController.new);
    void go() {
      if (add(ctl.text)) _changed();
      ctl.clear();
    }

    return TextField(
      controller: ctl,
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => go(),
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        suffixIcon: IconButton(tooltip: 'Add', icon: const Icon(Icons.add_rounded), onPressed: go),
      ),
    );
  }

  Widget _level(int i) {
    final c = KsTokens.of(context);
    final l = levels[i];
    final parents = i == 0 ? const <String>[] : _parents(i);
    final parent = parents.contains(_parent[i]) ? _parent[i] : null;
    final o = parent == null ? null : l.own[parent];
    return Section(
      title: 'Level ${i + 1}',
      children: [
        Row(
          children: [
            Expanded(
              child: TextFormField(
                key: ObjectKey(l), // a removed level above doesn't hand its name to this one
                initialValue: l.name,
                enabled: !widget.editing || l.id == 0,
                decoration: InputDecoration(labelText: 'Level ${i + 1} name', hintText: i == 0 ? 'Size, Model…' : 'Colour, Flavour…'),
                onChanged: (v) {
                  l.name = v;
                  widget.onChanged();
                },
              ),
            ),
            if (!widget.editing || l.id == 0)
              IconButton(
                tooltip: 'Remove this level',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () {
                  levels.removeAt(i);
                  _changed();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.editing && l.id == 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              "The first value is what the variants there now have; the others make new ones.",
              style: TextStyle(fontSize: 12.5, color: c.mutedForeground),
            ),
          ),
        _chips(l, l.values),
        const SizedBox(height: 6),
        _adder('${identityHashCode(l)}', l.name.trim().isEmpty ? 'Add a value' : 'Add a ${l.name.trim().toLowerCase()}', (v) => l.add(v)),
        if (parents.isNotEmpty) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: parent,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Different for one ${levels[i - 1].name.trim().isEmpty ? 'value' : levels[i - 1].name.trim().toLowerCase()}?',
            ),
            items: [
              const DropdownMenuItem(value: null, child: Text('No — every one has these')),
              for (final p in parents) DropdownMenuItem(value: p, child: Text('$p has its own')),
            ],
            onChanged: (v) => setState(() => _parent[i] = v),
          ),
          if (parent != null) ...[
            const SizedBox(height: 8),
            Text('$parent has', style: TextStyle(fontSize: 13, color: c.mutedForeground)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final v in l.values)
                  FilterChip(
                    label: Text(v),
                    selected: !(o?.skip.contains(v) ?? false),
                    // Leaving a shared value out is on the PC once the family is made.
                    onSelected: widget.editing && l.id != 0
                        ? null
                        : (on) {
                            final d = l.own.putIfAbsent(parent, OwnDraft.new);
                            on ? d.skip.remove(v) : d.skip.add(v);
                            _changed();
                          },
                  ),
              ],
            ),
            if (o != null && o.values.isNotEmpty) ...[const SizedBox(height: 6), _chips(l, o.values, parent: parent)],
            const SizedBox(height: 6),
            _adder('${identityHashCode(l)}|$parent', 'Add one only $parent has', (v) => l.add(v, parent: parent)),
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < levels.length; i++) ...[_level(i), const SizedBox(height: 12)],
      OutlinedButton.icon(
        onPressed: () {
          levels.add(LevelDraft());
          _changed();
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(levels.isEmpty ? 'Add a level (Size, Colour…)' : 'Add another level'),
      ),
    ],
  );
}
