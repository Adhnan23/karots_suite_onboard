import 'package:flutter/material.dart';

import '../data/models.dart';

/// Where a batch goes, when the shop keeps stock in two or more places (Suite LOC-25). Starts at the place picked
/// last on this phone; a pick is remembered for the next batch. Nothing shows with one place.
class PlaceField extends StatelessWidget {
  const PlaceField({super.key, required this.shop, required this.value, required this.onChanged});
  final Shop shop;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final ps = shop.places;
    if (ps.length < 2) return const SizedBox.shrink();
    return DropdownButtonFormField<int>(
      initialValue: ps.any((p) => p['id'] == value) ? value : shop.workPlace,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Place', prefixIcon: Icon(Icons.place_outlined)),
      items: [
        for (final p in ps)
          DropdownMenuItem(
            value: (p['id'] as num).toInt(),
            child: Text('${p['name']}', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (id) {
        if (id == null) return;
        shop.snapshot['place'] = id; // the next batch starts here; saved with the shop
        onChanged(id);
      },
    );
  }
}
