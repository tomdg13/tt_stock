import 'package:flutter/material.dart';
import 'api.dart';
import 'widgets.dart';

const _fields = {
  'atmLocation': 'ຊື່ຕູ້ ATM',
  'atmGroupId': 'Group ID',
  'atmIpAddr': 'IP',
  'atmPortNum': 'Port',
  'serialAtm': 'Serial',
  'note': 'ໝາຍເຫດ',
};

class AtmEditPage extends StatefulWidget {
  final String atmId;
  const AtmEditPage(this.atmId, {super.key});
  @override
  State<AtmEditPage> createState() => _AtmEditPageState();
}

class _AtmEditPageState extends State<AtmEditPage> {
  final _c = {for (final k in _fields.keys) k: TextEditingController()};
  final _brands = <String, String>{};
  Map<String, dynamic> _atm = {};
  String _version = '';
  String _error = '';
  bool _ready = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await Api.get('/atms/${Uri.encodeComponent(widget.atmId)}');
      final models = asList(await Api.get('/models'));
      if (mounted == false) return;
      setState(() {
        _atm = Map<String, dynamic>.from(d as Map);
        for (final k in _fields.keys) {
          _c[k]?.text = pick(_atm, [k]);
        }
        for (final m in models) {
          final v = pick(m, ['legacyName']);
          if (v.isNotEmpty) _brands[v] = pick(m, ['brandName']);
        }
        _version = pick(_atm, ['atmVersion']);
        if (_version.isNotEmpty) _brands.putIfAbsent(_version, () => '');
        _ready = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _save() async {
    final body = <String, dynamic>{};
    for (final k in _fields.keys) {
      final v = (_c[k]?.text ?? '').trim();
      if (v == pick(_atm, [k])) continue;
      body[k] = v;
    }
    if (_version != pick(_atm, ['atmVersion'])) {
      body['atmVersion'] = _version;
      final brand = _brands[_version] ?? '';
      if (brand.isNotEmpty &&
          brand.toLowerCase() != pick(_atm, ['atmType']).toLowerCase()) {
        body['atmType'] = brand;
      }
    }
    if (body.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      await Api.put('/atms/${Uri.encodeComponent(widget.atmId)}', body);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('ແກ້ໄຂຕູ້ · ${widget.atmId}')),
      body: _ready == false
          ? Center(
              child: _error.isEmpty
                  ? const CircularProgressIndicator()
                  : Text(_error))
          : ListView(padding: const EdgeInsets.all(16), children: [
              DropdownButtonFormField<String>(
                initialValue: _version.isEmpty ? null : _version,
                decoration: const InputDecoration(labelText: 'Model'),
                items: [
                  for (final v in _brands.keys)
                    DropdownMenuItem(value: v, child: Text(v)),
                ],
                onChanged: (v) => _version = v ?? _version,
              ),
              for (final e in _fields.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextField(
                    controller: _c[e.key],
                    decoration: InputDecoration(labelText: e.value),
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('ບັນທຶກ')),
            ]),
    );
  }
}
