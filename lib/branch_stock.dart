import 'package:flutter/material.dart';

import 'api.dart';
import 'crud.dart';
import 'receive_home.dart';
import 'terminal_history.dart';
import 'withdraw_bill_list.dart';
import 'specs.dart';
import 'product_images.dart';
import 'type_image.dart';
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

final _modelImages = <String, String>{};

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
  _Branch(this.id, this.name, [this.image = '']);
  final String id;
  final String name;
  final String image;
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
    final b = map.putIfAbsent(bid,
        () => _Branch(bid, pick(r, ['branchName']), pick(r, ['branchImage'])));
    final item = b.items.putIfAbsent(pick(r, ['productId']), () => _Item(r));
    final model = pick(r, ['modelName']);
    if (model.isNotEmpty) {
      item.models.add(model);
      final img = pick(r, ['modelImage']);
      if (img.isNotEmpty) _modelImages[model] = img;
    }
  }
  return map.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}

class BranchStockPage extends StatefulWidget {
  final bool embedded; // true = ຢູ່ໃນແຖບຫຼັກ (ບໍ່ມີ AppBar ຂອງຕົນເອງ)
  final List<Widget> extra; // ປຸ່ມເພີ່ມໃນແຖວເທິງ ເມື່ອ embedded
  const BranchStockPage(
      {this.embedded = false, this.extra = const [], super.key});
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
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text('ສະຕັອກສາຂາ'), actions: [
              _viewToggle(() => setState(() => _asTable = !_asTable)),
              IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
            ]),
      body: _wrap(FutureBuilder(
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
                  leading: typeThumb(context, b.image,
                      size: 44, icon: Icons.store_outlined, folder: 'branches'),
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
      )),
    );
  }

  Widget _wrap(Widget body) {
    if (!widget.embedded) return body;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
        child: Row(children: [
          Expanded(
              child: Text('ສະຕັອກສາຂາ',
                  style: Theme.of(context).textTheme.titleMedium)),
          ...widget.extra,
          _viewToggle(() => setState(() => _asTable = !_asTable)),
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh)),
        ]),
      ),
      Expanded(child: body),
    ]);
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

  static const _sentStates = {
    'SENT': 'ລະຫວ່າງທາງ',
    'RECEIVED': 'ສາຂາຮັບແລ້ວ',
  };

  /// Units of the part's type: sent from HQ to this branch, and in repair.
  Future<(String, List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
      _units(_Item item) async {
    final balances = asList(await Api.get(
        '/stock/balances?branchId=${widget.branch.id}&limit=2000'));
    var type = '';
    for (final r in balances) {
      if (pick(r, ['productId']) == item.id) type = pick(r, ['typeName']);
    }
    final info = <String, Map<String, dynamic>>{};
    for (final t in asList(await Api.get('/terminals?limit=5000'))) {
      info[pick(t, ['barcode'])] = t;
    }
    bool match(Map<String, dynamic> r) =>
        type.isNotEmpty &&
        pick(r, ['branchId']) == widget.branch.id &&
        pick(info[pick(r, ['barcode'])] ?? {}, ['typeName']) == type;
    Map<String, dynamic> withModel(Map<String, dynamic> r) => {
          ...r,
          'model': info[pick(r, ['barcode'])]?['model']
        };

    final dispatch =
        Map<String, dynamic>.from(await Api.get('/repair/dispatch'));
    final sent = [
      for (final r in asList(dispatch['rows']))
        if (match(r) && _sentStates.containsKey(pick(r, ['status'])))
          withModel(r)
    ];
    final fix = Map<String, dynamic>.from(await Api.get('/repair/hq-fix'));
    final repair = [
      for (final r in [
        for (final x in asList(fix['pending'])) {...x, 'status': 'PENDING'},
        ...asList(fix['tickets']),
      ])
        if (match(r) && _repairStates.containsKey(pick(r, ['status'])))
          withModel(r)
    ];
    return (type, sent, repair);
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.all(12),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
      );

  Widget _unitTile(Map<String, dynamic> u, String state) => ListTile(
        leading: const Icon(Icons.qr_code_2),
        title: SelectableText(pick(u, ['barcode'])),
        subtitle: Text([
          pick(u, ['model']),
          if (pick(u, ['atmId']).isNotEmpty) 'ATM ${pick(u, ['atmId'])}',
          pick(u, ['atmLocation']),
        ].where((v) => v.isNotEmpty).join(' • ')),
        trailing: Text(state),
        onTap: pick(u, ['barcode']).isEmpty
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        HistoryPage(barcode: pick(u, ['barcode'])))),
      );

  bool _grouped = true;

  final _openGroups = <String>{};

  bool _expandAll = false;

  Widget _groupTable(List<_Item> items) {
    final p = pal(context);
    final searching = _q.trim().isNotEmpty;
    const bold = TextStyle(fontWeight: FontWeight.bold);
    bool isOpen(String k) =>
        searching || (_expandAll != _openGroups.contains(k));
    bool isFull(_Item i) =>
        pick(i.row, ['parentProductId']).isEmpty &&
        pick(i.row, ['partType']) == 'FULL';
    Widget pic(String file, String folder, IconData icon) => file.isEmpty
        ? Icon(icon, size: 32, color: p.mut)
        : typeThumb(context, file, size: 44, folder: folder);
    final canEdit = crudSpec('prod')?.canWrite ?? false;
    Widget detail(_Item i) => Row(mainAxisSize: MainAxisSize.min, children: [
          if (canEdit)
            IconButton(
                tooltip: 'ແກ້ໄຂ',
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: () => _editProduct(i)),
          IconButton(
              tooltip: 'ເບິ່ງລາຍລະອຽດ',
              icon: const Icon(Icons.info_outline),
              onPressed: () => _showUnits(i)),
        ]);
    Widget num(String s, TextStyle? style) => SizedBox(
        width: 70, child: Text(s, textAlign: TextAlign.right, style: style));
    Widget line(int depth, Widget lead, Widget img, Widget name, String bin,
            String full, String sub, String total,
            [TextStyle? style, Widget? action]) =>
        Padding(
          padding: EdgeInsets.fromLTRB(12 + depth * 24.0, 6, 12, 6),
          child: Row(children: [
            SizedBox(width: 36, child: lead),
            SizedBox(
                width: 60,
                child: Align(alignment: Alignment.centerLeft, child: img)),
            Expanded(flex: 5, child: name),
            Expanded(child: Text(bin, style: style)),
            num(full, style),
            num(sub, style),
            num(total, style),
            SizedBox(width: 96, child: action),
          ]),
        );
    Widget head(String key, int depth, Widget img, String title, String bin,
        Iterable<_Item> list,
        [Widget? action]) {
      var full = 0.0, sub = 0.0;
      for (final i in list) {
        if (isFull(i)) {
          full += i.qty;
        } else {
          sub += i.qty;
        }
      }
      return InkWell(
        key: ValueKey(key),
        onTap: () => setState(() => _openGroups.contains(key)
            ? _openGroups.remove(key)
            : _openGroups.add(key)),
        child: line(
            depth,
            Icon(isOpen(key) ? Icons.expand_less : Icons.expand_more),
            img,
            Text(title, style: bold),
            bin,
            _fmt(full),
            _fmt(sub),
            _fmt(full + sub),
            bold,
            action),
      );
    }

    final tree = <String, Map<String, List<_Item>>>{};
    final brandPics = <String, String>{};
    for (final i in items) {
      var brand = pick(i.row, ['brandName']);
      if (brand.isEmpty) brand = 'ບໍ່ລະບຸ Brand';
      final logo = pick(i.row, ['brandImage']);
      if (logo.isNotEmpty) brandPics[brand] = logo;
      for (final m in i.models.isEmpty ? ['ບໍ່ລະບຸຮຸ່ນ'] : i.models) {
        tree.putIfAbsent(brand, () => {}).putIfAbsent(m, () => []).add(i);
      }
    }
    final rows = <Widget>[];
    for (final brand in tree.keys.toList()..sort()) {
      final models = tree[brand]!;
      final bk = 'b:$brand';
      rows.add(head(
          bk,
          0,
          pic(brandPics[brand] ?? '', 'brands', Icons.business_outlined),
          brand,
          '',
          {for (final l in models.values) ...l}));
      rows.add(Divider(height: 1, color: p.bd));
      if (!isOpen(bk)) continue;
      for (final model in models.keys.toList()..sort()) {
        final mk = 'm:$brand|$model';
        rows.add(head(
            mk,
            1,
            pic(_modelImages[model] ?? '', 'models', Icons.atm),
            model,
            '',
            models[model]!));
        if (!isOpen(mk)) continue;
        final groups = <String, List<_Item>>{};
        final titles = <String, String>{};
        for (final i in models[model]!) {
          final key = isFull(i) ? i.id : pick(i.row, ['parentProductId']);
          final title = isFull(i) ? i.name : pick(i.row, ['parentName']);
          groups.putIfAbsent(key, () => []).add(i);
          if (title.isNotEmpty) titles[key] = title;
        }
        String titleOf(String k) =>
            k.isEmpty ? 'ບໍ່ໄດ້ຜູກກັບເຄື່ອງໃຫຍ່' : titles[k] ?? k;
        final keys = groups.keys.toList()
          ..sort((a, b) {
            if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
            return titleOf(a).compareTo(titleOf(b));
          });
        for (final k in keys) {
          final list = groups[k]!;
          final subs = list.where((i) => !isFull(i)).toList()
            ..sort((a, b) => a.name.compareTo(b.name));
          final fulls = list.where(isFull).toList();
          final gk = 'g:$brand|$model|$k';
          rows.add(head(
              gk,
              2,
              k.isEmpty ? const SizedBox() : _thumb(k),
              '${titleOf(k)} (${subs.length})',
              fulls.isEmpty ? '' : fulls.first.bin,
              list,
              fulls.isEmpty ? null : detail(fulls.first)));
          if (!isOpen(gk)) continue;
          for (final i in subs) {
            rows.add(InkWell(
              key: ValueKey('i:$brand|$model|$k|${i.id}'),
              onTap: () => _showUnits(i),
              child: line(
                  3,
                  const SizedBox(),
                  _thumb(i.id),
                  Text(i.name),
                  i.bin,
                  '',
                  '${_fmt(i.qty)} ${i.unit}',
                  '',
                  i.low ? TextStyle(color: p.bad) : null,
                  detail(i)),
            ));
          }
        }
      }
    }
    Widget all(String label, IconData icon, bool value) => TextButton.icon(
        icon: Icon(icon),
        label: Text(label),
        onPressed: () => setState(() {
              _expandAll = value;
              _openGroups.clear();
            }));
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        all('ເປີດທັງໝົດ', Icons.unfold_more, true),
        all('ປິດທັງໝົດ', Icons.unfold_less, false),
        const SizedBox(width: 12),
      ]),
      line(
          0,
          const SizedBox(),
          const Text('ຮູບ', style: bold),
          const Text('Brand / Model / ອາໄຫຼ່', style: bold),
          'ບ່ອນເກັບ',
          'ເຕັມ',
          'ຍ່ອຍ',
          'ລວມ',
          bold),
      Divider(height: 1, color: p.bd),
      Expanded(child: ListView(children: rows)),
    ]);
  }

  Future<void> _editProduct(_Item item) async {
    final spec = crudSpec('prod');
    if (spec == null) return;
    Future<Map<String, dynamic>?> find() async {
      for (final e in asList(await Api.get(spec.path))) {
        final m = Map<String, dynamic>.from(e as Map);
        if (pick(m, ['id', 'productId']) == item.id) return m;
      }
      return null;
    }

    void say(String s) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    try {
      final m = await find();
      if (!mounted) return;
      if (m == null) {
        say('ບໍ່ພົບສິນຄ້ານີ້');
        return;
      }
      final ok = await Navigator.push<bool>(
          context, MaterialPageRoute(builder: (_) => CrudForm(spec, row: m)));
      if (ok != true) return;
      final fresh = await find();
      if (!mounted || fresh == null) return;
      setState(() {
        final name = pick(fresh, ['name', 'productName']);
        if (name.isNotEmpty) item.row['productName'] = name;
        for (final k in ['unit', 'partType', 'parentProductId']) {
          if (fresh.containsKey(k)) item.row[k] = fresh[k];
        }
      });
    } catch (e) {
      if (mounted) say('$e');
    }
  }

  Future<void> _openPo(String poNo, String productId) =>
      openPoByNo(context, poNo, highlightProductId: productId);

  void _showAtmUse(String atm, _Item item) {
    final data = Future.wait<dynamic>([
      Api.get('/stock/product-atm-uses?productId=${item.id}'
          '&atmId=${Uri.encodeQueryComponent(atm)}'),
      Api.get('/withdrawals'),
    ]);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * 0.7,
        child: FutureBuilder<List<dynamic>>(
          future: data,
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasError) return Center(child: Text('${s.error}'));
            final uses = asList(s.data![0]);
            final bills = asList(s.data![1])
                .where((w) =>
                    atm.isNotEmpty &&
                    pick(w, ['atmId']) == atm &&
                    asList(w['items'])
                        .any((i) => pick(i, ['productId']) == item.id))
                .toList();
            return ListView(children: [
              ListTile(
                leading: _thumb(item.id),
                title: Text(item.name),
                subtitle: Text(atm.isEmpty ? 'ບໍ່ລະບຸຕູ້' : 'ATM $atm'),
              ),
              const Divider(height: 1),
              _heading('ບັນທຶກການໃຊ້ (${uses.length})'),
              for (final u in uses)
                ListTile(
                  leading: const Icon(Icons.build_outlined),
                  title: Text(pick(u, ['terminalBarcode']).isEmpty
                      ? 'ບໍ່ລະບຸ terminal'
                      : pick(u, ['terminalBarcode'])),
                  subtitle: Text([
                    pick(u, ['useDate']),
                    if (pick(u, ['poNo']).isNotEmpty) 'PO ${pick(u, ['poNo'])}',
                  ].join(' • ')),
                  trailing: Text('${_fmt(_num(u['qty']))} ${item.unit}'),
                ),
              _heading('ໃບເບີກ (${bills.length})'),
              if (bills.isEmpty) const ListTile(title: Text('ບໍ່ມີໃບເບີກ')),
              for (final w in bills)
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(pick(w, ['withdrawNo', 'id'])),
                  subtitle: Text(pick(w, ['barcode'])),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => WithdrawBillListPage(
                              barcode: pick(w, ['barcode']),
                              highlightNo: pick(w, ['withdrawNo', 'id'])))),
                ),
            ]);
          },
        ),
      ),
    );
  }

  Widget _billList(
          _Item item, Future<dynamic> bills, ValueNotifier<String> find) =>
      FutureBuilder<dynamic>(
        future: bills,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (s.hasError) return ListTile(title: Text('${s.error}'));
          return ValueListenableBuilder<String>(
            valueListenable: find,
            builder: (c, text, _) {
              final rows = <Widget>[];
              for (final w in asList(s.data)) {
                final lines = asList(w['items'])
                    .where((i) => pick(i, ['productId']) == item.id)
                    .toList();
                if (lines.isEmpty) continue;
                final no = pick(w, ['withdrawNo', 'id']);
                final atm = pick(w, ['atmId']);
                final code = pick(w, ['barcode']);
                if (!'$no $atm $code'.toLowerCase().contains(text)) continue;
                final qty = lines.fold(0.0, (v, i) => v + _num(i['qty']));
                rows.add(ListTile(
                  dense: true,
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text('$no • ATM ${atm.isEmpty ? '-' : atm}'),
                  subtitle: Text([
                    code,
                    pick(w, ['status'])
                  ].where((v) => v.isNotEmpty).join(' • ')),
                  trailing: Text('${_fmt(qty)} ${item.unit}'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => WithdrawBillListPage(
                              barcode: code, highlightNo: no))),
                ));
              }
              return Column(children: [
                _heading('ໃບເບີກທີ່ມີອາໄຫຼ່ນີ້ (${rows.length})'),
                if (rows.isEmpty) const ListTile(title: Text('ບໍ່ມີໃບເບີກ')),
                ...rows,
                const Divider(height: 1),
              ]);
            },
          );
        },
      );

  void _showUnits(_Item item) {
    final allowed = Api.can('ATM_MANAGE');
    final future = allowed ? _units(item) : null;
    final findText = ValueNotifier('');
    final bills = Api.get('/withdrawals');
    final pos = Api.get('/stock/product-pos?productId=${item.id}');
    final atms = Api.get('/stock/product-atms?productId=${item.id}');
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * 0.9,
        child: Column(children: [
          ListTile(
            leading: _thumb(item.id),
            title: Text(item.name),
            subtitle: Text('ໃນສະຕັອກ ${_fmt(item.qty)} ${item.unit}'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: TextField(
              onChanged: (v) => findText.value = v.trim().toLowerCase(),
              decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search),
                  hintText: 'ຄົ້ນຫາ ATM ID / ສະຖານທີ່ / PO'),
            ),
          ),
          const Divider(height: 1),
          FutureBuilder(
            future: pos,
            builder: (c, s) {
              if (s.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (s.hasError) return ListTile(title: Text('${s.error}'));
              final all = asList(s.data)
                  .map((e) => Map<String, dynamic>.from(e as Map))
                  .toList();
              return ValueListenableBuilder<String>(
                  valueListenable: findText,
                  builder: (c, text, _) {
                    final list = all
                        .where((r) => [
                              pick(r, ['poNo']),
                              pick(r, ['grnNo']),
                              pick(r, ['atmId']),
                              pick(r, ['atmLocation']),
                            ].join(' ').toLowerCase().contains(text))
                        .toList();
                    return Column(children: [
                      _heading('ຊື້ຈາກ PO (${list.length})'),
                      if (list.isEmpty)
                        const ListTile(
                            title: Text('ບໍ່ພົບການຮັບເຂົ້າຂອງອາໄຫຼ່ນີ້'))
                      else
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 180),
                          child: ListView(shrinkWrap: true, children: [
                            for (final r in list)
                              ListTile(
                                dense: true,
                                leading:
                                    const Icon(Icons.receipt_long_outlined),
                                onTap: pick(r, ['poNo']).isEmpty
                                    ? null
                                    : () => _openPo(pick(r, ['poNo']), item.id),
                                title: Text(pick(r, ['poNo']).isEmpty
                                    ? 'ບໍ່ມີເລກ PO'
                                    : 'PO ${pick(r, ['poNo'])}'),
                                subtitle: Text([
                                  pick(r, ['grnNo']),
                                  pick(r, ['receiptDate']),
                                  pick(r, ['branchName']),
                                ].where((v) => v.isNotEmpty).join(' • ')),
                                trailing:
                                    Text('${pick(r, ['qty'])} ${item.unit}'),
                              ),
                          ]),
                        ),
                      const Divider(height: 1),
                    ]);
                  });
            },
          ),
          FutureBuilder(
            future: atms,
            builder: (c, s) {
              if (s.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (s.hasError) return ListTile(title: Text('${s.error}'));
              final all = asList(s.data)
                  .map((e) => Map<String, dynamic>.from(e as Map))
                  .toList();
              return ValueListenableBuilder<String>(
                  valueListenable: findText,
                  builder: (c, text, _) {
                    final list = all
                        .where((r) => [
                              pick(r, ['poNo']),
                              pick(r, ['grnNo']),
                              pick(r, ['atmId']),
                              pick(r, ['atmLocation']),
                            ].join(' ').toLowerCase().contains(text))
                        .toList();
                    final used = list.fold(0.0, (v, r) => v + _num(r['qty']));
                    return Column(children: [
                      _heading(
                          'ໃຊ້ກັບຕູ້ ATM (${list.length} ຕູ້ • ລວມ ${_fmt(used)} ${item.unit})'),
                      if (list.isEmpty)
                        const ListTile(title: Text('ຍັງບໍ່ມີບັນທຶກການໃຊ້'))
                      else
                        ConstrainedBox(
                          constraints: BoxConstraints(
                              maxHeight: MediaQuery.of(c).size.height * 0.18),
                          child: ListView(shrinkWrap: true, children: [
                            for (final r in list)
                              ListTile(
                                dense: true,
                                leading: const Icon(Icons.atm),
                                onTap: () =>
                                    _showAtmUse(pick(r, ['atmId']), item),
                                title: Text(pick(r, ['atmId']).isEmpty
                                    ? 'ບໍ່ລະບຸຕູ້'
                                    : 'ATM ${pick(r, ['atmId'])}'),
                                subtitle: Text([
                                  pick(r, ['atmLocation']),
                                  pick(r, ['lastDate']),
                                ].where((v) => v.isNotEmpty).join(' • ')),
                                trailing: Text(
                                    '${_fmt(_num(r['qty']))} ${item.unit}'),
                              ),
                          ]),
                        ),
                      const Divider(height: 1),
                    ]);
                  });
            },
          ),
          Expanded(
            child: future == null
                ? const Center(child: Text('ບໍ່ມີສິດເບິ່ງຂໍ້ມູນ Terminal'))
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
                      final (type, sent, repair) = data;
                      return ListView(children: [
                        _billList(item, bills, findText),
                        _heading('ສົ່ງຈາກ HQ: $type (${sent.length})'),
                        if (sent.isEmpty)
                          const ListTile(
                              title:
                                  Text('ຍັງບໍ່ໄດ້ບັນທຶກເລກ barcode ທີ່ສົ່ງ')),
                        for (final u in sent)
                          _unitTile(u, _sentStates[pick(u, ['status'])] ?? ''),
                        _heading('ກຳລັງສ້ອມແປງ / ລໍຖ້າສົ່ງ (${repair.length})'),
                        for (final u in repair)
                          _unitTile(
                              u, _repairStates[pick(u, ['status'])] ?? ''),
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
        IconButton(
            tooltip: 'ຈັດກຸ່ມຕາມເຄື່ອງໃຫຍ່',
            icon: Icon(
                _grouped ? Icons.account_tree : Icons.account_tree_outlined),
            onPressed: () => setState(() => _grouped = !_grouped)),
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
          child: _grouped
              ? _groupTable(items)
              : _asTable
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
                              DataCell(SizedBox(
                                  width:
                                      MediaQuery.of(context).size.width * 0.22,
                                  child: Text(items[n].name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis))),
                              DataCell(SizedBox(
                                  width:
                                      MediaQuery.of(context).size.width * 0.18,
                                  child: Text(items[n].models.join(', '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis))),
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
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: p.bd),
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
