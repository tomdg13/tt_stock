import 'dart:typed_data';
import 'package:flutter/foundation.dart' show compute, debugPrint;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as imglib;
import 'api.dart';
import 'po_excel.dart';
import 'price_report_export.dart' show shareUnitsPdf;
import 'product_images.dart' show productImageUrl;
import 'theme.dart';
import 'widgets.dart';

double _num(String v) => double.tryParse(v.replaceAll(',', '')) ?? 0;

String _d(String? v) => (v == null || v.isEmpty) ? '-' : v;

String _normPo(String v) =>
    v.trim().toUpperCase().replaceFirst(RegExp(r'^PO0+'), 'PO');

String _money(double v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  final s = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '${neg ? '-' : ''}${b.toString()}.${parts[1]}';
}

int _cnt(Map<String, dynamic> m) {
  final q = _num(pick(m, ['qtyChange', 'qty', 'quantity', 'delta'])).round();
  return q < 1 ? 1 : q;
}

class _PoRow {
  final String po;
  String branch = '';
  String date = '';
  String currency = '';
  int lines = 0;
  double qty = 0;
  double amount = 0;
  final List<Map<String, dynamic>> items = [];
  _PoRow(this.po);
}

/// Report 6: tick one or more POs, then show their items one row per unit.
class PoReportPage extends StatefulWidget {
  const PoReportPage({super.key});
  @override
  State<PoReportPage> createState() => _PoReportPageState();
}

class _PoReportPageState extends State<PoReportPage> {
  late Future<List<_PoRow>> _f = _load();
  String _q = '';
  final Set<String> _sel = <String>{};
  List<_PoRow> _all = [];

  Future<List<_PoRow>> _load() async {
    final d = await Api.get('/stock/movements?type=purchase_in&limit=5000');
    final map = <String, _PoRow>{};
    for (final e in asList(d)) {
      if (e is Map) {
        final m = Map<String, dynamic>.from(e);
        final po = pick(m, ['poNo']);
        if (po.isEmpty) continue;
        final r = map.putIfAbsent(po, () => _PoRow(po));
        final q = _num(pick(m, ['qtyChange', 'qty']));
        final a = pick(m, ['amount']);
        r.items.add(m);
        r.lines++;
        r.qty += q;
        r.amount += a.isNotEmpty ? _num(a) : q * _num(pick(m, ['unitCost']));
        if (r.branch.isEmpty) r.branch = pick(m, ['branchName', 'branchId']);
        if (r.currency.isEmpty) r.currency = pick(m, ['currency']);
        final day =
            pick(m, ['receiptDate', 'createdAt', 'movementDate', 'date']);
        final dd = day.length >= 10 ? day.substring(0, 10) : day;
        if (dd.compareTo(r.date) > 0) r.date = dd;
      }
    }
    final out = map.values.toList();
    out.sort((a, b) => b.date.compareTo(a.date));
    _all = out;
    return out;
  }

  Future<void> _refresh() async {
    setState(() => _f = _load());
    await _f;
  }

  bool _match(_PoRow r) =>
      _q.isEmpty ||
      r.po.toUpperCase().contains(_q) ||
      r.branch.toUpperCase().contains(_q);

