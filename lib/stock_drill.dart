// Stock drill-down: Brand > Model > products (qty, min, low flag, branch, bin).
// Data: GET /stock/overview (one row per product x model x branch).
import 'type_image.dart';
import 'product_images.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'terminal_history.dart';
import 'theme.dart';
import 'widgets.dart';

const _kNoBrand = '(ບໍ່ມີ Brand)';
const _kNoModel = '(ບໍ່ມີຮຸ່ນ)';

double _n(Map<String, dynamic> r, String k) =>
    double.tryParse(pick(r, [k])) ?? 0;

String _fmt(double v) {
  final neg = v < 0;
  final a = v.abs();
  final s =
      a == a.roundToDouble() ? a.round().toString() : a.toStringAsFixed(2);
  final parts = s.split('.');
  parts[0] =
      parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return (neg ? '-' : '') + parts.join('.');
}

String _brandOf(Map<String, dynamic> r) {
  final v = pick(r, ['brandName']);
  return v.isEmpty ? _kNoBrand : v;
}

String _modelOf(Map<String, dynamic> r) {
  final v = pick(r, ['modelName']);
  return v.isEmpty ? _kNoModel : v;
}

bool _isLow(Map<String, dynamic> r) {
  final mn = _n(r, 'minStock');
  return mn > 0 && _n(r, 'qty') < mn;
}

class _Agg {
  final products = <String>{};
  final qty = <String, double>{};
  final low = <String>{};
  double get total => qty.values.fold(0.0, (a, b) => a + b);
}

class StockDrill extends StatefulWidget {
  const StockDrill({super.key});
  @override
  State<StockDrill> createState() => _StockDrillState();
}

class _StockDrillState extends State<StockDrill> {
  final _q = TextEditingController();
  bool _low = false;
  String? _brand;
  String? _model;
  String? _branchSel; // branch filter, null = all branches
  int _view = 2; // 0 = list, 1 = table, 2 = group (brand > model > product)
  late Future<dynamic> _f = Api.get('/stock/overview');

  void _reload() => setState(() {
        _f = Api.get('/stock/overview');
      });

  Map<String, String> _pimg = {};

  @override
  void initState() {
    super.initState();
    _loadPimg();
  }

  Future<void> _loadPimg() async {
    try {
      final d = await Api.get('/products?limit=500');
      final m = <String, String>{};
      for (final e in asList(d)) {
        final img = pick(e, ['imageUrl', 'image', 'photo']);
        final id = pick(e, ['id', 'productId']);
        if (img.isNotEmpty && id.isNotEmpty) m[id] = img;
      }
      if (mounted) setState(() => _pimg = m);
    } catch (_) {}
  }

