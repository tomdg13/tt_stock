import 'package:flutter/material.dart';
import 'api.dart';
import 'widgets.dart';
import 'terminal_dispatch.dart';
import 'terminal_fix_docs.dart';
import 'terminal_actions.dart' show TerminalInfoPage;
import 'type_image.dart';

String _branchOf(Map r) => '${r['branchName'] ?? 'ບໍ່ຮູ້ສາຂາ'}';

/// ສ້ອມແປງ Terminal: MA -> SENT -> RECEIVED -> DONE (GET/POST /repair/hq-fix)
class TerminalFixPage extends StatefulWidget {
  const TerminalFixPage({super.key});
  @override
  State<TerminalFixPage> createState() => _TerminalFixPageState();
}

class _TerminalFixPageState extends State<TerminalFixPage> {
  late Future<Map<String, dynamic>> _f = _load();
  bool _busy = false;
  String _branch = ''; // '' = all branches
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool _match(Map r) {
    if (_branch.isNotEmpty && _branchOf(r) != _branch) return false;
    final k = _q.text.trim().toLowerCase();
    return k.isEmpty ||
        '${r['barcode']} ${r['atmId'] ?? ''} ${r['atmLocation'] ?? ''} ${_branchOf(r)}'
            .toLowerCase()
            .contains(k);
  }

  String _st = ''; // '' = all, else PENDING / SENT / RECEIVED / DONE

  static const _states = <String, (String, IconData, Color)>{
    'PENDING': ('ລໍຖ້າສົ່ງ', Icons.hourglass_bottom, Colors.orange),
    'SENT': ('ກຳລັງສົ່ງ', Icons.local_shipping_outlined, Colors.blue),
    'RECEIVED': ('ກຳລັງແປງ', Icons.build_outlined, Colors.deepPurple),
    'DONE': ('ສຳເລັດ', Icons.check_circle_outline, Colors.green),
  };

  /// tickets + pending MA terminals in one list, with type picture from /terminals
  Future<Map<String, dynamic>> _load() async {
    final d = Map<String, dynamic>.from(await Api.get('/repair/hq-fix'));
    final info = <String, Map>{};
    try {
      final t = await Api.get('/terminals?limit=5000');
      for (final e in (t as List)) {
        info['${e['barcode']}'] = e as Map;
      }
    } catch (e) {
      debugPrint('[TFIX] terminals: $e');
    }
    Map<String, dynamic> row(Map r, String st) => {
          ...Map<String, dynamic>.from(r),
          'status': st,
          'typeImage': info['${r['barcode']}']?['typeImage'],
          'typeName': info['${r['barcode']}']?['typeName'],
          'model': info['${r['barcode']}']?['model'],
        };
    return {
      'isHq': d['isHq'],
      'rows': [
        for (final r in (d['pending'] as List? ?? [])) row(r as Map, 'PENDING'),
        for (final r in (d['tickets'] as List? ?? []))
          row(r as Map, '${r['status']}'),
      ],
    };
  }

  void _reload() => setState(() {
        _f = _load();
      });

