import 'package:flutter/material.dart';
import 'api.dart';
import 'widgets.dart';

/// ສ້ອມແປງ Terminal: MA -> SENT -> RECEIVED -> DONE (GET/POST /repair/hq-fix)
class TerminalFixPage extends StatefulWidget {
  const TerminalFixPage({super.key});
  @override
  State<TerminalFixPage> createState() => _TerminalFixPageState();
}

class _TerminalFixPageState extends State<TerminalFixPage> {
  late Future<Map<String, dynamic>> _f = _load();
  bool _busy = false;

  Future<Map<String, dynamic>> _load() async =>
      Map<String, dynamic>.from(await Api.get('/repair/hq-fix'));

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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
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
    final ok = await _confirm(
        '${t['barcode']} ແປງສຳເລັດ → Ready\nອາໄຫຼ່ ${parts.length} ລາຍການ');
    if (ok == false || mounted == false) return;
    await _post('/repair/hq-fix/${t['id']}/done', {'parts': parts});
  }

  Widget _list(List rows, Widget? Function(Map) action) {
    if (rows.isEmpty) return const Center(child: Text('ບໍ່ມີລາຍການ'));
    return ListView.separated(
      itemCount: rows.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final r = rows[i] as Map;
        return ListTile(
          title: Text('${r['barcode']}'),
          subtitle: Text(
              'ຕູ້ ${r['atmId'] ?? '-'}  ${r['branchName'] ?? ''}'),
          trailing: action(r),
        );
      },
    );
  }

  Widget _button(String label, VoidCallback onTap) =>
      FilledButton(onPressed: _busy ? null : onTap, child: Text(label));

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ສ້ອມແປງ Terminal'),
          actions: [
            IconButton(onPressed: _reload, icon: const Icon(Icons.refresh))
          ],
          bottom: const TabBar(tabs: [
            Tab(text: 'ລໍຖ້າສົ່ງ'),
            Tab(text: 'ກຳລັງສົ່ງ'),
            Tab(text: 'ກຳລັງແປງ'),
            Tab(text: 'ສຳເລັດ'),
          ]),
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
            final tickets = (d['tickets'] as List?) ?? [];
            List by(String st) =>
                tickets.where((t) => t['status'] == st).toList();
            return TabBarView(children: [
              _list(
                  (d['pending'] as List?) ?? [],
                  (r) => _button('ສົ່ງ HQ', () async {
                        final ok = await _confirm(
                            'ສົ່ງ ${r['barcode']} ໄປສຳນັກງານໃຫຍ່');
                        if (ok) {
                          await _post('/repair/hq-fix/send',
                              {'barcode': r['barcode']});
                        }
                      })),
              _list(
                  by('SENT'),
                  (r) => hq
                      ? _button('ຮັບ', () async {
                          final ok = await _confirm('ຮັບ ${r['barcode']}');
                          if (ok) {
                            await _post(
                                '/repair/hq-fix/${r['id']}/receive', {});
                          }
                        })
                      : null),
              _list(by('RECEIVED'),
                  (r) => hq ? _button('ແປງສຳເລັດ', () => _done(r)) : null),
              _list(by('DONE'), (r) => const Text('Ready')),
            ]);
          },
        ),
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