  Widget _pthumb(Pal p, String id) {
    final ph = Container(
      width: 40,
      height: 40,
      decoration:
          BoxDecoration(color: p.bd, borderRadius: BorderRadius.circular(8)),
      child: Icon(Icons.image_outlined, color: p.mut, size: 20),
    );
    final url = productImageUrl(_pimg[id] ?? '');
    if (url.isEmpty) return ph;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(url,
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => ph),
    );
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> rows) {
    final q = _q.text.trim().toLowerCase();
    return rows.where((r) {
      if (_low && !_isLow(r)) return false;
      if (_branchSel != null && pick(r, ['branchName']) != _branchSel) return false;
      if (q.isEmpty) return true;
      return pick(r, ['productName']).toLowerCase().contains(q) ||
          pick(r, ['brandName']).toLowerCase().contains(q) ||
          pick(r, ['modelName']).toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                  hintText: 'ຄົ້ນຫາສິນຄ້າ / Brand / ຮຸ່ນ',
                  prefixIcon: Icon(Icons.search)),
            ),
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('ໃກ້ໝົດ'),
            selected: _low,
            onSelected: (v) => setState(() => _low = v),
          ),
        ]),
      ),
      _crumbs(p),
      Expanded(
        child: FutureBuilder(
          future: _f,
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasError) {
              return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${s.error}', textAlign: TextAlign.center),
                TextButton(onPressed: _reload, child: const Text('ລອງໃໝ່')),
              ]));
            }
            final all = asList(s.data);
            final branches = <String>{
              for (final r in all)
                if (pick(r, ['branchName']).isNotEmpty) pick(r, ['branchName'])
            }.toList()
              ..sort();
            final rows = _filter(all);
            return Column(children: [
              if (branches.length > 1 || _branchSel != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: DropdownButtonFormField<String>(
                    initialValue: _branchSel,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'ສາຂາ', isDense: true),
                    items: [
                      const DropdownMenuItem<String>(
                          value: null, child: Text('ທຸກສາຂາ')),
                      for (final b in branches)
                        DropdownMenuItem(value: b, child: Text(b)),
                    ],
                    onChanged: (v) => setState(() => _branchSel = v),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 0, icon: Icon(Icons.view_list)),
                      ButtonSegment(
                          value: 1, icon: Icon(Icons.table_chart_outlined)),
                      ButtonSegment(
                          value: 2, icon: Icon(Icons.folder_outlined)),
                    ],
                    selected: {_view},
                    onSelectionChanged: (v) => setState(() => _view = v.first),
                  ),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                    onRefresh: () async => _reload(),
                    child: _view == 2 ? _body(p, rows) : _flat(p, rows)),
              ),
            ]);
          },
        ),
      ),
    ]);
  }

  Widget _crumbs(Pal p) {
    if (_brand == null) return const SizedBox(height: 4);
    const bold = TextStyle(fontWeight: FontWeight.w700);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 16, 4),
      child: Row(children: [
        IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => setState(() {
            if (_model != null) {
              _model = null;
            } else {
              _brand = null;
            }
          }),
        ),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            InkWell(
              onTap: () => setState(() {
                _brand = null;
                _model = null;
              }),
              child: Text('ທັງໝົດ', style: TextStyle(color: p.mut)),
            ),
            const Text('  ›  '),
            InkWell(
              onTap:
                  _model == null ? null : () => setState(() => _model = null),
              child: Text(_brand!, style: bold),
            ),
            if (_model != null) ...[
              const Text('  ›  '),
              Text(_model!, style: bold),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _body(Pal p, List<Map<String, dynamic>> rows) {
    var scoped = rows;
    if (_brand != null) {
      scoped = scoped.where((r) => _brandOf(r) == _brand).toList();
    }
    if (_model != null) {
      scoped = scoped.where((r) => _modelOf(r) == _model).toList();
    }
    if (scoped.isEmpty) {
      return ListView(children: [
        const SizedBox(height: 120),
        Center(child: Text('ຍັງບໍ່ມີລາຍການ', style: TextStyle(color: p.mut))),
      ]);
    }
    if (_brand == null) return _groupTable(p, scoped, byBrand: true);
    if (_model == null) return _groupTable(p, scoped, byBrand: false);
    return _itemTable(p, scoped);
  }

  /// one row per product and branch (the overview also has one row per model)
  List<Map<String, dynamic>> _flatRows(List<Map<String, dynamic>> rows) {
    final m = <String, Map<String, dynamic>>{};
    for (final r in rows) {
      m.putIfAbsent('${pick(r, ['productId'])}|${pick(r, ['branchId'])}', () => r);
    }
    final l = m.values.toList();
    l.sort((a, b) {
      final c = _brandOf(a).compareTo(_brandOf(b));
      if (c != 0) return c;
      final d = pick(a, ['productName']).compareTo(pick(b, ['productName']));
      if (d != 0) return d;
      return pick(a, ['branchName']).compareTo(pick(b, ['branchName']));
    });
    return l;
  }

  String _qtyText(Map<String, dynamic> r) {
    final q = num.tryParse(pick(r, ['qty'])) ?? 0;
    return q % 1 == 0 ? '${q.toInt()}' : '$q';
  }

  /// list view (0) and table view (1)
  Widget _flat(Pal p, List<Map<String, dynamic>> rows) {
    final list = _flatRows(rows);
    if (list.isEmpty) {
      return ListView(children: [
        const SizedBox(height: 120),
        Center(child: Text('ຍັງບໍ່ມີລາຍການ', style: TextStyle(color: p.mut))),
      ]);
    }
    if (_view == 1) {
      return _wrap(_table(p, const [
        DataColumn(label: Text('Brand')),
        DataColumn(label: Text('ຮຸ່ນ')),
        DataColumn(label: Text('ສິນຄ້າ')),
        DataColumn(label: Text('ສາຂາ')),
        DataColumn(label: Text('ຈຳນວນ'), numeric: true),
      ], [
        for (final r in list)
          DataRow(cells: [
            DataCell(Text(_brandOf(r))),
            DataCell(Text(_modelOf(r))),
            DataCell(Text(pick(r, ['productName']))),
            DataCell(Text(pick(r, ['branchName']))),
            DataCell(Text(_qtyText(r),
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _isLow(r) ? Colors.redAccent : null))),
          ]),
      ]));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      itemCount: list.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final r = list[i];
        return ListTile(
          leading: _pthumb(p, pick(r, ['productId'])),
          title: Text(pick(r, ['productName'])),
          subtitle: Text([pick(r, ['branchName']), _brandOf(r), _modelOf(r)]
              .where((x) => x.isNotEmpty)
              .join(' · ')),
          trailing: Text(_qtyText(r),
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _isLow(r) ? Colors.redAccent : null)),
        );
      },
    );
  }

  Widget _wrap(Widget table) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: [
        AppCard(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  minWidth: MediaQuery.of(context).size.width - 64),
              child: table,
            ),
          ),
        ),
      ],
    );
  }

  DataTable _table(Pal p, List<DataColumn> cols, List<DataRow> rows) {
    return DataTable(
      showCheckboxColumn: false,
      columnSpacing: 20,
      horizontalMargin: 8,
      headingRowHeight: 38,
      dataRowMinHeight: 46,
      dataRowMaxHeight: 54,
      dividerThickness: 0.6,
      headingTextStyle:
          TextStyle(color: p.mut, fontSize: 12, fontWeight: FontWeight.w600),
      columns: cols,
      rows: rows,
    );
  }

  Widget _groupTable(Pal p, List<Map<String, dynamic>> rows,
      {required bool byBrand}) {
    final imgs = <String, String>{};
    final groups = <String, _Agg>{};
    final all = <String, double>{};
    final allP = <String>{};
    final allLow = <String>{};
    for (final r in rows) {
      final key = byBrand ? _brandOf(r) : _modelOf(r);
      final im = pick(r, [byBrand ? 'brandImage' : 'modelImage']);
      if (im.isNotEmpty) imgs.putIfAbsent(key, () => im);
      final a = groups.putIfAbsent(key, () => _Agg());
      final pid = pick(r, ['productId']);
      final pk = '$pid|${pick(r, ['branchId'])}';
      a.products.add(pid);
      a.qty[pk] = _n(r, 'qty');
      all[pk] = _n(r, 'qty');
      allP.add(pid);
      if (_isLow(r)) {
        a.low.add(pid);
        allLow.add(pid);
      }
    }
    final keys = groups.keys.toList()
      ..sort((x, y) {
        final ax = x.startsWith('('), ay = y.startsWith('(');
        if (ax != ay) return ax ? 1 : -1;
        return x.toLowerCase().compareTo(y.toLowerCase());
      });
    const bold = TextStyle(fontWeight: FontWeight.w700);
    final dataRows = <DataRow>[
      for (final k in keys)
        DataRow(
          onSelectChanged: (_) => setState(() {
            if (byBrand) {
              _brand = k;
              _model = null;
            } else {
              _model = k;
            }
          }),
          cells: [
            DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
              (imgs[k] ?? '').isEmpty
                  ? const SizedBox(width: 34)
                  : typeThumb(context, imgs[k]!,
                      size: 34, folder: byBrand ? 'brands' : 'models'),
              const SizedBox(width: 8),
              Text(k, style: bold),
            ])),
            DataCell(Text('${groups[k]!.products.length}')),
            DataCell(Text(_fmt(groups[k]!.total), style: bold)),
            DataCell(Text('${groups[k]!.low.length}',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: groups[k]!.low.isEmpty ? p.mut : p.bad))),
            const DataCell(Icon(Icons.chevron_right)),
          ],
        ),
      DataRow(cells: [
        const DataCell(Text('ລວມ', style: bold)),
        DataCell(Text('${allP.length}', style: bold)),
        DataCell(
            Text(_fmt(all.values.fold(0.0, (a, b) => a + b)), style: bold)),
        DataCell(Text('${allLow.length}',
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: allLow.isEmpty ? p.mut : p.bad))),
        const DataCell(Text('')),
      ]),
    ];
    return _wrap(_table(
      p,
      [
        DataColumn(label: Text(byBrand ? 'Brand' : 'ຮຸ່ນ')),
        const DataColumn(label: Text('ສິນຄ້າ'), numeric: true),
        const DataColumn(label: Text('ຈຳນວນ'), numeric: true),
        const DataColumn(label: Text('ໃກ້ໝົດ'), numeric: true),
        const DataColumn(label: Text('')),
      ],
      dataRows,
    ));
  }

  Widget _itemTable(Pal p, List<Map<String, dynamic>> rows) {
    final list = [...rows]..sort((a, b) {
        final c = pick(a, ['productName'])
            .toLowerCase()
            .compareTo(pick(b, ['productName']).toLowerCase());
        if (c != 0) return c;
        return pick(a, ['branchName']).compareTo(pick(b, ['branchName']));
      });
    const bold = TextStyle(fontWeight: FontWeight.w700);
    double total = 0;
    final dataRows = <DataRow>[];
    for (final r in list) {
      final q = _n(r, 'qty'), mn = _n(r, 'minStock');
      final low = _isLow(r);
      total += q;
      final branch = pick(r, ['branchName']);
      final bin = pick(r, ['binCode']);
      dataRows.add(DataRow(cells: [
        DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
          _pthumb(p, pick(r, ['productId'])),
          const SizedBox(width: 10),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(pick(r, ['productName']),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              if (pick(r, ['unit']).isNotEmpty)
                Text(pick(r, ['unit']),
                    style: TextStyle(color: p.mut, fontSize: 12)),
            ],
          ),
        ])),
        DataCell(Text(_fmt(mn), style: TextStyle(color: p.mut))),
        DataCell(Text(_fmt(q),
            style: TextStyle(
                fontWeight: FontWeight.w700, color: low ? p.bad : p.tx))),
        DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(low ? Icons.warning_amber_rounded : Icons.check_circle_outline,
              size: 16, color: low ? p.bad : p.mut),
          const SizedBox(width: 4),
          Text(low ? 'ໃກ້ໝົດ' : 'ປົກກະຕິ',
              style: TextStyle(color: low ? p.bad : p.mut, fontSize: 13)),
        ])),
        DataCell(Text(branch.isEmpty ? 'ຍັງບໍ່ມີສະຕັອກ' : branch)),
        DataCell(Text(bin.isEmpty ? '-' : bin)),
      ]));
    }
    dataRows.add(DataRow(cells: [
      const DataCell(Text('ລວມ', style: bold)),
      const DataCell(Text('')),
      DataCell(Text(_fmt(total), style: bold)),
      const DataCell(Text('')),
      const DataCell(Text('')),
      const DataCell(Text('')),
    ]));
    return _wrap(_table(
      p,
      const [
        DataColumn(label: Text('ສິນຄ້າ')),
        DataColumn(label: Text('ຕ່ຳສຸດ'), numeric: true),
        DataColumn(label: Text('ຈຳນວນ'), numeric: true),
        DataColumn(label: Text('ສະຖານະ')),
        DataColumn(label: Text('ສາຂາ')),
        DataColumn(label: Text('ບິນ')),
      ],
      dataRows,
    ));
  }
}

