import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:file_picker/file_picker.dart';
import 'api.dart';
import 'product_images.dart' show productImageUrl, productPhotoUrl;
import 'terminal_actions.dart' show ScanBarcodePage, PickProductPage;

/// Bill / documents sent with a terminal to Head Office.
/// true = sent
Future<bool> openSendHq(BuildContext context, String barcode) => _openUpload(
    context,
    'ສົ່ງ HQ - $barcode',
    'ຢືນຢັນສົ່ງ HQ',
    '/repair/hq-fix/send',
    {'barcode': barcode});

Future<bool> openReceiveHq(BuildContext context, Map ticket) => _openUpload(
    context,
    'ຮັບ - ${ticket['barcode']}',
    'ຢືນຢັນຮັບ',
    '/repair/hq-fix/${ticket['id']}/receive',
    {});

/// Head Office: parts are taken from the Head Office stock (branch fixed)
Future<bool> openDoneHq(BuildContext context, Map ticket) => _openUpload(
    context,
    'ແປງສຳເລັດ - ${ticket['barcode']}',
    'ຢືນຢັນແປງສຳເລັດ → Ready',
    '/repair/hq-fix/${ticket['id']}/done',
    {},
    partsFor: ticket['atmId'] == null ? null : ticket);

Future<bool> openUploadPage(BuildContext context, String title, String action,
        String path, Map<String, String> fields) =>
    _openUpload(context, title, action, path, fields);

Future<bool> _openUpload(BuildContext context, String title, String action,
        String path, Map<String, String> fields,
        {Map? partsFor, int? partsBranchId, bool branchPicker = false}) async =>
    await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _UploadPage(title, action, path, fields,
                partsFor: partsFor,
                partsBranchId: partsBranchId,
                branchPicker: branchPicker))) ==
    true;

const _types = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
};

const _stages = {
  'SEND': 'ສົ່ງ',
  'RECEIVE': 'ຮັບ',
  'DONE': 'ແປງ',
  'SCRAP': 'ແປງບໍ່ໄດ້',
  'SELF': 'ແປງເອງ'
};

String fixStatusLabel(dynamic s) =>
    const {'CANCELLED': 'ຍົກເລີກ', 'SCRAPPED': 'No Use'}['$s'] ?? '$s';

String _url(String path) =>
    '${Api.baseUrl.replaceAll(RegExp(r'/+$'), '')}$path';

class _Doc {
  final String name;
  final Uint8List bytes;
  _Doc(this.name, this.bytes);
}

