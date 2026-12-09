import 'package:flutter/material.dart';
import 'api.dart';

class CountComparePage extends StatefulWidget {
  const CountComparePage({super.key, required this.ids});
  final List<String> ids;
  @override
  State<CountComparePage> createState() => _CountComparePageState();
}

class _CountComparePageState extends State<CountComparePage> {
  late final Future<List<Map>> _data = Future.wait(widget.ids.map((id) async {
    dynamic d = await Api.get('/stock/audits/$id');
    if (d['lines'] == null) d = d['data'];
    return d as Map;
  }));

  double? _n(dynamic v) => v == null ? null : double.tryParse('$v');

  String _f(double? v) {
    if (v == null) return '-';
    final t = v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2).split('.');
    t[0] = t[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return t.join('.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ທຽບການນັບ')),
      body: FutureBuilder<List<Map>>(
        future: _data,
        builder: (_, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _report(snap.data!);
        },
      ),
    );
  }

  Widget _report(List<Map> audits) {
    final products = <String, Map>{};
    final byAudit = <Map<String, Map>>[];
    final totals = <String>[];
    for (final a in audits) {
      final m = <String, Map>{};
      final sum = <String, List<double>>{};
      var noPrice = 0;
      var left = 0;
      for (final l in a['lines'] as List) {
        final id = '${l['productId']}';
        m[id] = l as Map;
        products[id] = l;
        final c = _n(l['countedQty']);
        final price = _n(l['unitCost']);
        if (c == null) left++;
        if (price == null) {
          noPrice++;
          continue;
        }
        final t = sum.putIfAbsent('${l['currency'] ?? '?'}', () => [0, 0, 0]);
        final sys = (_n(l['systemQty']) ?? 0) * price;
        t[0] += sys;
        if (c != null) {
          t[1] += sys;
          t[2] += c * price;
        }
      }
      byAudit.add(m);
      totals.add('${a['countNo']}  (ຍັງບໍ່ນັບ $left, ບໍ່ມີລາຄາ $noPrice)');
      for (final e in sum.entries) {
        final v = e.value;
        totals.add('${e.key}: ລະບົບທັງໝົດ ${_f(v[0])} | ສະເພາະທີ່ນັບແລ້ວ: '
            'ລະບົບ ${_f(v[1])}, ນັບຈິງ ${_f(v[2])}, ຕ່າງ ${_f(v[2] - v[1])}');
      }
    }

    final cols = <String>['ອາໄຫຼ່', 'ລາຄາ', 'ສະກຸນ'];
    for (final a in audits) {
      final no = audits.length > 1 ? '\n${a['countNo']}' : '';
      for (final h in [
        'ລະບົບ',
        'ນັບຈິງ',
        'ຕ່າງ',
        'ມູນຄ່າລະບົບ',
        'ມູນຄ່ານັບຈິງ',
        'ມູນຄ່າຕ່າງ'
      ]) {
        cols.add('$h$no');
      }
    }

    final rows = products.entries.map((e) {
      final price = _n(e.value['unitCost']);
      final cells = <String>[
        '${e.value['productName']}',
        _f(price),
        '${e.value['currency'] ?? '-'}'
      ];
      for (final m in byAudit) {
        final s = _n(m[e.key]?['systemQty']);
        final c = _n(m[e.key]?['countedQty']);
        final d = s == null || c == null ? null : c - s;
        double? money(double? q) =>
            q == null || price == null ? null : q * price;
        cells.addAll([s, c, d, money(s), money(c), money(d)].map(_f));
      }
      return DataRow(cells: [for (final t in cells) DataCell(Text(t))]);
    }).toList();

    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final t in totals)
        Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
            columns: [for (final c in cols) DataColumn(label: Text(c))],
            rows: rows),
      ),
    ]);
  }
}
