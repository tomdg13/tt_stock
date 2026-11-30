import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'plan_bar.dart';
import 'product_images.dart' show productImageUrl;
import 'purchase_orders.dart' show kPoDocExt;
import 'withdraw_bill.dart' show WithdrawBillPage;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:printing/printing.dart' show Printing;
import 'price_report_export.dart' show buildWithdrawalSticker;
import 'withdraw_ship.dart';

/// Documents of an approved withdrawal (upload by the branch, check by Head Office).
/// Server: POST/GET /withdrawals/:id/docs, POST /withdrawals/:id/check.
/// DOC_STATUS: empty -> submitted -> checked | rejected.

class _WdFile {
  final String name;
  final Uint8List bytes;
  const _WdFile(this.name, this.bytes);
}

String _wdMime(String name) {
  final e = name.toLowerCase().split('.').last;
  const m = {
    'pdf': 'application/pdf',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx':
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  };
  return m[e] ?? 'application/octet-stream';
}

String wdDocStatusLabel(String s) => s == 'submitted'
    ? 'ລໍຖ້າກວດ'
    : s == 'checked'
        ? 'ກວດແລ້ວ (ຜ່ານ)'
        : s == 'rejected'
            ? 'ບໍ່ຜ່ານ (ອັບໃໝ່ໄດ້)'
            : 'ຍັງບໍ່ໄດ້ອັບເອກະສານ';

Color wdDocStatusColor(String s) => s == 'submitted'
    ? Colors.orange
    : s == 'checked'
        ? Colors.green
        : s == 'rejected'
            ? Colors.red
            : Colors.grey;

String wdStageLabel(int s) => const {
      2: 'ຂັ້ນ 2 · ອັບເອກະສານທີ່ເຊັນແລ້ວ',
      3: 'ຂັ້ນ 3 · HQ ອະນຸມັດ (ອັບໃບສົ່ງເຄື່ອງໄດ້)',
      4: 'ຂັ້ນ 4 · HQ ສົ່ງອາໄຫຼ່ ແລະ ສາຂາຮັບເຄື່ອງ (ຮູບ)',
      5: 'ຂັ້ນ 5 · ຕິດຕັ້ງ (ຮູບເຄື່ອງທີ່ຕິດຕັ້ງ)',
      6: 'ຂັ້ນ 6 · ສົ່ງອາໄຫຼ່ມີບັນຫາກັບ (ຮູບ)',
      7: 'ຂັ້ນ 7 · HQ ຮັບຄືນ ແລະ ປິດເຄດ (ຮູບ)',
    }[s] ?? 'ຂັ້ນ $s';

String wdStageStatusLabel(Map<String, dynamic> w) {
  final st = '${w['status'] ?? ''}';
  final sg = int.tryParse('${w['stage'] ?? ''}') ?? 0;
  if (st == 'closed') return 'ປິດເຄດ';
  if (st == 'requested') {
    if (sg == 3) return 'ລໍຖ້າອະນຸມັດ';
    return '${w['rejectNote'] ?? ''}'.isNotEmpty ? 'ບໍ່ອະນຸມັດ' : 'ອັບເອກະສານ';
  }
  if (sg == 4 && '${w['shippedAt'] ?? ''}'.isEmpty) return 'ສົ່ງອາໄຫຼ່';
  const m = {4: 'ຮັບເຄື່ອງ', 5: 'ຕິດຕັ້ງ', 6: 'ສົ່ງຄືນ', 7: 'HQ ຮັບຄືນ'};
  return m[sg] ?? 'ເປີດຢູ່';
}

Color wdStageStatusColor(Map<String, dynamic> w) {
  final st = '${w['status'] ?? ''}';
  final sg = int.tryParse('${w['stage'] ?? ''}') ?? 0;
  if (st == 'closed') return Colors.green;
  if (st == 'requested') {
    if (sg == 3) return Colors.orange;
    return '${w['rejectNote'] ?? ''}'.isNotEmpty ? Colors.red : Colors.grey;
  }
  if (sg == 4 && '${w['shippedAt'] ?? ''}'.isEmpty) return Colors.teal;
  if (sg == 7) return Colors.deepPurple;
  if (sg >= 4 && sg <= 6) return Colors.blue;
  return Colors.grey;
}

