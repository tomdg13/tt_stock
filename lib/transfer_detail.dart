import 'package:flutter/material.dart';

import 'api.dart';
import 'widgets.dart';

/// List or table view, kept while the app is running.
bool _asTable = false;

/// Items of one transfer, with barcodes. Head Office can correct barcodes.
class TrfItems extends StatefulWidget {
  const TrfItems(
      {super.key,
      required this.trf,
      required this.items,
      required this.thumb,
      required this.onOpen});
  final Map<String, dynamic> trf;
  final List<Map<String, dynamic>> items;
  final Widget Function(String id) thumb;
  final void Function(String id, String name) onOpen;
  @override
  State<TrfItems> createState() => _TrfItemsState();
}

class _TrfItemsState extends State<TrfItems> {
  bool _isHq = false;
  Set<String> _tracked = {};
  final Map<String, List<String>> _codes = {};
  String? _error;

  String get _trfId => pick(widget.trf, ['id']);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(
          await Api.get('/stock/transfers/$_trfId/serials-info'));
      final codes = <String, List<String>>{};
      for (final r in asList(d['rows'])) {
        codes
            .putIfAbsent(pick(r, ['productId']), () => [])
            .add(pick(r, ['barcode']));
      }
      if (mounted) {
        setState(() {
          _isHq = d['isHq'] == true;
          _tracked = {for (final id in (d['tracked'] as List)) '$id'};
          _codes
            ..clear()
            ..addAll(codes);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  String _id(Map<String, dynamic> m) => pick(m, ['productId']);
  String _name(Map<String, dynamic> m) =>
      pick(m, ['productName', 'name', 'productId']);
  String _qty(Map<String, dynamic> m) => pick(m, ['qty', 'quantity']);
  String _barcodes(Map<String, dynamic> m) =>
      (_codes[_id(m)] ?? const <String>[]).join('\n');

  Widget? _edit(Map<String, dynamic> m) {
    if (_isHq == false || _tracked.contains(_id(m)) == false) return null;
    return IconButton(
      tooltip: 'ແກ້ໄຂ barcode',
      icon: const Icon(Icons.qr_code_2),
      onPressed: () async {
        final saved = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
                builder: (_) => _EditSerialsPage(
                    trfId: _trfId,
                    productId: _id(m),
                    name: _name(m),
                    poNo: pick(m, ['poNo']))));
        if (saved == true) _load();
      },
    );
  }

  Widget _list() => Column(children: [
        for (final e in widget.items.asMap().entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: () => widget.onOpen(_id(e.value), _name(e.value)),
            leading: widget.thumb(_id(e.value)),
            title: Text('${e.key + 1}. ${_name(e.value)}'),
            subtitle: Text([
              pick(e.value, ['poNo']),
              _barcodes(e.value),
            ].where((v) => v.isNotEmpty).join('\n')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('× ${_qty(e.value)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
              if (_edit(e.value) case final button?) button,
            ]),
          ),
      ]);

  Widget _table() => LayoutBuilder(
        builder: (c, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: DataTable(
              dataRowMaxHeight: double.infinity,
              columns: const [
                DataColumn(label: Text('#'), numeric: true),
                DataColumn(label: Text('ຮູບ')),
                DataColumn(label: Text('ຊື່ອາໄຫຼ່')),
                DataColumn(label: Text('PO')),
                DataColumn(label: Text('ຈຳນວນ'), numeric: true),
                DataColumn(label: Text('Barcode')),
                DataColumn(label: Text('')),
              ],
              rows: [
                for (final e in widget.items.asMap().entries)
                  DataRow(cells: [
                    DataCell(Text('${e.key + 1}')),
                    DataCell(Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: widget.thumb(_id(e.value)))),
                    DataCell(Text(_name(e.value)),
                        onTap: () =>
                            widget.onOpen(_id(e.value), _name(e.value))),
                    DataCell(Text(pick(e.value, ['poNo']))),
                    DataCell(Text(_qty(e.value))),
                    DataCell(SelectableText(_barcodes(e.value))),
                    DataCell(_edit(e.value) ?? const SizedBox()),
                  ]),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(
        alignment: Alignment.centerRight,
        child: IconButton(
          tooltip: _asTable ? 'ລາຍການ' : 'ຕາຕະລາງ',
          icon: Icon(_asTable ? Icons.view_list : Icons.table_chart_outlined),
          onPressed: () => setState(() => _asTable = !_asTable),
        ),
      ),
      if (error != null) Text('ໂຫຼດ barcode ບໍ່ໄດ້: $error'),
      _asTable ? _table() : _list(),
    ]);
  }
}

class _EditSerialsPage extends StatefulWidget {
  const _EditSerialsPage(
      {required this.trfId,
      required this.productId,
      required this.name,
      required this.poNo});
  final String trfId, productId, name, poNo;
  @override
  State<_EditSerialsPage> createState() => _EditSerialsPageState();
}

class _EditSerialsPageState extends State<_EditSerialsPage> {
  List<Map<String, dynamic>>? _rows;
  final _picked = <String>{};
  int _max = 0;
  String _q = '';
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = Map<String, dynamic>.from(await Api.get(
          '/stock/transfers/${widget.trfId}/serial-options?productId=${widget.productId}'));
      if (mounted) {
        setState(() {
          _max = int.tryParse('${d['qty']}') ?? 0;
          _rows = asList(d['rows']);
          _picked.addAll([for (final c in (d['selected'] as List)) '$c']);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.post('/stock/transfers/${widget.trfId}/serials', {
        'productId': int.parse(widget.productId),
        'barcodes': _picked.toList(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _row(
      {required Widget check,
      required String number,
      required String code,
      required String serial,
      required String po,
      required String state,
      bool header = false}) {
    final style =
        TextStyle(fontWeight: header ? FontWeight.w700 : FontWeight.normal);
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(color: Theme.of(context).dividerColor))),
      child: Row(children: [
        SizedBox(width: 48, child: check),
        SizedBox(width: 48, child: Text(number, style: style)),
        Expanded(flex: 3, child: Text(code, style: style)),
        Expanded(flex: 3, child: Text(serial, style: style)),
        Expanded(flex: 2, child: Text(po, style: style)),
        Expanded(flex: 2, child: Text(state, style: style)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _rows;
    final q = _q.trim().toLowerCase();
    final rows = (all ?? const <Map<String, dynamic>>[])
        .where((r) =>
            q.isEmpty ||
            '${pick(r, ['barcode'])} ${pick(r, ['serial'])} ${pick(r, [
                  'poNumber'
                ])}'
                .toLowerCase()
                .contains(q))
        .toList()
      ..sort((a, b) {
        final x = _picked.contains(pick(a, ['barcode'])) ? 0 : 1;
        final y = _picked.contains(pick(b, ['barcode'])) ? 0 : 1;
        return x - y;
      });
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
                hintText: 'ຄົ້ນຫາ Barcode / Serial / PO',
                prefixIcon: Icon(Icons.search)),
          ),
        ),
        Text('ເລືອກແລ້ວ ${_picked.length} / $_max'),
        if (widget.poNo.isNotEmpty) Text('PO ໃນໃບໂອນ: ${widget.poNo}'),
        if (error != null) Text(error),
        Expanded(
          child: all == null
              ? const Center(child: CircularProgressIndicator())
              : Column(children: [
                  _row(
                      check: const SizedBox(),
                      number: '#',
                      code: 'Barcode',
                      serial: 'Serial',
                      po: 'PO',
                      state: 'ສະຖານະ',
                      header: true),
                  Expanded(
                    child: ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (c, n) {
                        final code = pick(rows[n], ['barcode']);
                        final on = _picked.contains(code);
                        final toggle = on == false && _picked.length >= _max
                            ? null
                            : () => setState(() {
                                  if (on) {
                                    _picked.remove(code);
                                  } else {
                                    _picked.add(code);
                                  }
                                });
                        return InkWell(
                          onTap: toggle,
                          child: _row(
                              check: Checkbox(
                                  value: on,
                                  onChanged:
                                      toggle == null ? null : (_) => toggle()),
                              number: '${n + 1}',
                              code: code,
                              serial: pick(rows[n], ['serial']),
                              po: pick(rows[n], ['poNumber']),
                              state: pick(rows[n], ['state'])),
                        );
                      },
                    ),
                  ),
                ]),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy || all == null ? null : _save,
                child: const Text('ບັນທຶກ'),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
