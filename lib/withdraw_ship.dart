import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'api.dart';
import 'purchase_orders.dart' show kPoDocExt;

/// HQ ship page of one withdrawal (replaces the old "ສົ່ງອາໄຫຼ່ໃຫ້ສາຂາ" dialog).
/// Steps: 1) print sticker  2) stick it on the box
///        3) upload transport-company delivery note + photos of the goods
///        4) confirm -> POST /withdrawals/:id/ship, then POST /withdrawals/:id/docs (stage 4)
/// Files are named SHIP-NOTE_* / SHIP-PHOTO_* so they can be told apart from the
/// branch's receive photos that are also stored at stage 4.
/// Pops `true` when shipped.

class _ShipFile {
  final String name;
  final Uint8List bytes;
  const _ShipFile(this.name, this.bytes);
}

String _shipMime(String name) {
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

bool _isImg(String n) =>
    RegExp(r'\.(jpg|jpeg|png|webp)$', caseSensitive: false).hasMatch(n);

class WithdrawShipPage extends StatefulWidget {
  final Map<String, dynamic> w;

  /// Prints the sticker with the given phones (provided by the bill page).
  final Future<void> Function(String senderPhone, String receiverPhone) onPrint;
  const WithdrawShipPage(this.w, {super.key, required this.onPrint});
  @override
  State<WithdrawShipPage> createState() => _WithdrawShipPageState();
}

class _WithdrawShipPageState extends State<WithdrawShipPage> {
  late final TextEditingController _pa =
      TextEditingController(text: '${widget.w['senderPhone'] ?? ''}');
  late final TextEditingController _pb =
      TextEditingController(text: '${widget.w['receiverPhone'] ?? ''}');
  final List<_ShipFile> _notes = [];
  final List<_ShipFile> _photos = [];
  bool _printed = false;
  bool _stuck = false;
  bool _shipped = false;
  bool _busy = false;
  String? _error;

  String get _id => '${widget.w['id']}';
  String get _no => '${widget.w['withdrawNo'] ?? widget.w['id']}';
  bool get _ready =>
      _printed && _stuck && _notes.isNotEmpty && _photos.isNotEmpty && !_busy;

  @override
  void dispose() {
    _pa.dispose();
    _pb.dispose();
    super.dispose();
  }

  void _msg(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _print() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onPrint(_pa.text.trim(), _pb.text.trim());
      if (mounted) setState(() => _printed = true);
    } catch (e) {
      debugPrint('[WD] ship print failed: $e');
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _fixName(String name) {
    var n = name;
    if (n.isEmpty) n = 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
    if (!_isImg(n) && !n.contains('.')) n = '$n.jpg';
    return n;
  }

  Future<void> _addNote() async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('ຖ່າຍຮູບໃບນຳສົ່ງ'),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('ເລືອກຮູບຈາກຄັງຮູບ'),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
          ListTile(
            leading: const Icon(Icons.attach_file),
            title: const Text('ເລືອກໄຟລ໌ (PDF, ຮູບ)'),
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
        final add = <_ShipFile>[];
        for (final f in files) {
          add.add(_ShipFile(f.name, await f.readAsBytes()));
        }
        if (mounted) setState(() => _notes.addAll(add));
      } else {
        final x = await ImagePicker().pickImage(
            source: how == 'camera' ? ImageSource.camera : ImageSource.gallery,
            imageQuality: 85,
            maxWidth: 2400);
        if (x == null || !mounted) return;
        final bytes = await x.readAsBytes();
        if (mounted) setState(() => _notes.add(_ShipFile(_fixName(x.name), bytes)));
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'ເປີດກ້ອງ/ໄຟລ໌ບໍ່ໄດ້: $e');
    }
  }

  Future<void> _addPhoto() async {
    final how = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('ຖ່າຍຮູບເຄື່ອງທີ່ສົ່ງ'),
            onTap: () => Navigator.pop(c, 'camera'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('ເລືອກຮູບຈາກຄັງຮູບ (ຫຼາຍຮູບ)'),
            onTap: () => Navigator.pop(c, 'gallery'),
          ),
        ]),
      ),
    );
    if (how == null || !mounted) return;
    try {
      final picker = ImagePicker();
      final xs = <dynamic>[];
      if (how == 'camera') {
        final x = await picker.pickImage(
            source: ImageSource.camera, imageQuality: 85, maxWidth: 2400);
        if (x != null) xs.add(x);
      } else {
        xs.addAll(await picker.pickMultiImage(imageQuality: 85, maxWidth: 2400));
      }
      if (xs.isEmpty || !mounted) return;
      final add = <_ShipFile>[];
      for (final x in xs) {
        add.add(_ShipFile(_fixName('${x.name}'), await x.readAsBytes()));
      }
      if (mounted) setState(() => _photos.addAll(add));
    } catch (e) {
      if (mounted) setState(() => _error = 'ເປີດກ້ອງ/ຄັງຮູບບໍ່ໄດ້: $e');
    }
  }

  Future<void> _uploadDocs() async {
    final base = Api.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final req =
        http.MultipartRequest('POST', Uri.parse('$base/withdrawals/$_id/docs'));
    if (Api.token != null) req.headers['Authorization'] = 'Bearer ${Api.token}';
    req.fields['stage'] = '4';
    req.fields['hasProblem'] = '0';
    for (final f in _notes) {
      req.files.add(http.MultipartFile.fromBytes('files', f.bytes,
          filename: 'SHIP-NOTE_${f.name}',
          contentType: MediaType.parse(_shipMime(f.name))));
    }
    for (final f in _photos) {
      req.files.add(http.MultipartFile.fromBytes('files', f.bytes,
          filename: 'SHIP-PHOTO_${f.name}',
          contentType: MediaType.parse(_shipMime(f.name))));
    }
    debugPrint(
        '[WD] ship upload withdrawal=$_id notes=${_notes.length} photos=${_photos.length}');
    final res = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 180)));
    if (res.statusCode >= 300) {
      var m = res.body;
      try {
        final j = jsonDecode(res.body);
        if (j is Map && j['message'] != null) m = '${j['message']}';
      } catch (_) {}
      throw Exception(m);
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!_shipped) {
        await Api.post('/withdrawals/$_id/ship', {
          'senderPhone': _pa.text.trim(),
          'receiverPhone': _pb.text.trim(),
        });
        _shipped = true;
      }
      await _uploadDocs();
      _msg('ສົ່ງອາໄຫຼ່ແລ້ວ');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('[WD] ship confirm failed: $e');
      if (mounted) {
        setState(() {
          _error = (_shipped
                  ? 'ສົ່ງອາໄຫຼ່ແລ້ວ ແຕ່ອັບໂຫຼດເອກະສານບໍ່ສຳເລັດ (ກົດລອງໃໝ່): '
                  : '') +
              '$e'.replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _stepCard(int n, String title, bool done, List<Widget> children) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: done ? Colors.green : cs.primary,
              child: done
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : Text('$n',
                      style: TextStyle(fontSize: 13, color: cs.onPrimary)),
            ),
            const SizedBox(width: 8),
            Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 8),
          ...children,
        ]),
      ),
    );
  }

  Widget _thumbs(List<_ShipFile> list) {
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < list.length; i++)
          Stack(clipBehavior: Clip.none, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _isImg(list[i].name)
                  ? Image.memory(list[i].bytes,
                      width: 76, height: 76, fit: BoxFit.cover)
                  : Container(
                      width: 76,
                      height: 76,
                      color: Colors.black12,
                      padding: const EdgeInsets.all(4),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.description_outlined, size: 26),
                            Text(list[i].name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 10)),
                          ])),
            ),
            if (!_shipped)
              Positioned(
                right: -6,
                top: -6,
                child: InkWell(
                  onTap: _busy ? null : () => setState(() => list.removeAt(i)),
                  child: const CircleAvatar(
                      radius: 10,
                      backgroundColor: Colors.red,
                      child: Icon(Icons.close, size: 13, color: Colors.white)),
                ),
              ),
          ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mut = Theme.of(context).hintColor;
    final locked = _shipped || _busy;
    return Scaffold(
      appBar: AppBar(title: Text('ສົ່ງອາໄຫຼ່ · $_no')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
              '${widget.w['fromBranchName'] ?? 'Head Office'} → ${widget.w['branchName'] ?? ''}',
              style: TextStyle(color: mut)),
        ),
        _stepCard(1, 'ພິມສະຕິກເກີ', _printed, [
          TextField(
              controller: _pa,
              enabled: !locked,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'ເບີໂທຜູ້ສົ່ງ')),
          const SizedBox(height: 8),
          TextField(
              controller: _pb,
              enabled: !locked,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'ເບີໂທຜູ້ຮັບ')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: locked ? null : _print,
            icon: const Icon(Icons.print_outlined),
            label: Text(_printed ? 'ພິມອີກຄັ້ງ' : 'ພິມສະຕິກເກີ'),
          ),
        ]),
        _stepCard(2, 'ຕິດສະຕິກເກີໃສ່ກ່ອງ', _stuck, [
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _stuck,
            onChanged: (!_printed || locked)
                ? null
                : (v) => setState(() => _stuck = v ?? false),
            title: const Text('ຕິດສະຕິກເກີໃສ່ກ່ອງແລ້ວ'),
            subtitle: _printed ? null : const Text('ພິມສະຕິກເກີກ່ອນ'),
          ),
        ]),
        _stepCard(3, 'ອັບໂຫຼດໃບນຳສົ່ງ (ບໍລິສັດຂົນສົ່ງ)', _notes.isNotEmpty, [
          _thumbs(_notes),
          OutlinedButton.icon(
            onPressed: locked ? null : _addNote,
            icon: const Icon(Icons.add),
            label: const Text('ເພີ່ມໃບນຳສົ່ງ'),
          ),
        ]),
        _stepCard(4, 'ຮູບເຄື່ອງທີ່ສົ່ງ', _photos.isNotEmpty, [
          _thumbs(_photos),
          OutlinedButton.icon(
            onPressed: locked ? null : _addPhoto,
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('ເພີ່ມຮູບເຄື່ອງ'),
          ),
        ]),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(_error!,
                  style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: (_shipped ? !_busy : _ready) ? _confirm : null,
          icon: _busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.local_shipping_outlined),
          label: Text(_shipped ? 'ລອງອັບໂຫຼດໃໝ່' : 'ຢືນຢັນການສົ່ງ'),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}
