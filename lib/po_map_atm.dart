import 'dart:math';
import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

String _normPo(String v) =>
    v.trim().toUpperCase().replaceFirst(RegExp(r'^PO0+'), 'PO');

/// Map one PO item to an ATM: create a new terminal barcode for the item, then set it In Use in the chosen ATM.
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
  List<Map<String, dynamic>> _atms = [];
  String _typeId = '';
  String _typeCode = '';
  String _modelId = '';
  String _barcode = '';
  String _selAtm = '';
  String _q = '';
  int _sameStock = 0;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _gen() {
    final r = Random.secure();
    final b = StringBuffer();
    for (var i = 0; i < 8; i++) {
      b.write(r.nextInt(10));
    }
    return '$_typeCode-${b.toString()}';
  }

  Future<void> _load() async {
    try {
      final pid = pick(widget.item, ['productId']);
      final po = _normPo(pick(widget.item, ['poNo']));
      var typeId = '';
      var typeCode = '';
      var modelId = '';
      if (pid.isNotEmpty) {
        final pd = await Api.get('/products/${Uri.encodeComponent(pid)}');
        if (pd is Map) {
          final m = Map<String, dynamic>.from(pd);
          typeId = pick(m, ['typeId']);
          typeCode = pick(m, ['typeCode']).toUpperCase();
          final ids = m['modelIds'];
          if (ids is List && ids.length == 1) modelId = '${ids.first}';
        }
      }
      if (typeId.isNotEmpty && typeCode.isEmpty) {
        final td = await Api.get('/terminal-types');
        for (final e in asList(td)) {
          if (e is Map) {
            final tm = Map<String, dynamic>.from(e);
            if (pick(tm, ['typeId', 'id']) == typeId) {
              typeCode = pick(tm, ['code']).toUpperCase();
            }
          }
        }
      }
      if (typeId.isEmpty || typeCode.isEmpty) {
        throw Exception('ບໍ່ພົບປະເພດ (type) ຂອງ product');
      }
      var same = 0;
      try {
        final td = await Api.get('/terminals?limit=5000');
        for (final e in asList(td)) {
          if (e is Map) {
            final m = Map<String, dynamic>.from(e);
            if (_normPo(pick(m, ['poNumber', 'poNo'])) == po &&
                pick(m, ['atmId']).isEmpty &&
                pick(m, ['typeId']) == typeId) {
              same++;
            }
          }
        }
      } catch (_) {}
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
          _typeId = typeId;
          _typeCode = typeCode;
          _modelId = modelId;
          _sameStock = same;
          _atms = atms;
          _barcode = _gen();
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
    if (_selAtm.isEmpty || _barcode.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ຢືນຢັນ'),
        content: Text(
            'ສ້າງ Terminal ໃໝ່ $_barcode (PO ${pick(widget.item, ['poNo'])}) ແລ້ວຕັ້ງເປັນ In Use ໃນ ATM $_selAtm\n\nຂໍ້ມູນນີ້ປ່ຽນສະຖານະຈິງຂອງຕູ້ ATM'),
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
      final po = pick(widget.item, ['poNo']);
      var bc = _barcode;
      var created = false;
      Object? lastErr;
      try {
        for (var i = 0; i < 5 && created == false; i++) {
          try {
            await Api.post('/terminals', {
              'barcode': bc,
              'typeId': _typeId,
              if (_modelId.isNotEmpty) 'modelId': _modelId,
              'poNumber': po,
              'remark': 'PO $po',
            });
            created = true;
          } catch (e) {
            lastErr = e;
            if ('$e'.toLowerCase().contains('exists')) {
              bc = _gen();
            } else {
              break;
            }
          }
        }
        if (created == false) {
          throw lastErr ?? Exception('ສ້າງ Terminal ບໍ່ສຳເລັດ');
        }
        try {
          await Api.post('/activities', {
            'barcode': bc,
            'status': 'In Use',
            'atmId': _selAtm,
            'remark': 'PO $po',
          });
        } catch (e) {
          if (mounted) {
            setState(() => _error =
                'ສ້າງ Terminal $bc ແລ້ວ ແຕ່ຕັ້ງ In Use ບໍ່ສຳເລັດ: $e');
          }
          return;
        }
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('ບັນທຶກແລ້ວ · $bc')));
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
            onPressed:
                (_busy || _selAtm.isEmpty || _barcode.isEmpty) ? null : _save,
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
                const Text('1. Terminal ໃໝ່',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.qr_code_2),
                    title: Text(_barcode,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    subtitle: Text('ປະເພດ $_typeCode'),
                    trailing: IconButton(
                      tooltip: 'ສ້າງໃໝ່',
                      icon: const Icon(Icons.refresh),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _barcode = _gen()),
                    ),
                  ),
                ),
                if (_sameStock > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        'ເຕືອນ: PO ນີ້ມີ Terminal ປະເພດດຽວກັນທີ່ຍັງເປັນ Stock ຢູ່ແລ້ວ $_sameStock ໜ່ວຍ. ການສ້າງໃໝ່ຈະເພີ່ມຈຳນວນ Terminal ຂອງ PO.',
                        style: TextStyle(
                            color: Colors.orange.shade800, fontSize: 13)),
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
