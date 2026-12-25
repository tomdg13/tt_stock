// ຂະບວນການຍ້າຍຕູ້ ATM: ສາຂາສ້າງຄຳຂໍ -> ພິມ -> ເຊັນ -> ອັບໂຫຼດ -> ສົ່ງ HQ -> HQ ອະນຸມັດ/ປະຕິເສດ
// Server: /atm-moves (ເບິ່ງ atm.ts), ໄຟລ໌ທີ່ເຊັນ: /uploads/atm-move/<file>
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'ldb_letterhead.dart'
    show LdbLetterhead, loadLetterhead, ldbPdfBackground;
import 'product_images.dart';
import 'type_image.dart';
import 'widgets.dart';

class _F {
  final String key, label;
  final String? atm; // ຊ່ອງໃນຕູ້ເກົ່າ ທີ່ຄັດລອກມາ/ປຽບທຽບ
  final bool extra; // true = ເກັບໃນ EXTRA_JSON
  const _F(this.key, this.label, this.atm, this.extra);
}

const _fields = <_F>[
  _F('newAtmId', 'ເລກຕູ້ໃໝ່ (ATM ID)', null, false),
  _F('atmType', 'ຍີ່ຫໍ້ (Type)', 'atmType', true),
  _F('atmVersion', 'Model', 'atmVersion', true),
  _F('newLocation', 'ຊື່ຕູ້ / ສະຖານທີ່ໃໝ່', 'atmLocation', false),
  _F('serialAtm', 'Serial', 'serialAtm', true),
  _F('newGroupId', 'Group ID', 'atmGroupId', false),
  _F('newBranchId', 'ສາຂາ', 'atmBranchId', false),
  _F('newIp', 'IP', 'atmIpAddr', false),
  _F('newLat', 'Latitude', 'atmLat', false),
  _F('newLong', 'Longitude', 'atmLong', false),
  _F('isp', 'ISP', 'isp', true),
  _F('bandwith', 'Bandwidth', 'bandwith', true),
  _F('cash', 'ຊະນິດໃບເງິນ', 'cash', true),
  _F('maxNotes', 'Max notes', 'maxNotes', true),
  _F('accAtm', 'ບັນຊີຕູ້ ATM', 'accAtm', true),
  _F('accIsp', 'ບັນຊີ ISP', 'accIsp', true),
  _F('accElectric', 'ບັນຊີໄຟຟ້າ', 'accElectric', true),
  _F('accCash', 'ບັນຊີເງິນສົດໃນຕູ້', 'accCash', true),
  _F('accFront', 'ບັນຊີລ່ອງໜ້າ', 'accFront', true),
  _F('accRemain', 'ບັນຊີເງິນເຫຼືອຕູ້', 'accRemain', true),
  _F('accShort', 'ບັນຊີເງິນຂາດຕູ້', 'accShort', true),
  _F('effectiveDate', 'ວັນທີມີຜົນ (yyyyMMdd)', null, false),
  _F('note', 'ໝາຍເຫດ', 'note', true),
  _F('reason', 'ເຫດຜົນ', null, false),
];

final _oldRows = <(String, String)>[
  ('ATM ID', 'atmId'),
  for (final f in _fields)
    if (f.atm != null) (f.label.replaceAll('ໃໝ່', '').trim(), f.atm!),
];

const _statusLabel = {
  'NEW': 'ຄຳຂໍໃໝ່',
  'DRAFT': 'ຮ່າງ',
  'SUBMITTED': 'ລໍຖ້າ HQ',
  'APPROVED': 'ອະນຸມັດແລ້ວ',
  'REJECTED': 'ຖືກປະຕິເສດ',
  'CANCELLED': 'ຍົກເລີກ',
};

String _today() {
  final d = DateTime.now();
  return '${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}';
}

String _clean(String v) => v.trim() == 'null' ? '' : v.trim();

/// ສາຂາຕົວຢ່າງ 'LA0010201-002 Phongsaly Branch' -> 'Phongsaly Branch'
String _branchName(String v) {
  final i = v.indexOf(' ');
  return i < 0 ? v : v.substring(i + 1).trim();
}

class AtmMovePage extends StatefulWidget {
  final String atmId;
  final int? moveId; // ເປີດຄຳຂໍສະເພາະ (ລວມທີ່ອະນຸມັດ/ຍົກເລີກແລ້ວ) ເພື່ອເບິ່ງ
  const AtmMovePage(this.atmId, {this.moveId, super.key});
  @override
  State<AtmMovePage> createState() => _AtmMovePageState();
}

class _AtmMovePageState extends State<AtmMovePage> {
  final _c = {for (final f in _fields) f.key: TextEditingController()};
  Map<String, dynamic> _atm = {};
  Map<String, dynamic>? _move;
  // ຂໍ້ມູນສຳລັບ dropdown
  final _lookups = <String, List<String>>{};
  final _brandNames = <String>[];
  final _modelBrand = <String, String>{};
  final _brandRows = <String, dynamic>{};
  final _modelRows = <String, dynamic>{};
  final _lookupRows = <String, dynamic>{};
  final _branchesByGroup = <String, Set<String>>{};
  final _groupsByBranch = <String, Set<String>>{};
  static const _lookupKind = {
    'newGroupId': 'atmGroupId',
    'newBranchId': 'atmBranchId',
    'isp': 'isp',
    'bandwith': 'bandwith',
    'cash': 'cash',
  };
  String _error = '';
  bool _ready = false;
  bool _busy = false;

