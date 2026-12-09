import 'package:flutter/material.dart';
import 'api.dart';
import 'po_count_compare.dart';
import 'receive_home.dart' show openPoByNo;
import 'terminal_actions.dart' show printTerminalBarcode;
import 'theme.dart';
import 'widgets.dart';

/// Barcode setup: pick a PO, then open it in the per-unit table (Terminal / Serial / Barcode).
class BarcodeSetupPage extends StatefulWidget {
  const BarcodeSetupPage({super.key});
  @override
  State<BarcodeSetupPage> createState() => _BarcodeSetupPageState();
}

class _BarcodeSetupPageState extends State<BarcodeSetupPage> {
  late Future<dynamic> _f =
      Api.get('/stock/movements?type=purchase_in&limit=5000');
  final _q = TextEditingController();
  final Set<String> _sel = {};
  bool _printing = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _groups(dynamic d) {
    final m = <String, Map<String, dynamic>>{};
    for (final r in asList(d)) {
      final po = pick(r, ['poNo', 'poNumber', 'po']);
      if (po.isEmpty) continue;
      final g = m.putIfAbsent(
          po,
          () => {
                'po': po,
                'branch': pick(r, ['branchName']),
                'grn': pick(r, ['grnNo', 'refNo']),
                'items': 0,
                'qty': 0.0,
              });
      g['items'] = (g['items'] as int) + 1;
      g['qty'] =
          (g['qty'] as double) + num0(pick(r, ['qtyChange', 'qty'])).toDouble();
    }
    return m.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      appBar: AppBar(title: const Text('ຕັ້ງຄ່າ Barcode')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), hintText: 'ຄົ້ນຫາ PO'),
          ),
        ),
        Expanded(
          child: FutureBuilder<dynamic>(
            future: _f,
            builder: (c, s) {
              if (s.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (s.hasError) return Center(child: Text('${s.error}'));
              final q = _q.text.trim().toLowerCase();
              final rows = _groups(s.data)
                  .where((g) =>
                      q.isEmpty || '${g['po']}'.toLowerCase().contains(q))
                  .toList();
              return RefreshIndicator(
                onRefresh: () async {
                  setState(() => _f =
                      Api.get('/stock/movements?type=purchase_in&limit=5000'));
                  await _f;
                },
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (c, i) {
                    final g = rows[i];
                    final po = '${g['po']}';
                    return ListTile(
                      leading: Checkbox(
                          value: _sel.contains(po),
                          onChanged: (v) => setState(() =>
                              v == true ? _sel.add(po) : _sel.remove(po))),
                      title: Text('PO ${g['po']}',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                          '${g['branch']} · ${g['grn']} · ${g['items']} ລາຍການ',
                          style: TextStyle(color: p.mut)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openPoByNo(context, '${g['po']}',
                          startMode: 2, lockMode: true),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
      bottomNavigationBar: _sel.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  Expanded(
                      child: OutlinedButton(
                          onPressed: () => setState(_sel.clear),
                          child: Text('ລ້າງ (${_sel.length})'))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: FilledButton.tonalIcon(
                          icon: const Icon(Icons.format_list_numbered),
                          label: const Text('ເບິ່ງລາຍການ'),
                          onPressed: () {
                            final l = _sel.toList();
                            openPoByNo(context, l.first,
                                startMode: 2,
                                lockMode: true,
                                more: l.sublist(1));
                          })),
                  const SizedBox(width: 10),
                  Expanded(
                      child: FilledButton.tonalIcon(
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('ທຽບກັບການນັບ'),
                          onPressed: () => openPoCountCompare(context, _sel))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: FilledButton.icon(
                          icon: const Icon(Icons.print_outlined),
                          label: Text(
                              _printing ? 'ກຳລັງພິມ...' : 'ພິມ Barcode ທັງໝົດ'),
                          onPressed: _printing ? null : _printSel)),
                ]),
              ),
            ),
    );
  }

  Future<void> _printSel() async {
    setState(() => _printing = true);
    try {
      final d = await Api.get('/terminals?limit=5000');
      final terms = asList(d)
          .where((m) => _sel.contains(pick(m, ['poNumber', 'poNo'])))
          .toList();
      if (terms.isEmpty) {
        if (mounted) _toast(context, 'ບໍ່ພົບ Terminal ຂອງ PO ທີ່ເລືອກ');
        return;
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('ຢືນຢັນ'),
          content: Text('ພິມ ${terms.length} ສະຕິກເກີ ຈາກ ${_sel.length} PO?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('ຍົກເລີກ')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('ພິມ')),
          ],
        ),
      );
      if (ok != true) return;
      for (final m in terms) {
        if (!mounted) return;
        await printTerminalBarcode(context, m);
        await Future.delayed(const Duration(milliseconds: 800));
      }
    } catch (e) {
      if (mounted) _toast(context, '$e');
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }
}

void _toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}