class _UploadPage extends StatefulWidget {
  final String title, action, path;
  final Map<String, String> fields;
  final Map? partsFor; // when set, the page also lists spare parts to pick
  final int? partsBranchId; // stock branch (Head Office when null)
  final bool branchPicker; // true: choose the stock branch, false: Head Office
  const _UploadPage(this.title, this.action, this.path, this.fields,
      {this.partsFor, this.partsBranchId, this.branchPicker = false});
  @override
  State<_UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<_UploadPage> {
  final _files = <_Doc>[];
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;
  // spare parts (same look as the withdrawal page)
  final _qty = <String, int>{};
  final _names = <String, String>{};
  final _img = <String, String>{};
  List _branches = [];
  dynamic _branchId;
  Map<String, dynamic> _term = {}, _atm = {};

  bool get _withParts => widget.partsFor != null;

  @override
  void initState() {
    super.initState();
    if (_withParts) _initParts();
  }

  Future<void> _initParts() async {
    try {
      final bc = '${widget.partsFor?['barcode']}';
      final t = await Api.get('/terminals/${Uri.encodeComponent(bc)}');
      if (t is Map) _term = Map<String, dynamic>.from(t);
      final atmId = '${widget.partsFor?['atmId'] ?? ''}';
      if (atmId.isNotEmpty && atmId != 'null') {
        final a = await Api.get('/atms/${Uri.encodeComponent(atmId)}');
        if (a is Map) _atm = Map<String, dynamic>.from(a);
      }
      final list = await Api.get('/withdrawals/branches') as List;
      dynamic pick;
      if (widget.branchPicker) {
        for (final b in list) {
          if ('${b['id']}' == '${widget.partsBranchId}') pick = b['id'];
        }
        if (pick == null && list.length == 1) pick = list.first['id'];
      } else {
        for (final b in list) {
          if ('${b['isHq']}' == '1') pick = b['id'];
        }
      }
      if (mounted) {
        setState(() {
          _branches = list;
          _branchId = pick;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  void _msg(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  /// The picker defaults to the model of the ATM. A terminal is often another
  /// model than the ATM it came from, so use the terminal's own model when known.
  Map<String, dynamic> _pickerAtm() {
    final tm = '${widget.partsFor?['model'] ?? ''}';
    return tm.isEmpty ? _atm : {'atmVersion': tm};
  }

  Future<void> _pickPart() async {
    if (_branchId == null) {
      _msg('ກະລຸນາເລືອກສາຂາກ່ອນ');
      return;
    }
    final row = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) => PickProductPage(
                branchId: _branchId,
                terminalType: '${_term['typeName'] ?? ''}',
                terminalTypeId: '${_term['typeId'] ?? ''}',
                terminal: _term,
                atm: _pickerAtm())));
    if (row == null || mounted == false) return;
    final id = '${row['id'] ?? row['productId'] ?? ''}';
    if (id.isEmpty) return;
    setState(() {
      _names[id] = '${row['name'] ?? id}';
      final u0 = '${row['imageUrl'] ?? ''}';
      if (u0.isNotEmpty && u0 != 'null') _img[id] = u0;
      _qty[id] = (_qty[id] ?? 0) + 1;
    });
    _loadImg(id);
  }

  Future<void> _scanPart() async {
    if (_branchId == null) {
      _msg('ກະລຸນາເລືອກສາຂາກ່ອນ');
      return;
    }
    final nav = Navigator.of(context);
    while (mounted) {
      final raw = await nav.push<String>(
          MaterialPageRoute(builder: (_) => const ScanBarcodePage()));
      if (raw == null || raw.trim().isEmpty || mounted == false) return;
      try {
        final r = await Api.get(
            '/products/by-barcode/${Uri.encodeComponent(raw.trim())}');
        final id =
            r is Map && r['productId'] != null ? '${r['productId']}' : '';
        if (id.isEmpty) {
          _msg('ບໍ່ພົບສິນຄ້າ: $raw');
          continue;
        }
        final p = await Api.get('/products/$id');
        setState(() {
          _names[id] = p is Map ? '${p['name'] ?? id}' : id;
          final u1 = p is Map ? '${p['imageUrl'] ?? ''}' : '';
          if (u1.isNotEmpty && u1 != 'null') _img[id] = u1;
          _qty[id] = (_qty[id] ?? 0) + 1;
        });
        _loadImg(id);
      } catch (e) {
        if (mounted) setState(() => _error = '$e');
        return;
      }
    }
  }

  Future<void> _loadImg(String id) async {
    if (_img.containsKey(id)) return;
    _img[id] = '';
    try {
      final d = await Api.get('/products/${Uri.encodeComponent(id)}/images');
      if (d is List && d.isNotEmpty && d.first is Map) {
        final m0 = Map<String, dynamic>.from(d.first as Map);
        final u = productPhotoUrl(m0);
        if (mounted && u.isNotEmpty) setState(() => _img[id] = u);
      }
    } catch (e) {
      debugPrint('image load failed for $id: $e');
    }
  }

  Widget _thumb(String id) {
    final url = productImageUrl(_img[id] ?? '');
    final box = Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8)),
      child: const Icon(Icons.memory, size: 24),
    );
    if (url.isEmpty) return box;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(url,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => box),
    );
  }