// ------------------------------------------------------------ Stock report
class StockReport extends StatefulWidget {
  const StockReport({super.key});
  @override
  State<StockReport> createState() => _StockReportState();
}

class _StockReportState extends State<StockReport> {
  final _q = TextEditingController();
  bool _low = false;
  String _by = 'brand';
  String? _brandF;
  String? _branchF;
  String? _dBrand;
  String? _dModel;
  String? _dBranch;
  bool _showTerm = true;
  List<List<String>> _lines = [];
  late Future<dynamic> _f = Api.get('/stock/overview');

  static const _byLabels = {
    'brand': 'Brand',
    'model': 'ຮຸ່ນ',
    'branch': 'ສາຂາ',
    'product': 'ສິນຄ້າ',
  };

  void _reload() => setState(() {
        _f = Api.get('/stock/overview');
      });

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  String _branchOf(Map<String, dynamic> r) {
    final v = pick(r, ['branchName']);
    return v.isEmpty ? '(ບໍ່ມີສາຂາ)' : v;
  }

  String _keyOf(Map<String, dynamic> r) {
    if (_dBranch != null && _dBrand == null) return _brandOf(r);
    if (_dBrand != null) return _modelOf(r);
    switch (_by) {
      case 'model':
        return _modelOf(r);
      case 'branch':
        return _branchOf(r);
      case 'product':
        final v = pick(r, ['productName']);
        return v.isEmpty ? '-' : v;
      default:
        return _brandOf(r);
    }
  }