  String get _status => _move == null ? 'NEW' : pick(_move!, ['status']);
  bool get _editable =>
      ['NEW', 'DRAFT', 'REJECTED'].contains(_status) && Api.can('ATM_MOVE');
  String get _id => _move == null ? '' : pick(_move!, ['id']);
  String get _signed =>
      _move == null ? '' : _clean(pick(_move!, ['signedFile']));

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

  void _msg(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  Future<void> _loadRefs() async {
    try {
      final brands = asList(await Api.get('/brands'));
      final byId = {
        for (final b in brands) pick(b, ['id']): pick(b, ['name'])
      };
      _brandRows
        ..clear()
        ..addAll({
          for (final b in brands) pick(b, ['name']): b
        });
      _modelRows.clear();
      _brandNames
        ..clear()
        ..addAll(byId.values);
      _modelBrand.clear();
      for (final m in asList(await Api.get('/models'))) {
        final v = pick(m, ['legacyName']);
        if (v.isEmpty) continue;
        _modelBrand[v] = byId[pick(m, ['brandId'])] ?? '';
        _modelRows[v] = m;
      }
    } catch (e) {
      debugPrint('move refs: $e');
    }
    try {
      _lookups.clear();
      _lookupRows.clear();
      for (final r in asList(await Api.get('/atm-lookups'))) {
        (_lookups[pick(r, ['kind'])] ??= []).add(pick(r, ['val']));
        _lookupRows['${pick(r, ['kind'])}|${pick(r, ['val'])}'] = r;
      }
    } catch (e) {
      debugPrint('move lookups: $e');
    }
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
      debugPrint('move pairs: $e');
    }
  }

  // ຮູບຂອງຄ່າ: atmKey ແມ່ນຊື່ຊ່ອງໃນຕູ້ (atmType, atmVersion, isp, ...)
  String _imgFile(String atmKey, String val) {
    final dynamic row = atmKey == 'atmType'
        ? _brandRows[val]
        : atmKey == 'atmVersion'
            ? _modelRows[val]
            : _lookupRows['$atmKey|$val'];
    return row == null ? '' : _clean(pick(row, ['imageFile']));
  }

  String _imgFolder(String atmKey) => atmKey == 'atmType'
      ? 'brands'
      : atmKey == 'atmVersion'
          ? 'models'
          : 'atm-lookups';

  bool _isDrop(String key) =>
      key == 'atmType' || key == 'atmVersion' || _lookupKind.containsKey(key);

  List<String> _options(String key) {
    switch (key) {
      case 'atmType':
        return _brandNames;
      case 'atmVersion':
        final b = _c['atmType']!.text.trim().toLowerCase();
        return [
          for (final e in _modelBrand.entries)
            if (b.isEmpty || e.value.toLowerCase() == b) e.key
        ];
      case 'newBranchId':
        final all = _lookups['atmBranchId'] ?? <String>[];
        final ok = _branchesByGroup[_c['newGroupId']!.text.trim()];
        if (ok == null || ok.isEmpty) return all;
        return [
          for (final x in all)
            if (ok.contains(x)) x
        ];
      default:
        final k = _lookupKind[key];
        return k == null ? <String>[] : (_lookups[k] ?? <String>[]);
    }
  }

  // ເລືອກຄ່າ: ຍີ່ຫໍ້ <-> Model ແລະ Group <-> ສາຂາ ສຳພັນກັນ
  void _picked(String key, String? v) {
    setState(() {
      _c[key]!.text = v ?? '';
      if (key == 'atmType' &&
          !_options('atmVersion').contains(_c['atmVersion']!.text.trim())) {
        _c['atmVersion']!.text = '';
      }
      if (key == 'atmVersion') {
        final b = _modelBrand[v ?? ''];
        if (b != null && b.isNotEmpty) _c['atmType']!.text = b;
      }
      if (key == 'newGroupId' &&
          !_options('newBranchId').contains(_c['newBranchId']!.text.trim())) {
        _c['newBranchId']!.text = '';
      }
      if (key == 'newBranchId') {
        final g = _groupsByBranch[(v ?? '').trim()];
        if (g != null && g.length == 1) _c['newGroupId']!.text = g.first;
      }
    });
  }

