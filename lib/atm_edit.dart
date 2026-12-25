import 'package:flutter/material.dart';
import 'api.dart';
import 'atm_move.dart';
import 'type_image.dart';
import 'widgets.dart';

const _groups = <String, Map<String, String>>{
  'ຂໍ້ມູນຕູ້': {
    'atmType': 'ຍີ່ຫໍ້ (Type)',
    'atmLocation': 'ຊື່ຕູ້ ATM',
    'serialAtm': 'Serial',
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
  'ບັນຊີ Core Banking': {
    'accCash': 'ບັນຊີເງິນສົດໃນຕູ້',
    'accFront': 'ບັນຊີລ່ອງໜ້າ',
    'accRemain': 'ບັນຊີເງິນເຫຼືອຕູ້',
    'accShort': 'ບັນຊີເງິນຂາດຕູ້',
  },
  'ໝາຍເຫດ': {
    'note': 'ໝາຍເຫດ',
  },
};

const _icons = <String, IconData>{
  'model': Icons.memory,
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
  'accCash': Icons.savings,
  'accFront': Icons.account_balance_wallet,
  'accRemain': Icons.price_check,
  'accShort': Icons.money_off,
  'note': Icons.edit_note,
};

const _sectionIcons = <String, IconData>{
  'ຂໍ້ມູນຕູ້': Icons.info,
  'ເຄືອຂ່າຍ': Icons.wifi,
  'ສະຖານທີ່': Icons.place,
  'ບັນຊີ Core Banking': Icons.account_balance,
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
  var _models = [];
  final _brandById = <String, String>{};
  Map<String, dynamic> _atm = {};
  final _lookups = <String, List<String>>{};
  // ຂໍ້ມູນຮູບ: 'kind|val' -> ແຖວໃນ lookup, ຊື່ -> ແຖວ BRAND
  final _lookupRows = <String, dynamic>{};
  final _brandRows = <String, dynamic>{};
  // ຄູ່ Group ID <-> ສາຂາ ຈາກຕູ້ທີ່ມີຢູ່ແລ້ວ
  final _branchesByGroup = <String, Set<String>>{};
  final _groupsByBranch = <String, Set<String>>{};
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
      await _loadMaster();
      await _loadLookups();
      await _loadPairs();
      if (!mounted) return;
      setState(() {
        _atm = Map<String, dynamic>.from(d as Map);
        for (final e in _c.entries) {
          e.value.text = _val(e.key);
        }
        _version = _val('atmVersion').trim();
        if (_version.isNotEmpty) _brands.putIfAbsent(_version, () => '');
        _ready = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  // ຖ້າດຶງ lookup ບໍ່ໄດ້ ຊ່ອງເຫຼົ່ານັ້ນຈະເປັນຊ່ອງພິມຄືເກົ່າ
  Future<void> _loadLookups() async {
    try {
      final rows = asList(await Api.get('/atm-lookups'));
      _lookups.clear();
      _lookupRows.clear();
      for (final r in rows) {
        final k = pick(r, ['kind']), v = pick(r, ['val']);
        (_lookups[k] ??= []).add(v);
        _lookupRows['$k|$v'] = r;
      }
    } catch (e) {
      debugPrint('atm-lookups: $e');
    }
  }

  Future<void> _loadPairs() async {
    try {
      _branchesByGroup.clear();
      _groupsByBranch.clear();
      for (final a in asList(await Api.get('/atms?limit=1000'))) {
        final g = pick(a, ['atmGroupId']).trim();
        final b = pick(a, ['atmBranchId']).trim();
        if (g.isEmpty || b.isEmpty || g == 'null' || b == 'null') continue;
        (_branchesByGroup[g] ??= {}).add(b);
        (_groupsByBranch[b] ??= {}).add(g);
      }
    } catch (e) {
      debugPrint('atm pairs: $e');
    }
  }

  // ສາຂາສະແດງສະເພາະຂອງ Group ທີ່ເລືອກ (ຖ້າ Group ບໍ່ມີຕູ້ ສະແດງທັງໝົດ)
  List<String> _branchesOfGroup() {
    final all = _lookups['atmBranchId'] ?? <String>[];
    final ok = _branchesByGroup[_c['atmGroupId']!.text.trim()];
    if (ok == null || ok.isEmpty) return all;
    return [
      for (final b in all)
        if (ok.contains(b)) b
    ];
  }

  // (folder, ແຖວຂໍ້ມູນ) ຂອງຄ່າທີ່ມີຮູບໄດ້
  (String, dynamic) _imageRow(String key, String val) {
    if (key == 'model') {
      for (final m in _models) {
        if (pick(m, ['legacyName']) == val) return ('models', m);
      }
      return ('models', null);
    }
    if (key == 'atmType') return ('brands', _brandRows[val]);
    return ('atm-lookups', _lookupRows['$key|$val']);
  }

  String _imageFile(String key, String val) {
    final row = _imageRow(key, val).$2;
    return row == null ? '' : pick(row, ['imageFile']);
  }

  Future<void> _editImage(String key, String val) async {
    if (val.isEmpty) return _msg('ເລືອກຄ່າກ່ອນ ຈຶ່ງໃສ່ຮູບ');
    final master = key == 'model' || key == 'atmType';
    if (!Api.can(master ? 'PRODUCT_MANAGE' : 'ATM_MANAGE')) return;
    try {
      // ຄ່າທີ່ຍັງບໍ່ມີໃນ lookup ໃຫ້ເພີ່ມກ່ອນ ເພື່ອໃຫ້ມີ ID
      if (!master && _imageRow(key, val).$2 == null) {
        await Api.post('/atm-lookups', {'kind': key, 'val': val});
        await _loadLookups();
      }
      final (folder, row) = _imageRow(key, val);
      if (row == null || !mounted) return;
      final image = TypeImageController();
      final ok = await _confirm(
          val,
          SizedBox(
            width: 320,
            child: TypeImageEditor(
                existingFile: pick(row, ['imageFile']),
                folder: folder,
                controller: image),
          ),
          'ບັນທຶກຮູບ');
      if (!ok || !image.dirty) return;
      await image.apply(pick(row, ['id']), '/$folder');
      master ? await _loadMaster() : await _loadLookups();
      if (mounted) setState(() {});
    } catch (e) {
      _msg('$e');
    }
  }

  Future<void> _loadMaster() async {
    final models = asList(await Api.get('/models'));
    final brands = asList(await Api.get('/brands'));
    _models = models;
    _brandById
      ..clear()
      ..addAll({
        for (final b in brands) pick(b, ['id']): pick(b, ['name'])
      });
    _brandRows
      ..clear()
      ..addAll({
        for (final b in brands) pick(b, ['name']): b
      });
    _brandNames
      ..clear()
      ..addAll(_brandById.values);
    _brands.clear();
    for (final m in models) {
      final v = pick(m, ['legacyName']);
      if (v.isNotEmpty) _brands[v] = _brandById[pick(m, ['brandId'])] ?? '';
    }
    if (_version.isNotEmpty) _brands.putIfAbsent(_version, () => '');
  }

  void _msg(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<bool> _confirm(String title, Widget body, String okLabel) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: body,
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(okLabel)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _addBrand() async {
    var name = '';
    final ok = await _confirm(
        'ເພີ່ມ BRAND',
        TextField(
            autofocus: true,
            decoration: const InputDecoration(labelText: 'ຊື່ BRAND'),
            onChanged: (s) => name = s.trim()),
        'ເພີ່ມ');
    if (!ok || name.isEmpty) return;
    if (_brandNames.any((b) => b.toLowerCase() == name.toLowerCase())) {
      return _msg('ມີ BRAND ນີ້ແລ້ວ');
    }
    try {
      await Api.post('/brands', {'name': name});
      await _loadMaster();
      if (!mounted) return;
      setState(() => _c['atmType']!.text = name);
      await _editImage('atmType', name);
    } catch (e) {
      _msg('$e');
    }
  }

  Future<void> _addModel() async {
    String? brandId;
    var name = '';
    var legacy = '';
    final ok = await _confirm(
        'ເພີ່ມ MODEL',
        Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(labelText: 'BRAND'),
            items: [
              for (final b in _brandById.entries)
                DropdownMenuItem(value: b.key, child: Text(b.value)),
            ],
            onChanged: (v) => brandId = v,
          ),
          TextField(
              decoration: const InputDecoration(labelText: 'ຊື່ MODEL'),
              onChanged: (s) => name = s.trim()),
          TextField(
              decoration: const InputDecoration(labelText: 'ຊື່ເກົ່າ (legacy)'),
              onChanged: (s) => legacy = s.trim()),
        ]),
        'ເພີ່ມ');
    if (!ok) return;
    if (brandId == null || name.isEmpty) {
      return _msg('ຕ້ອງເລືອກ BRAND ແລະ ໃສ່ຊື່ MODEL');
    }
    final version = legacy.isEmpty ? name : legacy;
    if (_brands.keys.any((v) => v.toLowerCase() == version.toLowerCase())) {
      return _msg('ມີ MODEL ນີ້ແລ້ວ');
    }
    try {
      await Api.post('/models', {
        'brandId': int.tryParse(brandId!) ?? brandId,
        'name': name,
        'legacyName': version,
      });
      await _loadMaster();
      if (!mounted) return;
      setState(() {
        _version = version;
        _c['atmType']!.text = _brandById[brandId] ?? _c['atmType']!.text;
      });
      await _editImage('model', version);
    } catch (e) {
      _msg('$e');
    }
  }

  // ລຶບໄດ້ສະເພາະຄ່າທີ່ບໍ່ມີຕູ້, ອາໄຫຼ່ ຫຼື MODEL ໃຊ້ຢູ່
  Future<void> _removeMaster({required bool isModel}) async {
    final value = isModel ? _version : _c['atmType']!.text;
    var id = '';
    if (isModel) {
      for (final m in _models) {
        if (pick(m, ['legacyName']) == value) id = pick(m, ['id']);
      }
    } else {
      for (final b in _brandById.entries) {
        if (b.value == value) id = b.key;
      }
    }
    if (id.isEmpty) return _msg('ບໍ່ພົບ $value ໃນລາຍການ');
    try {
      final atms = asList(await Api.get('/atms?limit=1000'));
      final used = atms.where((a) =>
          pick(a, [isModel ? 'atmVersion' : 'atmType']).toLowerCase() ==
          value.toLowerCase());
      if (used.isNotEmpty) {
        return _msg('ລຶບບໍ່ໄດ້: ມີ ${used.length} ຕູ້ໃຊ້ $value ຢູ່');
      }
      if (isModel) {
        final terms = asList(await Api.get('/terminals?limit=5000'));
        if (terms.any((x) => pick(x, ['modelId']) == id)) {
          return _msg('ລຶບບໍ່ໄດ້: ຍັງມີອຸປະກອນໃຊ້ $value ຢູ່');
        }
      } else if (_models.any((m) => pick(m, ['brandId']) == id)) {
        return _msg('ລຶບບໍ່ໄດ້: ຍັງມີ MODEL ຂອງ $value ຢູ່');
      }
      final ok = await _confirm(
          isModel ? 'ລຶບ MODEL?' : 'ລຶບ BRAND?', Text(value), 'ລຶບ');
      if (!ok) return;
      await Api.delete('${isModel ? '/models' : '/brands'}/$id');
      // ກັບໄປໃຊ້ຄ່າເດີມຂອງຕູ້
      if (isModel) _version = _val('atmVersion').trim();
      await _loadMaster();
      if (mounted) {
        setState(() {
          if (!isModel) _c['atmType']!.text = _val('atmType');
        });
      }
    } catch (e) {
      _msg('$e');
    }
  }

  Widget _withButtons(
      Widget child, VoidCallback onAdd, VoidCallback? onRemove) {
    return Row(children: [
      Expanded(child: child),
      const SizedBox(width: 6),
      IconButton.filledTonal(
          tooltip: 'ເພີ່ມໃໝ່', onPressed: onAdd, icon: const Icon(Icons.add)),
      IconButton(
          tooltip: 'ລຶບ',
          onPressed: onRemove,
          icon: const Icon(Icons.remove_circle_outline)),
    ]);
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
    if (_version.isEmpty && _val('atmVersion').isNotEmpty) {
      return _msg('ເລືອກ Model ໃຫ້ກົງກັບຍີ່ຫໍ້ກ່ອນບັນທຶກ');
    }
    if (_c['atmBranchId']!.text.trim().isEmpty &&
        _val('atmBranchId').isNotEmpty) {
      return _msg('ເລືອກສາຂາໃຫ້ກົງກັບ Group ກ່ອນບັນທຶກ');
    }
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

  Widget _iconBox(IconData icon, {String? imageKey, String val = ''}) {
    final cs = Theme.of(context).colorScheme;
    final file = imageKey == null ? '' : _imageFile(imageKey, val);
    final folder = imageKey == null ? '' : _imageRow(imageKey, val).$1;
    final box = Container(
      margin: const EdgeInsets.all(6),
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: file.isEmpty
          ? Icon(imageKey == null ? icon : Icons.add_a_photo_outlined,
              size: 20, color: cs.primary)
          : typeThumb(context, file, size: 38, icon: icon, folder: folder),
    );
    if (imageKey == null) return box;
    return Tooltip(
      message: 'ໃສ່ ຫຼື ປ່ຽນຮູບ',
      child: InkWell(onTap: () => _editImage(imageKey, val), child: box),
    );
  }

  InputDecoration _deco(String key, String label,
          {Widget? suffix, String? val}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: _iconBox(_icons[key] ?? Icons.memory,
            imageKey: val == null ? null : key, val: val ?? ''),
        suffixIcon: suffix,
      );

  // ລາຍການໃນ dropdown: ຮູບນ້ອຍ + ຊື່
  DropdownMenuItem<String> _item(String key, String s) {
    return DropdownMenuItem(
      value: s,
      child: Row(children: [
        typeThumb(context, _imageFile(key, s),
            size: 32,
            icon: _icons[key] ?? Icons.memory,
            folder: _imageRow(key, s).$1),
        const SizedBox(width: 10),
        Expanded(child: Text(s, overflow: TextOverflow.ellipsis)),
      ]),
    );
  }

  List<Widget> _plain(Iterable<String> values) => [
        for (final s in values) Text(s, overflow: TextOverflow.ellipsis),
      ];

  // ປະຫວັດ: ໃຜແກ້ ເມື່ອໃດ ແກ້ຫຍັງ
  Future<void> _showHistory() async {
    try {
      final labels = <String, String>{
        for (final g in _groups.values) ...g,
        'atmVersion': 'Model',
        'stopDate': 'ວັນທີຢຸດ',
      };
      final rows = asList(
          await Api.get('/atms/${Uri.encodeComponent(widget.atmId)}/changes'));
      // ລວມການແກ້ໄຂໃນເທື່ອດຽວກັນ (ເວລາ + ຜູ້ແກ້) ເປັນກຸ່ມດຽວ
      final groups = <String, List<dynamic>>{};
      for (final r in rows) {
        final k = '${pick(r, ['changedAt'])} · ${pick(r, ['changedBy'])}';
        (groups[k] ??= []).add(r);
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ປະຫວັດ'),
              const SizedBox(height: 4),
              Text(
                  [
                    'ATM ${widget.atmId}',
                    if (_val('atmLocation').isNotEmpty) _val('atmLocation'),
                  ].join(' · '),
                  style: Theme.of(ctx).textTheme.titleSmall),
              if (_val('serialAtm').isNotEmpty)
                Text('Serial: ${_val('serialAtm')}',
                    style: Theme.of(ctx).textTheme.bodySmall),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: groups.isEmpty
                ? const Text('ຍັງບໍ່ມີການແກ້ໄຂ')
                : ListView(shrinkWrap: true, children: [
                    for (final g in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
                        child: Text(g.key,
                            style: Theme.of(ctx).textTheme.titleSmall),
                      ),
                      for (final r in g.value)
                        Padding(
                          padding: const EdgeInsets.only(left: 8, bottom: 2),
                          child: Text('${labels[pick(r, ['field'])] ?? pick(r, [
                                        'field'
                                      ])}: '
                              '${pick(r, ['oldVal']).isEmpty ? '-' : pick(r, [
                                      'oldVal'
                                    ])}'
                              '  →  '
                              '${pick(r, ['newVal']).isEmpty ? '-' : pick(r, [
                                      'newVal'
                                    ])}'),
                        ),
                    ],
                  ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('ປິດ')),
          ],
        ),
      );
    } catch (e) {
      _msg('$e');
    }
  }

  // ແຖບປຸ່ມລຸ່ມຈໍ ແບບ navigation: ຍົກເລີກ | ປະຫວັດ | ບັນທຶກ
  Widget _bottomBar() {
    final cs = Theme.of(context).colorScheme;
    Widget item(IconData icon, String label, VoidCallback? onTap,
        {bool primary = false}) {
      final color = onTap == null
          ? cs.onSurface.withValues(alpha: 0.38)
          : primary
              ? cs.primary
              : cs.onSurfaceVariant;
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 56,
                height: 30,
                decoration: BoxDecoration(
                  color: primary && onTap != null
                      ? cs.primary.withValues(alpha: 0.18)
                      : null,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      color: color,
                      fontWeight:
                          primary ? FontWeight.w600 : FontWeight.normal)),
            ]),
          ),
        ),
      );
    }

    return Material(
      color: cs.surfaceContainer,
      child: SafeArea(
        child: Row(children: [
          item(Icons.close, 'ຍົກເລີກ',
              _saving ? null : () => Navigator.pop(context)),
          item(Icons.history, 'ປະຫວັດ', _saving ? null : _showHistory),
          if (Api.can('ATM_MOVE') || Api.can('ATM_MOVE_APPROVE'))
            item(
                Icons.drive_file_move_outlined,
                'ຍ້າຍຕູ້',
                _saving
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => AtmMovePage(widget.atmId)))),
          item(Icons.save, _saving ? 'ກຳລັງບັນທຶກ...' : 'ບັນທຶກ',
              _saving ? null : _save,
              primary: true),
        ]),
      ),
    );
  }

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
                if (_val('atmLocation').isNotEmpty)
                  Text(_val('atmLocation'),
                      style: Theme.of(context).textTheme.titleMedium),
                if (_val('serialAtm').isNotEmpty)
                  Text('Serial: ${_val('serialAtm')}',
                      style: Theme.of(context).textTheme.bodyMedium),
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
      await _loadLookups();
      if (!mounted) return;
      setState(() => _c[key]!.text = saved);
      await _editImage(key, saved);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  // ຊື່ພາສາລາວ (ໃຊ້ໃນເອກະສານທາງການ)
  Future<void> _editLao(String key, String val) async {
    final row = _lookupRows['$key|$val'];
    var lao = row == null ? '' : _val2(pick(row, ['valLao']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ຊື່ພາສາລາວ'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Align(alignment: Alignment.centerLeft, child: Text(val)),
            TextFormField(
              initialValue: lao,
              autofocus: true,
              maxLength: 200,
              decoration: const InputDecoration(
                  labelText: 'ຊື່ລາວ ເຊັ່ນ ສາຂາ ຜົ້ງສາລີ',
                  helperText:
                      'ຂຽນຊື່ເຕັມຕາມທາງການ ລວມຄຳ ສາຂາ/ສາຂາພາກ/ໜ່ວຍບໍລິການ'),
              onChanged: (s) => lao = s,
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ບັນທຶກ')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.post(
          '/atm-lookups/lao', {'kind': key, 'val': val, 'lao': lao.trim()});
      await _loadLookups();
      if (mounted) setState(() {});
      _msg('ບັນທຶກຊື່ລາວແລ້ວ');
    } catch (e) {
      _msg('$e');
    }
  }

  String _val2(String v) => v.trim() == 'null' ? '' : v.trim();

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
            : key == 'atmBranchId' && addable
                ? _branchesOfGroup()
                : addable
                    ? (_lookups[key] ?? <String>[])
                    : null;
    if (options != null) {
      final cur = _c[key]!.text;
      final drop = DropdownButtonFormField<String>(
        key: ValueKey('$key/$cur/${options.length}'),
        isExpanded: true,
        initialValue: cur.isEmpty ? null : cur,
        decoration: _deco(key, label, val: cur),
        items: [
          for (final s in {...options, if (cur.isNotEmpty) cur}) _item(key, s),
        ],
        selectedItemBuilder: (_) =>
            _plain({...options, if (cur.isNotEmpty) cur}),
        onChanged: (v) => setState(() {
          _c[key]!.text = v ?? cur;
          // ປ່ຽນຍີ່ຫໍ້ ແລ້ວ Model ທີ່ບໍ່ຕົງຖືກລ້າງ
          if (key == 'atmType' && !_modelsOfBrand().contains(_version)) {
            _version = '';
          }
          // ປ່ຽນ Group ແລ້ວ ສາຂາທີ່ບໍ່ຕົງຖືກລ້າງ
          if (key == 'atmGroupId' &&
              !_branchesOfGroup().contains(_c['atmBranchId']!.text.trim())) {
            _c['atmBranchId']!.text = '';
          }
          // ເລືອກສາຂາທີ່ຢູ່ໃນ Group ດຽວ ໃຫ້ Group ປ່ຽນຕາມ
          if (key == 'atmBranchId') {
            final g = _groupsByBranch[_c[key]!.text.trim()];
            if (g != null && g.length == 1) _c['atmGroupId']!.text = g.first;
          }
        }),
      );
      if (key == 'atmType' && Api.can('PRODUCT_MANAGE')) {
        return _withButtons(drop, _addBrand,
            cur.isEmpty ? null : () => _removeMaster(isModel: false));
      }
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
        if (key == 'atmBranchId')
          IconButton(
            tooltip: 'ຊື່ພາສາລາວ (ສຳລັບເອກະສານ)',
            onPressed: cur.isEmpty ? null : () => _editLao(key, cur),
            icon: const Icon(Icons.translate),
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

  // Model ສະແດງສະເພາະຂອງຍີ່ຫໍ້ທີ່ເລືອກ
  List<String> _modelsOfBrand() {
    final brand = _c['atmType']!.text.toLowerCase();
    return [
      for (final e in _brands.entries)
        if (brand.isEmpty ||
            e.value.toLowerCase() == brand ||
            (e.value.isEmpty && e.key == _version))
          e.key
    ];
  }

  Widget _model() {
    final keys = _modelsOfBrand();
    final valid = keys.contains(_version);
    final drop = DropdownButtonFormField<String>(
      key: ValueKey('model/$_version/${_c['atmType']!.text}/${_brands.length}'),
      isExpanded: true,
      initialValue: valid ? _version : null,
      decoration: _deco('model', 'Model', val: valid ? _version : '').copyWith(
        helperText: !valid && _version.isNotEmpty
            ? 'Model ເດີມ ($_version) ບໍ່ຕົງກັບຍີ່ຫໍ້ - ເລືອກໃໝ່'
            : null,
      ),
      items: [for (final v in keys) _item('model', v)],
      selectedItemBuilder: (_) => _plain(keys),
      onChanged: (v) => setState(() {
        _version = v ?? _version;
        final brand = _brands[_version] ?? '';
        if (brand.isNotEmpty) _c['atmType']!.text = brand;
      }),
    );
    if (!Api.can('PRODUCT_MANAGE')) return drop;
    return _withButtons(drop, _addModel,
        !valid || _version.isEmpty ? null : () => _removeMaster(isModel: true));
  }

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
                // ຍີ່ຫໍ້ ຢູ່ເທິງສຸດ ແລ້ວຕາມດ້ວຍ Model
                for (final f in fields.entries) ...[
                  SizedBox(
                    width: f.key == 'note' ? box.maxWidth : w,
                    child: _field(f.key, f.value),
                  ),
                  if (f.key == 'atmType') SizedBox(width: w, child: _model()),
                ],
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
      appBar: AppBar(
        title: Text('ແກ້ໄຂຕູ້ · ${widget.atmId}'),
      ),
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
      bottomNavigationBar: !_ready ? null : _bottomBar(),
    );
  }
}