  void _open() {
    final chosen = [
      for (final r in _all)
        if (_sel.contains(r.po)) r
    ];
    if (chosen.isEmpty) return;
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => _PoItemsPage(pos: chosen)));
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      appBar: AppBar(
          title: const Text('ລາຍງານອາໄຫຼ່',
              style: TextStyle(fontWeight: FontWeight.w700))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: FilledButton.icon(
            onPressed: _sel.isEmpty ? null : _open,
            icon: const Icon(Icons.table_rows_outlined),
            label: Text('ສະແດງລາຍການ (${_sel.length} PO)'),
          ),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'ຄົ້ນຫາ PO',
                border: OutlineInputBorder(),
                isDense: true),
            onChanged: (v) => setState(() => _q = v.trim().toUpperCase()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            TextButton(
                onPressed: () => setState(() {
                      for (final r in _all) {
                        if (_match(r)) _sel.add(r.po);
                      }
                    }),
                child: const Text('ເລືອກທັງໝົດ')),
            TextButton(
                onPressed: () => setState(() => _sel.clear()),
                child: const Text('ລ້າງ')),
            const Spacer(),
            Text('${_sel.length} PO', style: TextStyle(color: p.mut)),
          ]),
        ),
        Expanded(
          child: FutureBuilder<List<_PoRow>>(
            future: _f,
            builder: (context, snap) {
              final done = snap.connectionState == ConnectionState.done;
              if (done == false) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${snap.error}', style: TextStyle(color: p.bad)),
                    const SizedBox(height: 8),
                    FilledButton(
                        onPressed: _refresh, child: const Text('ລອງໃໝ່')),
                  ]),
                );
              }
              final all = snap.data ?? const <_PoRow>[];
              final rows = [
                for (final r in all)
                  if (_match(r)) r
              ];
              if (rows.isEmpty) {
                return const Center(child: Text('ບໍ່ພົບ PO'));
              }
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => Divider(height: 1, color: p.bd),
                  itemBuilder: (context, i) {
                    final r = rows[i];
                    return CheckboxListTile(
                      value: _sel.contains(r.po),
                      onChanged: (bool? v) => setState(() {
                        if (v == true) {
                          _sel.add(r.po);
                        } else {
                          _sel.remove(r.po);
                        }
                      }),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(r.po,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                          [r.branch, r.date]
                              .where((e) => e.isNotEmpty)
                              .join(' · '),
                          style: TextStyle(color: p.mut, fontSize: 12)),
                      secondary: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${r.lines} ລາຍການ · +${r.qty.round()}',
                              style: const TextStyle(fontSize: 13)),
                          Text('${_money(r.amount)} ${r.currency}',
                              style: TextStyle(color: p.mut, fontSize: 12)),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _Unit {
  final String po, imgUrl, brand, model, full, part, atm, terminal, serial;
  const _Unit({
    required this.po,
    required this.imgUrl,
    required this.brand,
    required this.model,
    required this.full,
    required this.part,
    required this.atm,
    required this.terminal,
    required this.serial,
  });
}

class _PoItemsPage extends StatefulWidget {
  final List<_PoRow> pos;
  const _PoItemsPage({required this.pos});
  @override
  State<_PoItemsPage> createState() => _PoItemsPageState();
}

class _PoItemsPageState extends State<_PoItemsPage> {
  late Future<List<_Unit>> _f = _build();
  List<_Unit> _units = [];
  String _q = '';
  bool _busy = false;

  Future<List<_Unit>> _build() async {
    final prod = <String, Map<String, String>>{};
    final pd = await Api.get('/products?limit=200');
    for (final e in asList(pd)) {
      if (e is Map) {
        final m = Map<String, dynamic>.from(e);
        final id = pick(m, ['id', 'productId']);
        if (id.isEmpty) continue;
        prod[id] = {
          'name': pick(m, ['name', 'productName']),
          'type': pick(m, ['partType']).toUpperCase(),
          'parent': pick(m, ['parentProductId']),
          'brand': pick(m, ['brandName']),
          'typeId': pick(m, ['typeId']),
          'img': pick(m, ['imageUrl', 'image', 'photo']),
          'model': m['modelNames'] is List
              ? (m['modelNames'] as List).map((x) => '$x').join('/')
              : '',
        };
      }
    }
    final terms = <Map<String, dynamic>>[];
    try {
      final td = await Api.get('/terminals?limit=5000');
      for (final e in asList(td)) {
        if (e is Map) terms.add(Map<String, dynamic>.from(e));
      }
    } catch (e) {
      debugPrint('[PO6] terminals failed: $e');
    }
    final ids = <String>{
      for (final r in widget.pos)
        for (final m in r.items)
          if (pick(m, ['productId']).isNotEmpty) pick(m, ['productId'])
    };
    final bcs = <String, List<String>>{};
    await Future.wait(ids.map((id) async {
      try {
        final d =
            await Api.get('/products/${Uri.encodeComponent(id)}/barcodes');
        if (d is List) bcs[id] = d.map((x) => '$x').toList();
      } catch (e) {
        debugPrint('[PO6] barcodes failed $id: $e');
      }
    }));

    final out = <_Unit>[];
    for (final r in widget.pos) {
      final po = _normPo(r.po);
      final mine = terms
          .where((t) => _normPo(pick(t, ['poNumber', 'poNo'])) == po)
          .toList();
      mine.sort((a, b) => _num(pick(a, ['terminalId']))
          .compareTo(_num(pick(b, ['terminalId']))));
      final pool = <String, List<Map<String, dynamic>>>{};
      for (final t in mine) {
        pool
            .putIfAbsent(pick(t, ['typeId']), () => <Map<String, dynamic>>[])
            .add(t);
      }
      final order = [...r.items];
      order.sort((a, b) =>
          _num(pick(a, ['itemId'])).compareTo(_num(pick(b, ['itemId']))));
      final used = <String, int>{};
      final assign = <String, Map<String, dynamic>>{};
      for (final m in order) {
        final ty = prod[pick(m, ['productId'])]?['typeId'] ?? '';
        final list = pool[ty] ?? const <Map<String, dynamic>>[];
        for (var i = 0; i < _cnt(m); i++) {
          final k = used[ty] ?? 0;
          used[ty] = k + 1;
          if (k < list.length) assign['${pick(m, ['itemId'])}#$i'] = list[k];
        }
      }
      for (final m in r.items) {
        final pid = pick(m, ['productId']);
        final info = prod[pid] ?? const <String, String>{};
        final name = pick(m, ['productName', 'name', 'productId']);
        final partial = info['type'] == 'PARTIAL';
        final parentName =
            partial ? (prod[info['parent'] ?? '']?['name'] ?? '') : '';
        final full = partial ? (parentName.isEmpty ? name : parentName) : name;
        final b = bcs[pid] ?? const <String>[];
        for (var i = 0; i < _cnt(m); i++) {
          final t = assign['${pick(m, ['itemId'])}#$i'];
          final atmId = t == null ? '' : pick(t, ['atmId']);
          out.add(_Unit(
            po: r.po,
            imgUrl: productImageUrl(info['img'] ?? ''),
            brand: _d(info['brand']),
            model: _d(info['model']),
            full: full,
            part: partial ? name : '-',
            atm: t == null ? '-' : (atmId.isEmpty ? 'Stock' : atmId),
            terminal: t == null ? '-' : _d(pick(t, ['barcode'])),
            serial: b.isEmpty ? '-' : b.join(' / '),
          ));
        }
      }
    }
    _units = out;
    return out;
  }

  bool _match(_Unit u) {
    if (_q.isEmpty) return true;
    final s = [u.po, u.brand, u.model, u.full, u.part, u.atm, u.terminal, u.serial]
        .join(' ')
        .toUpperCase();
    return s.contains(_q);
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final shown = [
        for (final u in _units)
          if (_match(u)) u
      ];
      final thumbs = await _poThumbs(<String>{
        for (final u in shown)
          if (u.imgUrl.isNotEmpty) u.imgUrl
      });
      final rows = <List<Object>>[
        <Object>[
          'No',
          'Image',
          'Brand',
          'Model',
          'Full part',
          'Part',
          'Amount',
          'ATM',
          'Terminal',
          'Serial / Barcode',
          'PO'
        ],
      ];
      final images = <XlImage>[];
      final heights = <int, double>{};
      var n = 0;
      for (final u in shown) {
        n++;
        final th = thumbs[u.imgUrl];
        if (th != null) {
          images.add(XlImage(
              row: rows.length,
              col: 1,
              key: u.imgUrl,
              bytes: th.bytes,
              w: th.w,
              h: th.h));
          heights[rows.length] = 40.0;
        }
        rows.add(<Object>[
          n,
          '',
          u.brand,
          u.model,
          u.full,
          u.part,
          1,
          u.atm,
          u.terminal,
          u.serial,
          u.po
        ]);
      }
      final label = widget.pos.length == 1
          ? widget.pos.first.po
          : '${widget.pos.length}PO';
      final safe = label.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final tn = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final stamp =
          '${two(tn.month)}${two(tn.day)}_${two(tn.hour)}${two(tn.minute)}';
      await sharePoXlsx(
        fileName: 'PO_${safe}_units_$stamp.xlsx',
        rows: rows,
        boldRows: {0},
        widths: [6, 14, 10, 22, 38, 30, 8, 12, 20, 44, 10],
        images: images,
        rowHeights: heights,
      );
    } catch (e) {
      debugPrint('[PO6] export failed: $e');
      messenger.showSnackBar(SnackBar(content: Text('ດາວໂຫຼດບໍ່ສຳເລັດ: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final shown = [
        for (final u in _units)
          if (_match(u)) u
      ];
      final label = widget.pos.length == 1
          ? widget.pos.first.po
          : '${widget.pos.length}PO';
      final names = widget.pos.map((r) => r.po).join(', ');
      await shareUnitsPdf(
        title: 'ລາຍງານອາໄຫຼ່',
        subtitle: 'PO: $names · ${shown.length} units',
        fileLabel: label.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_'),
        rows: [
          for (final u in shown)
            [u.brand, u.model, u.full, u.part, u.atm, u.terminal, u.serial, u.po]
        ],
        imgUrls: [for (final u in shown) u.imgUrl],
      );
    } catch (e) {
      debugPrint('[PO6] pdf failed: $e');
      messenger.showSnackBar(SnackBar(content: Text('PDF ບໍ່ສຳເລັດ: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    const wNo = 44.0;
    const wImg = 56.0;
    const wBrand = 64.0;
    const wModel = 130.0;
    const wFull = 200.0;
    const wPart = 150.0;
    const wQty = 50.0;
    const wAtm = 90.0;
    const wTerm = 130.0;
    const wSer = 260.0;
    const wPo = 90.0;
    const tableW = wNo +
        wImg +
        wBrand +
        wModel +
        wFull +
        wPart +
        wQty +
        wAtm +
        wTerm +
        wSer +
        wPo +
        16;

    Widget cell(double w, Widget child) => SizedBox(
          width: w,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
                padding: const EdgeInsets.only(right: 8), child: child),
          ),
        );
    Widget head(double w, String t) => cell(
        w,
        Text(t,
            style: TextStyle(
                fontWeight: FontWeight.w700, fontSize: 13, color: p.mut)));
    Widget txt(String t, {int lines = 2}) => Text(t,
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13));

    return Scaffold(
      appBar: AppBar(
        title: Text(
            widget.pos.length == 1
                ? widget.pos.first.po
                : '${widget.pos.length} PO',
            style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        indicatorColor: Colors.transparent,
        onDestinationSelected: (i) {
          if (i == 0) _export();
          if (i == 1) _exportPdf();
        },
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.table_view_outlined), label: 'Excel'),
          NavigationDestination(
              icon: Icon(Icons.picture_as_pdf_outlined), label: 'PDF'),
        ],
      ),
      body: FutureBuilder<List<_Unit>>(
        future: _f,
        builder: (context, snap) {
          final done = snap.connectionState == ConnectionState.done;
          if (done == false) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
                child: Text('${snap.error}', style: TextStyle(color: p.bad)));
          }
          final rows = [
            for (final u in _units)
              if (_match(u)) u
          ];
          return Column(children: [
            if (_busy) const LinearProgressIndicator(),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: TextField(
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Terminal / Serial / ອາໄຫຼ່ / PO',
                    border: OutlineInputBorder(),
                    isDense: true),
                onChanged: (v) =>
                    setState(() => _q = v.trim().toUpperCase()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    '${widget.pos.length} PO · ${rows.length} / ${_units.length} ຊິ້ນ',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: tableW,
                  child: Column(children: [
                    Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        border: Border(bottom: BorderSide(color: p.bd)),
                      ),
                      child: Row(children: [
                        head(wNo, '#'),
                        head(wImg, 'ຮູບ'),
                        head(wBrand, 'Brand'),
                        head(wModel, 'Model'),
                        head(wFull, 'ອາໄຫຼ່ເຕັມ'),
                        head(wPart, 'ອາໄຫຼ່ຍ່ອຍ'),
                        head(wQty, 'ຈຳນວນ'),
                        head(wAtm, 'ATM'),
                        head(wTerm, 'Terminal'),
                        head(wSer, 'Serial / Barcode'),
                        head(wPo, 'PO'),
                      ]),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemExtent: 60,
                        itemCount: rows.length,
                        itemBuilder: (context, i) {
                          final u = rows[i];
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(color: p.bd)),
                            ),
                            child: Row(children: [
                              cell(wNo, Text('${i + 1}')),
                              cell(
                                  wImg,
                                  u.imgUrl.isEmpty
                                      ? Icon(Icons.image_outlined, color: p.mut)
                                      : ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: Image.network(u.imgUrl,
                                              width: 44,
                                              height: 44,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  Icon(
                                                      Icons
                                                          .broken_image_outlined,
                                                      color: p.mut)),
                                        )),
                              cell(wBrand, txt(u.brand)),
                              cell(wModel, txt(u.model)),
                              cell(
                                  wFull,
                                  Text(u.full,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13))),
                              cell(wPart, txt(u.part)),
                              cell(wQty, txt('1')),
                              cell(wAtm, txt(u.atm)),
                              cell(wTerm, txt(u.terminal)),
                              cell(wSer, txt(u.serial)),
                              cell(wPo, txt(u.po)),
                            ]),
                          );
                        },
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _PoThumb {
  final Uint8List bytes;
  final int w;
  final int h;
  const _PoThumb(this.bytes, this.w, this.h);
}

List<Object>? _poMakeThumb(Uint8List b) {
  final im = imglib.decodeImage(b);
  if (im == null) return null;
  final sq = imglib.copyResizeCropSquare(im, size: 96);
  final jpg = Uint8List.fromList(imglib.encodeJpg(sq, quality: 78));
  return <Object>[jpg, 48, 48];
}

Future<Map<String, _PoThumb>> _poThumbs(Set<String> urls) async {
  final out = <String, _PoThumb>{};
  await Future.wait(urls.map((u) async {
    try {
      final res =
          await http.get(Uri.parse(u)).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final r = await compute(_poMakeThumb, res.bodyBytes);
        if (r != null) {
          out[u] = _PoThumb(r[0] as Uint8List, r[1] as int, r[2] as int);
        }
      }
    } catch (e) {
      debugPrint('[PO6] image failed $u: $e');
    }
  }));
  return out;
}
