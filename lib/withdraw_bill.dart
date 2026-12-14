import 'wd_bill_small.dart';
import 'package:pdf/pdf.dart' as bpdf;
import 'terminal_actions.dart' show printPdfSmart;
import 'wd_sticker_small.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'api.dart';
import 'branch_contacts_page.dart';
import 'plan_bar.dart';
import 'withdraw_docs.dart';
import 'ldb_letterhead.dart' show LdbLetterhead, loadLetterhead;
import 'price_report_export.dart'
    show buildWithdrawalPdf, buildWithdrawalSticker;
import 'product_images.dart' show productImageUrl;

/// ໃບເບີກອາໄຫຼ່: one withdrawal as a bill. The preview shows the LDB letterhead;
/// print / share build the PDF with buildWithdrawalPdf (same method as the price
/// report: letterhead as page background, Lao words as images).
/// [data] = one row of GET /withdrawals.
class WithdrawBillPage extends StatefulWidget {
  final Map<String, dynamic> data;
  const WithdrawBillPage(this.data, {super.key});
  @override
  State<WithdrawBillPage> createState() => _WithdrawBillPageState();
}

class _WithdrawBillPageState extends State<WithdrawBillPage> {
  late Map<String, dynamic> _d = widget.data;
  bool _busy = false;
  final Map<String, String> _img = {};
  LdbLetterhead? _lh;
  Future<void>? _loading;

  String get _name => '${_d['withdrawNo'] ?? 'withdraw'}';

  bool get _isRejected =>
      '${_d['status']}' == 'requested' &&
      (int.tryParse('${_d['stage'] ?? ''}') ?? 0) != 3 &&
      '${_d['rejectNote'] ?? ''}'.isNotEmpty;

  static String _s(dynamic v) => v == null ? '' : '$v';

  static String _stLabel(String st) => st == 'requested'
      ? 'ລໍຖ້າອະນຸມັດ (ຍັງບໍ່ຕັດສະຕັອກ)'
      : st == 'open'
          ? 'ອະນຸມັດແລ້ວ (ຕັດສະຕັອກແລ້ວ)'
          : st == 'closed'
              ? 'ປິດແລ້ວ'
              : st;

