import 'package:flutter/material.dart';

class DashEntry {
  const DashEntry(this.icon, this.label, this.color, this.onTap);
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
}

class _Group {
  const _Group(this.label, this.icon, this.color, this.items);
  final String label;
  final IconData icon;
  final Color color;
  final List<String> items;
}

const _groups = <_Group>[
  _Group('ສະຕັອກ', Icons.inventory_2_outlined, Colors.deepOrange,
      ['ຄົ້ນຫາ', 'ນັບສະຕັອກ', 'ໂອນສາຂາ']),
  _Group('ເບີກ ແລະ ຕູ້ ATM', Icons.atm, Colors.pink,
      ['ໃບເບີກອາໄຫຼ່', 'ຖ່າຍຮູບເລກຕູ້ ATM']),
  _Group('ຈັດຊື້', Icons.shopping_cart_outlined, Colors.teal,
      ['ຄາດການຊື້ອາໄຫຼ່', 'ງົບປະມານ']),
];

class DashGroups extends StatelessWidget {
  const DashGroups(this.entries, {super.key});
  final List<DashEntry> entries;

  Widget _tile(BuildContext context, DashEntry e, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: cs.surface,
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Icon(e.icon,
              size: 30,
              color: cs.brightness == Brightness.dark
                  ? Color.alphaBlend(
                      Colors.white.withValues(alpha: 0.28), e.color)
                  : e.color),
        ),
        const SizedBox(height: 8),
        Text(e.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13)),
      ]),
    );
  }

  void _open(BuildContext context, String title, List<DashEntry> items) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 16, children: [
              for (final e in items)
                SizedBox(
                    width: 96,
                    child: _tile(sheet, e, () {
                      Navigator.pop(sheet);
                      e.onTap();
                    })),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tiles = <Widget>[];
    final used = <String>{};
    for (final g in _groups) {
      final items = entries.where((e) => g.items.contains(e.label)).toList();
      used.addAll(g.items);
      if (items.isEmpty) continue;
      if (items.length == 1) {
        tiles.add(_tile(context, items.first, items.first.onTap));
        continue;
      }
      tiles.add(_tile(context, DashEntry(g.icon, g.label, g.color, () {}),
          () => _open(context, g.label, items)));
    }
    for (final e in entries) {
      if (used.contains(e.label)) continue;
      tiles.add(_tile(context, e, e.onTap));
    }
    final wide = MediaQuery.of(context).size.width >= 600;
    return GridView(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: wide ? 150 : 80,
        mainAxisExtent: 118,
        mainAxisSpacing: 12,
      ),
      padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
      children: tiles,
    );
  }
}
