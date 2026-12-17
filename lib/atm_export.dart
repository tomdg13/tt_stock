import 'package:flutter/material.dart';
import 'api.dart';
import 'po_excel.dart';
import 'widgets.dart';

/// Export all active ATMs with their terminals (one column per type, repeated
/// up to the max count of that type found in any ATM).
Future<void> exportAtmTerminalsExcel(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final atms = asList(await Api.get('/atms?limit=500'))
        .map((e) => Map<String, dynamic>.from(e))
        .where(
            (a) => pick(a, ['atmStatus', 'status']).toLowerCase() == 'active')
        .toList();
    final terms = asList(await Api.get('/terminals?limit=5000'))
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final modelName = <String, String>{};
    try {
      for (final e in asList(await Api.get('/models'))) {
        final m = Map<String, dynamic>.from(e);
        final lg = pick(m, ['legacyName']).trim().toLowerCase();
        if (lg.isNotEmpty) modelName[lg] = pick(m, ['name']);
      }
    } catch (_) {}

    final byAtm = <String, Map<String, List<String>>>{};
    final maxOf = <String, int>{};
    for (final t in terms) {
      final aid = pick(t, ['atmId']);
      if (aid.isEmpty) continue;
      final ty = pick(t, ['typeName']).isEmpty ? '-' : pick(t, ['typeName']);
      final lg = pick(t, ['model']).trim().toLowerCase();
      final mn = modelName[lg] ?? pick(t, ['model']);
      final bc = pick(t, ['barcode']);
      final cell = mn.isEmpty ? bc : '$bc($mn)';
      final l = byAtm.putIfAbsent(aid, () => {}).putIfAbsent(ty, () => []);
      l.add(cell);
      if (l.length > (maxOf[ty] ?? 0)) maxOf[ty] = l.length;
    }
    final types = maxOf.keys.toList()..sort();
    final head = <Object>[
      'ATM ID',
      'ATM Location',
      'ATM Brand',
      'ATM Model',
      'ATM Serial Number',
      for (final ty in types)
        if (maxOf[ty] == 1)
          ty
        else
          for (var i = 1; i <= maxOf[ty]!; i++) '$ty $i',
    ];
    final rows = <List<Object>>[head];
    for (final a in atms) {
      final id = pick(a, ['atmId']);
      final mine = byAtm[id] ?? const <String, List<String>>{};
      final v = pick(a, ['atmVersion']).trim().toLowerCase();
      rows.add(<Object>[
        id,
        pick(a, ['atmLocation', 'location']),
        pick(a, ['atmType']),
        modelName[v] ?? pick(a, ['atmVersion']),
        pick(a, ['serialAtm']),
        for (final ty in types)
          for (var i = 0; i < maxOf[ty]!; i++)
            (mine[ty] != null && i < mine[ty]!.length) ? mine[ty]![i] : '',
      ]);
    }
    final tn = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    await sharePoXlsx(
      fileName:
          'ATM_terminals_${two(tn.month)}${two(tn.day)}_${two(tn.hour)}${two(tn.minute)}.xlsx',
      rows: rows,
      boldRows: {0},
      widths: [14, 28, 10, 12, 18, for (var i = 5; i < head.length; i++) 26],
    );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Export ບໍ່ສຳເລັດ: $e')));
  }
}
