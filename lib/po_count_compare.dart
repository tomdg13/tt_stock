import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

double? _n(dynamic v) => v == null ? null : double.tryParse('$v');

String _f(double? v) {
  if (v == null) return '-';
  final t = v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2).split('.');
  t[0] = t[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return t.join('.');
}

/// Choose a stock count, then compare it with the ticked POs.
Future<void> openPoCountCompare(BuildContext context, Set<String> pos) async {
  try {
    final audits = asList(await Api.get('/stock/audits?limit=100'));
    if (!context.mounted) return;
    final a = await showDialog<Map>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('ເລືອກການນັບ'),
        children: [
          if (audits.isEmpty)
            const Padding(
                padding: EdgeInsets.all(16), child: Text('ຍັງບໍ່ມີການນັບ')),
          for (final x in audits)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, x),
              child: Text(
                  '${x['countNo']} · ${x['branchName']} · ${x['status']}'),
            ),
        ],
      ),
    );
    if (a == null || !context.mounted) return;
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => PoCountPage(pos: {...pos}, audit: a)));
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
  }
}

class PoCountPage extends StatefulWidget {
  const PoCountPage({super.key, required this.pos, required this.audit});
  final Set<String> pos;
  final Map audit;
  @override
  State<PoCountPage> createState() => _PoCountPageState();
}

class _PoCountPageState extends State<PoCountPage> {
  late final Future<List<dynamic>> _data = Future.wait<dynamic>([
    Api.get('/stock/movements?type=purchase_in&limit=5000'),
    Api.get('/stock/audits/${widget.audit['id']}'),
  ]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('PO ທຽບ ${widget.audit['countNo']}')),
      body: FutureBuilder<List<dynamic>>(
        future: _data,
        builder: (_, s) {
          if (s.hasError) return Center(child: Text('${s.error}'));
          if (!s.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _report(s.data![0], s.data![1]);
        },
      ),
    );
  }

  Widget _report(dynamic moves, dynamic audit) {
    final lines = (audit['lines'] ?? audit['data']['lines']) as List;
    final count = {for (final l in lines) '${l['productId']}': l};

    // PO lines grouped by product
    final items = <String, Map<String, dynamic>>{};
    final seen = <String>{};
    for (final r in asList(moves)) {
      final po = '${r['poNo']}';
      if (!widget.pos.contains(po) || !seen.add('${r['id']}')) continue;
      final g = items.putIfAbsent(
          '${r['productId']}',
          () => {
                'name': '${r['productName']}',
                'qty': 0.0,
                'amt': 0.0,
                'cur': <String>{},
                'noPrice': false,
              });
      final q = _n(r['qtyChange']) ?? 0;
      final c = _n(r['unitCost']) ?? 0;
      g['qty'] = (g['qty'] as double) + q;
      if (c > 0) {
        g['amt'] = (g['amt'] as double) + q * c;
        (g['cur'] as Set<String>).add('${r['currency']}');
      } else {
        g['noPrice'] = true;
      }
    }

    final totals = <String, List<double>>{};
    var skipped = 0;
    final rows = <DataRow>[];
    for (final e in items.entries) {
      final g = e.value;
      final qty = g['qty'] as double;
      final curs = g['cur'] as Set<String>;
      // no money for missing price or mixed currencies
      final priced = curs.length == 1 && g['noPrice'] == false && qty != 0;
      final price = priced ? (g['amt'] as double) / qty : null;
      final sys = _n(count[e.key]?['systemQty']);
      final cnt = _n(count[e.key]?['countedQty']);
      final diff = sys == null || cnt == null ? null : cnt - sys;
      double? money(double? q) =>
          q == null || price == null ? null : q * price;
      if (price == null) {
        skipped++;
      } else {
        final t = totals.putIfAbsent(curs.first, () => [0, 0, 0]);
        t[0] += g['amt'] as double;
        if (diff != null) {
          t[1] += sys! * price;
          t[2] += cnt! * price;
        }
      }
      rows.add(DataRow(cells: [
        for (final v in [
          '${g['name']}',
          _f(qty),
          _f(sys),
          _f(cnt),
          _f(diff),
          _f(price),
          curs.join('/'),
          _f(money(qty)),
          _f(money(sys)),
          _f(money(cnt)),
          _f(money(diff)),
        ])
          DataCell(Text(v))
      ]));
    }

    const bold = TextStyle(fontWeight: FontWeight.w700);
    return ListView(padding: const EdgeInsets.all(12), children: [
      Text('PO: ${widget.pos.join(', ')}', style: bold),
      for (final t in totals.entries)
        Text(
            '${t.key}: ມູນຄ່າ PO ${_f(t.value[0])} | ນັບແລ້ວ: ລະບົບ '
            '${_f(t.value[1])}, ນັບຈິງ ${_f(t.value[2])}, '
            'ຕ່າງ ${_f(t.value[2] - t.value[1])}',
            style: bold),
      if (skipped > 0) Text('ບໍ່ຄິດມູນຄ່າ $skipped ລາຍການ (ບໍ່ມີລາຄາ ຫຼືຫຼາຍສະກຸນ)'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(columns: [
          for (final h in [
            'ອາໄຫຼ່', 'ຈຳນວນ PO', 'ລະບົບ', 'ນັບຈິງ', 'ຕ່າງ', 'ລາຄາ', 'ສະກຸນ',
            'ມູນຄ່າ PO', 'ມູນຄ່າລະບົບ', 'ມູນຄ່ານັບຈິງ', 'ມູນຄ່າຕ່າງ'
          ])
            DataColumn(label: Text(h))
        ], rows: rows),
      ),
    ]);
  }
}