String _wdWhen(dynamic v) {
  final s = '${v ?? ''}'.replaceFirst('T', ' ');
  return s.length >= 16 ? s.substring(0, 16) : s;
}

// ---------------------------------------------------------------------------
// Section shown inside the bill page: documents + upload
// ---------------------------------------------------------------------------
class WithdrawDocsSection extends StatefulWidget {
  final Map<String, dynamic> w;
  final bool canUpload;
  final VoidCallback? onChanged;
  const WithdrawDocsSection(this.w,
      {super.key, this.canUpload = true, this.onChanged});
  @override
  State<WithdrawDocsSection> createState() => WithdrawDocsSectionState();
}

class WithdrawDocsSectionState extends State<WithdrawDocsSection> {
  List<Map<String, dynamic>> _docs = [];
  final List<_WdFile> _pending = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  String get _id => '${widget.w['id']}';
  String get _status => '${widget.w['status'] ?? ''}';
  String get _docStatus => '${widget.w['docStatus'] ?? ''}';
  int get _stage => int.tryParse('${widget.w['stage'] ?? ''}') ?? 2;
  bool _problem = false;
  final TextEditingController _noteC = TextEditingController();
  bool get _mayUpload =>
      widget.canUpload &&
      _status != 'closed' &&
      _stage >= 2 &&
      _stage <= 7 &&
      Api.can('WD_S$_stage') &&
      (_stage != 4 || '${widget.w['shippedAt'] ?? ''}'.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteC.dispose();
    super.dispose();
  }