  Widget _fieldWidget(_F f, double w, double full) {
    final wide = f.key == 'note' || f.key == 'reason';
    final text = _c[f.key]!.text.trim();
    final base = _isDrop(f.key) ? _options(f.key) : <String>[];
    Widget child;
    if (base.isNotEmpty) {
      final opts = <String>{...base, if (text.isNotEmpty) text}.toList();
      final ak = f.atm!;
      final curImg = text.isEmpty ? '' : _imgFile(ak, text);
      child = DropdownButtonFormField<String>(
        key: ValueKey('${f.key}/$text/${opts.length}'),
        isExpanded: true,
        initialValue: text.isEmpty ? null : text,
        decoration: InputDecoration(
          labelText: f.label,
          prefixIcon: curImg.isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.all(6),
                  child: typeThumb(context, curImg,
                      size: 34, folder: _imgFolder(ak))),
        ),
        selectedItemBuilder: (_) => [
          for (final o in opts) Text(o, overflow: TextOverflow.ellipsis),
        ],
        items: [
          for (final o in opts)
            DropdownMenuItem(
              value: o,
              child: Row(children: [
                typeThumb(context, _imgFile(ak, o),
                    size: 32,
                    icon: Icons.image_outlined,
                    folder: _imgFolder(ak)),
                const SizedBox(width: 10),
                Expanded(child: Text(o, overflow: TextOverflow.ellipsis)),
              ]),
            ),
        ],
        onChanged: _editable ? (v) => _picked(f.key, v) : null,
      );
    } else {
      child = TextField(
        controller: _c[f.key],
        readOnly: !_editable,
        maxLines: wide ? 2 : 1,
        decoration: InputDecoration(labelText: f.label),
      );
    }
    return SizedBox(width: wide ? full : w, child: child);
  }

  Future<void> _load() async {
    try {
      final enc = Uri.encodeComponent(widget.atmId);
      final atm = Map<String, dynamic>.from(await Api.get('/atms/$enc') as Map);
      final list = asList(await Api.get('/atm-moves?atm=$enc'));
      await _loadRefs();
      Map<String, dynamic>? detail;
      if (widget.moveId != null) {
        detail = Map<String, dynamic>.from(
            await Api.get('/atm-moves/${widget.moveId}') as Map);
      } else {
        for (final m in list) {
          if (['DRAFT', 'SUBMITTED', 'REJECTED']
              .contains(pick(m, ['status']))) {
            detail = Map<String, dynamic>.from(
                await Api.get('/atm-moves/${pick(m, ['id'])}') as Map);
            break;
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _atm = atm;
        _move = detail;
        final extra = <String, dynamic>{};
        if (detail != null) {
          try {
            final j = jsonDecode(_clean(pick(detail, ['extraJson'])));
            if (j is Map) extra.addAll(Map<String, dynamic>.from(j));
          } catch (_) {}
        }
        for (final f in _fields) {
          String v;
          if (f.extra) {
            v = extra.containsKey(f.key)
                ? '${extra[f.key] ?? ''}'
                : _clean(pick(atm, [f.atm!]));
          } else if (detail != null) {
            v = _clean(pick(detail, [f.key]));
          } else if (f.key == 'newAtmId' || f.key == 'reason') {
            v = '';
          } else if (f.key == 'effectiveDate') {
            v = _today();
          } else {
            v = _clean(pick(atm, [f.atm!]));
          }
          _c[f.key]!.text = v;
        }
        _ready = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Map<String, dynamic> _body() => {
        for (final f in _fields)
          if (!f.extra) f.key: _c[f.key]!.text.trim(),
        'extra': {
          for (final f in _fields)
            if (f.extra) f.key: _c[f.key]!.text.trim(),
        },
      };

  Future<T?> _run<T>(Future<T> Function() f) async {
    setState(() => _busy = true);
    try {
      return await f();
    } catch (e) {
      _msg('$e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_c['newAtmId']!.text.trim().isEmpty) return _msg('ໃສ່ເລກຕູ້ໃໝ່ກ່ອນ');
    if (_c['atmVersion']!.text.trim().isEmpty) {
      return _msg('ເລືອກ Model ໃຫ້ກົງກັບຍີ່ຫໍ້ກ່ອນ');
    }
    final hadSigned = _signed.isNotEmpty;
    final ok = await _run(() async {
      if (_move == null) {
        await Api.post('/atm-moves', {'oldAtmId': widget.atmId, ..._body()});
      } else {
        await Api.put('/atm-moves/$_id', _body());
      }
      await _load();
      return true;
    });
    if (ok == true) {
      _msg(hadSigned
          ? 'ບັນທຶກແລ້ວ - ເອກະສານທີ່ເຊັນຖືກລ້າງ ຕ້ອງພິມ, ເຊັນ ແລະ ອັບໂຫຼດໃໝ່'
          : 'ບັນທຶກຮ່າງແລ້ວ');
    }
  }

  Future<void> _upload() async {
    if (_move == null) return _msg('ບັນທຶກຄຳຂໍກ່ອນ ຈຶ່ງອັບໂຫຼດເອກະສານໄດ້');
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
    );
    if (files.isEmpty) return;
    final f = files.first;
    final bytes = await f.readAsBytes();
    const mimes = {
      'pdf': 'application/pdf',
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'webp': 'image/webp',
    };
    final mime =
        mimes[f.name.split('.').last.toLowerCase()] ?? 'application/pdf';
    final t = mime.split('/');
    await _run(() async {
      final base = Api.baseUrl.replaceAll(RegExp(r'/+$'), '');
      final req =
          http.MultipartRequest('POST', Uri.parse('$base/atm-moves/$_id/file'));
      if (Api.token != null)
        req.headers['Authorization'] = 'Bearer ${Api.token}';
      req.files.add(http.MultipartFile.fromBytes('file', bytes,
          filename: f.name, contentType: MediaType(t[0], t[1])));
      final res = await http.Response.fromStream(
          await req.send().timeout(const Duration(seconds: 60)));
      if (res.statusCode >= 400) {
        throw Exception('ອັບໂຫຼດບໍ່ສຳເລັດ (${res.statusCode}) ${res.body}');
      }
      await _load();
      _msg('ອັບໂຫຼດເອກະສານແລ້ວ');
    });
  }

  Future<void> _openSigned() async {
    if (_signed.isEmpty) return _msg('ຍັງບໍ່ມີເອກະສານທີ່ເຊັນ');
    await launchUrl(Uri.parse(productImageUrl('/uploads/atm-move/$_signed')),
        mode: LaunchMode.externalApplication);
  }

  Future<void> _submit() async {
    if (_signed.isEmpty) return _msg('ຕ້ອງອັບໂຫຼດເອກະສານທີ່ເຊັນແລ້ວກ່ອນສົ່ງ');
    final ok = await _confirm(
        'ສົ່ງຄຳຂໍໃຫ້ HQ?',
        const Text('ຫຼັງສົ່ງແລ້ວ ສາຂາຈະແກ້ໄຂບໍ່ໄດ້ ຈົນກວ່າ HQ ຈະປະຕິເສດ.'),
        'ສົ່ງ');
    if (!ok) return;
    await _run(() async {
      await Api.post('/atm-moves/$_id/submit', {});
      await _load();
      _msg('ສົ່ງໃຫ້ HQ ແລ້ວ');
    });
  }

  Future<void> _cancel() async {
    final ok = await _confirm(
        'ຍົກເລີກຄຳຂໍນີ້?', Text(_c['newAtmId']!.text), 'ຍົກເລີກຄຳຂໍ');
    if (!ok) return;
    await _run(() async {
      await Api.post('/atm-moves/$_id/cancel', {});
      await _load();
    });
  }

  Future<void> _approve() async {
    final eff = TextEditingController(
        text: _c['effectiveDate']!.text.isEmpty
            ? _today()
            : _c['effectiveDate']!.text);
    final note = TextEditingController();
    final ok = await _confirm(
        'ອະນຸມັດການຍ້າຍ?',
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
              '${widget.atmId} → ${_c['newAtmId']!.text}\nຕູ້ເກົ່າຈະເປັນ close, ສ້າງຕູ້ໃໝ່ເປັນ active ແລະ ຍ້າຍອຸປະກອນທີ່ຢູ່ໃນຕູ້ເກົ່າໄປຕູ້ໃໝ່.'),
          const SizedBox(height: 12),
          TextField(
              controller: eff,
              decoration:
                  const InputDecoration(labelText: 'ວັນທີມີຜົນ (yyyyMMdd)')),
          TextField(
              controller: note,
              decoration:
                  const InputDecoration(labelText: 'ໝາຍເຫດ (ບໍ່ບັງຄັບ)')),
        ]),
        'ອະນຸມັດ');
    if (!ok) return;
    await _run(() async {
      final r = await Api.post('/atm-moves/$_id/approve',
          {'effectiveDate': eff.text.trim(), 'note': note.text.trim()});
      await _load();
      final left = r is Map ? '${r['devicesLeftOnOldAtm'] ?? 0}' : '0';
      final moved = r is Map ? '${r['devicesMoved'] ?? 0}' : '0';
      _msg(left == '0'
          ? 'ອະນຸມັດແລ້ວ - ຍ້າຍອຸປະກອນ $moved ຊິ້ນໄປຕູ້ໃໝ່'
          : 'ອະນຸມັດແລ້ວ - ຍ້າຍ $moved ຊິ້ນ ແຕ່ຍັງມີ $left ຊິ້ນຄ້າງຢູ່ຕູ້ເກົ່າ ຕ້ອງກວດ');
    });
  }

  Future<void> _reject() async {
    final note = TextEditingController();
    final ok = await _confirm(
        'ປະຕິເສດຄຳຂໍ?',
        TextField(
            controller: note,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'ເຫດຜົນ (ຕ້ອງໃສ່)')),
        'ປະຕິເສດ');
    if (!ok) return;
    if (note.text.trim().isEmpty) return _msg('ຕ້ອງໃສ່ເຫດຜົນ');
    await _run(() async {
      await Api.post('/atm-moves/$_id/reject', {'note': note.text.trim()});
      await _load();
    });
  }

  Future<bool> _confirm(String title, Widget body, String okLabel) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(width: 420, child: body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ປິດ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(okLabel)),
        ],
      ),
    );
    return ok == true;
  }

  // ---------------------------------------------------------------- ພິມໜັງສືສະເໜີ
  Future<void> _print() async {
    if (_c['newAtmId']!.text.trim().isEmpty) return _msg('ໃສ່ເລກຕູ້ໃໝ່ກ່ອນພິມ');
    final font =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Phetsarath-OT.ttf'));
    final bold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/Phetsarath-OT-Bold.ttf'));
    // Phetsarath ບໍ່ມີຕົວອັກສອນ A-Z ຈຶ່ງໃຊ້ຟອນຕ໌ສຳຮອງ
    var fallback = <pw.Font>[];
    try {
      fallback = [
        await PdfGoogleFonts.notoSansRegular(),
        await PdfGoogleFonts.notoSansBold()
      ];
    } catch (e) {
      _msg(
          'ໂຫຼດຟອນຕ໌ອັກສອນອັງກິດບໍ່ໄດ້ (ຕ້ອງມີອິນເຕີເນັດ) ຕົວ A-Z ອາດບໍ່ຂຶ້ນໃນເອກະສານ');
    }
    final doc = pw.Document(
        theme: pw.ThemeData.withFont(
            base: font, bold: bold, fontFallback: fallback));
    String old(String k) => _clean(pick(_atm, [k]));
    String nw(String k) => _c[k]!.text.trim();
    // ຊື່ສາຂາເປັນພາສາລາວ (VAL_LAO) ຖ້າບໍ່ມີໃຊ້ຊື່ອັງກິດ
    String laoOf(String v) {
      final r = _lookupRows['atmBranchId|$v'];
      return r == null ? '' : _clean(pick(r, ['valLao']));
    }

    String branchTitle(String v) {
      final l = laoOf(v);
      return l.isNotEmpty ? l : 'ສາຂາ ${_branchName(v)}';
    }

    String branchDisp(String v) {
      final l = laoOf(v);
      if (l.isEmpty) return v;
      final code = v.contains(' ') ? v.substring(0, v.indexOf(' ')) : v;
      return '$code $l';
    }

    final branchT = branchTitle(old('atmBranchId'));
    const months = [
      'ມັງກອນ',
      'ກຸມພາ',
      'ມີນາ',
      'ເມສາ',
      'ພຶດສະພາ',
      'ມິຖຸນາ',
      'ກໍລະກົດ',
      'ສິງຫາ',
      'ກັນຍາ',
      'ຕຸລາ',
      'ພະຈິກ',
      'ທັນວາ'
    ];
    final d = DateTime.now();
    final date = '${d.day} ${months[d.month - 1]} ${d.year}';
    final newId = nw('newAtmId');
    final newLoc = nw('newLocation');

    pw.Widget cell(String s, {bool head = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: pw.Text(s,
            style: pw.TextStyle(
                fontSize: 10, fontWeight: head ? pw.FontWeight.bold : null)));
    pw.TextStyle st(double size, {bool b = false}) => pw.TextStyle(
        fontSize: size,
        fontWeight: b ? pw.FontWeight.bold : null,
        lineSpacing: 3);

    // ວັກ: ຫຍໍ້ໜ້າ (ບັນທັດທຳອິດຖອຍເຂົ້າ)
    pw.Widget para(String s) => pw.RichText(
            text: pw.TextSpan(style: st(12), children: [
          pw.WidgetSpan(child: pw.SizedBox(width: 32)),
          pw.TextSpan(text: s),
        ]));

    // ແຖວຫຼັກສະແດງສະເໝີ, ຊ່ອງອື່ນສະແດງສະເພາະທີ່ປ່ຽນ
    final rows = <(String, String, String)>[
      ('ເລກຕູ້ (ATM ID)', widget.atmId, newId),
      for (final f in _fields)
        if (f.atm != null &&
            (!f.extra || f.key == 'serialAtm' || old(f.atm!) != nw(f.key)))
          (
            f.label.replaceAll('ໃໝ່', '').trim(),
            f.atm == 'atmBranchId' ? branchDisp(old(f.atm!)) : old(f.atm!),
            f.atm == 'atmBranchId' ? branchDisp(nw(f.key)) : nw(f.key),
          ),
    ];

    // ບັນຊີ Core Banking ຂອງຕູ້ໃໝ່
    final accs = <(String, String)>[
      ('ບຊ ເງິນສົດໃນຕູ້', nw('accCash')),
      ('ບຊ ລ່ອງໜ້າ', nw('accFront')),
      ('ບຊ ເງິນເຫຼືອຕູ້', nw('accRemain')),
      ('ບຊ ເງິນຂາດຕູ້', nw('accShort')),
    ].where((a) => a.$2.isNotEmpty).toList();
    final cassette = nw('cash')
        .split(RegExp(r'\s*-\s*'))
        .where((s) => s.isNotEmpty)
        .toList();
    final withAcc = accs.isNotEmpty;

    // ຫົວ/ທ້າຍກະດາດ ທະນາຄານ ແບບດຽວກັບໃບເບີກອາໄຫຼ່
    LdbLetterhead? lh;
    try {
      lh = await loadLetterhead();
    } catch (e) {
      _msg('ໂຫຼດຫົວກະດາດບໍ່ໄດ້: $e');
    }
    final l = lh;
    final pageW = PdfPageFormat.a4.width;
    final topM = l == null ? 40.0 : pageW * l.headerRatio + 12;
    final bottomM = l == null ? 40.0 : pageW * l.footerRatio + 12;
    // ໜ້າດຽວ: ຖ້າເນື້ອຫາຍາວເກີນ ຫຍໍ້ລົງອັດຕະໂນມັດ
    doc.addPage(pw.Page(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.fromLTRB(46, topM, 46, bottomM),
        buildBackground: l == null ? null : (_) => ldbPdfBackground(l),
      ),
      build: (_) => pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          alignment: pw.Alignment.topCenter,
          child: pw.SizedBox(
              width: pageW - 92,
              child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(height: 4),
                    pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text('ທະນາຄານ ພັດທະນາລາວ ຈຳກັດ',
                                    style: st(11, b: true)),
                                pw.Text(branchT, style: st(11)),
                              ]),
                          pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.end,
                              children: [
                                pw.Text(
                                    'ເລກທີ: ........................./ ......',
                                    style: st(11)),
                                pw.Text('ວັນທີ: $date', style: st(11)),
                              ]),
                        ]),
                    pw.SizedBox(height: 18),
                    pw.Center(
                        child: pw.Text('ໜັງສືສະເໜີ', style: st(18, b: true))),
                    pw.SizedBox(height: 14),
                    pw.Text(
                        'ຮຽນ: ທ່ານ ຫົວໜ້າ ຝ່າຍເຕັກໂນໂລຊີ ແລະ ຂໍ້ມູນຂ່າວສານ ທີ່ເຄົາລົບ ແລະ ນັບຖືຢ່າງສູງ',
                        style: st(12, b: true)),
                    pw.Text(
                        withAcc
                            ? 'ເລື່ອງ: ຂໍຍ້າຍຕູ້ ATM ແລະ ແມັບບັນຊີຕູ້ ATM ເຂົ້າໃນລະບົບ Core Banking'
                            : 'ເລື່ອງ: ຂໍຍ້າຍຕູ້ ATM',
                        style: st(12, b: true)),
                    pw.SizedBox(height: 10),
                    para(
                        'ທະນາຄານ ພັດທະນາລາວ ຈຳກັດ $branchT ຂໍຮຽນສະເໜີມາຍັງທ່ານ ເພື່ອ ຂໍຍ້າຍຕູ້ ATM ເລກທີ ${widget.atmId} '
                        'ຈາກ ${old('atmLocation')} ໄປຕັ້ງຢູ່ $newLoc ເປັນເລກຕູ້ໃໝ່ $newId'
                        '${withAcc ? ' ແລະ Mapping ບັນຊີຕູ້ ATM ເຂົ້າລະບົບ Core Banking' : ''} ເຊິ່ງມີລາຍລະອຽດດັ່ງລຸ່ມນີ້:'),
                    if (nw('reason').isNotEmpty)
                      pw.Padding(
                          padding: const pw.EdgeInsets.only(top: 4),
                          child: pw.Text('ເຫດຜົນ: ${nw('reason')}',
                              style: st(12))),
                    pw.SizedBox(height: 10),
                    pw.Text('1. ຂໍ້ມູນຕູ້ ATM ທີ່ຍ້າຍ', style: st(12, b: true)),
                    pw.SizedBox(height: 4),
                    pw.Table(
                      border: pw.TableBorder.all(width: 0.7),
                      columnWidths: {
                        0: const pw.FixedColumnWidth(34),
                        1: const pw.FlexColumnWidth(2.2),
                        2: const pw.FlexColumnWidth(3),
                        3: const pw.FlexColumnWidth(3),
                      },
                      children: [
                        pw.TableRow(children: [
                          cell('ລຳດັບ', head: true),
                          cell('ລາຍການ', head: true),
                          cell('ຂໍ້ມູນເກົ່າ', head: true),
                          cell('ຂໍ້ມູນໃໝ່', head: true),
                        ]),
                        for (var i = 0; i < rows.length; i++)
                          pw.TableRow(children: [
                            cell('${i + 1}'),
                            cell(rows[i].$1),
                            cell(rows[i].$2),
                            cell(rows[i].$3),
                          ]),
                      ],
                    ),
                    pw.SizedBox(height: 10),
                    if (withAcc) ...[
                      pw.Text(
                          '2. ເລກບັນຊີ Core Banking ຂອງຕູ້ ATM ເລກທີ $newId  ($newLoc)',
                          style: st(12, b: true)),
                      pw.SizedBox(height: 3),
                      pw.Padding(
                          padding: const pw.EdgeInsets.only(left: 12),
                          child: pw.Wrap(spacing: 20, runSpacing: 2, children: [
                            for (final a in accs)
                              pw.Text(
                                  '${a.$1.replaceFirst('ບຊ ', 'ບັນຊີ')}: ${a.$2}',
                                  style: st(11)),
                          ])),
                      pw.SizedBox(height: 6),
                    ],
                    pw.Text(
                        'ໝາຍເຫດ: ຂໍ້ມູນທາງດ້ານເຕັກນິກ  ATM IP: ${nw('newIp')}'
                        '${nw('serialAtm').isEmpty ? '' : '   Serial: ${nw('serialAtm')}'}',
                        style: st(11)),
                    if (cassette.isNotEmpty)
                      pw.Text(
                          'Cassette: ${[
                            for (var i = 0; i < cassette.length; i++)
                              '${i + 1}: ${cassette[i]}'
                          ].join('   ')}',
                          style: st(11)),
                    pw.SizedBox(height: 12),
                    para(
                        'ດັ່ງນັ້ນ, ຈຶ່ງຮຽນສະເໜີມາຍັງທ່ານ ເພື່ອຄົ້ນຄວ້າ ແລະ ພິຈາລະນາຕາມຄວາມເໝາະສົມດ້ວຍ.'),
                    pw.Align(
                        alignment: pw.Alignment.centerRight,
                        child: pw.Text('ຮຽນມາດ້ວຍຄວາມເຄົາລົບ ແລະ ນັບຖືຢ່າງສູງ.',
                            style: st(12))),
                    pw.SizedBox(height: 14),
                    pw.Align(
                      alignment: pw.Alignment.centerRight,
                      child: pw.SizedBox(
                        width: 230,
                        child: pw.Column(children: [
                          pw.Text('ຫົວໜ້າ $branchT', style: st(12, b: true)),
                          pw.Text('ທະນາຄານ ພັດທະນາລາວ ຈຳກັດ',
                              style: st(12, b: true)),
                          pw.SizedBox(height: 56),
                          pw.Text('(.........................................)',
                              style: st(12)),
                        ]),
                      ),
                    ),
                  ]))),
    ));
    await Printing.layoutPdf(
        name: 'ATM-move-${widget.atmId}-$newId.pdf',
        onLayout: (_) async => doc.save());
  }

  // ---------------------------------------------------------------- UI
  Widget _oldCard() {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.lock_outline, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            Text('ຂໍ້ມູນເກົ່າ (ອ່ານຢ່າງດຽວ)',
                style: Theme.of(context).textTheme.titleMedium),
          ]),
          const SizedBox(height: 12),
          for (final r in _oldRows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.$1,
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant)),
                    Builder(builder: (_) {
                      final v = _clean(pick(_atm, [r.$2]));
                      final img = v.isEmpty ? '' : _imgFile(r.$2, v);
                      return Row(children: [
                        if (img.isNotEmpty) ...[
                          typeThumb(context, img,
                              size: 28, folder: _imgFolder(r.$2)),
                          const SizedBox(width: 8),
                        ],
                        Expanded(child: Text(v.isEmpty ? '-' : v)),
                      ]);
                    }),
                  ]),
            ),
        ]),
      ),
    );
  }

  Widget _newCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.edit_location_alt_outlined,
                color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Text('ຂໍ້ມູນໃໝ່', style: Theme.of(context).textTheme.titleMedium),
          ]),
          const SizedBox(height: 4),
          Text('ທຸກຊ່ອງຄັດລອກຈາກຕູ້ເກົ່າ ແກ້ສະເພາະສິ່ງທີ່ປ່ຽນ',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, box) {
            final cols = box.maxWidth >= 640 ? 2 : 1;
            final w = (box.maxWidth - 12 * (cols - 1)) / cols;
            return Wrap(spacing: 12, runSpacing: 12, children: [
              for (final f in _fields) _fieldWidget(f, w, box.maxWidth),
            ]);
          }),
        ]),
      ),
    );
  }

  Widget _statusCard() {
    final cs = Theme.of(context).colorScheme;
    final note = _move == null ? '' : _clean(pick(_move!, ['decisionNote']));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Chip(label: Text(_statusLabel[_status] ?? _status)),
            const SizedBox(width: 12),
            if (_move != null)
              Expanded(
                  child: Text(
                      'ຄຳຂໍເລກທີ #$_id · ${_clean(pick(_move!, [
                            'requestedBy'
                          ]))}',
                      style: TextStyle(color: cs.onSurfaceVariant))),
          ]),
          if (['APPROVED', 'CANCELLED'].contains(_status) && _move != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  '${_status == 'APPROVED' ? 'ອະນຸມັດ' : 'ຍົກເລີກ'} ໂດຍ ${_clean(pick(_move!, [
                    'decidedBy'
                  ]))} · ${_clean(pick(_move!, ['decidedAt']))}'
                  '${_status == 'APPROVED' ? '\nຕູ້ໃໝ່: ${_clean(pick(_move!, [
                          'newAtmId'
                        ]))}   ວັນມີຜົນ: ${_clean(pick(_move!, [
                          'effectiveDate'
                        ]))}' : ''}'),
            ),
          if (_status == 'REJECTED' && note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child:
                  Text('HQ ປະຕິເສດ: $note', style: TextStyle(color: cs.error)),
            ),
          if (_signed.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                const Icon(Icons.attach_file, size: 18),
                const SizedBox(width: 6),
                Expanded(child: Text('ເອກະສານທີ່ເຊັນແລ້ວ ອັບໂຫຼດແລ້ວ')),
                TextButton(
                    onPressed: _openSigned, child: const Text('ເປີດເບິ່ງ')),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _bar() {
    final cs = Theme.of(context).colorScheme;
    Widget item(IconData icon, String label, VoidCallback? onTap,
        {bool primary = false}) {
      final off = onTap == null || _busy;
      final color = off
          ? cs.onSurface.withValues(alpha: 0.38)
          : primary
              ? cs.primary
              : cs.onSurfaceVariant;
      return Expanded(
        child: InkWell(
          onTap: off ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 56,
                height: 30,
                decoration: BoxDecoration(
                  color: primary && !off
                      ? cs.primary.withValues(alpha: 0.18)
                      : null,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 12, color: color)),
            ]),
          ),
        ),
      );
    }

    final items = <Widget>[];
    if (_editable) {
      items.addAll([
        item(Icons.save, 'ບັນທຶກຮ່າງ', _save),
        item(Icons.print, 'ພິມເອກະສານ', _print),
        item(
            Icons.upload_file, 'ອັບໂຫຼດໃບເຊັນ', _move == null ? null : _upload),
        item(Icons.cancel_outlined, 'ຍົກເລີກຄຳຂໍ',
            _move == null ? null : _cancel),
        item(Icons.send, 'ສົ່ງ HQ', _move == null ? null : _submit,
            primary: true),
      ]);
    } else if (_status == 'SUBMITTED') {
      items.addAll([
        item(Icons.print, 'ພິມເອກະສານ', _print),
        item(Icons.visibility, 'ເບິ່ງໃບເຊັນ', _openSigned),
        if (Api.can('ATM_MOVE_APPROVE')) ...[
          item(Icons.close, 'ປະຕິເສດ', _reject),
          item(Icons.check_circle, 'ອະນຸມັດ', _approve, primary: true),
        ],
      ]);
    } else if (_status == 'APPROVED' || _status == 'CANCELLED') {
      items.addAll([
        item(Icons.print, 'ພິມເອກະສານ', _print),
        item(Icons.visibility, 'ເບິ່ງໃບເຊັນ',
            _signed.isEmpty ? null : _openSigned),
      ]);
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return Material(
        color: cs.surfaceContainer,
        child: SafeArea(child: Row(children: items)));
  }

  @override
  Widget build(BuildContext context) {
    final active = _clean(pick(_atm, ['atmStatus'])) == 'active';
    return Scaffold(
      appBar: AppBar(
        title: Text('ຍ້າຍຕູ້ · ${widget.atmId}'),
        actions: [
          IconButton(
              tooltip: 'ລາຍການຄຳຂໍຍ້າຍຕູ້ທັງໝົດ',
              icon: const Icon(Icons.list_alt),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AtmMovesPage()))),
        ],
      ),
      body: !_ready
          ? Center(
              child: _error.isEmpty
                  ? const CircularProgressIndicator()
                  : Text(_error))
          : (_move == null && !active)
              ? const Center(
                  child: Text('ຕູ້ນີ້ບໍ່ໄດ້ເປັນ active ຈຶ່ງຍ້າຍບໍ່ໄດ້'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  _statusCard(),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (context, box) {
                    final wide = box.maxWidth >= 760;
                    return wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Expanded(child: _oldCard()),
                                const SizedBox(width: 12),
                                Expanded(flex: 2, child: _newCard()),
                              ])
                        : Column(children: [
                            _oldCard(),
                            const SizedBox(height: 12),
                            _newCard()
                          ]);
                  }),
                ]),
      bottomNavigationBar: _ready ? _bar() : null,
    );
  }
}