  Widget _partsSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<dynamic>(
              initialValue:
                  _branches.any((b) => b['id'] == _branchId) ? _branchId : null,
              isExpanded: true,
              decoration: InputDecoration(
                  labelText: widget.branchPicker
                      ? 'ເບີກຈາກສາຂາ'
                      : 'ເບີກຈາກ Head Office'),
              items: [
                for (final b in _branches)
                  DropdownMenuItem(
                      value: b['id'], child: Text('${b['name']}')),
              ],
              onChanged: (_busy || widget.branchPicker == false)
                  ? null
                  : (v) => setState(() {
                        _branchId = v;
                        _qty.clear();
                        _names.clear();
                      }),
            ),
            const SizedBox(height: 12),
            if (_qty.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(
                      child: Text('ຍັງບໍ່ໄດ້ເລືອກອາໄຫຼ່ (ແປງໂດຍບໍ່ໃຊ້ອາໄຫຼ່ໄດ້)'))),
            for (final id in _qty.keys)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _thumb(id),
                title: Text(_names[id] ?? id),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                if ((_qty[id] ?? 1) > 1) {
                                  _qty[id] = (_qty[id] ?? 1) - 1;
                                } else {
                                  _qty.remove(id);
                                }
                              })),
                  Text('${_qty[id]}'),
                  IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: _busy
                          ? null
                          : () => setState(() => _qty[id] = (_qty[id] ?? 0) + 1)),
                ]),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('ສະແກນ'),
              onPressed: (_busy || _branchId == null) ? null : _scanPart,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.list_alt),
              label: const Text('ເລືອກອາໄຫຼ່ຈາກລາຍການ'),
              onPressed: (_busy || _branchId == null) ? null : _pickPart,
            ),
            const Divider(height: 32),
          ]);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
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
    if (how == null || mounted == false) return;
    try {
      final add = <_Doc>[];
      if (how == 'file') {
        final files = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: _types.keys.toList(),
        );
        for (final f in files) {
          add.add(_Doc(f.name, await f.readAsBytes()));
        }
      } else {
        final x = await ImagePicker().pickImage(
            source: how == 'camera' ? ImageSource.camera : ImageSource.gallery,
            imageQuality: 85,
            maxWidth: 2400);
        if (x == null) return;
        var name = x.name;
        if (_types.containsKey(name.split('.').last.toLowerCase()) == false) {
          name = 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
        }
        add.add(_Doc(name, await x.readAsBytes()));
      }
      if (mounted) setState(() => _files.addAll(add));
    } catch (e) {
      if (mounted) setState(() => _error = 'ເປີດກ້ອງ/ໄຟລ໌ບໍ່ໄດ້: $e');
    }
  }

  Future<void> _send() async {
    if (_withParts && _branchId == null) {
      setState(() => _error = 'ກະລຸນາເລືອກສາຂາກ່ອນ');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final req = http.MultipartRequest('POST', Uri.parse(_url(widget.path)));
      if (Api.token != null) {
        req.headers['Authorization'] = 'Bearer ${Api.token}';
      }
      req.fields.addAll(widget.fields);
      if (_withParts) {
        req.fields['branchId'] = '$_branchId';
        req.fields['parts'] = jsonEncode([
          for (final e in _qty.entries)
            {'productId': int.parse(e.key), 'qty': e.value}
        ]);
      }
      req.fields['note'] = _note.text.trim();
      for (final f in _files) {
        final type = _types[f.name.split('.').last.toLowerCase()];
        req.files.add(http.MultipartFile.fromBytes('files', f.bytes,
            filename: f.name,
            contentType:
                MediaType.parse(type ?? 'application/octet-stream')));
      }
      final res = await http.Response.fromStream(
          await req.send().timeout(const Duration(seconds: 90)));
      debugPrint('[TFIX] ${widget.path} ${res.statusCode} ${res.body}');
      if (res.statusCode >= 400) {
        throw Exception('${res.statusCode} ${utf8.decode(res.bodyBytes)}');
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (widget.partsFor != null) _partsSection(),
        OutlinedButton.icon(
            onPressed: _busy ? null : _pick,
            icon: const Icon(Icons.add),
            label: const Text('ເລືອກເອກະສານ / ໃບບິນ')),
        for (final f in _files)
          ListTile(
            leading: const Icon(Icons.insert_drive_file_outlined),
            title: Text(f.name),
            trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _busy ? null : () => setState(() => _files.remove(f))),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(
              labelText: 'ໝາຍເຫດ', border: OutlineInputBorder()),
        ),
        if (_error != null)
          Text(_error ?? '', style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 12),
        FilledButton.icon(
            onPressed: _busy || _files.isEmpty ? null : _send,
            icon: const Icon(Icons.local_shipping_outlined),
            label: Text(_busy ? 'ກຳລັງບັນທຶກ...' : widget.action)),
      ]),
    );
  }
}

/// cancel / cannot fix / set source ATM of an open ticket
class FixMoreButton extends StatelessWidget {
  final Map ticket;
  final bool isHq;
  final VoidCallback onDone;
  const FixMoreButton(this.ticket, this.isHq, this.onDone, {super.key});

