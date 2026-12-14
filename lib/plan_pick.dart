import 'package:flutter/material.dart';
import 'api.dart';
import 'image_search.dart' show SearchTools;
import 'plan_bar.dart';
import 'product_images.dart' show productImageUrl;

class PlanPickPage extends StatefulWidget {
  final List<Map<String, dynamic>> items;
  final Future<void> Function() onExport;
  const PlanPickPage({super.key, required this.items, required this.onExport});
  @override
  State<PlanPickPage> createState() => _PlanPickPageState();
}

class _PlanPickPageState extends State<PlanPickPage> {
  final _qc = TextEditingController();
  String _q = '';
  final Set<Map<String, dynamic>> _sel = {};
  final Map<Map<String, dynamic>, num> _amt = {};

  num? _n(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}');

  String _fmt(num v) => v % 1 == 0 ? '${v.toInt()}' : '$v';

  num? _must(Map<String, dynamic> x) =>
      x['isNew'] == true ? null : _n(x['must'] ?? x['qty']);

  num? _suggest(Map<String, dynamic> x) {
    final b = _n(x['buyQty']);
    if (b != null && b > 0) return b;
    final m = _must(x);
    return (m != null && m > 0) ? m : null;
  }

  Future<num?> _askQty(Map<String, dynamic> x) async {
    final cur = _amt[x] ?? _suggest(x);
    final c = TextEditingController(text: cur == null ? '' : _fmt(cur));
    final m = _must(x);
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${x['name'] ?? ''}',
            maxLines: 2, overflow: TextOverflow.ellipsis),
        content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ຕ້ອງຊື້ ${m == null ? '-' : _fmt(m)} ${x['unit'] ?? ''}'),
              const SizedBox(height: 8),
              TextField(
                controller: c,
                autofocus: true,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration:
                    InputDecoration(labelText: 'ຈຳນວນຊື້ (${x['unit'] ?? ''})'),
                onSubmitted: (v) => Navigator.pop(d, v),
              ),
            ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(d, c.text),
              child: const Text('ຕົກລົງ')),
        ],
      ),
    );
    if (r == null) return null;
    final v = num.tryParse(r.trim());
    if (v == null || v <= 0) return null;
    return v;
  }

  Future<void> _tick(Map<String, dynamic> x) async {
    final v = await _askQty(x);
    if (v == null || !mounted) return;
    setState(() {
      _sel.add(x);
      _amt[x] = v;
    });
  }

  void _save() {
    for (final x in _sel) {
      final v = _amt[x] ?? _suggest(x);
      if (v != null) x['buyQty'] = v;
    }
    Navigator.pop(context, _sel.toList());
  }

  String _selQtyTxt() {
    if (_sel.isEmpty) return '';
    num t = 0;
    for (final x in _sel) {
      t += _amt[x] ?? _suggest(x) ?? 0;
    }
    return ' • ຊື້ ${_fmt(t)}';
  }

  Widget? _subOf(Map<String, dynamic> x, String sub) {
    final m = _must(x);
    final info = [sub, if (m != null) 'ຕ້ອງຊື້ ${_fmt(m)}']
        .where((e) => e.isNotEmpty)
        .join(' • ');
    if (!_sel.contains(x)) return info.isEmpty ? null : Text(info);
    final a = _amt[x] ?? _suggest(x);
    return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          if (info.isNotEmpty) Text(info),
          ActionChip(
            visualDensity: VisualDensity.compact,
            avatar: const Icon(Icons.edit, size: 16),
            label: Text('ຊື້ ${a == null ? '?' : _fmt(a)} ${x['unit'] ?? ''}'),
            onPressed: () async {
              final v = await _askQty(x);
              if (v != null && mounted) setState(() => _amt[x] = v);
            },
          ),
        ]);
  }

  @override
  void dispose() {
    _qc.dispose();
    super.dispose();
  }

  void _onQ(String v) => setState(() => _q = v.trim().toLowerCase());

  Widget _thumb(String raw) {
    final url = productImageUrl(raw);
    final holder = Container(
        width: 44,
        height: 44,
        color: Colors.black12,
        child: const Icon(Icons.inventory_2_outlined, size: 20));
    if (url.isEmpty) return holder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
          width: 44,
          height: 44,
          child: Image.network(url,
              fit: BoxFit.cover,
              headers: Api.token == null
                  ? null
                  : {'Authorization': 'Bearer ${Api.token}'},
              errorBuilder: (_, __, ___) => holder)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shown = widget.items.where((x) {
      if (_q.isEmpty) return true;
      return ['name', 'brand', 'bin']
          .any((k) => '${x[k] ?? ''}'.toLowerCase().contains(_q));
    }).toList();
    final nSel = shown.where((x) => _sel.contains(x)).length;
    return Scaffold(
      appBar: AppBar(title: Text('ເລືອກເພີ່ມ (${_sel.length})')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _qc,
            decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: 'ຄົ້ນຫາອາໄຫຼ່',
                suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                  SearchTools(onResult: (v) {
                    _qc.text = v;
                    _onQ(v);
                  }),
                  IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _qc.clear();
                        _onQ('');
                      }),
                ])),
            onChanged: _onQ,
          ),
        ),
        Material(
          color: cs.surfaceContainerHighest,
          child: CheckboxListTile(
            tristate: true,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: nSel == 0 ? false : (nSel == shown.length ? true : null),
            title: Text('ເລືອກທັງໝົດ (${shown.length})',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            onChanged: (_) => setState(() {
              if (nSel == shown.length) {
                for (final x in shown) {
                  _sel.remove(x);
                  _amt.remove(x);
                }
              } else {
                for (final x in shown) {
                  _sel.add(x);
                  final s = _suggest(x);
                  if (s != null) _amt.putIfAbsent(x, () => s);
                }
              }
            }),
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? const Center(child: Text('ບໍ່ມີຂໍ້ມູນ'))
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final x = shown[i];
                    final sub = ['${x['brand'] ?? ''}', '${x['bin'] ?? ''}']
                        .where((e) => e.isNotEmpty)
                        .join(' • ');
                    return CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _sel.contains(x),
                      secondary: _thumb('${x['imageUrl'] ?? ''}'),
                      title: Text('${x['name'] ?? ''}'),
                      subtitle: _subOf(x, sub),
                      onChanged: (v) {
                        if (v == true) {
                          _tick(x);
                        } else {
                          setState(() {
                            _sel.remove(x);
                            _amt.remove(x);
                          });
                        }
                      },
                    );
                  }),
        ),
      ]),
      bottomNavigationBar: PlanNav(
        summary:
            'ເລືອກແລ້ວ ${_sel.length} / ${widget.items.length}${_selQtyTxt()}',
        items: [
          PlanNavItem(Icons.save_outlined, 'ບັນທຶກ (${_sel.length})',
              _sel.isEmpty ? null : _save),
          PlanNavItem(Icons.checklist, 'ລາຍການ',
              () => Navigator.pop(context, <Map<String, dynamic>>[])),
          PlanNavItem(
              Icons.table_view_outlined, 'Excel', () => widget.onExport()),
        ],
      ),
    );
  }
}