/// ລາຍການຄຳຂໍຍ້າຍຕູ້ (HQ ກວດ ແລະ ອະນຸມັດ)
class AtmMovesPage extends StatefulWidget {
  final bool embedded; // true = ໃຊ້ໃນເມນູຫຼັກ (ບໍ່ມີ AppBar ຂອງຕົວເອງ)
  const AtmMovesPage({this.embedded = false, super.key});
  @override
  State<AtmMovesPage> createState() => _AtmMovesPageState();
}

class _AtmMovesPageState extends State<AtmMovesPage> {
  String _status = 'SUBMITTED';
  List _rows = [];
  String _error = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = asList(await Api.get(
          '/atm-moves${_status.isEmpty ? '' : '?status=$_status'}'));
      if (mounted)
        setState(() {
          _rows = r;
          _error = '';
        });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(children: [
      if (widget.embedded)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Text('ຄຳຂໍຍ້າຍຕູ້ ATM',
              style: Theme.of(context).textTheme.titleMedium),
        ),
      Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(spacing: 8, children: [
          for (final s in ['SUBMITTED', 'DRAFT', 'REJECTED', 'APPROVED', ''])
            ChoiceChip(
              label: Text(s.isEmpty ? 'ທັງໝົດ' : (_statusLabel[s] ?? s)),
              selected: _status == s,
              onSelected: (_) {
                _status = s;
                _load();
              },
            ),
        ]),
      ),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error.isNotEmpty
                ? Center(child: Text(_error))
                : _rows.isEmpty
                    ? const Center(child: Text('ບໍ່ມີຄຳຂໍ'))
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                            for (final r in _rows)
                              Card(
                                child: ListTile(
                                  title: Text('${pick(r, [
                                        'oldAtmId'
                                      ])}  →  ${pick(r, ['newAtmId'])}'),
                                  subtitle: Text('${_clean(pick(r, [
                                        'oldLocation'
                                      ]))}  →  ${_clean(pick(r, [
                                        'newLocation'
                                      ]))}\n'
                                      '${_clean(pick(r, [
                                        'requestedBy'
                                      ]))} · ${pick(r, ['requestedAt'])}'),
                                  isThreeLine: true,
                                  trailing: Chip(
                                      label: Text(
                                          _statusLabel[pick(r, ['status'])] ??
                                              pick(r, ['status']))),
                                  onTap: () async {
                                    await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                            builder: (_) => AtmMovePage(
                                                pick(r, ['oldAtmId']),
                                                moveId: int.tryParse(
                                                    pick(r, ['id'])))));
                                    _load();
                                  },
                                ),
                              ),
                          ]),
      ),
    ]);
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('ຄຳຂໍຍ້າຍຕູ້ ATM')), body: body);
  }
}
