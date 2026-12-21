import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show MediaType;
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'package:file_picker/file_picker.dart';
import 'api.dart';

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

Future<bool> openDoneHq(BuildContext context, Map ticket, List parts) =>
    _openUpload(
        context,
        'ແປງສຳເລັດ - ${ticket['barcode']} (ອາໄຫຼ່ ${parts.length})',
        'ຢືນຢັນແປງສຳເລັດ → Ready',
        '/repair/hq-fix/${ticket['id']}/done',
        {'parts': jsonEncode(parts)});

Future<bool> _openUpload(BuildContext context, String title, String action,
        String path, Map<String, String> fields) async =>
    await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => _UploadPage(title, action, path, fields))) ==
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

const _stages = {'SEND': 'ສົ່ງ', 'RECEIVE': 'ຮັບ', 'DONE': 'ແປງ'};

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
  const _UploadPage(this.title, this.action, this.path, this.fields);
  @override
  State<_UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<_UploadPage> {
  final _files = <_Doc>[];
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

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

/// list of attached files; pictures open in a viewer
class FixDocsButton extends StatelessWidget {
  final List docs;
  const FixDocsButton(this.docs, {super.key});

  void _open(BuildContext context, Map d) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        child: InteractiveViewer(
          child: Image.network(
            _url('/repair/hq-fix/doc/${d['id']}'),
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
