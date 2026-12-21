import 'package:flutter/material.dart';
import 'api.dart';
import 'widgets.dart';

const _groups = <String, Map<String, String>>{
  'ຂໍ້ມູນຕູ້': {
    'atmLocation': 'ຊື່ຕູ້ ATM',
    'serialAtm': 'Serial',
    'atmType': 'ຍີ່ຫໍ້ (Type)',
    'atmStatus': 'ສະຖານະ',
    'startDate': 'ວັນທີເລີ່ມໃຊ້',
    'cash': 'ຊະນິດໃບເງິນ',
    'maxNotes': 'Max notes',
    'accAtm': 'ບັນຊີຕູ້ ATM',
  },
  'ເຄືອຂ່າຍ': {
    'atmIpAddr': 'IP',
    'atmPortNum': 'Port',
    'isp': 'ISP',
    'bandwith': 'Bandwidth',
    'accIsp': 'ບັນຊີ ISP',
  },
  'ສະຖານທີ່': {
    'atmGroupId': 'Group ID',
    'atmBranchId': 'ສາຂາ',
    'atmLat': 'Latitude',
    'atmLong': 'Longitude',
    'accElectric': 'ບັນຊີໄຟຟ້າ',
  },
  'ໝາຍເຫດ': {
    'note': 'ໝາຍເຫດ',
  },
};

const _statuses = ['active', 'close', 'waitLocation'];

class AtmEditPage extends StatefulWidget {
  final String atmId;
  const AtmEditPage(this.atmId, {super.key});
  @override
  State<AtmEditPage> createState() => _AtmEditPageState();
}

class _AtmEditPageState extends State<AtmEditPage> {
  final _c = {
    for (final g in _groups.values)
      for (final k in g.keys) k: TextEditingController()
  };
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

  // ຄ່າເກົ່າບາງແຖວເກັບເປັນຂໍ້ຄວາມ "null"
  String _val(String k) {
    final v = pick(_atm, [k]).trim();
    return v == 'null' ? '' : v;
  }

  Future<void> _load() async {
    try {
      final d = await Api.get('/atms/${Uri.encodeComponent(widget.atmId)}');
      final models = asList(await Api.get('/models'));
      if (!mounted) return;
      setState(() {
        _atm = Map<String, dynamic>.from(d as Map);
        for (final e in _c.entries) {
          e.value.text = _val(e.key);
        }
        for (final m in models) {
          final v = pick(m, ['legacyName']);
          if (v.isNotEmpty) _brands[v] = pick(m, ['brandName']);
        }
        _version = _val('atmVersion').trim();
        if (_version.isNotEmpty) _brands.putIfAbsent(_version, () => '');
        _ready = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _pickDate() async {
    final old = _c['startDate']!.text;
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(old) ?? DateTime.now(),
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    // DB ເກັບເປັນ yyyyMMdd
    _c['startDate']!.text = '${d.year}${'${d.month}'.padLeft(2, '0')}'
        '${'${d.day}'.padLeft(2, '0')}';
  }

  Future<void> _save() async {
    final body = <String, dynamic>{};
    for (final e in _c.entries) {
      final v = e.value.text.trim();
      if (v != _val(e.key)) body[e.key] = v;
    }
    if (_version != _val('atmVersion')) {
      body['atmVersion'] = _version;
      final brand = _brands[_version] ?? '';
      if (!body.containsKey('atmType') &&
          brand.isNotEmpty &&
          brand.toLowerCase() != _val('atmType').toLowerCase()) {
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

  Widget _field(String key, String label) {
    if (key == 'atmStatus') {
      final cur = _c[key]!.text;
      return DropdownButtonFormField<String>(
        initialValue: cur.isEmpty ? null : cur,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final s in {..._statuses, if (cur.isNotEmpty) cur})
            DropdownMenuItem(value: s, child: Text(s)),
        ],
        onChanged: (v) => _c[key]!.text = v ?? cur,
      );
    }
    final isDate = key == 'startDate';
    return TextField(
      controller: _c[key],
      readOnly: isDate,
      onTap: isDate ? _pickDate : null,
      maxLines: key == 'note' ? 3 : 1,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: isDate ? const Icon(Icons.calendar_today) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('ແກ້ໄຂຕູ້ · ${widget.atmId}')),
      body: !_ready
          ? Center(
              child: _error.isEmpty
                  ? const CircularProgressIndicator()
                  : Text(_error))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _version.isEmpty ? null : _version,
                    decoration: const InputDecoration(labelText: 'Model'),
                    items: [
                      for (final v in _brands.keys)
                        DropdownMenuItem(value: v, child: Text(v)),
                    ],
                    onChanged: (v) => _version = v ?? _version,
                  ),
                  for (final g in _groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Text(g.key,
                          style: Theme.of(context).textTheme.titleMedium),
                    ),
                    for (final f in g.value.entries)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: _field(f.key, f.value),
                      ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                      onPressed: _saving ? null : _save,
                      child: const Text('ບັນທຶກ')),
                ],
              ),
            ),
    );
  }
}
