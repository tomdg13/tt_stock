import 'package:flutter/material.dart';

import 'api.dart';
import 'product_images.dart';
import 'theme.dart';
import 'widgets.dart';

double _num(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

/// List or table view, kept while the app is running.
bool _asTable = false;

Widget _viewToggle(VoidCallback onTap) => IconButton(
      tooltip: _asTable ? 'ລາຍການ' : 'ຕາຕະລາງ',
      icon: Icon(_asTable ? Icons.view_list : Icons.table_chart_outlined),
      onPressed: onTap,
    );

Widget _table(List<DataColumn> columns, List<DataRow> rows) => LayoutBuilder(
      builder: (c, box) => SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: DataTable(
                showCheckboxColumn: false, columns: columns, rows: rows),
          ),
        ),
      ),
    );

class _Item {
  _Item(this.row);
  final Map<String, dynamic> row;
  final models = <String>{};
  String get id => pick(row, ['productId']);
  String get name => pick(row, ['productName']);
  String get unit => pick(row, ['unit']);
  String get bin => pick(row, ['binCode']);
  double get qty => _num(row['qty']);
  bool get low => _num(row['minStock']) > 0 && qty < _num(row['minStock']);
}

class _Branch {
  _Branch(this.id, this.name);
  final String id;
  final String name;
  final items = <String, _Item>{};
  double get total => items.values.fold(0.0, (a, i) => a + i.qty);
}

/// The overview API returns one row per product, model and branch,
/// so rows are merged by product to avoid counting a quantity twice.
List<_Branch> _group(List<Map<String, dynamic>> rows) {
  final map = <String, _Branch>{};
  for (final r in rows) {
    final bid = pick(r, ['branchId']);
    if (bid.isEmpty || _num(r['qty']) <= 0) continue;
    final b = map.putIfAbsent(bid, () => _Branch(bid, pick(r, ['branchName'])));
    final item = b.items.putIfAbsent(pick(r, ['productId']), () => _Item(r));
    final model = pick(r, ['modelName']);
    if (model.isNotEmpty) item.models.add(model);
  }
  return map.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}

class BranchStockPage extends StatefulWidget {
  const BranchStockPage({super.key});
  @override
  State<BranchStockPage> createState() => _BranchStockPageState();
}

class _BranchStockPageState extends State<BranchStockPage> {
  late Future<dynamic> _f = Api.get('/stock/overview');
  Map<String, String> _img = {};

  @override
  void initState() {
    super.initState();
    _loadImages();
  }

  Future<void> _loadImages() async {
    try {
      final d = await Api.get('/products?limit=500');
      final m = <String, String>{};
      for (final e in asList(d)) {
        final img = pick(e, ['imageUrl', 'image', 'photo']);
        final id = pick(e, ['id', 'productId']);
        if (img.isNotEmpty && id.isNotEmpty) m[id] = img;
      }
      if (mounted) setState(() => _img = m);
    } catch (e) {
      debugPrint('branch stock images: $e');
    }
  }

  void _reload() => setState(() {
        _f = Api.get('/stock/overview');
      });

