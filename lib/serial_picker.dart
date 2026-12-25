import 'package:flutter/material.dart';

import 'api.dart';
import 'pages.dart';
import 'widgets.dart';

/// Asks for barcodes for every full part that is tracked as a terminal.
/// Sets each such line's qty to the number picked.
/// Returns productId -> barcodes, or null when the user backs out.
Future<Map<String, List<String>>?> pickSerials(
    BuildContext context, List<Line> lines, dynamic fromBranchId) async {
  final result = <String, List<String>>{};
  for (final l in lines) {
    if (pick(l.product, ['partType']) == 'PARTIAL') continue;
    final id = '${l.product['id']}';
    final d = Map<String, dynamic>.from(await Api.get(
        '/stock/transfer-serials/available?productId=$id&fromBranchId=$fromBranchId'));
    if (d['required'] != true) continue;
    final name = pick(l.product, ['name', 'productName']);
    if (result.containsKey(id)) throw 'ມີ $name ຊ້ຳ 2 ແຖວ ກະລຸນາລວມກ່ອນ';
    final rows = asList(d['rows']);
    if (rows.isEmpty) throw 'ບໍ່ມີ barcode ທີ່ພ້ອມໂອນສຳລັບ $name';
    if (context.mounted == false) return null;
    final codes = await Navigator.push<List<String>>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                _SerialPickPage(name: name, wanted: l.qty, rows: rows)));
    if (codes == null) return null;
    l.qty = codes.length;
    result[id] = codes;
  }
  return result;
}

class _SerialPickPage extends StatefulWidget {
  const _SerialPickPage(
      {required this.name, required this.wanted, required this.rows});
  final String name;
  final int wanted;
  final List<Map<String, dynamic>> rows;
  @override
  State<_SerialPickPage> createState() => _SerialPickPageState();
}

class _SerialPickPageState extends State<_SerialPickPage> {
  final _picked = <String>{};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final rows = widget.rows
        .where((r) =>
            q.isEmpty ||
            '${pick(r, ['barcode'])} ${pick(r, ['serial'])} ${pick(r, [
                  'model'
                ])}'
                .toLowerCase()
                .contains(q))
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
                hintText: 'ຄົ້ນຫາ Barcode / Serial / ຮຸ່ນ',
                prefixIcon: Icon(Icons.search)),
          ),
        ),
        Text('ເລືອກແລ້ວ ${_picked.length} (ຈຳນວນທີ່ໃສ່ໄວ້ ${widget.wanted})'),
        Expanded(
          child: ListView(children: [
            for (final r in rows)
              CheckboxListTile(
                value: _picked.contains(pick(r, ['barcode'])),
                title: Text(pick(r, ['barcode'])),
                subtitle: Text([
                  pick(r, ['serial']),
                  pick(r, ['model']),
                ].where((v) => v.isNotEmpty).join(' • ')),
                onChanged: (v) => setState(() {
                  final code = pick(r, ['barcode']);
                  if (v == true) {
                    _picked.add(code);
                  } else {
                    _picked.remove(code);
                  }
                }),
              ),
          ]),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _picked.isEmpty
                    ? null
                    : () => Navigator.pop(context, _picked.toList()),
                child: Text('ຢືນຢັນ ${_picked.length} ອັນ'),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