  String get _groupLabel =>
      _dBrand != null ? 'ຮຸ່ນ' : (_dBranch != null ? 'Brand' : _byLabels[_by]!);

  bool get _canDrill =>
      _dBrand != null ||
      _dBranch != null ||
      _by == 'brand' ||
      _by == 'model' ||
      _by == 'branch';

  void _drill(String k) => setState(() {
        if (_dBrand != null) {
          _dModel = k;
          _showTerm = _dBranch == null;
        } else if (_dBranch != null) {
          _dBrand = k;
        } else if (_by == 'branch') {
          _dBranch = k;
        } else if (_by == 'brand') {
          _dBrand = k;
        } else if (_by == 'model') {
          _dModel = k;
        }
      });

  void _back() => setState(() {
        if (_dModel != null) {
          _dModel = null;
        } else if (_dBrand != null) {
          _dBrand = null;
        } else {
          _dBranch = null;
        }
      });

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> rows) {
    final q = _q.text.trim().toLowerCase();
    return rows.where((r) {
      if (_low && !_isLow(r)) return false;
      if (_brandF != null && _brandOf(r) != _brandF) return false;
      if (_branchF != null && _branchOf(r) != _branchF) return false;
      if (_dBranch != null && _branchOf(r) != _dBranch) return false;
      if (_dBrand != null && _brandOf(r) != _dBrand) return false;
      if (_dModel != null && _modelOf(r) != _dModel) return false;
      if (q.isEmpty) return true;
      return pick(r, ['productName']).toLowerCase().contains(q) ||
          pick(r, ['brandName']).toLowerCase().contains(q) ||
          pick(r, ['modelName']).toLowerCase().contains(q);
    }).toList();
  }

  void _copy() {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('ບໍ່ມີຂໍ້ມູນ')));
      return;
    }
    String q(String s) => '"${s.replaceAll('"', '""')}"';
    final text = _lines.map((l) => l.map(q).join(',')).join('\n');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('ຄັດລອກ CSV ແລ້ວ')));
  }

  Widget _dd(
      String label, List<String> items, String? val, ValueChanged<String?> on) {
    return DropdownButton<String?>(
      isExpanded: true,
      value: items.contains(val) ? val : null,
      hint: Text(label),
      items: [
        DropdownMenuItem<String?>(value: null, child: Text('$label: ທັງໝົດ')),
        for (final i in items)
          DropdownMenuItem<String?>(
              value: i, child: Text(i, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: on,
    );
  }

  Widget _crumbs(Pal p) {
    const bold = TextStyle(fontWeight: FontWeight.w700);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
      child: Row(children: [
        IconButton(icon: const Icon(Icons.arrow_back), onPressed: _back),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            InkWell(
              onTap: () => setState(() {
                _dBranch = null;
                _dBrand = null;
                _dModel = null;
              }),
              child: Text('ທັງໝົດ', style: TextStyle(color: p.mut)),
            ),
            if (_dBrand != null) ...[
              const Text('  ›  '),
              InkWell(
                onTap: _dModel == null
                    ? null
                    : () => setState(() => _dModel = null),
                child: Text(_dBrand!, style: bold),
              ),
            ],
            if (_dModel != null) ...[
              const Text('  ›  '),
              Text(_dModel!, style: bold),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _card(Pal p, DataTable table) {
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          AppCard(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                    minWidth: MediaQuery.of(context).size.width - 64),
                child: table,
              ),
            ),
          ),
        ],
      ),
    );
  }

  DataTable _mk(Pal p, List<DataColumn> cols, List<DataRow> rows) {
    return DataTable(
      showCheckboxColumn: false,
      columnSpacing: 20,
      horizontalMargin: 8,
      headingRowHeight: 38,
      dataRowMinHeight: 46,
      dataRowMaxHeight: 54,
      dividerThickness: 0.6,
      headingTextStyle:
          TextStyle(color: p.mut, fontSize: 12, fontWeight: FontWeight.w600),
      columns: cols,
      rows: rows,
    );
  }

  Widget _groupView(Pal p, List<Map<String, dynamic>> rows) {
    final groups = <String, _Agg>{};
    final all = <String, double>{};
    final allP = <String>{};
    final allLow = <String>{};
    for (final r in rows) {
      final a = groups.putIfAbsent(_keyOf(r), () => _Agg());
      final pid = pick(r, ['productId']);
      final pk = '$pid|${pick(r, ['branchId'])}';
      a.products.add(pid);
      a.qty[pk] = _n(r, 'qty');
      all[pk] = _n(r, 'qty');
      allP.add(pid);
      if (_isLow(r)) {
        a.low.add(pid);
        allLow.add(pid);
      }
    }
    final keys = groups.keys.toList()
      ..sort((x, y) {
        final ax = x.startsWith('('), ay = y.startsWith('(');
        if (ax != ay) return ax ? 1 : -1;
        return x.toLowerCase().compareTo(y.toLowerCase());
      });
    final totalQty = all.values.fold(0.0, (a, b) => a + b);
    _lines = [
      [_groupLabel, 'ສິນຄ້າ', 'ຈຳນວນ', 'ໃກ້ໝົດ'],
      for (final k in keys)
        [
          k,
          '${groups[k]!.products.length}',
          _fmt(groups[k]!.total),
          '${groups[k]!.low.length}'
        ],
      ['ລວມ', '${allP.length}', _fmt(totalQty), '${allLow.length}'],
    ];
    const bold = TextStyle(fontWeight: FontWeight.w700);
    final drill = _canDrill;
    final dataRows = <DataRow>[
      for (final k in keys)
        DataRow(
          onSelectChanged: drill ? (_) => _drill(k) : null,
          cells: [
            DataCell(Text(k, style: bold)),
            DataCell(Text('${groups[k]!.products.length}')),
            DataCell(Text(_fmt(groups[k]!.total), style: bold)),
            DataCell(Text('${groups[k]!.low.length}',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: groups[k]!.low.isEmpty ? p.mut : p.bad))),
            DataCell(drill ? const Icon(Icons.chevron_right) : const Text('')),
          ],
        ),
      DataRow(cells: [
        const DataCell(Text('ລວມ', style: bold)),
        DataCell(Text('${allP.length}', style: bold)),
        DataCell(Text(_fmt(totalQty), style: bold)),
        DataCell(Text('${allLow.length}',
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: allLow.isEmpty ? p.mut : p.bad))),
        const DataCell(Text('')),
      ]),
    ];
    return _card(
      p,
      _mk(
        p,
        [
          DataColumn(label: Text(_groupLabel)),
          const DataColumn(label: Text('ສິນຄ້າ'), numeric: true),
          const DataColumn(label: Text('ຈຳນວນ'), numeric: true),
          const DataColumn(label: Text('ໃກ້ໝົດ'), numeric: true),
          const DataColumn(label: Text('')),
        ],
        dataRows,
      ),
    );
  }

  Widget _itemView(Pal p, List<Map<String, dynamic>> rows) {
    final list = [...rows]..sort((a, b) {
        final c = pick(a, ['productName'])
            .toLowerCase()
            .compareTo(pick(b, ['productName']).toLowerCase());
        if (c != 0) return c;
        return pick(a, ['branchName']).compareTo(pick(b, ['branchName']));
      });
    const bold = TextStyle(fontWeight: FontWeight.w700);
    double total = 0;
    final dataRows = <DataRow>[];
    final lines = <List<String>>[
      ['ສິນຄ້າ', 'ຕ່ຳສຸດ', 'ຈຳນວນ', 'ສະຖານະ', 'ສາຂາ', 'ບິນ'],
    ];
    for (final r in list) {
      final q = _n(r, 'qty'), mn = _n(r, 'minStock');
      final low = _isLow(r);
      total += q;
      final branch = pick(r, ['branchName']);
      final bin = pick(r, ['binCode']);
      lines.add([
        pick(r, ['productName']),
        _fmt(mn),
        _fmt(q),
        low ? 'ໃກ້ໝົດ' : 'ປົກກະຕິ',
        branch,
        bin,
      ]);
      dataRows.add(DataRow(cells: [
        DataCell(Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(pick(r, ['productName']),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            if (pick(r, ['unit']).isNotEmpty)
              Text(pick(r, ['unit']),
                  style: TextStyle(color: p.mut, fontSize: 12)),
          ],
        )),
        DataCell(Text(_fmt(mn), style: TextStyle(color: p.mut))),
        DataCell(Text(_fmt(q),
            style: TextStyle(
                fontWeight: FontWeight.w700, color: low ? p.bad : p.tx))),
        DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(low ? Icons.warning_amber_rounded : Icons.check_circle_outline,
              size: 16, color: low ? p.bad : p.mut),
          const SizedBox(width: 4),
          Text(low ? 'ໃກ້ໝົດ' : 'ປົກກະຕິ',
              style: TextStyle(color: low ? p.bad : p.mut, fontSize: 13)),
        ])),
        DataCell(Text(branch.isEmpty ? 'ຍັງບໍ່ມີສະຕັອກ' : branch)),
        DataCell(Text(bin.isEmpty ? '-' : bin)),
      ]));
    }
    lines.add(['ລວມ', '', _fmt(total), '', '', '']);
    _lines = lines;
    dataRows.add(DataRow(cells: [
      const DataCell(Text('ລວມ', style: bold)),
      const DataCell(Text('')),
      DataCell(Text(_fmt(total), style: bold)),
      const DataCell(Text('')),
      const DataCell(Text('')),
      const DataCell(Text('')),
    ]));
    return _card(
      p,
      _mk(
        p,
        const [
          DataColumn(label: Text('ສິນຄ້າ')),
          DataColumn(label: Text('ຕ່ຳສຸດ'), numeric: true),
          DataColumn(label: Text('ຈຳນວນ'), numeric: true),
          DataColumn(label: Text('ສະຖານະ')),
          DataColumn(label: Text('ສາຂາ')),
          DataColumn(label: Text('ບິນ')),
        ],
        dataRows,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final drilled = _dBranch != null || _dBrand != null || _dModel != null;
    return PopScope(
      canPop: !drilled,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ລາຍງານສະຕັອກ',
              style: TextStyle(fontWeight: FontWeight.w700)),
          actions: [
            IconButton(
                icon: const Icon(Icons.copy_all_outlined),
                tooltip: 'ຄັດລອກ CSV',
                onPressed: _copy),
            IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'ໂຫຼດໃໝ່',
                onPressed: _reload),
          ],
        ),
        body: FutureBuilder(
          future: _f,
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasError) {
              return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${s.error}', textAlign: TextAlign.center),
                TextButton(onPressed: _reload, child: const Text('ລອງໃໝ່')),
              ]));
            }
            final allRows = asList(s.data);
            final brands = allRows.map(_brandOf).toSet().toList()..sort();
            final branches = allRows.map(_branchOf).toSet().toList()..sort();
            final rows = _filter(allRows);

            return Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _q,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          hintText: 'ຄົ້ນຫາສິນຄ້າ / Brand / ຮຸ່ນ',
                          prefixIcon: Icon(Icons.search)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('ໃກ້ໝົດ'),
                    selected: _low,
                    onSelected: (v) => setState(() => _low = v),
                  ),
                ]),
              ),
              if (!drilled) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Row(children: [
                    Expanded(
                        child: _dd('Brand', brands, _brandF,
                            (v) => setState(() => _brandF = v))),
                    const SizedBox(width: 12),
                    Expanded(
                        child: _dd('ສາຂາ', branches, _branchF,
                            (v) => setState(() => _branchF = v))),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('ຈັດກຸ່ມ:', style: TextStyle(color: p.mut)),
                      for (final e in _byLabels.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _by == e.key,
                          onSelected: (_) => setState(() => _by = e.key),
                        ),
                    ],
                  ),
                ),
              ] else ...[
                if (_dBranch != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('ສາຂາ: $_dBranch',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                _crumbs(p),
              ],
              if (_dModel != null)
                _ViewToggle(
                    term: _showTerm,
                    onChanged: (v) => setState(() => _showTerm = v)),
              Expanded(
                child: rows.isEmpty
                    ? Center(
                        child: Text('ຍັງບໍ່ມີລາຍການ',
                            style: TextStyle(color: p.mut)))
                    : (_dModel != null
                        ? (_showTerm
                            ? _ModelTerminals(
                                brand: _dBrand ?? "", model: _dModel!)
                            : _itemView(p, rows))
                        : _groupView(p, rows)),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Terminals of a model
class _ViewToggle extends StatelessWidget {
  final bool term;
  final ValueChanged<bool> onChanged;
  const _ViewToggle({required this.term, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
              value: true, label: Text('Terminal'), icon: Icon(Icons.memory)),
          ButtonSegment(
              value: false,
              label: Text('ສະຕັອກ'),
              icon: Icon(Icons.inventory_2_outlined)),
        ],
        selected: {term},
        onSelectionChanged: (s) => onChanged(s.first),
      ),
    );
  }
}