  Future<bool> _confirm(String msg) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          content: Text(msg),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('ຍົກເລີກ')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('ຢືນຢັນ')),
          ],
        ),
      ) ??
      false;

  Future<void> _post(String path, Map<String, dynamic> body) async {
    setState(() => _busy = true);
    try {
      await Api.post(path, body);
      if (mounted) _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _done(Map t) async {
    var parts = <Map<String, dynamic>>[];
    if (t['atmId'] != null) {
      final picked = await Navigator.push<List<Map<String, dynamic>>>(context,
          MaterialPageRoute(builder: (_) => _PartsPage(t)));
      if (picked == null || mounted == false) return;
      parts = picked;
    }
    if (await openDoneHq(context, t, parts) && mounted) _reload();
  }

  Widget _stateBar(List<Map<String, dynamic>> rows) => Row(children: [
        for (final e in _states.entries)
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => setState(() => _st = _st == e.key ? '' : e.key),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: _st == e.key
                      ? e.value.$3.withValues(alpha: 0.15)
                      : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(children: [
                  Badge(
                    label: Text(
                        '${rows.where((r) => r['status'] == e.key).length}'),
                    isLabelVisible: rows.any((r) => r['status'] == e.key),
                    child: Icon(e.value.$2,
                        size: 28, color: _st == e.key ? e.value.$3 : null),
                  ),
                  const SizedBox(height: 4),
                  Text(e.value.$1, style: const TextStyle(fontSize: 12)),
                ]),
              ),
            ),
          ),
      ]);

  Widget _filters(List<Map<String, dynamic>> all) {
    final names = <String>{for (final r in all) _branchOf(r)}.toList()..sort();
    if (_branch.isNotEmpty && names.contains(_branch) == false) {
      names.add(_branch);
    }
    return Column(children: [
      TextField(
        controller: _q,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: const Icon(Icons.search),
          hintText: 'ຄົ້ນຫາ: Barcode, ຕູ້ ATM, ສະຖານທີ່, ສາຂາ',
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => setState(_q.clear)),
        ),
      ),
      const SizedBox(height: 8),
      DropdownButtonFormField<String>(
        initialValue: _branch,
        isExpanded: true,
        decoration: const InputDecoration(
            isDense: true, labelText: 'ສາຂາ', border: OutlineInputBorder()),
        items: [
          const DropdownMenuItem(value: '', child: Text('ທຸກສາຂາ')),
          for (final n in names) DropdownMenuItem(value: n, child: Text(n)),
        ],
        onChanged: (v) => setState(() => _branch = v ?? ''),
      ),
    ]);
  }

  Widget? _action(Map r, bool hq) {
    switch (r['status']) {
      case 'PENDING':
        return _button('ສົ່ງ HQ', () async { if (await openSendHq(context, r['barcode'].toString()) && mounted) _reload(); });
      case 'SENT':
        if (hq == false) return null;
        return _button('ຮັບ', () async {
          if (await openReceiveHq(context, r) && mounted) _reload();
        });
      case 'RECEIVED':
        return hq ? _button('ແປງສຳເລັດ', () => _done(r)) : null;
      default:
        return null;
    }
  }

  String _date(dynamic v) {
    final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
    return d == null ? '' : d.toString().substring(0, 16);
  }

  Widget _tile(Map<String, dynamic> r, bool hq) {
    final state = _states[r['status']];
    final color = state?.$3 ?? Colors.grey;
    final muted = TextStyle(
        fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant);
    final when = _date(r['doneAt'] ?? r['receivedAt'] ?? r['sentAt']);
    final action = _action(r, hq);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        typeThumb(context, '${r['typeImage'] ?? ''}', size: 56),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${r['barcode']} · ${_branchOf(r)}',
                    style: const TextStyle(fontSize: 16)),
                Text(
                    [r['typeName'], r['model'], when]
                        .where((x) => '${x ?? ''}'.isNotEmpty)
                        .join(' · '),
                    style: muted),
                Text('ATM ${r['atmId'] ?? '-'}  ${r['atmLocation'] ?? ''}',
                    style: muted),
              ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              border: Border.all(color: color),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(state?.$1 ?? fixStatusLabel(r['status']),
                style: const TextStyle(fontSize: 12)),
          ),
          FixDocsButton(r['docs'] as List? ?? const []),
          FixMoreButton(r, hq, _reload),
          if (action != null) ...[const SizedBox(height: 8), action],
        ]),
      ]),
    );
  }

  Widget _button(String label, VoidCallback onTap) =>
      FilledButton(onPressed: _busy ? null : onTap, child: Text(label));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ສ້ອມແປງ Terminal'),
        actions: [
          IconButton(icon: const Icon(Icons.local_shipping_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TerminalDispatchPage()))),
          IconButton(onPressed: _reload, icon: const Icon(Icons.refresh))
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _f,
        builder: (context, s) {
          if (s.hasError) return ErrorView(s.error ?? '', _reload);
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final d = s.data ?? {};
          final hq = d['isHq'] == true;
          final all = (d['rows'] as List? ?? []).cast<Map<String, dynamic>>();
          final found = all.where(_match).toList();
          final rows = _st.isEmpty
              ? found
              : found.where((r) => r['status'] == _st).toList();
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Column(children: [
                Row(children: [
                  const Text('ສະຖານະສ້ອມແປງ',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  TextButton(
                      onPressed: () => setState(() => _st = ''),
                      child: const Text('ເບິ່ງທັງໝົດ')),
                ]),
                _stateBar(found),
                const SizedBox(height: 8),
                _filters(all),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${rows.length} / ${all.length} ລາຍການ'),
                  ),
                ),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('ບໍ່ມີລາຍການ'))
                  : ListView.separated(
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) => InkWell(onTap: () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => TerminalInfoPage({'barcode': rows[i]['barcode']}))); if (mounted) _reload(); }, child: _tile(rows[i], hq)),
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

/// pick spare parts from Head Office stock
class _PartsPage extends StatefulWidget {
  final Map ticket;
  const _PartsPage(this.ticket);
  @override
  State<_PartsPage> createState() => _PartsPageState();
}

class _PartsPageState extends State<_PartsPage> {
  late final Future<List> _f = _load();
  final _qty = <int, int>{};

  Future<List> _load() async {
    final branches = await Api.get('/repair/branches') as List;
    final hq = branches.firstWhere((b) => '${b['isHq']}' == '1');
    final q = Uri(queryParameters: {
      'barcode': '${widget.ticket['barcode']}',
      'atmId': '${widget.ticket['atmId']}',
      'branchId': '${hq['id']}',
    }).query;
    final r = await Api.get('/repair/parts?$q');
    return (r['parts'] as List?) ?? [];
  }

  void _set(int id, int v) => setState(() {
        if (v <= 0) {
          _qty.remove(id);
        } else {
          _qty[id] = v;
        }
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ເລືອກອາໄຫຼ່ທີ່ໃຊ້')),
      body: FutureBuilder<List>(
        future: _f,
        builder: (context, s) {
          if (s.hasError) return Center(child: Text('${s.error}'));
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            children: [
              for (final p in s.data ?? [])
                ListTile(
                  title: Text('${p['name']}'),
                  subtitle: Text('ສະຕັອກ ${p['stock']}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                          icon: const Icon(Icons.remove),
                          onPressed: () => _set(
                              p['id'] as int, (_qty[p['id']] ?? 0) - 1)),
                      Text('${_qty[p['id']] ?? 0}'),
                      IconButton(
                          icon: const Icon(Icons.add),
                          onPressed: (_qty[p['id']] ?? 0) < (p['stock'] as num)
                              ? () => _set(
                                  p['id'] as int, (_qty[p['id']] ?? 0) + 1)
                              : null),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: () => Navigator.pop(context, [
              for (final e in _qty.entries)
                {'productId': e.key, 'qty': e.value}
            ]),
            child: Text('ຕໍ່ໄປ (${_qty.length})'),
          ),
        ),
      ),
    );
  }
}