  Future<void> _post(
      BuildContext context, String what, Map<String, dynamic> body) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Api.post('/repair/hq-fix/${ticket['id']}/$what', body);
      onDone();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _cancel(BuildContext context) async {
    var reason = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('ຍົກເລີກການສົ່ງ ${ticket['barcode']}'),
        content: TextField(
          autofocus: true,
          maxLength: 500,
          onChanged: (v) => reason = v.trim(),
          decoration: const InputDecoration(labelText: 'ເຫດຜົນ'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ປິດ')),
          FilledButton(
              onPressed: () {
                if (reason.isNotEmpty) Navigator.pop(c, true);
              },
              child: const Text('ຢືນຢັນຍົກເລີກ')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await _post(context, 'cancel', {'reason': reason});
    }
  }

  Future<void> _scrap(BuildContext context) async {
    final ok = await _openUpload(
        context,
        'ແປງບໍ່ໄດ້ - ${ticket['barcode']} (ຂຽນເຫດຜົນໃນໝາຍເຫດ)',
        'ຢືນຢັນ → No Use',
        '/repair/hq-fix/${ticket['id']}/scrap',
        {});
    if (ok) onDone();
  }

  /// the branch fixes the MA terminal itself with its own stock: one page
  Future<void> _self(BuildContext context) async {
    final ok = await _openUpload(
        context,
        'ແປງເອງ - ${ticket['barcode']}',
        'ຢືນຢັນແປງສຳເລັດ → Ready',
        '/repair/hq-fix/self-fix',
        {'barcode': '${ticket['barcode']}'},
        partsFor: ticket['atmId'] == null ? null : ticket,
        partsBranchId: int.tryParse('${ticket['stockBranchId']}'),
        branchPicker: true);
    if (ok) onDone();
  }

  Future<void> _setAtm(BuildContext context) async {
    final atmId = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => const _PickAtmPage()));
    if (atmId != null && context.mounted) {
      await _post(context, 'atm', {'atmId': atmId});
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = '${ticket['status']}';
    final items = <String, String>{
      if (isHq && (st == 'SENT' || st == 'RECEIVED')) 'atm': 'ເລືອກຕູ້ຕົ້ນທາງ',
      if (st == 'SENT') 'cancel': 'ຍົກເລີກການສົ່ງ',
      if (isHq && st == 'RECEIVED') 'scrap': 'ແປງບໍ່ໄດ້ → No Use',
    };
    if (items.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_horiz),
      onSelected: (v) => v == 'atm'
          ? _setAtm(context)
          : v == 'self'
              ? _self(context)
              : v == 'cancel'
                  ? _cancel(context)
                  : _scrap(context),
      itemBuilder: (_) => [
        for (final e in items.entries)
          PopupMenuItem(value: e.key, child: Text(e.value)),
      ],
    );
  }
}

class _PickAtmPage extends StatefulWidget {
  const _PickAtmPage();
  @override
  State<_PickAtmPage> createState() => _PickAtmPageState();
}

class _PickAtmPageState extends State<_PickAtmPage> {
  late final Future<dynamic> _f = Api.get('/atms?limit=1000');
  String _q = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ເລືອກຕູ້ຕົ້ນທາງ')),
      body: FutureBuilder<dynamic>(
        future: _f,
        builder: (context, s) {
          if (s.hasError) return Center(child: Text('${s.error}'));
          if (s.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = (s.data as List? ?? [])
              .where((a) => '${a['atmId']} ${a['atmLocation']}'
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
                    hintText: 'ຄົ້ນຫາ ເລກຕູ້ / ສະຖານທີ່',
                    border: OutlineInputBorder()),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: rows.length,
                itemBuilder: (_, i) => ListTile(
                  title: Text('${rows[i]['atmId']}'),
                  subtitle: Text('${rows[i]['atmLocation'] ?? ''}'),
                  onTap: () => Navigator.pop(context, '${rows[i]['atmId']}'),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// list of attached files; pictures open in a viewer
class FixDocsButton extends StatelessWidget {
  final List docs;
  final String api;
  const FixDocsButton(this.docs, {super.key, this.api = '/repair/hq-fix'});

  void _open(BuildContext context, Map d) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        child: InteractiveViewer(
          child: Image.network(
            _url('$api/doc/${d['id']}'),
            headers: {'Authorization': 'Bearer ${Api.token}'},
            errorBuilder: (_, e, __) => Padding(
                padding: const EdgeInsets.all(24), child: Text('$e')),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (docs.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<Map>(
      onSelected: (d) => _open(context, d),
      itemBuilder: (_) => [
        for (final d in docs.cast<Map>())
          PopupMenuItem(
              value: d,
              enabled: '${d['mime']}'.startsWith('image/'),
              child: Text(
                  '${_stages[d['stage']] ?? ''} · ${d['name']}')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.attach_file, size: 18),
          Text('${docs.length}'),
        ]),
      ),
    );
  }
}
