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

const _icons = <String, IconData>{
  'atmLocation': Icons.atm,
  'serialAtm': Icons.qr_code,
  'atmType': Icons.sell,
  'atmStatus': Icons.toggle_on,
  'startDate': Icons.event,
  'cash': Icons.payments,
  'maxNotes': Icons.money,
  'accAtm': Icons.verified_user,
  'atmIpAddr': Icons.lan,
  'atmPortNum': Icons.settings_ethernet,
  'isp': Icons.dns,
  'bandwith': Icons.speed,
  'accIsp': Icons.cell_tower,
  'atmGroupId': Icons.groups,
  'atmBranchId': Icons.business,
  'atmLat': Icons.location_on,
  'atmLong': Icons.location_on,
  'accElectric': Icons.bolt,
  'note': Icons.edit_note,
};

const _sectionIcons = <String, IconData>{
  'ຂໍ້ມູນຕູ້': Icons.info,
  'ເຄືອຂ່າຍ': Icons.wifi,
  'ສະຖານທີ່': Icons.place,
  'ໝາຍເຫດ': Icons.description,
};

const _statuses = ['active', 'close', 'waitLocation'];
const _addable = [
  'atmStatus',
  'cash',
  'isp',
  'bandwith',
  'atmGroupId',
  'atmBranchId'
];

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
  final _brandNames = <String>[];
  Map<String, dynamic> _atm = {};
  final _lookups = <String, List<String>>{};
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
      final brandById = <String, String>{
        for (final b in asList(await Api.get('/brands')))
          pick(b, ['id']): pick(b, ['name'])
      };
      // ຖ້າດຶງ lookup ບໍ່ໄດ້ ຊ່ອງເຫຼົ່ານັ້ນຈະເປັນຊ່ອງພິມຄືເກົ່າ
      try {
        for (final r in asList(await Api.get('/atm-lookups'))) {
          (_lookups[pick(r, ['kind'])] ??= []).add(pick(r, ['val']));
        }
      } catch (e) {
        debugPrint('atm-lookups: $e');
      }
      if (!mounted) return;
      setState(() {
        _atm = Map<String, dynamic>.from(d as Map);
        for (final e in _c.entries) {
          e.value.text = _val(e.key);
        }
        _brandNames
          ..clear()
          ..addAll(brandById.values);
        for (final m in models) {
          final v = pick(m, ['legacyName']);
          if (v.isNotEmpty) _brands[v] = brandById[pick(m, ['brandId'])] ?? '';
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

  Widget _iconBox(IconData icon) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.all(6),
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 20, color: cs.primary),
    );
  }

  InputDecoration _deco(String key, String label, {Widget? suffix}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: _iconBox(_icons[key] ?? Icons.memory),
        suffixIcon: suffix,
      );

  Widget _header() {
    final cs = Theme.of(context).colorScheme;
    final status = _c['atmStatus']!.text;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(children: [
          Icon(Icons.atm, size: 64, color: cs.primary),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ATM ເລກທີ: ${widget.atmId}',
                    style: Theme.of(context).textTheme.headlineSmall),
                if (status.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Chip(
                    avatar: Icon(Icons.circle, size: 12, color: cs.primary),
                    label: Text(status),
                  ),
                ],
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _addValue(String key, String label) async {
    var text = '';
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ເພີ່ມ $label'),
        content: TextField(
          autofocus: true,
          maxLength: 100,
          onChanged: (s) => text = s,
          onSubmitted: (s) => Navigator.pop(ctx, s),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, text),
              child: const Text('ເພີ່ມ')),
        ],
      ),
    );
    if (v == null || v.trim().isEmpty) return;
    try {
      final r = await Api.post('/atm-lookups', {'kind': key, 'val': v.trim()});
      final saved = pick(Map<String, dynamic>.from(r as Map), ['val']);
      if (!mounted) return;
      setState(() {
        final list = _lookups[key] ??= [];
        if (!list.contains(saved)) list.add(saved);
        _c[key]!.text = saved;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _removeValue(String key, String val) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ລຶບອອກຈາກລາຍການ?'),
        content: Text(val),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ລຶບ')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.post('/atm-lookups/remove', {'kind': key, 'val': val});
      if (!mounted) return;
      setState(() {
        _lookups[key]?.remove(val);
        // ກັບໄປໃຊ້ຄ່າເດີມຂອງຕູ້
        _c[key]!.text = _val(key) == val ? val : _val(key);
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Widget _field(String key, String label) {
    final addable = _addable.contains(key) && _lookups.isNotEmpty;
    final options = key == 'atmStatus'
        ? <String>{..._statuses, ...?_lookups[key]}.toList()
        : key == 'atmType'
            ? _brandNames
            : addable
                ? (_lookups[key] ?? <String>[])
                : null;
    if (options != null) {
      final cur = _c[key]!.text;
      final drop = DropdownButtonFormField<String>(
        key: ValueKey('$key/$cur/${options.length}'),
        isExpanded: true,
        initialValue: cur.isEmpty ? null : cur,
        decoration: _deco(key, label),
        items: [
          for (final s in {...options, if (cur.isNotEmpty) cur})
            DropdownMenuItem(
                value: s, child: Text(s, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => _c[key]!.text = v ?? cur),
      );
      if (!addable) return drop;
      return Row(children: [
        Expanded(child: drop),
        const SizedBox(width: 6),
        IconButton.filledTonal(
          tooltip: 'ເພີ່ມໃໝ່',
          onPressed: () => _addValue(key, label),
          icon: const Icon(Icons.add),
        ),
        IconButton(
          tooltip: 'ລຶບຄ່ານີ້ອອກຈາກລາຍການ',
          onPressed:
              cur.isEmpty || (key == 'atmStatus' && _statuses.contains(cur))
                  ? null
                  : () => _removeValue(key, cur),
          icon: const Icon(Icons.remove_circle_outline),
        ),
      ]);
    }
    final isDate = key == 'startDate';
    return TextField(
      controller: _c[key],
      readOnly: isDate,
      onTap: isDate ? _pickDate : null,
      maxLines: key == 'note' ? 3 : 1,
      maxLength: key == 'note' ? 500 : null,
      decoration: _deco(key, label,
          suffix: isDate ? const Icon(Icons.calendar_today, size: 18) : null),
    );
  }

  Widget _model() => DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: _version.isEmpty ? null : _version,
        decoration: _deco('model', 'Model'),
        items: [
          for (final v in _brands.keys)
            DropdownMenuItem(value: v, child: Text(v)),
        ],
        onChanged: (v) => setState(() {
          _version = v ?? _version;
          // ເລືອກ Model ແລ້ວ ຍີ່ຫໍ້ປ່ຽນຕາມ
          final brand = _brands[_version] ?? '';
          if (brand.isNotEmpty) _c['atmType']!.text = brand;
        }),
      );

  // 3 ຖັນໃນຈໍກວ້າງ, 2 ຖັນໃນຈໍກາງ, 1 ຖັນໃນມືຖື
  Widget _section(String title, Map<String, String> fields) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(builder: (context, box) {
          final cols = box.maxWidth >= 900
              ? 3
              : box.maxWidth >= 560
                  ? 2
                  : 1;
          final w = (box.maxWidth - 12 * (cols - 1)) / cols;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(_sectionIcons[title],
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 12, children: [
                if (fields.containsKey('atmLocation'))
                  SizedBox(width: w, child: _model()),
                for (final f in fields.entries)
                  SizedBox(
                    width: f.key == 'note' ? box.maxWidth : w,
                    child: _field(f.key, f.value),
                  ),
              ]),
            ],
          );
        }),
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
                  _header(),
                  for (final g in _groups.entries) _section(g.key, g.value),
                ],
              ),
            ),
      // ປຸ່ມບັນທຶກຄ້າງຢູ່ລຸ່ມຈໍ ບໍ່ຕ້ອງເລື່ອນລົງ
      bottomNavigationBar: !_ready
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OutlinedButton.icon(
                        onPressed:
                            _saving ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                        label: const Text('ຍົກເລີກ')),
                    FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: const Icon(Icons.save),
                        label: const Text('ບັນທຶກ')),
                  ],
                ),
              ),
            ),
    );
  }
}