class _ModelTerminals extends StatefulWidget {
  final String model;
  final String brand;
  const _ModelTerminals({required this.model, this.brand = ''});
  @override
  State<_ModelTerminals> createState() => _ModelTerminalsState();
}

class _ModelTerminalsState extends State<_ModelTerminals> {
  late final Future<dynamic> _f = Api.get('/terminals?limit=5000');

  bool _match(Map<String, dynamic> t) {
    final m = widget.model.toLowerCase();
    for (final k in const ['modelName', 'model', 'typeName', 'type']) {
      final v = pick(t, [k]).toLowerCase();
      if (v.isEmpty) continue;
      if (v == m) return true;
      if (v.length >= 3 && m.length >= 3 && (v.contains(m) || m.contains(v))) {
        return true;
      }
    }
    return false;
  }

  String _typeOf(Map<String, dynamic> t) {
    final v = pick(t, ['typeName']);
    return v.isEmpty ? '(ບໍ່ມີ type)' : v;
  }

  String get _path =>
      [widget.brand, widget.model].where((e) => e.isNotEmpty).join(' › ');

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return FutureBuilder(
      future: _f,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (s.hasError) {
          return Center(child: Text('${s.error}', textAlign: TextAlign.center));
        }
        final all = asList(s.data);
        final ofModel = all.where(_match).toList();
        if (ofModel.isEmpty) {
          return ListView(padding: const EdgeInsets.all(16), children: [
            const SizedBox(height: 60),
            Center(
                child: Text('ບໍ່ພົບ terminal ຂອງ ${widget.model}',
                    style: TextStyle(color: p.mut))),
            if (all.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('fields: ${all.first.keys.join(', ')}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.mut, fontSize: 12)),
              ),
          ]);
        }
        final byType = <String, List<Map<String, dynamic>>>{};
        for (final t in ofModel) {
          byType.putIfAbsent(_typeOf(t), () => []).add(t);
        }
        final types = byType.keys.toList()..sort();
        const bold = TextStyle(fontWeight: FontWeight.w700);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            AppCard(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      minWidth: MediaQuery.of(context).size.width - 64),
                  child: DataTable(
                    showCheckboxColumn: false,
                    columnSpacing: 20,
                    horizontalMargin: 8,
                    headingRowHeight: 38,
                    dataRowMinHeight: 46,
                    dataRowMaxHeight: 54,
                    dividerThickness: 0.6,
                    headingTextStyle: TextStyle(
                        color: p.mut,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                    columns: const [
                      DataColumn(label: Text('Type')),
                      DataColumn(label: Text('Terminal'), numeric: true),
                      DataColumn(label: Text('')),
                    ],
                    rows: [
                      for (final t in types)
                        DataRow(
                          onSelectChanged: (_) => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => _TypeTerminalsPage(
                                      path: '$_path › $t', items: byType[t]!))),
                          cells: [
                            DataCell(Text(t, style: bold)),
                            DataCell(Text('${byType[t]!.length}')),
                            const DataCell(Icon(Icons.chevron_right)),
                          ],
                        ),
                      DataRow(cells: [
                        const DataCell(Text('ລວມ', style: bold)),
                        DataCell(Text('${ofModel.length}', style: bold)),
                        const DataCell(Text('')),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TypeTerminalsPage extends StatefulWidget {
  final String path;
  final List<Map<String, dynamic>> items;
  const _TypeTerminalsPage({required this.path, required this.items});
  @override
  State<_TypeTerminalsPage> createState() => _TypeTerminalsPageState();
}

class _TypeTerminalsPageState extends State<_TypeTerminalsPage> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final q = _q.text.trim().toLowerCase();
    final list = widget.items.where((t) {
      if (q.isEmpty) return true;
      return pick(t, ['barcode']).toLowerCase().contains(q) ||
          pick(t, ['serial']).toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => pick(a, ['barcode']).compareTo(pick(b, ['barcode'])));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.path,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                hintText: 'ຄົ້ນຫາ barcode / serial',
                prefixIcon: Icon(Icons.search),
                isDense: true),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('${list.length} / ${widget.items.length} terminal',
                style: TextStyle(color: p.mut, fontSize: 12)),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text('ບໍ່ພົບລາຍການ', style: TextStyle(color: p.mut)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (final t in list)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(pick(t, ['barcode']),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text([
                            pick(t, ['serial']),
                            pick(t, ['state', 'status'])
                          ].where((e) => e.isNotEmpty).join(' · ')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => _TerminalPartsPage(
                                      path: widget.path,
                                      barcode: pick(t, ['barcode'])))),
                        ),
                      ),
                  ],
                ),
        ),
      ]),
    );
  }
}