  static String _when(dynamic v) {
    final s = _s(v);
    final d = DateTime.tryParse(s);
    if (d == null) return s;
    final l = d.toLocal();
    String t(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${t(l.month)}-${t(l.day)} ${t(l.hour)}:${t(l.minute)}';
  }

  @override
  void initState() {
    super.initState();
    debugPrint(
        '[WD] bill page open: no=${_d['withdrawNo']} status=${_d['status']} items=${(_d['items'] as List?)?.length ?? 0}');
    _loading = _loadAll();
  }

  /// Letterhead (same as the price report) + first image of every part.
  Future<void> _loadAll() async {
    try {
      final l = await loadLetterhead();
      if (mounted) setState(() => _lh = l);
      debugPrint('[WD] bill: letterhead ready');
    } catch (e) {
      debugPrint('[WD] bill: letterhead FAILED: $e');
    }
    final items = _d['items'] is List ? _d['items'] as List : const [];
    for (final it in items) {
      if (it is! Map) continue;
      final id = '${it['productId'] ?? ''}';
      if (id.isEmpty || _img.containsKey(id)) continue;
      _img[id] = '';
      try {
        final d = await Api.get('/products/${Uri.encodeComponent(id)}/images');
        if (d is List && d.isNotEmpty && d.first is Map) {
          _img[id] = '${(d.first as Map)['url'] ?? ''}';
        }
      } catch (e) {
        debugPrint('[WD] bill: image $id FAILED: $e');
      }
    }
    if (mounted) setState(() {});
  }

  /// Adds the ATM's model / location / branch (GET /atms/:id) for the letter table.
  Future<Map<String, dynamic>> _withAtm() async {
    final m = Map<String, dynamic>.from(_d);
    final atmId = '${_d['atmId'] ?? ''}';
    if (atmId.isNotEmpty) {
      try {
        final a = await Api.get('/atms/${Uri.encodeComponent(atmId)}');
        if (a is Map) {
          m['atmModel'] = '${a['atmVersion'] ?? ''}';
          m['atmLocation'] = '${a['atmLocation'] ?? ''}';
          m['atmBranch'] = '${a['atmBranchId'] ?? ''}'
              .replaceFirst(RegExp(r'^[A-Z0-9]+-\d+\s+'), '');
        }
      } catch (e) {
        debugPrint('[WD] bill: atm lookup failed: $e');
      }
    }
    return m;
  }

  Future<Uint8List> _pdf() async {
    await _loading;
    final urls = <String, String>{
      for (final e in _img.entries)
        if (e.value.isNotEmpty) e.key: productImageUrl(e.value),
    };
    debugPrint('[WD] bill: buildWithdrawalPdf no=$_name images=${urls.length}');
    final bytes = await buildWithdrawalPdf(await _withAtm(), urls);
    debugPrint('[WD] bill: PDF built ${bytes.length} bytes');
    return bytes;
  }

  Future<void> _run(Future<void> Function(Uint8List) fn) async {
    setState(() => _busy = true);
    try {
      await fn(await _pdf());
    } catch (e) {
      debugPrint('[WD] bill: PDF/print FAILED: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ອະນຸມັດເບີກ'),
        content: const Text('ຈະຕັດສະຕັອກອາໄຫຼ່ຕາມໃບນີ້ທັນທີ. ດຳເນີນການຕໍ່ບໍ?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('ຢືນຢັນ')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await Api.post('/withdrawals/${_d['id']}/approve', {});
      final list = await Api.get('/withdrawals');
      if (list is List) {
        for (final w in list) {
          if (w is Map && '${w['id']}' == '${_d['id']}') {
            _d = Map<String, dynamic>.from(w);
            break;
          }
        }
      }
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('ອະນຸມັດແລ້ວ ຕັດສະຕັອກແລ້ວ')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Reloads this withdrawal (document status changes after an upload).
  Future<void> _reloadD() async {
    try {
      final list = await Api.get('/withdrawals');
      if (list is List) {
        for (final w in list) {
          if (w is Map && '${w['id']}' == '${_d['id']}') {
            if (mounted) setState(() => _d = Map<String, dynamic>.from(w));
            break;
          }
        }
      }
    } catch (e) {
      debugPrint('[WD] bill: reload failed: $e');
    }
  }

  Widget _sheet() {
    final d = _d;
    final items = d['items'] is List ? d['items'] as List : const [];
    const base = TextStyle(color: Colors.black, fontSize: 14, height: 1.4);
    const bold = TextStyle(
        color: Colors.black,
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.4);
    Widget kv(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(k, style: bold)),
            Expanded(child: Text(v.isEmpty ? '-' : v, style: base)),
          ]),
        );
    Widget cell(String t, {bool head = false}) => Padding(
          padding: const EdgeInsets.all(6),
          child: Text(t, style: head ? bold : base),
        );
    Widget pic(String id) {
      final url = productImageUrl(_img[id] ?? '');
      return Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          width: 48,
          height: 48,
          child: url.isEmpty
              ? const Icon(Icons.memory, color: Colors.black38)
              : Image.network(url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.memory, color: Colors.black38)),
        ),
      );
    }

    Widget sign(String title) => Expanded(
          child: Column(children: [
            const SizedBox(height: 64),
            Container(
                height: 1,
                color: Colors.black54,
                margin: const EdgeInsets.symmetric(horizontal: 16)),
            const SizedBox(height: 4),
            Text(title, style: bold),
            const SizedBox(height: 4),
            const Text('ວັນທີ ........../........../..........', style: base),
          ]),
        );
    final bc = _s(d['barcode']);
    final atm = _s(d['atmId']);
    final lh = _lh;
    return Container(
      width: 595,
      constraints: const BoxConstraints(minHeight: 842),
      color: Colors.white,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (lh != null)
                Image.memory(lh.headerPng,
                    width: 595, height: 595 * lh.headerRatio, fit: BoxFit.fill),
              Padding(
                padding: const EdgeInsets.fromLTRB(32, 16, 32, 16),
                child: DefaultTextStyle(
                  style: base,
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('ໃບເບີກອາໄຫຼ່',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: Colors.black,
                                fontSize: 24,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text('ເລກທີ່: ${_s(d['withdrawNo'])}',
                            textAlign: TextAlign.center, style: bold),
                        const SizedBox(height: 16),
                        kv('ວັນທີ', _when(d['createdAt'])),
                        kv('ສາຂາ', _s(d['branchName'])),
                        kv('ຜູ້ບັນທຶກ', _s(d['createdBy'])),
                        kv(
                            'ສະຖານະ',
                            _isRejected
                                ? 'ບໍ່ອະນຸມັດ (ລໍຖ້າສາຂາແກ້ໄຂ)'
                                : _stLabel(_s(d['status']))),
                        if (_isRejected) kv('ເຫດຜົນ', _s(d['rejectNote'])),
                        if (atm.isNotEmpty) kv('ຕູ້ ATM', atm),
                        if (bc.isNotEmpty) kv('Terminal', bc),
                        const SizedBox(height: 12),
                        const Text('ລາຍການອາໄຫຼ່ທີ່ເບີກ', style: bold),
                        const SizedBox(height: 6),
                        Table(
                          border: TableBorder.all(color: Colors.black54),
                          defaultVerticalAlignment:
                              TableCellVerticalAlignment.middle,
                          columnWidths: const {
                            0: FixedColumnWidth(48),
                            1: FixedColumnWidth(60),
                            2: FlexColumnWidth(3),
                            3: FixedColumnWidth(64),
                          },
                          children: [
                            TableRow(children: [
                              cell('ລຳດັບ', head: true),
                              cell('ຮູບ', head: true),
                              cell('ຊື່ອາໄຫຼ່', head: true),
                              cell('ຈຳນວນ', head: true),
                            ]),
                            for (var n = 0; n < items.length; n++)
                              TableRow(children: [
                                cell('${n + 1}'),
                                pic('${(items[n] as Map)['productId'] ?? ''}'),
                                cell(_s((items[n] as Map)['productName'])),
                                cell(_s((items[n] as Map)['qty'])),
                              ]),
                          ],
                        ),
                        const SizedBox(height: 12),
                        kv('ໝາຍເຫດ', _s(d['note'])),
                        const SizedBox(height: 24),
                        Row(children: [
                          sign('ຜູ້ເບີກ'),
                          sign('ຜູ້ອະນຸມັດ'),
                        ]),
                      ]),
                ),
              ),
            ],
          ),
          if (lh != null)
            Image.memory(lh.footerPng,
                width: 595, height: 595 * lh.footerRatio, fit: BoxFit.fill),
        ],
      ),
    );
  }

  Future<void> _reject() async {
    final c = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ບໍ່ອະນຸມັດ'),
        content: TextField(
          controller: c,
          maxLines: 3,
          decoration: const InputDecoration(
              labelText: 'ໝາຍເຫດ (ຕ້ອງໃສ່)', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('ຢືນຢັນ')),
        ],
      ),
    );
    if (note == null) return;
    if (note.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ກະລຸນາໃສ່ໝາຍເຫດ')));
      }
      return;
    }
    setState(() => _busy = true);
    try {
      await Api.post('/withdrawals/${_d['id']}/reject', {'note': note});
      await _reloadD();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('ບໍ່ອະນຸມັດ ສົ່ງກັບໃຫ້ສາຂາແກ້ໄຂ')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _closeCase() async {
    final items = (_d['items'] is List ? _d['items'] as List : const [])
        .whereType<Map>()
        .toList();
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
        title: Text('ປິດເຄດ ${_d['withdrawNo'] ?? _d['id']}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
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
                        decoration: const InputDecoration(labelText: 'ຄືນ'))),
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
    setState(() => _busy = true);
    try {
      await Api.post('/withdrawals/${_d['id']}/return', {
        'items': [
          for (final i in items)
            {
              'id': i['id'],
              'qtyUsed': int.tryParse(used['${i['id']}']?.text ?? '') ?? 0,
              'qtyReturned': int.tryParse(back['${i['id']}']?.text ?? '') ?? 0,
            }
        ],
      });
      await _reloadD();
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
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sticker({bool ship = false}) async {
    final canSet = Api.can('WD_S3') || Api.can('WD_S6');
    final sg = int.tryParse('${_d['stage'] ?? ''}') ?? 0;
    var back = ship ? false : sg >= 6;
    final from = '${_d['branchName'] ?? ''}';
    final to = '${_d['requestBranchName'] ?? _d['branchName'] ?? ''}';
    String firstOf(List<String> xs) {
      for (final x in xs) {
        if (x.isNotEmpty) return x;
      }
      return '';
    }

    final pa = TextEditingController(
        text: firstOf(
            ['${_d['senderPhone'] ?? ''}', '${_d['fromPhone'] ?? ''}']));
    final pb = TextEditingController(
        text: firstOf(
            ['${_d['receiverPhone'] ?? ''}', '${_d['toPhone'] ?? ''}']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c2, setD) {
        final fromName = back ? to : from;
        final toName = back ? from : to;
        return AlertDialog(
          title: Text(ship ? 'ສົ່ງອາໄຫຼ່ໃຫ້ສາຂາ' : 'ສະຕິກເກີ'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (ship == false) ...[
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('ສົ່ງໄປ')),
                    ButtonSegment(value: true, label: Text('ສົ່ງຄືນ')),
                  ],
                  selected: {back},
                  onSelectionChanged: (s) => setD(() => back = s.first),
                ),
                const SizedBox(height: 12),
              ],
              Text('$fromName  ->  $toName'),
              const SizedBox(height: 12),
              TextField(
                  controller: back ? pb : pa,
                  enabled: canSet,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'ເບີໂທຜູ້ສົ່ງ')),
              const SizedBox(height: 8),
              TextField(
                  controller: back ? pa : pb,
                  enabled: canSet,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'ເບີໂທຜູ້ຮັບ')),
              if (Api.can('BRANCH_MANAGE'))
                TextButton.icon(
                  icon: const Icon(Icons.location_on_outlined),
                  label: const Text('ແກ້ໄຂທີ່ຢູ່ສາຂາ'),
                  onPressed: () async {
                    await Navigator.push(
                        c2,
                        MaterialPageRoute(
                            builder: (_) => const BranchContactsPage()));
                    await _reloadD();
                  },
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c2, false),
                child: const Text('ຍົກເລີກ')),
            FilledButton(
                onPressed: () => Navigator.pop(c2, true),
                child: Text(ship ? 'ສົ່ງ ແລະ ພິມສະຕິກເກີ' : 'ພິມ')),
          ],
        );
      }),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      var d = Map<String, dynamic>.from(_d);
      d['senderPhone'] = pa.text.trim();
      d['receiverPhone'] = pb.text.trim();
      if (ship) {
        await Api.post('/withdrawals/${_d['id']}/ship', {
          'senderPhone': pa.text.trim(),
          'receiverPhone': pb.text.trim(),
        });
        await _reloadD();
        d = Map<String, dynamic>.from(_d);
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('ສົ່ງອາໄຫຼ່ແລ້ວ')));
        }
      } else if (canSet) {
        await Api.post('/withdrawals/${_d['id']}/sticker', {
          'senderPhone': pa.text.trim(),
          'receiverPhone': pb.text.trim(),
        });
        if (mounted) setState(() => _d = d);
      }
      final bytes = await buildWithdrawalSticker(d, back: back);
      debugPrint(
          '[WD] sticker built bytes=${bytes.length}, calling printPdfSmart');
      if (!mounted) return;
      await printPdfSmart(context, bytes,
          p10Builder: () => buildWithdrawalStickerSmall(d, back: back),
          name: '$_name-sticker',
          format: const PdfPageFormat(
              100 * PdfPageFormat.mm, 150 * PdfPageFormat.mm));
    } catch (e) {
      debugPrint('[WD] sticker failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _goDocs() async {
    await Navigator.push<dynamic>(
        context,
        MaterialPageRoute(
            builder: (_) => WithdrawDocsPage(Map<String, dynamic>.from(_d))));
    if (mounted) _reloadD();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('ໃບເບີກອາໄຫຼ່ · $_name')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          FittedBox(fit: BoxFit.fitWidth, child: _sheet()),
          if (_isRejected) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.12),
                  border: Border.all(color: Colors.red),
                  borderRadius: BorderRadius.circular(8)),
              child: Text('ບໍ່ອະນຸມັດ: ${_d['rejectNote']}',
                  style: const TextStyle(
                      color: Colors.red, fontWeight: FontWeight.w700)),
            ),
          ],
          if ('${_d['status']}' == 'requested') ...[
            const SizedBox(height: 16),
            Text(
                (int.tryParse('${_d['stage'] ?? ''}') ?? 0) == 3
                    ? 'ລໍຖ້າ Head Office ອະນຸມັດ'
                    : 'ຂັ້ນ 2: ອັບໂຫຼດເອກະສານທີ່ເຊັນແລ້ວ ໃນປຸ່ມ ເອກະສານ',
                style: TextStyle(color: Theme.of(context).hintColor)),
          ],
        ]),
      ),
      bottomNavigationBar: Builder(
        builder: (context) {
          final st = '${_d['status']}';
          final sg = int.tryParse('${_d['stage'] ?? ''}') ?? 0;
          PlanNavItem docs(IconData ic, String label) =>
              PlanNavItem(ic, label, _busy ? null : _goDocs);
          final prn = PlanNavItem(
              Icons.print_outlined,
              'ພິມ',
              _busy
                  ? null
                  : () => _run((bytes) async {
                        if (!mounted) return;
                        final w = await _withAtm();
                        if (!mounted) return;
                        await printPdfSmart(context, bytes,
                            name: _name,
                            format: bpdf.PdfPageFormat.a4,
                            p10Builder: () => buildWithdrawalBillSmall(w));
                      }));
          final shr = PlanNavItem(
              Icons.ios_share,
              'ແຊຣ໌ PDF',
              _busy
                  ? null
                  : () => _run((bytes) async {
                        await Printing.sharePdf(
                            bytes: bytes, filename: '$_name.pdf');
                      }));
          final okBtn = PlanNavItem(
              Icons.check_circle_outline, 'ອະນຸມັດ', _busy ? null : _approve);
          final noBtn = PlanNavItem(
              Icons.cancel_outlined, 'ບໍ່ອະນຸມັດ', _busy ? null : _reject);
          final closeBtn =
              PlanNavItem(Icons.task_alt, 'ປິດເຄດ', _busy ? null : _closeCase);
          final folder = docs(Icons.folder_outlined, 'ເອກະສານ');
          final List<PlanNavItem> items;
          if (st == 'closed') {
            items = [folder, prn, shr];
          } else if (st == 'requested' && sg == 3) {
            items = Api.can('WD_S3')
                ? [folder, okBtn, noBtn, prn]
                : [folder, prn, shr];
          } else if (sg == 7) {
            items = Api.can('WD_S7')
                ? [folder, closeBtn, prn, shr]
                : [folder, prn, shr];
          } else if (st == 'requested') {
            items = [
              Api.can('WD_S2') ? docs(Icons.upload_file, 'ອັບເອກະສານ') : folder,
              prn,
              shr
            ];
          } else if (sg == 4) {
            items = [
              Api.can('WD_S4')
                  ? docs(Icons.inventory_2_outlined, 'ຮັບເຄື່ອງ')
                  : folder,
              prn,
              shr
            ];
          } else if (sg == 5) {
            items = [
              Api.can('WD_S5') ? docs(Icons.build_outlined, 'ຕິດຕັ້ງ') : folder,
              prn,
              shr
            ];
          } else if (sg == 6) {
            items = [
              Api.can('WD_S6') ? docs(Icons.undo, 'ສົ່ງຄືນ') : folder,
              prn,
              shr
            ];
          } else {
            items = [folder, prn, shr];
          }
          final shipped = '${_d['shippedAt'] ?? ''}'.isNotEmpty;
          final needShip = st == 'open' && sg == 4 && shipped == false;
          final stk = PlanNavItem(Icons.local_shipping_outlined, 'ສະຕິກເກີ',
              _busy ? null : _sticker);
          final showStk = (st == 'open' || st == 'closed') && sg >= 4;
          final List<PlanNavItem> out;
          if (needShip) {
            out =
                Api.can('WD_S3') ? [folder, stk, prn, shr] : [folder, prn, shr];
          } else {
            out = showStk ? [...items, stk] : items;
          }
          return PlanNav(items: out);
        },
      ),
    );
  }
}