  void _msg(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _load() async {
    try {
      final d = await Api.get('/withdrawals/$_id/docs');
      if (!mounted) return;
      setState(() {
        _docs = d is List
            ? [
                for (final e in d)
                  if (e is Map) Map<String, dynamic>.from(e)
              ]
            : [];
        _loading = false;
      });
    } catch (e) {
      debugPrint('[WD] docs load failed: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> reload() => _load();

  void pickFiles() {
    if (_mayUpload) {
      _pick();
    } else {
      _msg('ຂັ້ນນີ້ອັບໂຫຼດບໍ່ໄດ້');
    }
  }

  Future<void> _pick() async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('ຖ່າຍຮູບເອກະສານ'),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('ເລືອກຮູບຈາກຄັງຮູບ'),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
          ListTile(
            leading: const Icon(Icons.attach_file),
            title: const Text('ເລືອກໄຟລ໌ (PDF, Word, Excel, ຮູບ)'),
            onTap: () => Navigator.pop(c, 'file'),
          ),
        ]),
      ),
    );
    if (how == null || !mounted) return;
    try {
      if (how == 'file') {
        final files = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: kPoDocExt,
        );
        if (files.isEmpty || !mounted) return;
        final add = <_WdFile>[];
        for (final f in files) {
          add.add(_WdFile(f.name, await f.readAsBytes()));
        }
        if (mounted) setState(() => _pending.addAll(add));
      } else {
        final x = await ImagePicker().pickImage(
            source: how == 'camera' ? ImageSource.camera : ImageSource.gallery,
            imageQuality: 85,
            maxWidth: 2400);
        if (x == null || !mounted) return;
        final bytes = await x.readAsBytes();
        var name = x.name;
        if (name.isEmpty) {
          name = 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
        }
        if (!RegExp(r'\.(jpg|jpeg|png|webp)$', caseSensitive: false)
            .hasMatch(name)) {
          name = '$name.jpg';
        }
        if (mounted) setState(() => _pending.add(_WdFile(name, bytes)));
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'ເປີດກ້ອງ/ໄຟລ໌ບໍ່ໄດ້: $e');
    }
  }

  Future<void> _upload() async {
    if (_pending.isEmpty) {
      setState(() => _error = 'ກະລຸນາເລືອກເອກະສານກ່ອນ');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final base = Api.baseUrl.replaceAll(RegExp(r'/+$'), '');
      final req =
          http.MultipartRequest('POST', Uri.parse('$base/withdrawals/$_id/docs'));
      if (Api.token != null) req.headers['Authorization'] = 'Bearer ${Api.token}';
      req.fields['stage'] = '$_stage';
      if (_stage >= 4 && _stage <= 6) {
        req.fields['hasProblem'] = _problem ? '1' : '0';
        req.fields['note'] = _noteC.text.trim();
      }
      for (final f in _pending) {
        req.files.add(http.MultipartFile.fromBytes('files', f.bytes,
            filename: f.name, contentType: MediaType.parse(_wdMime(f.name))));
      }
      debugPrint('[WD] upload docs withdrawal=$_id files=${_pending.length}');
      final res = await http.Response.fromStream(
          await req.send().timeout(const Duration(seconds: 120)));
      if (res.statusCode >= 300) {
        var m = res.body;
        try {
          final j = jsonDecode(res.body);
          if (j is Map && j['message'] != null) m = '${j['message']}';
        } catch (_) {}
        throw Exception(m);
      }
      if (!mounted) return;
      setState(() => _pending.clear());
      await _load();
      widget.onChanged?.call();
      _noteC.clear();
      if (mounted) setState(() => _problem = false);
      _msg('ອັບໂຫຼດແລ້ວ');
    } catch (e) {
      debugPrint('[WD] upload failed: $e');
      if (mounted) {
        setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Map<String, dynamic> d,
      [List<Map<String, dynamic>>? group]) async {
    final mime = '${d['mime'] ?? ''}';
    if (mime.startsWith('image/')) {
      final imgs = [
        for (final x in (group ?? [d]))
          if ('${x['mime'] ?? ''}'.startsWith('image/')) x
      ];
      var idx = imgs.indexWhere((x) => '${x['id']}' == '${d['id']}');
      if (idx < 0) idx = 0;
      await Navigator.push<void>(
          context,
          MaterialPageRoute(
              fullscreenDialog: true, builder: (_) => _PhotoViewer(imgs, idx)));
    } else {
      final url = productImageUrl('${d['url'] ?? ''}');
      final ok =
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) _msg('ເປີດໄຟລ໌ບໍ່ໄດ້');
    }
  }

  static const _grpName = <int, String>{
    2: 'ເອກະສານທີ່ເຊັນ',
    3: 'ອະນຸມັດ',
    4: 'ສົ່ງ ແລະ ຮັບເຄື່ອງ',
    5: 'ຕິດຕັ້ງ',
    6: 'ສົ່ງຄືນ',
    7: 'HQ ຮັບຄືນ',
  };
  static const _dotName = <int, String>{
    2: 'ເອກະສານ',
    3: 'ອະນຸມັດ',
    4: 'ສົ່ງ/ຮັບ',
    5: 'ຕິດຕັ້ງ',
    6: 'ສົ່ງຄືນ',
    7: 'ປິດເຄດ',
  };

  Widget _dot(int s) {
    final cs = Theme.of(context).colorScheme;
    final mut = Theme.of(context).hintColor.withValues(alpha: 0.4);
    final closed = _status == 'closed';
    final done = closed || s < _stage;
    final cur = !closed && s == _stage;
    final c = done ? Colors.green : (cur ? cs.primary : mut);
    final left = s == 2
        ? Colors.transparent
        : ((done || cur) ? Colors.green : mut);
    final right = s == 7 ? Colors.transparent : (done ? Colors.green : mut);
    return Column(children: [
      Row(children: [
        Expanded(child: Container(height: 2, color: left)),
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (done || cur) ? c : null,
            border: Border.all(color: c, width: 2),
          ),
          child: done
              ? const Icon(Icons.check, size: 15, color: Colors.white)
              : Text('$s',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: cur ? cs.onPrimary : mut)),
        ),
        Expanded(child: Container(height: 2, color: right)),
      ]),
      const SizedBox(height: 4),
      Text(_dotName[s] ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontSize: 10,
              fontWeight: cur ? FontWeight.w700 : FontWeight.w400,
              color: cur ? cs.primary : null)),
    ]);
  }

  Widget _stepper() => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (var s = 2; s <= 7; s++) Expanded(child: _dot(s))]);

  Widget _thumb(
      Map<String, dynamic> d, int n, List<Map<String, dynamic>> group) {
    final mut = Theme.of(context).hintColor;
    final name = '${d['name'] ?? ''}';
    final isNote = name.startsWith('SHIP-NOTE_');
    final isPhoto = name.startsWith('SHIP-PHOTO_');
    final shown = isNote
        ? name.substring(10)
        : (isPhoto ? name.substring(11) : name);
    final ext =
        shown.contains('.') ? shown.split('.').last.toUpperCase() : 'FILE';
    final isImg = '${d['mime'] ?? ''}'.startsWith('image/');
    const sz = 56.0;
    return SizedBox(
      width: sz,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _open(d, group),
        child: Column(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(children: [
              isImg
                  ? Image.network(productImageUrl('${d['url'] ?? ''}'),
                      width: sz,
                      height: sz,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                          width: sz,
                          height: sz,
                          color: mut.withValues(alpha: 0.12),
                          child: const Icon(Icons.broken_image_outlined)))
                  : Container(
                      width: sz,
                      height: sz,
                      color: mut.withValues(alpha: 0.12),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.description_outlined, size: 22),
                            Text(ext, style: const TextStyle(fontSize: 9)),
                          ])),
              Positioned(
                left: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: const BoxDecoration(
                      color: Colors.black54,
                      borderRadius:
                          BorderRadius.only(bottomRight: Radius.circular(6))),
                  child: Text('$n',
                      style: const TextStyle(fontSize: 10, color: Colors.white)),
                ),
              ),
              if (isNote || isPhoto)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: Colors.black54,
                    child: Text(isNote ? 'ໃບນຳສົ່ງ' : 'ເຄື່ອງສົ່ງ',
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(fontSize: 8, color: Colors.white)),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 2),
          Text(shown,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9)),
        ]),
      ),
    );
  }

  List<Widget> _files() {
    final mut = Theme.of(context).hintColor;
    final by = <int, List<Map<String, dynamic>>>{};
    for (final d in _docs) {
      final s = int.tryParse('${d['stage'] ?? ''}') ?? 2;
      by.putIfAbsent(s, () => <Map<String, dynamic>>[]).add(d);
    }
    final out = <Widget>[];
    for (var s = 7; s >= 2; s--) {
      final list = by[s];
      if (list == null || list.isEmpty) continue;
      list.sort((x, y) => '${x['at']}'.compareTo('${y['at']}'));
      final last = list.last;
      out.add(Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(children: [
          const Icon(Icons.folder_outlined, size: 18),
          const SizedBox(width: 6),
          Expanded(
              child: Text('ຂັ້ນ $s · ${_grpName[s]} (${list.length})',
                  style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      ));
      out.add(Padding(
        padding: const EdgeInsets.only(left: 24, top: 2),
        child: Text('${last['by'] ?? ''} · ${_wdWhen(last['at'])}',
            style: TextStyle(color: mut, fontSize: 11)),
      ));
      out.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 6, runSpacing: 8, children: [
          for (var k = 0; k < list.length; k++) _thumb(list[k], k + 1, list),
        ]),
      ));
    }
    return out;
  }

  Widget _action() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('ຕອນນີ້: ${wdStageLabel(_stage)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (_stage >= 4 && _stage <= 6) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              avatar: const Icon(Icons.warning_amber_rounded, size: 18),
              label: const Text('ມີບັນຫາ'),
              selected: _problem,
              onSelected: _busy
                  ? null
                  : (v) {
                      setState(() => _problem = v);
                      if (!v) _noteC.clear();
                    },
            ),
          ),
          if (_problem) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _noteC,
              maxLines: 2,
              decoration: const InputDecoration(
                  labelText: 'ໝາຍເຫດ (ບັນຫາທີ່ພົບ)',
                  border: OutlineInputBorder()),
            ),
          ],
          const SizedBox(height: 8),
        ],
        if (_pending.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (var i = 0; i < _pending.length; i++)
                InputChip(
                  avatar: const Icon(Icons.attach_file, size: 16),
                  label: Text(_pending[i].name),
                  onDeleted:
                      _busy ? null : () => setState(() => _pending.removeAt(i)),
                ),
            ]),
          ),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!,
                  style: const TextStyle(color: Colors.redAccent))),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.add),
              label: const Text('ເລືອກເອກະສານ'),
            ),
          ),
          if (_pending.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _upload,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.cloud_upload_outlined),
                label: const Text('ອັບໂຫຼດ'),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  Widget _hint() {
    final mut = Theme.of(context).hintColor;
    final shipped = '${widget.w['shippedAt'] ?? ''}'.isNotEmpty;
    final t = _status == 'closed'
        ? 'ປິດເຄດແລ້ວ ບໍ່ສາມາດອັບເພີ່ມ'
        : (_stage == 3
            ? 'ລໍຖ້າອະນຸມັດ (HQ / Admin)'
            : (_stage == 4 && !shipped
                ? 'ລໍຖ້າ HQ ສົ່ງອາໄຫຼ່'
                : (_stage == 7
                    ? 'ລໍຖ້າ HQ ຮັບຄືນ ແລະ ປິດເຄດ'
                    : 'ຂັ້ນ $_stage · ຂັ້ນນີ້ບໍ່ແມ່ນສິດຂອງທ່ານ')));
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: mut.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(Icons.info_outline, size: 18, color: mut),
        const SizedBox(width: 8),
        Expanded(child: Text(t, style: TextStyle(color: mut))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mut = Theme.of(context).hintColor;
    final color = wdStageStatusColor(widget.w);
    final note = '${widget.w['checkNote'] ?? ''}';
    final by = '${widget.w['checkedBy'] ?? ''}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(
                child: Text('ເອກະສານ',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            Chip(
              label: Text(wdStageStatusLabel(widget.w)),
              backgroundColor: color.withValues(alpha: 0.15),
              side: BorderSide(color: color),
              visualDensity: VisualDensity.compact,
            ),
          ]),
          if ((_docStatus == 'checked' || _docStatus == 'rejected') &&
              (by.isNotEmpty || note.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  [
                    if (by.isNotEmpty) 'ຜູ້ກວດ: $by',
                    if (note.isNotEmpty) 'ໝາຍເຫດ: $note'
                  ].join('  ·  '),
                  style: TextStyle(color: mut)),
            ),
          const SizedBox(height: 14),
          _stepper(),
          if (_mayUpload) _action() else _hint(),
          const SizedBox(height: 18),
          Text('ໄຟລ໌ທີ່ອັບແລ້ວ (${_docs.length})',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          if (_loading)
            const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()))
          else if (_docs.isEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('ຍັງບໍ່ມີເອກະສານ', style: TextStyle(color: mut)))
          else
            ..._files(),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Full-screen photo viewer (pinch to zoom, arrows to move between photos)
