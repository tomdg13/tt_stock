import 'package:flutter/material.dart';
import 'api.dart';
import 'terminal_fix_docs.dart';

/// Head Office sends a Ready terminal to a branch, the branch confirms receipt.
class TerminalDispatchPage extends StatefulWidget {
  const TerminalDispatchPage({super.key});
  @override
  State<TerminalDispatchPage> createState() => _TerminalDispatchPageState();
}

class _TerminalDispatchPageState extends State<TerminalDispatchPage> {
  late Future<dynamic> _f = Api.get('/repair/dispatch');
  String _q = '';

  void _reload() => setState(() {
        _f = Api.get('/repair/dispatch');
      });

  Future<void> _new() async {
    try {
      final branches = (await Api.get('/repair/branches') as List)
          .where((b) => '${b['isHq']}' != '1')
          .toList();
      final ready =
          await Api.get('/terminals?limit=500&state=Ready') as List;
      final sent = ((await Api.get('/repair/dispatch'))['rows'] as List)
          .where((r) => r['status'] == 'SENT')
          .map((r) => '${r['barcode']}')
          .toSet();
      if (mounted == false) return;
      final barcode = await _choose('ເລືອກ Terminal (Ready)', [
        for (final t in ready)
          if (sent.contains('${t['barcode']}') == false)
            ('${t['barcode']}', '${t['barcode']} · ${t['typeName'] ?? ''} · ${t['model'] ?? ''}')
      ]);
      if (barcode == null || mounted == false) return;
      final branch = await _choose('ເລືອກສາຂາ',
          [for (final b in branches) ('${b['id']}', '${b['name']}')]);
      if (branch == null || mounted == false) return;
      final ok = await openUploadPage(
          context,
          'ສົ່ງ $barcode ໄປສາຂາ',
          'ຢືນຢັນສົ່ງ',
          '/repair/dispatch/send',
          {'barcode': barcode, 'branchId': branch});
      if (ok && mounted) _reload();
    } catch (e) {
      _error(e);
    }
  }

  void _error(Object e) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  /// searchable list, items are (value, label)
  Future<String?> _choose(String title, List<(String, String)> items) {
    var q = '';
    return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final rows =
            items.where((i) => i.$2.toLowerCase().contains(q)).toList();
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 480,
            height: 420,
            child: Column(children: [
              TextField(
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search), hintText: 'ຄົ້ນຫາ'),
                onChanged: (v) => set(() => q = v.trim().toLowerCase()),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) => ListTile(
                    title: Text(rows[i].$2),
                    onTap: () => Navigator.pop(c, rows[i].$1),
                  ),
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Future<void> _receive(Map r) async {
    final ok = await openUploadPage(context, 'ຮັບ ${r['barcode']}',
        'ຢືນຢັນຮັບ', '/repair/dispatch/${r['id']}/receive', {});
    if (ok && mounted) _reload();
  }

  Future<void> _cancel(Map r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        content: Text('ຍົກເລີກການສົ່ງ ${r['barcode']}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ປິດ')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('ຢືນຢັນ')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.post('/repair/dispatch/${r['id']}/cancel', {});
      if (mounted) _reload();
    } catch (e) {
      _error(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    const label = {
      'SENT': 'ກຳລັງສົ່ງ',
      'RECEIVED': 'ສາຂາຮັບແລ້ວ',
      'CANCELLED': 'ຍົກເລີກ'
    };
    return Scaffold(
      appBar: AppBar(title: const Text('ສົ່ງເຄື່ອງໄປສາຂາ'), actions: [
        IconButton(onPressed: _reload, icon: const Icon(Icons.refresh))
      ]),
      body: FutureBuilder<dynamic>(
        future: _f,
        builder: (context, s) {
          if (s.hasError) return Center(child: Text('${s.error}'));
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final hq = s.data['isHq'] == true;
          final rows = (s.data['rows'] as List)
              .where((r) => '${r['barcode']} ${r['branchName']}'
                  .toLowerCase()
                  .contains(_q))
              .toList();
          return Column(children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextField(
                onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'ຄົ້ນຫາ: Barcode, ສາຂາ',
                    border: OutlineInputBorder()),
              ),
            ),
            if (hq)
              FilledButton.icon(
                  onPressed: _new,
                  icon: const Icon(Icons.add),
                  label: const Text('ສົ່ງເຄື່ອງ')),
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemBuilder: (_, i) {
                  final r = rows[i] as Map;
                  return ListTile(
                    title: Text('${r['barcode']} · ${r['branchName'] ?? ''}'),
                    subtitle:
                        Text(label['${r['status']}'] ?? '${r['status']}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      FixDocsButton(r['docs'] as List? ?? const [],
                          api: '/repair/dispatch'),
                      if (r['status'] == 'SENT') ...[
                        if (hq)
                          TextButton(
                              onPressed: () => _cancel(r),
                              child: const Text('ຍົກເລີກ')),
                        FilledButton(
                            onPressed: () => _receive(r),
                            child: const Text('ຮັບ')),
                      ],
                    ]),
                  );
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}