class _TerminalPartsPage extends StatefulWidget {
  final String path;
  final String barcode;
  const _TerminalPartsPage({required this.path, required this.barcode});
  @override
  State<_TerminalPartsPage> createState() => _TerminalPartsPageState();
}

class _TerminalPartsPageState extends State<_TerminalPartsPage> {
  late Future<List<Map<String, dynamic>>> _f = _load();

  void _reload() => setState(() {
        _f = _load();
      });

  Future<List<Map<String, dynamic>>> _load() async {
    final d = await Api.get(
        '/install/log?barcode=${Uri.encodeComponent(widget.barcode)}&limit=300');
    final rows = asList(d).where((l) {
      final up = pick(l, ['action']).toUpperCase();
      return up.startsWith('MA PART') ||
          up.startsWith('INSTALL') ||
          up.startsWith('REMOVE');
    }).toList();
    final zero = DateTime.fromMillisecondsSinceEpoch(0);
    rows.sort((a, b) => (DateTime.tryParse(pick(b, ['logDate'])) ?? zero)
        .compareTo(DateTime.tryParse(pick(a, ['logDate'])) ?? zero));
    return rows;
  }

  String _actionLabel(String action) {
    final up = action.toUpperCase();
    if (up.startsWith('INSTALL')) return 'ຕິດຕັ້ງ';
    if (up.startsWith('REMOVE')) return 'ເອົາອອກ';
    return 'ໃຊ້';
  }

