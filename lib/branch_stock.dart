import 'package:flutter/material.dart';

import 'api.dart';
import 'product_images.dart';
import 'theme.dart';
import 'widgets.dart';

double _num(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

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
  _Branch(this.name);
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
    final b = map.putIfAbsent(bid, () => _Branch(pick(r, ['branchName'])));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ສະຕັອກສາຂາ'), actions: [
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
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              _BranchItemsPage(branch: b, images: _img))),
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
    const ph = SizedBox(
        width: 44, height: 44, child: Icon(Icons.image_outlined));
    final url = productImageUrl(widget.images[id] ?? '');
    if (url.isEmpty) return ph;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(url,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => ph),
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
      appBar: AppBar(title: Text(widget.branch.name)),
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
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: p.bd),
            itemBuilder: (c, n) {
              final i = items[n];
              return ListTile(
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