  Future<void> _open(_Branch b) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => _BranchItemsPage(branch: b, images: _img)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ສະຕັອກສາຂາ'), actions: [
        _viewToggle(() => setState(() => _asTable = !_asTable)),
        IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
      ]),
      body: FutureBuilder(
        future: _f,
        builder: (c, s) {
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${s.error}', textAlign: TextAlign.center),
                TextButton(onPressed: _reload, child: const Text('ລອງໃໝ່')),
              ]),
            );
          }
          final rows = asList(s.data);
          final branches = _group(rows);
          if (branches.isEmpty) {
            return const Center(child: Text('ບໍ່ມີຂໍ້ມູນສະຕັອກ'));
          }
          if (_asTable) {
            return Column(children: [
              if (rows.length >= 5000)
                Text('ຂໍ້ມູນເກີນ 5000 ແຖວ ຕົວເລກອາດບໍ່ຄົບ',
                    style: TextStyle(color: pal(context).bad)),
              Expanded(
                child: _table(const [
                  DataColumn(label: Text('ສາຂາ')),
                  DataColumn(label: Text('ລາຍການ'), numeric: true),
                  DataColumn(label: Text('ຈຳນວນ'), numeric: true),
                ], [
                  for (final b in branches)
                    DataRow(onSelectChanged: (_) => _open(b), cells: [
                      DataCell(Text(b.name)),
                      DataCell(Text('${b.items.length}')),
                      DataCell(Text(_fmt(b.total))),
                    ]),
                ]),
              ),
            ]);
          }
          return ListView(padding: const EdgeInsets.all(12), children: [
            if (rows.length >= 5000)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text('ຂໍ້ມູນເກີນ 5000 ແຖວ ຕົວເລກອາດບໍ່ຄົບ',
                    style: TextStyle(color: pal(context).bad)),
              ),
            for (final b in branches)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.store_outlined),
                  title: Text(b.name),
                  subtitle: Text('${b.items.length} ລາຍການ'),
                  trailing: Text(_fmt(b.total),
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  onTap: () => _open(b),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class _BranchItemsPage extends StatefulWidget {
  const _BranchItemsPage({required this.branch, required this.images});
  final _Branch branch;
  final Map<String, String> images;
  @override
  State<_BranchItemsPage> createState() => _BranchItemsPageState();
}

class _BranchItemsPageState extends State<_BranchItemsPage> {
  String _q = '';

  Widget _thumb(String id) {
    const ph =
        SizedBox(width: 44, height: 44, child: Icon(Icons.image_outlined));
    final url = productImageUrl(widget.images[id] ?? '');
    if (url.isEmpty) return ph;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(url,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => ph),
    );
  }

  static const _repairStates = {
    'PENDING': 'ລໍຖ້າສົ່ງ',
    'SENT': 'ສົ່ງມາ HQ',
    'RECEIVED': 'ກຳລັງແປງ',
  };

  /// Units in repair that came from this branch and have the part's type.
  Future<(String, List<Map<String, dynamic>>)> _repairUnits(_Item item) async {
    final balances = asList(await Api.get(
        '/stock/balances?branchId=${widget.branch.id}&limit=2000'));
    var type = '';
    for (final r in balances) {
      if (pick(r, ['productId']) == item.id) type = pick(r, ['typeName']);
    }
    if (type.isEmpty) return (type, <Map<String, dynamic>>[]);

    final info = <String, Map<String, dynamic>>{};
    for (final t in asList(await Api.get('/terminals?limit=5000'))) {
      info[pick(t, ['barcode'])] = t;
    }
    final d = Map<String, dynamic>.from(await Api.get('/repair/hq-fix'));
    final rows = [
      for (final r in asList(d['pending'])) {...r, 'status': 'PENDING'},
      ...asList(d['tickets']),
    ];
    return (
      type,
      [
        for (final r in rows)
          if (pick(r, ['branchId']) == widget.branch.id &&
              _repairStates.containsKey(pick(r, ['status'])) &&
              pick(info[pick(r, ['barcode'])] ?? {}, ['typeName']) == type)
            {
              ...r,
              'model': info[pick(r, ['barcode'])]?['model']
            }
      ]
    );
  }

  void _showUnits(_Item item) {
    final allowed = Api.can('ATM_MANAGE');
    final future = allowed ? _repairUnits(item) : null;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * 0.7,
        child: Column(children: [
          ListTile(
            leading: _thumb(item.id),
            title: Text(item.name),
            subtitle: Text('ໃນສະຕັອກ ${_fmt(item.qty)} ${item.unit}'),
          ),
          const Divider(height: 1),
          Expanded(
            child: future == null
                ? const Center(child: Text('ບໍ່ມີສິດເບິ່ງຂໍ້ມູນສ້ອມແປງ'))
                : FutureBuilder(
                    future: future,
                    builder: (c, s) {
                      if (s.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final data = s.data;
                      if (data == null) {
                        return Center(child: Text('${s.error}'));
                      }
                      final (type, units) = data;
                      if (units.isEmpty) {
                        return const Center(
                            child: Text('ບໍ່ມີໜ່ວຍທີ່ກຳລັງສ້ອມແປງ'));
                      }
                      return ListView(children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                              'ກຳລັງສ້ອມແປງ / ລໍຖ້າສົ່ງ: $type (${units.length})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                        for (final u in units)
                          ListTile(
                            leading: const Icon(Icons.qr_code_2),
                            title: SelectableText(pick(u, ['barcode'])),
                            subtitle: Text([
                              pick(u, ['model']),
                              if (pick(u, ['atmId']).isNotEmpty)
                                'ATM ${pick(u, ['atmId'])}',
                              pick(u, ['atmLocation']),
                            ].where((v) => v.isNotEmpty).join(' • ')),
                            trailing:
                                Text(_repairStates[pick(u, ['status'])] ?? ''),
                          ),
                      ]);
                    },
                  ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final q = _q.trim().toLowerCase();
    final items = widget.branch.items.values
        .where((i) =>
            q.isEmpty ||
            i.name.toLowerCase().contains(q) ||
            i.models.join(' ').toLowerCase().contains(q))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      appBar: AppBar(title: Text(widget.branch.name), actions: [
        _viewToggle(() => setState(() => _asTable = !_asTable)),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
                hintText: 'ຄົ້ນຫາອາໄຫຼ່ / ຮຸ່ນ',
                prefixIcon: Icon(Icons.search)),
          ),
        ),
        Expanded(
          child: _asTable
              ? _table(const [
                  DataColumn(label: Text('#'), numeric: true),
                  DataColumn(label: Text('ຮູບ')),
                  DataColumn(label: Text('ຊື່ອາໄຫຼ່')),
                  DataColumn(label: Text('ຮຸ່ນ')),
                  DataColumn(label: Text('ບ່ອນເກັບ')),
                  DataColumn(label: Text('ຈຳນວນ'), numeric: true),
                  DataColumn(label: Text('ຫົວໜ່ວຍ')),
                ], [
                  for (var n = 0; n < items.length; n++)
                    DataRow(
                        onSelectChanged: (_) => _showUnits(items[n]),
                        cells: [
                          DataCell(Text('${n + 1}')),
                          DataCell(_thumb(items[n].id)),
                          DataCell(Text(items[n].name)),
                          DataCell(Text(items[n].models.join(', '))),
                          DataCell(Text(items[n].bin)),
                          DataCell(Text(_fmt(items[n].qty),
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: items[n].low ? p.bad : null))),
                          DataCell(Text(items[n].unit)),
                        ]),
                ])
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: p.bd),
                  itemBuilder: (c, n) {
                    final i = items[n];
                    return ListTile(
                      onTap: () => _showUnits(i),
                      leading: _thumb(i.id),
                      title: Text(i.name),
                      subtitle: Text([
                        i.models.join(', '),
                        if (i.bin.isNotEmpty) 'ບ່ອນເກັບ ${i.bin}',
                      ].where((t) => t.isNotEmpty).join(' • ')),
                      trailing: Text('${_fmt(i.qty)} ${i.unit}',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: i.low ? p.bad : null)),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