// ---------------------------------------------------------------------------
class _PhotoViewer extends StatefulWidget {
  final List<Map<String, dynamic>> imgs;
  final int start;
  const _PhotoViewer(this.imgs, this.start);
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final PageController _pc = PageController(initialPage: widget.start);
  final TransformationController _tc = TransformationController();
  late int _i = widget.start;
  bool _zoomed = false;

  @override
  void dispose() {
    _pc.dispose();
    _tc.dispose();
    super.dispose();
  }

  void _go(int to) {
    if (to < 0 || to >= widget.imgs.length) return;
    _pc.animateToPage(to,
        duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.imgs[_i];
    var name = '${d['name'] ?? ''}';
    if (name.startsWith('SHIP-NOTE_')) name = 'ໃບນຳສົ່ງ · ${name.substring(10)}';
    if (name.startsWith('SHIP-PHOTO_')) {
      name = 'ຮູບເຄື່ອງສົ່ງ · ${name.substring(11)}';
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_i + 1} / ${widget.imgs.length}'),
      ),
      body: Column(children: [
        Expanded(
          child: PageView.builder(
            controller: _pc,
            itemCount: widget.imgs.length,
            physics: _zoomed
                ? const NeverScrollableScrollPhysics()
                : const PageScrollPhysics(),
            onPageChanged: (i) {
              _tc.value = Matrix4.identity();
              setState(() {
                _i = i;
                _zoomed = false;
              });
            },
            itemBuilder: (_, i) => InteractiveViewer(
              key: ValueKey(i),
              transformationController: i == _i ? _tc : null,
              minScale: 1,
              maxScale: 5,
              onInteractionUpdate: (_) {
                final z = _tc.value.getMaxScaleOnAxis() > 1.02;
                if (z != _zoomed) setState(() => _zoomed = z);
              },
              child: Center(
                child: Image.network(
                  productImageUrl('${widget.imgs[i]['url'] ?? ''}'),
                  fit: BoxFit.contain,
                  loadingBuilder: (c, w, p) => p == null
                      ? w
                      : const Center(child: CircularProgressIndicator()),
                  errorBuilder: (_, __, ___) => const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 48),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
            child: Row(children: [
              IconButton(
                color: Colors.white,
                icon: const Icon(Icons.chevron_left, size: 32),
                onPressed: _i > 0 ? () => _go(_i - 1) : null,
              ),
              Expanded(
                child: Column(children: [
                  Text(name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                  Text('${d['by'] ?? ''} · ${_wdWhen(d['at'])}',
                      style: const TextStyle(
                          color: Colors.white60, fontSize: 11)),
                ]),
              ),
              IconButton(
                color: Colors.white,
                icon: const Icon(Icons.chevron_right, size: 32),
                onPressed: _i < widget.imgs.length - 1
                    ? () => _go(_i + 1)
                    : null,
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Head Office: list of withdrawals with documents
// ---------------------------------------------------------------------------
class WithdrawDocCheckPage extends StatefulWidget {
  const WithdrawDocCheckPage({super.key});
  @override
  State<WithdrawDocCheckPage> createState() => _WithdrawDocCheckPageState();
}

class _WithdrawDocCheckPageState extends State<WithdrawDocCheckPage> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  bool _all = false;

  Future<List<Map<String, dynamic>>> _load() async {
    final d = await Api.get('/withdrawals');
    final out = <Map<String, dynamic>>[];
    if (d is List) {
      for (final w in d) {
        if (w is Map) out.add(Map<String, dynamic>.from(w));
      }
    }
    return out;
  }

  void _reload() => setState(() {
        _f = _load();
      });

  @override
  Widget build(BuildContext context) {
    final mut = Theme.of(context).hintColor;
    return Scaffold(
      appBar: AppBar(title: const Text('ກວດເອກະສານເບີກ')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            ChoiceChip(
                label: const Text('ລໍຖ້າກວດ'),
                selected: !_all,
                onSelected: (_) => setState(() => _all = false)),
            const SizedBox(width: 8),
            ChoiceChip(
                label: const Text('ມີເອກະສານທັງໝົດ'),
                selected: _all,
                onSelected: (_) => setState(() => _all = true)),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _f,
              builder: (c, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text('${snap.error}'),
                        TextButton(
                            onPressed: _reload, child: const Text('ລອງໃໝ່')),
                      ]);
                }
                final rows = (snap.data ?? [])
                    .where((w) {
                      final st = '${w['docStatus'] ?? ''}';
                      return _all ? st.isNotEmpty : st == 'submitted';
                    })
                    .toList();
                if (rows.isEmpty) {
                  return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(32),
                      children: [
                        Center(
                            child: Text(
                                _all
                                    ? 'ຍັງບໍ່ມີລາຍການທີ່ມີເອກະສານ'
                                    : 'ບໍ່ມີລາຍການລໍຖ້າກວດ',
                                style: TextStyle(color: mut))),
                      ]);
                }
                return ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final w = rows[i];
                    final st = '${w['docStatus'] ?? ''}';
                    return ListTile(
                      leading: Icon(Icons.fact_check_outlined,
                          color: wdDocStatusColor(st)),
                      title: Text(
                          '${w['withdrawNo'] ?? w['id']} · ${w['branchName'] ?? ''}'),
                      subtitle: Text(
                          '${w['barcode'] ?? ''} ${w['atmId'] ?? ''} · ${wdDocStatusLabel(st)}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final r = await Navigator.push<dynamic>(
                            context,
                            MaterialPageRoute(
                                builder: (_) => WithdrawDocCheckDetail(w)));
                        if (r == true && mounted) _reload();
                      },
                    );
                  },
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

class WithdrawDocCheckDetail extends StatefulWidget {
  final Map<String, dynamic> w;
  const WithdrawDocCheckDetail(this.w, {super.key});
  @override
  State<WithdrawDocCheckDetail> createState() => _WithdrawDocCheckDetailState();
}

class _WithdrawDocCheckDetailState extends State<WithdrawDocCheckDetail> {
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _check(String result) async {
    final note = _note.text.trim();
    if (result == 'rejected' && note.isEmpty) {
      setState(() => _error = 'ກະລຸນາໃສ່ໝາຍເຫດເຫດຜົນທີ່ບໍ່ຜ່ານ');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      debugPrint('[WD] check withdrawal=${widget.w['id']} result=$result');
      await Api.post('/withdrawals/${widget.w['id']}/check', {
        'result': result,
        if (note.isNotEmpty) 'note': note,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result == 'checked' ? 'ບັນທຶກ: ຜ່ານ' : 'ບັນທຶກ: ບໍ່ຜ່ານ')));
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('[WD] check failed: $e');
      if (mounted) setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 110,
              child: Text(k, style: const TextStyle(fontWeight: FontWeight.w600))),
          Expanded(child: Text(v.isEmpty ? '-' : v)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    final st = '${w['docStatus'] ?? ''}';
    final mut = Theme.of(context).hintColor;
    return Scaffold(
      appBar: AppBar(title: Text('ກວດເອກະສານ · ${w['withdrawNo'] ?? w['id']}')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              _kv('ເລກທີ່', '${w['withdrawNo'] ?? ''}'),
              _kv('ສາຂາ', '${w['branchName'] ?? ''}'),
              _kv('Terminal', '${w['barcode'] ?? ''}'),
              _kv('ຕູ້ ATM', '${w['atmId'] ?? ''}'),
              _kv('ຜູ້ບັນທຶກ', '${w['createdBy'] ?? ''}'),
              _kv('ວັນທີ', _wdWhen(w['createdAt'])),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              WithdrawBillPage(Map<String, dynamic>.from(w)))),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('ເບິ່ງໃບເບີກ'),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        WithdrawDocsSection(w, canUpload: false),
        const SizedBox(height: 8),
        if (st == 'submitted' && Api.can('WD_S3')) ...[
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'ໝາຍເຫດ (ຕ້ອງໃສ່ຖ້າບໍ່ຜ່ານ)',
                border: OutlineInputBorder()),
          ),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _check('rejected'),
                icon: const Icon(Icons.close, color: Colors.red),
                label: const Text('ບໍ່ຜ່ານ'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _check('checked'),
                icon: const Icon(Icons.check),
                label: const Text('ຜ່ານ'),
              ),
            ),
          ]),
        ] else if (st == 'submitted')
          Text('ສະເພາະ Head Office ກວດໄດ້', style: TextStyle(color: mut)),
      ]),
    );
  }
}


// ---------------------------------------------------------------------------
// Documents page of one withdrawal (opened from the bill page bottom bar)
// ---------------------------------------------------------------------------
class WithdrawDocsPage extends StatefulWidget {
  final Map<String, dynamic> w;
  const WithdrawDocsPage(this.w, {super.key});
  @override
  State<WithdrawDocsPage> createState() => _WithdrawDocsPageState();
}

class _WithdrawDocsPageState extends State<WithdrawDocsPage> {
  late Map<String, dynamic> _w = Map<String, dynamic>.from(widget.w);
  final GlobalKey<WithdrawDocsSectionState> _key =
      GlobalKey<WithdrawDocsSectionState>();
  bool _closing = false;

  Future<void> _closeCase() async {
    final items = (_w['items'] is List ? _w['items'] as List : const [])
        .whereType<Map>()
        .toList();
    var problems = <Map>[];
    try {
      final n = await Api.get('/withdrawals/${_w['id']}/notes');
      if (n is List) {
        problems = [
          for (final x in n)
            if (x is Map && x['problem'] == true) x
        ];
      }
    } catch (e) {
      debugPrint('[WD] notes load failed: $e');
    }
    if (mounted == false) return;
    final used = {
      for (final i in items)
        '${i['id']}': TextEditingController(text: '${i['qtyUsed'] ?? 0}')
    };
    final back = {
      for (final i in items)
        '${i['id']}': TextEditingController(text: '${i['qtyReturned'] ?? 0}')
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('ປິດເຄດ ${_w['withdrawNo'] ?? _w['id']}'),
        content: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (problems.isNotEmpty) ...[
                  const Text('ສາຂາລາຍງານບັນຫາ:',
                      style: TextStyle(
                          color: Colors.orange, fontWeight: FontWeight.w700)),
                  for (final p in problems)
                    Text('ຂັ້ນ ${p['stage']}: ${p['note'] ?? ''}'),
                  const SizedBox(height: 12),
                ],
                for (final i in items) ...[
                  Text('${i['productName']} (ເບີກ ${i['qty']})'),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            controller: used['${i['id']}'],
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'ໃຊ້ແລ້ວ'))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: TextField(
                            controller: back['${i['id']}'],
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'ຄືນ'))),
                  ]),
                  const SizedBox(height: 12),
                ],
              ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('ປິດເຄດ')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _closing = true);
    try {
      await Api.post('/withdrawals/${_w['id']}/return', {
        'items': [
          for (final i in items)
            {
              'id': i['id'],
              'qtyUsed': int.tryParse(used['${i['id']}']?.text ?? '') ?? 0,
              'qtyReturned': int.tryParse(back['${i['id']}']?.text ?? '') ?? 0,
            }
        ],
      });
      await _reloadW();
      await _key.currentState?.reload();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ປິດເຄດແລ້ວ')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _closing = false);
    }
  }

  bool get _canShip =>
      Api.can('WD_S3') &&
      '${_w['status']}' == 'open' &&
      (int.tryParse('${_w['stage'] ?? ''}') ?? 0) == 4 &&
      '${_w['shippedAt'] ?? ''}'.isEmpty;

  Future<void> _goShip() async {
    await Navigator.push<dynamic>(
        context,
        MaterialPageRoute(
            builder: (_) => WithdrawShipPage(Map<String, dynamic>.from(_w),
                onPrint: (sp, rp) async {
              final d = Map<String, dynamic>.from(_w);
              d['senderPhone'] = sp;
              d['receiverPhone'] = rp;
              final bytes = await buildWithdrawalSticker(d, back: false);
              await Printing.layoutPdf(
                  onLayout: (_) async => bytes,
                  name: '${_w['withdrawNo'] ?? _w['id']}-sticker',
                  format: const PdfPageFormat(
                      100 * PdfPageFormat.mm, 150 * PdfPageFormat.mm));
            })));
    await _reloadW();
    await _key.currentState?.reload();
  }

  bool get _canUp {
    final sg = int.tryParse('${_w['stage'] ?? ''}') ?? 0;
    return '${_w['status']}' != 'closed' &&
        sg >= 2 &&
        sg <= 7 &&
        Api.can('WD_S$sg') &&
        (sg != 4 || '${_w['shippedAt'] ?? ''}'.isNotEmpty);
  }

  Future<void> _reloadW() async {
    try {
      final list = await Api.get('/withdrawals');
      if (list is List) {
        for (final x in list) {
          if (x is Map && '${x['id']}' == '${_w['id']}') {
            if (mounted) setState(() => _w = Map<String, dynamic>.from(x));
            break;
          }
        }
      }
    } catch (e) {
      debugPrint('[WD] docs page reload failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('ເອກະສານ - ${_w['withdrawNo'] ?? _w['id']}')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: WithdrawDocsSection(_w, key: _key, onChanged: _reloadW),
      ),
      bottomNavigationBar: PlanNav(
        items: [
          PlanNavItem(Icons.upload_file, 'ເພີ່ມໄຟລ໌',
              _canUp ? () => _key.currentState?.pickFiles() : null),
          if (_canShip)
            PlanNavItem(Icons.local_shipping_outlined, 'ສົ່ງອາໄຫຼ່', _goShip),
          PlanNavItem(Icons.refresh, 'ໂຫຼດໃໝ່', () async {
            await _reloadW();
            await _key.currentState?.reload();
          }),
          if (Api.can('WD_S7') &&
              '${_w['status']}' == 'open' &&
              (int.tryParse('${_w['stage'] ?? ''}') ?? 0) == 7)
            PlanNavItem(Icons.task_alt, 'ປິດເຄດ',
                _closing ? null : _closeCase, loading: _closing),
        ],
      ),
    );
  }
}
