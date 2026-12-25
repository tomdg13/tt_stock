import 'package:flutter/material.dart';

import 'api.dart';
import 'pages.dart';
import 'widgets.dart';

/// Barcodes for one line. Returns [] when the part has no barcodes,
/// null when the user backs out. Sets the line's qty to the number picked.
Future<List<String>?> _pickLine(
    BuildContext context, Line l, dynamic fromBranchId) async {
  if (pick(l.product, ['partType']) == 'PARTIAL') return [];
  final id = '${l.product['id']}';
  final d = Map<String, dynamic>.from(await Api.get(
      '/stock/transfer-serials/available?productId=$id&fromBranchId=$fromBranchId'));
  if (d['required'] != true) return [];
  final name = pick(l.product, ['name', 'productName']);
  final rows = asList(d['rows']);
  if (rows.isEmpty) throw 'ບໍ່ມີ barcode ທີ່ພ້ອມໂອນສຳລັບ $name';
  if (context.mounted == false) return null;
  final codes = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
          builder: (_) => _SerialPickPage(
              name: name, wanted: l.qty, rows: rows, initial: l.serials)));
  if (codes == null) return null;
  l.serials = codes;
  l.qty = codes.length;
  return codes;
}

/// Called when a part is added to a transfer. False means do not add it.
Future<bool> addSerials(BuildContext context, Line line, dynamic fromBranchId,
    List<Line> lines) async {
  if (fromBranchId == null) return true;
  try {
    final codes = await _pickLine(context, line, fromBranchId);
    if (codes == null) return false;
    if (codes.isNotEmpty &&
        lines.any((x) => '${x.product['id']}' == '${line.product['id']}')) {
      throw 'ມີອາໄຫຼ່ນີ້ແລ້ວ ກະລຸນາລຶບແຖວເກົ່າກ່ອນ';
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
    return false;
  }
}

/// Called on save. Returns productId -> barcodes, or null when backed out.
Future<Map<String, List<String>>?> pickSerials(
    BuildContext context, List<Line> lines, dynamic fromBranchId) async {
  final result = <String, List<String>>{};
  for (final l in lines) {
    var codes = l.serials;
    if (codes.isEmpty || codes.length != l.qty) {
      if (context.mounted == false) return null;
      final picked = await _pickLine(context, l, fromBranchId);
      if (picked == null) return null;
      codes = picked;
    }
    if (codes.isEmpty) continue;
    final id = '${l.product['id']}';
    if (result.containsKey(id)) throw 'ມີອາໄຫຼ່ຊ້ຳ 2 ແຖວ ກະລຸນາລຶບອອກ 1 ແຖວ';
    result[id] = codes;
  }
  return result;
}

class _SerialPickPage extends StatefulWidget {
  const _SerialPickPage(
      {required this.name,
      required this.wanted,
      required this.rows,
      required this.initial});
  final List<String> initial;
  final String name;
  final int wanted;
  final List<Map<String, dynamic>> rows;
  @override
  State<_SerialPickPage> createState() => _SerialPickPageState();
}

class _SerialPickPageState extends State<_SerialPickPage> {
  late final _picked = <String>{
    for (final r in widget.rows)
      if (widget.initial.contains(pick(r, ['barcode']))) pick(r, ['barcode'])
  };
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