  String _qty(String action) {
    final m = RegExp(r'X(\d+)$').firstMatch(action.toUpperCase());
    return m == null ? '' : ' × ${m.group(1)}';
  }

  String _date(String raw) {
    final d = DateTime.tryParse(raw);
    if (d == null) return '';
    final l = d.toLocal();
    String t(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${t(l.month)}-${t(l.day)}\n${t(l.hour)}:${t(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.path} › ${widget.barcode}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'ປະຫວັດທັງໝົດ',
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => HistoryPage(barcode: widget.barcode))),
          ),
          IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'ໂຫຼດໃໝ່',
              onPressed: _reload),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasError) {
            return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${s.error}', textAlign: TextAlign.center),
              TextButton(onPressed: _reload, child: const Text('ລອງໃໝ່')),
            ]));
          }
          final rows = s.data ?? [];
          if (rows.isEmpty) {
            return Center(
                child: Text('ຍັງບໍ່ມີອາໄຫຼ່', style: TextStyle(color: p.mut)));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${rows.length} ລາຍການ',
                    style: TextStyle(color: p.mut, fontSize: 12)),
              ),
              for (final l in rows)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                        pick(l, ['productName']).isEmpty
                            ? '-'
                            : pick(l, ['productName']),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      [
                        '${_actionLabel(pick(l, ['action']))}${_qty(pick(l, [
                              'action'
                            ]))}',
                        pick(l, ['serialNo']),
                        pick(l, ['userName']),
                      ].where((e) => e.isNotEmpty).join(' · '),
                      style: TextStyle(
                          color: _actionLabel(pick(l, ['action'])) == 'ເອົາອອກ'
                              ? p.bad
                              : p.mut),
                    ),
                    trailing: Text(_date(pick(l, ['logDate'])),
                        textAlign: TextAlign.right,
                        style: TextStyle(color: p.mut, fontSize: 12)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
