import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

String _normPo(String v) =>
    v.trim().toUpperCase().replaceFirst(RegExp(r'^PO0+'), 'PO');

/// Map one PO item to an ATM: pick a Stock terminal of this PO, pick the ATM, set it In Use.
Future<bool?> openMapAtm(BuildContext context, Map<String, dynamic> item) {
  return Navigator.push<bool>(
      context, MaterialPageRoute(builder: (_) => _MapAtmPage(item: item)));
}

class _MapAtmPage extends StatefulWidget {
  final Map<String, dynamic> item;
  const _MapAtmPage({required this.item});
  @override
  State<_MapAtmPage> createState() => _MapAtmPageState();
}

class _MapAtmPageState extends State<_MapAtmPage> {
  List<Map<String, dynamic>> _terms = [];
  List<Map<String, dynamic>> _atms = [];
  String _selBarcode = '';
  String _selAtm = '';
  String _q = '';
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final po = _normPo(pick(widget.item, ['poNo']));
      final pid = pick(widget.item, ['productId']);
      var typeId = '';
      if (pid.isNotEmpty) {
        try {
          final pd = await Api.get('/products/${Uri.encodeComponent(pid)}');
          if (pd is Map) {
            typeId = pick(Map<String, dynamic>.from(pd), ['typeId']);
          }
        } catch (_) {}
      }
      final td = await Api.get('/terminals?limit=5000');
      final terms = <Map<String, dynamic>>[];
      for (final e in asList(td)) {
        if (e is Map) {
          final m = Map<String, dynamic>.from(e);
          final samePo = _normPo(pick(m, ['poNumber', 'poNo'])) == po;
          final inStock = pick(m, ['atmId']).isEmpty;
          final sameType = typeId.isEmpty || pick(m, ['typeId']) == typeId;
          if (samePo && inStock && sameType) terms.add(m);
        }
      }
      terms.sort((a, b) =>
          pick(a, ['barcode']).compareTo(pick(b, ['barcode'])));
      final ad = await Api.get('/atms?limit=500');
      final atms = <Map<String, dynamic>>[];
      for (final e in asList(ad)) {
        if (e is Map) {
          final m = Map<String, dynamic>.from(e);
          if (pick(m, ['atmStatus', 'status']).toLowerCase() == 'active') {
            atms.add(m);
          }
        }
      }
      atms.sort((a, b) => pick(a, ['atmId']).compareTo(pick(b, ['atmId'])));
      if (mounted) {
        setState(() {
          _terms = terms;
          _atms = atms;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_selBarcode.isEmpty || _selAtm.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ຢືນຢັນ'),
        content: Text(
            'Terminal $_selBarcode ຈະຖືກຕັ້ງເປັນ In Use ໃນ ATM $_selAtm\\n\\nຂໍ້ມູນນີ້ປ່ຽນສະຖານະຈິງຂອງຕູ້ ATM'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('ບັນທຶກ')),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _busy = true;
        _error = null;
      });
      try {
        await Api.post('/activities', {
          'barcode': _selBarcode,
          'status': 'In Use',
          'atmId': _selAtm,
          'remark': 'PO ${pick(widget.item, ['poNo'])}',
        });
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('ບັນທຶກແລ້ວ')));
          Navigator.pop(context, true);
        }
      } catch (e) {
        if (mounted) setState(() => _error = '$e');
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final name = pick(widget.item, ['productName', 'name', 'productId']);
    final atmsShown = [
      for (final m in _atms)
        if (_q.isEmpty ||
            '${pick(m, ['atmId'])} ${pick(m, ['atmName', 'name', 'location'])}'
                .toUpperCase()
                .contains(_q))
          m
    ].take(40).toList();
    return Scaffold(
      appBar: AppBar(
          title: const Text('ແມັບ ATM',
              style: TextStyle(fontWeight: FontWeight.w700))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
          child: FilledButton(
            onPressed: (_busy || _selBarcode.isEmpty || _selAtm.isEmpty)
                ? null
                : _save,
            child: Text(_busy ? '...' : 'ບັນທຶກ'),
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                Text(name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 15)),
                Text('PO ${pick(widget.item, ['poNo'])}',
                    style: TextStyle(color: p.mut)),
                if (Api.can('ATM_MANAGE') == false)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('ບໍ່ມີສິດ ATM_MANAGE',
                        style: TextStyle(color: p.bad)),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error ?? '', style: TextStyle(color: p.bad)),
                  ),
                const SizedBox(height: 16),
                Text('1. Terminal (${_terms.length})',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (_terms.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text('ບໍ່ມີ Terminal ທີ່ຍັງເປັນ Stock ໃນ PO ນີ້',
                        style: TextStyle(color: p.mut)),
                  ),
                for (final t in _terms)
                  ListTile(
                    dense: true,
                    selected: pick(t, ['barcode']) == _selBarcode,
                    leading: Icon(pick(t, ['barcode']) == _selBarcode
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked),
                    title: Text(pick(t, ['barcode'])),
                    subtitle: Text(pick(t, ['serial'])),
                    onTap: () =>
                        setState(() => _selBarcode = pick(t, ['barcode'])),
                  ),
                const SizedBox(height: 16),
                const Text('2. ATM',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextField(
                  decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'ຄົ້ນຫາ ATM',
                      border: OutlineInputBorder(),
                      isDense: true),
                  onChanged: (v) =>
                      setState(() => _q = v.trim().toUpperCase()),
                ),
                for (final m in atmsShown)
                  ListTile(
                    dense: true,
                    selected: pick(m, ['atmId']) == _selAtm,
                    leading: Icon(pick(m, ['atmId']) == _selAtm
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked),
                    title: Text(pick(m, ['atmId'])),
                    subtitle: Text(pick(m, ['atmName', 'name', 'location'])),
                    onTap: () => setState(() => _selAtm = pick(m, ['atmId'])),
                  ),
              ],
            ),
    );
  }
}
