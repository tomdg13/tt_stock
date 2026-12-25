import 'package:pdf/pdf.dart' as bpdf;
import 'package:pdf/widgets.dart' as bw;
import 'package:barcode/barcode.dart' as bwb;
import 'package:printing/printing.dart' as bp;
import 'terminal_history.dart';
import 'main_shell.dart';
// Terminal info page with "Fix" and "Change terminal" actions.
// New file: nothing existing is overwritten. Needs mobile_scanner (already in pubspec).
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'withdraw_bill_list.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'api.dart';
import 'crud.dart';
import 'specs.dart';
import 'theme.dart';
import 'type_image.dart';
import 'widgets.dart';

const kMA = 'MA', kReady = 'Ready', kInUse = 'In Use';

/// The only place that decides what POST /activities looks like.
/// If the server rejects a field name, fix it here.
Map<String, dynamic> activityBody(String barcode, String status,
        {String? atmId, String? note}) =>
    {
      'barcode': barcode,
      'status': status,
      if (atmId != null && atmId.isNotEmpty) 'atmId': atmId,
      if (note != null && note.isNotEmpty) 'note': note,
    };

/// Open the info page of a terminal (row from GET /terminals).
Future<void> openTerminalInfo(
        BuildContext context, Map<String, dynamic> terminal,
        {VoidCallback? onChanged, bool autoMap = false}) =>
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => TerminalInfoPage(terminal,
                onChanged: onChanged, autoMap: autoMap)));

// ------------------------------------------------------------ info page
// ---- print barcode as POS receipt (roll) ----
// 80 = 80mm roll, 58 = 58mm roll.
const double kRollWmm = 80;

Future<void> _printViaDialog(
    BuildContext context, Map<String, dynamic> m) async {
  final bc = pick(m, ['barcode']);
  if (bc.isEmpty) return;
  const mm = bpdf.PdfPageFormat.mm;
  final rows = <MapEntry<String, String>>[
    MapEntry('Type', pick(m, ['typeName'])),
    MapEntry('Model', pick(m, ['model', 'modelName'])),
    MapEntry('Serial', pick(m, ['serial', 'serialNo', 'serialNumber'])),
    MapEntry('PO', pick(m, ['poNumber', 'poNo'])),
    MapEntry('ATM', pick(m, ['atmId'])),
  ].where((e) => e.value.isNotEmpty).toList();
  final now = DateTime.now().toString().substring(0, 16);
  try {
    await bp.Printing.layoutPdf(
      name: 'barcode-$bc',
      format:
          bpdf.PdfPageFormat(kRollWmm * mm, double.infinity, marginAll: 3 * mm),
      onLayout: (fmt) async {
        final doc = bw.Document();
        doc.addPage(bw.Page(
          pageFormat: fmt,
          build: (_) => bw.Column(
              crossAxisAlignment: bw.CrossAxisAlignment.stretch,
              children: [
                bw.Center(
                    child: bw.Text('TT STOCK',
                        style: bw.TextStyle(
                            fontSize: 12, fontWeight: bw.FontWeight.bold))),
                bw.Center(
                    child: bw.Text('TERMINAL LABEL',
                        style: const bw.TextStyle(fontSize: 8))),
                bw.Divider(thickness: 0.5, height: 8),
                bw.Center(
                  child: bw.BarcodeWidget(
                      barcode: bwb.Barcode.code128(),
                      data: bc,
                      width: (kRollWmm - 8) * mm,
                      height: 18 * mm,
                      drawText: false),
                ),
                bw.SizedBox(height: 3),
                bw.Center(
                    child: bw.Text(bc,
                        style: bw.TextStyle(
                            fontSize: 12, fontWeight: bw.FontWeight.bold))),
                bw.Divider(thickness: 0.5, height: 8),
                for (final r in rows)
                  bw.Padding(
                    padding: const bw.EdgeInsets.symmetric(vertical: 1),
                    child: bw.Row(
                        mainAxisAlignment: bw.MainAxisAlignment.spaceBetween,
                        children: [
                          bw.Text(r.key,
                              style: const bw.TextStyle(fontSize: 8)),
                          bw.Flexible(
                              child: bw.Text(r.value,
                                  textAlign: bw.TextAlign.right,
                                  style: bw.TextStyle(
                                      fontSize: 8,
                                      fontWeight: bw.FontWeight.bold))),
                        ]),
                  ),
                bw.Divider(thickness: 0.5, height: 8),
                bw.Center(
                    child:
                        bw.Text(now, style: const bw.TextStyle(fontSize: 7))),
                bw.SizedBox(height: 12),
              ]),
        ));
        return doc.save();
      },
    );
  } catch (e) {
    if (context.mounted) toastMsg(context, '$e');
  }
}

const _p10 = MethodChannel('la.ldb/p10printer');

Future<bool> _isP10() async {
  if (kIsWeb) return false;
  try {
    return (await _p10.invokeMethod<bool>('isP10')) == true;
  } catch (_) {
    return false;
  }
}

/// Auto-print on the Kozen P10 (no dialog); other devices use the print dialog.
Future<void> printTerminalBarcode(
    BuildContext context, Map<String, dynamic> m) async {
  if (!await _isP10()) return _printViaDialog(context, m);
  final bc = pick(m, ['barcode']);
  if (bc.isEmpty) return;
  const mm = bpdf.PdfPageFormat.mm;
  final rows = <MapEntry<String, String>>[
    MapEntry('Type', pick(m, ['typeName'])),
    MapEntry('Model', pick(m, ['model', 'modelName'])),
    MapEntry('Serial', pick(m, ['serial', 'serialNo', 'serialNumber'])),
    MapEntry('PO', pick(m, ['poNumber', 'poNo'])),
    MapEntry('ATM', pick(m, ['atmId'])),
  ].where((e) => e.value.isNotEmpty).toList();
  try {
    final doc = bw.Document();
    doc.addPage(bw.Page(
      // 58mm paper = 384 dots
      pageFormat: const bpdf.PdfPageFormat(48 * mm, 38 * mm, marginAll: 1 * mm),
      build: (_) => bw.Column(
          crossAxisAlignment: bw.CrossAxisAlignment.stretch,
          children: [
            bw.Center(
                child: bw.BarcodeWidget(
                    barcode: bwb.Barcode.code128(),
                    data: bc,
                    width: 46 * mm,
                    height: 11 * mm,
                    drawText: false)),
            bw.SizedBox(height: 1),
            bw.Center(
                child: bw.Text(bc,
                    style: bw.TextStyle(
                        fontSize: 9, fontWeight: bw.FontWeight.bold))),
            bw.SizedBox(height: 1),
            for (final r in rows)
              bw.Text('${r.key}: ${r.value}',
                  style: const bw.TextStyle(fontSize: 7)),
          ]),
    ));
    final bytes = await doc.save();
    await for (final page in bp.Printing.raster(bytes, dpi: 203)) {
      final png = await page.toPng();
      final r = await _p10.invokeMethod<String>('printImage', {'png': png});
      if (r != 'ok' && context.mounted) toastMsg(context, 'P10: $r');
      break;
    }
  } catch (e) {
    if (context.mounted) toastMsg(context, '$e');
  }
}

/// P10: raster the PDF to a 384px-wide image and print at once.
/// Other devices: normal print dialog.
Future<void> printPdfSmart(BuildContext context, Uint8List bytes,
    {required String name,
    required bpdf.PdfPageFormat format,
    Future<Uint8List> Function()? p10Builder}) async {
  final p10 = await _isP10();
  if (p10 && p10Builder != null) bytes = await p10Builder();
  debugPrint('[PRINT] printPdfSmart name=$name bytes=${bytes.length} '
      'fmt=${format.width.toStringAsFixed(0)}x${format.height.toStringAsFixed(0)} isP10=$p10');
  if (p10) {
    try {
      // 58mm paper = 384 dots; 384 / (format width in inches) = dpi
      final pdfW =
          p10Builder != null ? 48 * bpdf.PdfPageFormat.mm : format.width;
      final dpi = 384 / (pdfW / 72);
      debugPrint('[PRINT] raster dpi=${dpi.toStringAsFixed(1)}');
      await for (final page in bp.Printing.raster(bytes, dpi: dpi)) {
        final png = await page.toPng();
        debugPrint(
            '[PRINT] png ${page.width}x${page.height} bytes=${png.length}');
        final r = await _p10.invokeMethod<String>('printImage', {'png': png});
        debugPrint('[PRINT] P10 result=$r');
        if (r != 'ok' && context.mounted) toastMsg(context, 'P10: $r');
        break;
      }
    } catch (e, st) {
      debugPrint('[PRINT] ERROR $e\n$st');
      if (context.mounted) toastMsg(context, '$e');
    }
    return;
  }
  debugPrint('[PRINT] using Printing.layoutPdf dialog');
  await bp.Printing.layoutPdf(
      onLayout: (_) async => bytes, name: name, format: format);
}

class TerminalInfoPage extends StatefulWidget {
  final Map<String, dynamic> terminal;
  final VoidCallback? onChanged;
  final bool autoMap;
  const TerminalInfoPage(this.terminal,
      {super.key, this.onChanged, this.autoMap = false});
  @override
  State<TerminalInfoPage> createState() => _TerminalInfoPageState();
}

class _TerminalInfoPageState extends State<TerminalInfoPage> {
  String get _barcode => pick(widget.terminal, ['barcode']);
  late Future<dynamic> _f = _load();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoMap) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final d = await _f;
          if (mounted) await _mapAtm(_merged(d));
        } catch (_) {}
      });
    }
  }

  Map<String, dynamic> _atmInfo =
      {}; // ATM that holds the terminal: brand + model (ATM_VERSION)

  Future<dynamic> _load() async {
    final d = await Api.get('/terminals/${Uri.encodeComponent(_barcode)}');
    final atm = pick(d is Map ? d : widget.terminal, ['atmId']);
    var info = <String, dynamic>{};
    if (atm.isNotEmpty) {
      try {
        final x = await Api.get('/atms/${Uri.encodeComponent(atm)}');
        if (x is Map) info = Map<String, dynamic>.from(x);
      } catch (_) {}
    }
    _atmInfo = info;
    return d;
  }

  void _reload() => setState(() {
        _f = _load();
      });

  Map<String, dynamic> _merged(dynamic d) =>
      {...widget.terminal, if (d is Map) ...Map<String, dynamic>.from(d)};

  /// Opens the bill list of this terminal (it has the create-bill button).
  Future<void> _openBill(Map<String, dynamic> m) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => WithdrawBillListPage(
                barcode: pick(m, ['barcode']), atmId: pick(m, ['atmId']))));
  }

  // ---------------------------------------------------------- change
  Future<void> _change(Map<String, dynamic> m) async {
    final old = _barcode;
    final atm = pick(m, ['atmId']);
    final typeId = pick(m, ['typeId']);

    final method = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text('ເລືອກ Terminal ໃໝ່ມາແທນ $old',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Terminal ເກົ່າຈະປ່ຽນເປັນ MA'),
          ),
          ListTile(
            leading: const Icon(Icons.qr_code_scanner),
            title: const Text('ສະແກນ Barcode'),
            onTap: () => Navigator.pop(c, 'scan'),
          ),
          ListTile(
            leading: const Icon(Icons.list_alt),
            title: const Text('ເລືອກເອງຈາກລາຍການ'),
            onTap: () => Navigator.pop(c, 'pick'),
          ),
        ]),
      ),
    );
    if (method == null || !mounted) return;

    String? nb;
    if (method == 'scan') {
      nb = await Navigator.push<String>(
          context, MaterialPageRoute(builder: (_) => const ScanBarcodePage()));
    } else {
      // ATM brand / model decide which MODEL chips are ticked by default
      var atmInfo = <String, dynamic>{};
      if (atm.isNotEmpty) {
        try {
          final d = await Api.get('/atms/${Uri.encodeComponent(atm)}');
          if (d is Map) atmInfo = Map<String, dynamic>.from(d);
        } catch (_) {}
      }
      if (!mounted) return;
      final row = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) => PickReadyTerminalPage(
                typeId: typeId, exclude: old, atm: atmInfo)),
      );
      nb = row == null ? null : pick(row, ['barcode']);
    }
    if (nb == null || nb.trim().isEmpty || !mounted) return;
    nb = nb.trim();
    if (nb == old) {
      toastMsg(context, 'ເປັນ Terminal ໂຕດຽວກັນ');
      return;
    }

    setState(() => _busy = true);
    try {
      // check the new terminal before touching anything
      final nd = await Api.get('/terminals/${Uri.encodeComponent(nb)}');
      final nm =
          nd is Map ? Map<String, dynamic>.from(nd) : <String, dynamic>{};
      final st = pick(nm, ['state', 'status']);
      if (st.toLowerCase() != kReady.toLowerCase()) {
        if (mounted) {
          toastMsg(context, 'Terminal $nb ສະຖານະ "$st" ບໍ່ແມ່ນ Ready');
        }
        return;
      }
      final nt = pick(nm, ['typeId']);
      if (typeId.isNotEmpty && nt.isNotEmpty && nt != typeId) {
        if (mounted) toastMsg(context, 'Terminal $nb ເປັນຄົນລະປະເພດກັບ $old');
        return;
      }
      if (!mounted) return;
      final oldSt =
          await askOldStatus(context, 'ຕູ້ $atm\n\n$nb  →  $kInUse', old);
      if (oldSt == null || mounted == false) return;

      await Api.post('/activities', activityBody(old, oldSt));
      try {
        await Api.post('/activities', activityBody(nb, kInUse, atmId: atm));
      } catch (e) {
        // put the old terminal back so the ATM is not left without one
        try {
          await Api.post('/activities', activityBody(old, kInUse, atmId: atm));
        } catch (_) {}
        rethrow;
      }
      widget.onChanged?.call();
      if (!mounted) return;
      toastMsg(context, 'ປ່ຽນ Terminal ແລ້ວ');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) toastMsg(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeFromAtm(Map<String, dynamic> m) async {
    final bc = _barcode;
    final atm = pick(m, ['atmId']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ເອົາ Terminal ອອກຈາກຕູ້'),
        content: Text(
            '$bc  ອອກຈາກ ATM $atm\n\nສະຖານະຈະກັບເປັນ $kReady (ເຂົ້າສະຕັອກ)\n\nຂໍ້ມູນນີ້ປ່ຽນສະຖານະຈິງຂອງຕູ້ ATM'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('ເອົາອອກ')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await Api.post('/activities', activityBody(bc, kReady));
      widget.onChanged?.call();
      if (!mounted) return;
      toastMsg(context, 'ເອົາອອກແລ້ວ');
      _reload();
    } catch (e) {
      if (mounted) toastMsg(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _mapAtm(Map<String, dynamic> m) async {
    final bc = _barcode;
    final typeId = pick(m, ['typeId']);
    setState(() => _busy = true);
    try {
      final ad = await Api.get('/atms?limit=500');
      final atms = <Map<String, dynamic>>[];
      for (final e in asList(ad)) {
        final a = Map<String, dynamic>.from(e);
        if (pick(a, ['atmStatus', 'status']).toLowerCase() == 'active') {
          atms.add(a);
        }
      }
      atms.sort((a, b) => pick(a, ['atmId']).compareTo(pick(b, ['atmId'])));
      if (!mounted) return;
      final atm = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (c) {
          var q = '';
          return StatefulBuilder(builder: (c, setS) {
            String sub(Map<String, dynamic> a) => pick(
                a, ['atmLocation', 'location', 'atmName', 'name', 'remark']);
            final list = atms.where((a) {
              if (q.isEmpty) return true;
              return '${pick(a, ['atmId'])} ${sub(a)}'
                  .toLowerCase()
                  .contains(q);
            }).toList();
            return Padding(
              padding:
                  EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
              child: SafeArea(
                child: SizedBox(
                  height: MediaQuery.of(c).size.height * 0.75,
                  child: Column(children: [
                    ListTile(
                      title: Text('ເລືອກ ATM ສຳລັບ $bc',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'ຄົ້ນຫາ ATM',
                            border: OutlineInputBorder()),
                        onChanged: (v) =>
                            setS(() => q = v.trim().toLowerCase()),
                      ),
                    ),
                    Expanded(
                      child: ListView(children: [
                        for (final a in list)
                          ListTile(
                            title: Text(pick(a, ['atmId'])),
                            subtitle: sub(a).isEmpty ? null : Text(sub(a)),
                            onTap: () => Navigator.pop(c, pick(a, ['atmId'])),
                          ),
                      ]),
                    ),
                  ]),
                ),
              ),
            );
          });
        },
      );
      if (atm == null || atm.isEmpty || !mounted) return;
      final td = await Api.get('/terminals?limit=5000');
      final same = <String>[];
      for (final e in asList(td)) {
        final t = Map<String, dynamic>.from(e);
        if (pick(t, ['atmId']) == atm &&
            pick(t, ['typeId']) == typeId &&
            pick(t, ['barcode']) != bc) {
          same.add(pick(t, ['barcode']));
        }
      }
      if (!mounted) return;
      if (same.isNotEmpty) {
        var old = same.first;
        if (same.length > 1) {
          final chosen = await showDialog<String>(
            context: context,
            builder: (c) => SimpleDialog(
              title: Text('ATM $atm ມີຫຼາຍ Terminal ປະເພດນີ້ ເລືອກໂຕທີ່ຈະປ່ຽນ'),
              children: [
                for (final b in same)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(c, b), child: Text(b)),
              ],
            ),
          );
          if (chosen == null || !mounted) return;
          old = chosen;
        }
        final oldBc = old;
        final oldSt = await askOldStatus(
            context,
            'ຕູ້ $atm ມີ $oldBc ຢູ່ແລ້ວ\n\n$bc  →  $kInUse\n\nຂໍ້ມູນນີ້ປ່ຽນສະຖານະຈິງຂອງຕູ້ ATM',
            oldBc);
        if (oldSt == null || mounted == false) return;
        await Api.post('/atms/${Uri.encodeComponent(atm)}/replace',
            {'oldBarcode': oldBc, 'newBarcode': bc, 'oldStatus': oldSt});
        widget.onChanged?.call();
        if (!mounted) return;
        toastMsg(context, 'ປ່ຽນ Terminal ແລ້ວ');
        _reload();
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('ຢືນຢັນການແມັບ ATM'),
          content: Text(
              '$bc  →  ATM $atm ($kInUse)\n\nຂໍ້ມູນນີ້ປ່ຽນສະຖານະຈິງຂອງຕູ້ ATM'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('ຍົກເລີກ')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('ບັນທຶກ')),
          ],
        ),
      );
      if (ok != true) return;
      await Api.post('/activities', activityBody(bc, kInUse, atmId: atm));
      widget.onChanged?.call();
      if (!mounted) return;
      toastMsg(context, 'ແມັບ ATM ແລ້ວ');
      _reload();
    } catch (e) {
      if (mounted) toastMsg(context, '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _kv(BuildContext c, String k, String v) {
    if (v.isEmpty) return const SizedBox();
    final p = pal(c);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 110, child: Text(k, style: TextStyle(color: p.mut))),
        Expanded(
            child:
                Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_barcode)),
      body: FutureBuilder(
        future: _f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (s.hasError) return ErrorView(s.error!, _reload);
          final m = _merged(s.data);
          final state = pick(m, ['state', 'status']);
          final atm = pick(m, ['atmId']);
          final canManage = Api.can('ATM_MANAGE');
          final inUse =
              state.toLowerCase() == kInUse.toLowerCase() && atm.isNotEmpty;
          Widget act(IconData icon, String label, VoidCallback? onTap) =>
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Opacity(
                      opacity: onTap == null ? 0.35 : 1,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icon),
                        const SizedBox(height: 2),
                        Text(label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11)),
                      ]),
                    ),
                  ),
                ),
              );
          return Column(children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  AppCard(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            typeThumb(c, pick(m, ['typeImage', 'imageFile']),
                                size: 40),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(_barcode,
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700))),
                            if (state.isNotEmpty) Tag(state, kindOf(state)),
                          ]),
                          const SizedBox(height: 8),
                          _kv(c, 'ປະເພດ', pick(m, ['typeName', 'typeId'])),
                          _kv(
                              c,
                              'Brand',
                              pick(_atmInfo, [
                                'atmType',
                                'atmBrand',
                                'brandName',
                                'brand'
                              ])),
                          _kv(
                              c,
                              'Model',
                              pick(_atmInfo, [
                                'atmVersion',
                                'atm_version',
                                'version',
                                'atmModel',
                                'modelName',
                                'model'
                              ])),
                          _kv(c, 'Serial',
                              pick(m, ['serial', 'serialNo', 'serialNumber'])),
                          _kv(c, 'ຕູ້ ATM', atm),
                          _kv(c, 'ສະຖານທີ່',
                              pick(m, ['atmLocation', 'location'])),
                        ]),
                  ),
                  ..._activitySection(c, m),
                  ..._installsSection(c, m),
                  const SizedBox(height: 12),
                  AppCard(title: 'ລາຍລະອຽດທັງໝົດ', child: DataView(m)),
                ]),
              ),
            ),
            Material(
              elevation: 8,
              color: Theme.of(context).colorScheme.surface,
              child: SafeArea(
                child: Row(children: [
                  if (Api.can('ISSUE') || Api.can('REPORT_VIEW') || canManage)
                    act(Icons.receipt_long_outlined, 'ໃບເບີກ',
                        () => _openBill(m)),
                  if (canManage)
                    act(Icons.swap_horiz, 'ປ່ຽນອຸປະກອນ',
                        (_busy || inUse == false) ? null : () => _change(m)),
                  if (canManage)
                    act(
                        Icons.add_location_alt_outlined,
                        'ແມັບ ATM',
                        (_busy || atm.isNotEmpty || state.toLowerCase() == 'ma')
                            ? null
                            : () => _mapAtm(m)),
                  if (canManage)
                    act(Icons.link_off, 'ເອົາອອກ',
                        (_busy || !inUse) ? null : () => _removeFromAtm(m)),
                  if (canManage || Api.can('REPORT_VIEW'))
                    act(Icons.print_outlined, 'ພິມ Barcode',
                        () => printTerminalBarcode(context, m)),
                  act(
                      Icons.history,
                      'ປະຫວັດ',
                      () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => HistoryPage(barcode: _barcode)))),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

// ------------------------------------------------------- pick / scan
/// Manual pick: only Terminals that are Ready (same type when known).
/// MODEL chips (like the product form): only terminals of the ticked models are listed.
/// Default ticks = the ATM's own model; untick everything to see all.
class PickReadyTerminalPage extends StatefulWidget {
  final String typeId, exclude;
  final Map<String, dynamic> atm;
  const PickReadyTerminalPage(
      {super.key, this.typeId = '', this.exclude = '', this.atm = const {}});
  @override
  State<PickReadyTerminalPage> createState() => _PickReadyTerminalPageState();
}

class _PickReadyTerminalPageState extends State<PickReadyTerminalPage> {
  static String _n(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9ກ-ໝ]'), '');

  late final String _brand =
      pick(widget.atm, ['atmType', 'atmBrand', 'brandName', 'brand']);
  late final String _model = pick(widget.atm, [
    'atmVersion',
    'atm_version',
    'version',
    'atmModel',
    'modelName',
    'model'
  ]);
  List<Map<String, dynamic>> _models = [];
  List<Map<String, dynamic>> _branches = [];
  Map<String, String> _where = {};
  String _branch = '';
  String _placeError = '';
  final _sel = <String>{}; // normalised names of ticked models

  @override
  void initState() {
    super.initState();
    _loadModels();
    _loadPlaces();
  }

  Future<void> _loadModels() async {
    try {
      final rows = asList(await Api.get('/models'));
      var list = rows;
      final bn = _n(_brand);
      if (bn.isNotEmpty) {
        final f = rows.where((r) {
          final b = _n(pick(r, ['brandName']));
          return b.isNotEmpty && (b == bn || bn.contains(b));
        }).toList();
        if (f.isNotEmpty) list = f; // models of the ATM's brand only
      }
      final hay = _n(_model);
      if (!mounted) return;
      setState(() {
        _models = list;
        if (hay.isNotEmpty) {
          for (final r in list) {
            final nm = _n(pick(r, ['name']));
            if (nm.isNotEmpty && hay.contains(nm)) _sel.add(nm);
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _loadPlaces() async {
    try {
      final branches = await loadBranches();
      final d = Map<String, dynamic>.from(await Api.get(
          '/stock/terminal-branches?atmId=${Uri.encodeQueryComponent(pick(widget.atm, [
            'atmId'
          ]))}'));
      if (!mounted) return;
      setState(() {
        _branches = branches;
        _where = {
          for (final r in asList(d['rows']))
            pick(r, ['barcode']): pick(r, ['branchId'])
        };
        final mine = '${d['atmBranchId'] ?? ''}';
        if (branches.any((b) => pick(b, ['id']) == mine)) _branch = mine;
      });
    } catch (e) {
      if (mounted) setState(() => _placeError = '$e');
    }
  }

  bool _ok(Map<String, dynamic> m) {
    if (pick(m, ['state', 'status']).toLowerCase() != kReady.toLowerCase()) {
      return false;
    }
    if (pick(m, ['barcode']) == widget.exclude) return false;
    if (_branch.isNotEmpty && _where[pick(m, ['barcode'])] != _branch) {
      return false;
    }
    if (_sel.isEmpty) return true;
    final t = _n([
      pick(m, ['modelName', 'model']),
      pick(m, ['serial'])
    ].join(' '));
    return _sel.any((x) => t.contains(x));
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final extra =
        'limit=500&state=Ready${widget.typeId.isEmpty ? '' : '&typeId=${Uri.encodeQueryComponent(widget.typeId)}'}';
    return Scaffold(
      appBar: AppBar(title: const Text('ເລືອກ Terminal ໃໝ່ (Ready)')),
      body: Column(children: [
        if (_placeError.isNotEmpty) Text('ໂຫຼດສາຂາບໍ່ໄດ້: $_placeError'),
        if (_branches.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: DropdownButtonFormField<String>(
              key: ValueKey(_branch),
              initialValue: _branch,
              isExpanded: true,
              decoration:
                  const InputDecoration(labelText: 'ສາຂາ', isDense: true),
              items: [
                const DropdownMenuItem(value: '', child: Text('ທຸກສາຂາ')),
                for (final b in _branches)
                  DropdownMenuItem(
                      value: pick(b, ['id']), child: Text(pick(b, ['name']))),
              ],
              onChanged: (v) => setState(() => _branch = v ?? ''),
            ),
          ),
        if (_models.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(
                      'MODEL ທີ່ສະແດງ${_brand.isEmpty ? '' : ' ($_brand)'}',
                      style: TextStyle(color: p.mut, fontSize: 14)),
                ),
                TextButton(
                  onPressed: _sel.isEmpty ? null : () => setState(_sel.clear),
                  child: const Text('ສະແດງທັງໝົດ'),
                ),
              ]),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final r in _models)
                  FilterChip(
                    label: Text(pick(r, ['name'])),
                    selected: _sel.contains(_n(pick(r, ['name']))),
                    onSelected: (on) => setState(() {
                      final k = _n(pick(r, ['name']));
                      if (on) {
                        _sel.add(k);
                      } else {
                        _sel.remove(k);
                      }
                    }),
                  ),
              ]),
            ]),
          ),
        Expanded(
          child: ListPage(
            title: 'Terminal',
            path: '/terminals',
            extraQuery: extra,
            titleKeys: const ['barcode'],
            subKeys: const ['typeName', 'modelName', 'model', 'serial'],
            tagKeys: const ['state'],
            rowFilter: _ok,
            onTapItem: (c, m) => Navigator.pop(c, m),
          ),
        ),
      ]),
    );
  }
}

class ScanBarcodePage extends StatefulWidget {
  const ScanBarcodePage({super.key});
  @override
  State<ScanBarcodePage> createState() => _ScanBarcodePageState();
}

class _ScanBarcodePageState extends State<ScanBarcodePage> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ສະແກນ Barcode Terminal ໃໝ່')),
      body: Stack(children: [
        MobileScanner(
          onDetect: (capture) {
            if (_done) return;
            for (final b in capture.barcodes) {
              final v = b.rawValue;
              if (v != null && v.trim().isNotEmpty) {
                _done = true;
                Navigator.pop(context, v.trim());
                return;
              }
            }
          },
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
                color: Colors.black54, borderRadius: BorderRadius.circular(20)),
            child: const Text('ເລັງກ້ອງໃສ່ Barcode',
                style: TextStyle(color: Colors.white)),
          ),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ fix
/// Repair: POST /repair = MA + parts used (stock goes down) [+ Ready + In Use if reinstall].
/// Parts are picked straight from the product list.
class FixTerminalPage extends StatefulWidget {
  final Map<String, dynamic> terminal;
  final VoidCallback? onChanged;
  const FixTerminalPage(this.terminal, {super.key, this.onChanged});
  @override
  State<FixTerminalPage> createState() => _FixTerminalPageState();
}

class _FixTerminalPageState extends State<FixTerminalPage> {
  final _note = TextEditingController();
  final _parts = <String, Map<String, dynamic>>{}; // productId -> product row
  final _qty = <String, int>{};
  final _cost = <String, Map<String, dynamic>>{};
  List<Map<String, dynamic>> _branches = [];
  dynamic _branchId = Api.user?['branchId'];
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _atmInfo = {};
  Future<void>? _atmLoad;

  String get _barcode => pick(widget.terminal, ['barcode']);
  String get _atm => pick(widget.terminal, ['atmId']);

  // ATM brand / model are used to filter the part picker
  Future<void> _loadAtm() async {
    if (_atm.isEmpty) return;
    try {
      final d = await Api.get('/atms/${Uri.encodeComponent(_atm)}');
      if (d is Map) _atmInfo = Map<String, dynamic>.from(d);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _atmLoad = _loadAtm();
    Api.get('/repair/branches').then((d) {
      final b = asList(d);
      if (!mounted) return;
      setState(() {
        _branches = b;
        // default = HQ (isHq == 1 or code HQ); user can still change it
        if (_branchId == null) {
          for (final x in b) {
            if ('${x['isHq']}' == '1' || '${x['code']}' == 'HQ') {
              _branchId = x['id'];
              break;
            }
          }
        }
        if (_branchId == null && b.length == 1) _branchId = b.first['id'];
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// FIFO PO cost preview (server: GET /repair/cost)
  Future<void> _loadCost(String id) async {
    final q = _qty[id] ?? 1;
    try {
      final r = await Api.get(
          '/repair/cost?productId=${Uri.encodeQueryComponent(id)}&qty=$q');
      if (r is Map && mounted) {
        setState(() => _cost[id] = Map<String, dynamic>.from(r));
      }
    } catch (_) {}
  }

  List<Widget> _costLines(String id, dynamic p) {
    final c = _cost[id];
    if (c == null) return const [];
    final lines = c['lines'] is List ? c['lines'] as List : const [];
    final out = <Widget>[];
    for (final l in lines) {
      if (l is! Map) continue;
      final po = '${l['poNo'] ?? ''}';
      final cur = '${l['currency'] ?? ''}';
      final txt = po.isEmpty
          ? '${l['qty']} ຊິ້ນ · ບໍ່ມີ PO'
          : 'PO $po · ${l['qty']} × ${l['unitCost']} $cur';
      out.add(Text(txt, style: TextStyle(color: p.mut, fontSize: 12)));
    }
    final tot = c['total'];
    if (tot is Map && tot.isNotEmpty) {
      out.add(Text(
          'ລວມ ${tot.entries.map((e) => '${e.value is num ? (e.value as num).toStringAsFixed(2) : e.value} ${e.key}').join(' + ')}',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)));
    }
    return out;
  }

  Future<void> _addPart() async {
    if (_branchId == null) {
      toastMsg(context, "ກະລຸນາເລືອກສາຂາກ່ອນ");
      return;
    }
    await _atmLoad;
    if (!mounted) return;
    final row = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) => PickProductPage(
                branchId: _branchId,
                terminalType: pick(widget.terminal, ['typeName']),
                terminalTypeId: pick(widget.terminal, ['typeId']),
                terminal: widget.terminal,
                atm: _atmInfo)));
    if (row == null || !mounted) return;
    final id = pick(row, ['id', 'productId']);
    if (id.isEmpty) return;
    setState(() {
      _parts[id] = row;
      _qty[id] = (_qty[id] ?? 0) + 1;
    });
    _loadCost(id);
  }

  /// Scan product barcodes: +1 per scan, only for parts that fit this terminal + ATM model
  /// and have stock in the chosen branch (keeps scanning until back is pressed). // check this terminal
  Future<void> _scanPart() async {
    if (_branchId == null) {
      setState(() => _error = 'ເລືອກສາຂາທີ່ຈະຕັດສະຕັອກກ່ອນ');
      return;
    }
    while (mounted) {
      final raw = await Navigator.push<String>(
          context, MaterialPageRoute(builder: (_) => const ScanBarcodePage()));
      if (raw == null || raw.trim().isEmpty || !mounted) return;
      final code = raw.trim();
      try {
        final r =
            await Api.get('/products/by-barcode/${Uri.encodeComponent(code)}');
        final id =
            r is Map && r['productId'] != null ? '${r['productId']}' : '';
        if (id.isEmpty) {
          if (mounted) toastMsg(context, 'ບໍ່ພົບສິນຄ້າ barcode: $code');
          continue;
        }
        final name = '${r['name'] ?? id}';
        final cp = await Api.get(
            '/repair/parts?barcode=${Uri.encodeQueryComponent(_barcode)}&atmId=${Uri.encodeQueryComponent(_atm)}&branchId=${Uri.encodeQueryComponent('$_branchId')}');
        final fit = (cp is Map ? asList(cp['parts']) : <Map<String, dynamic>>[])
            .where((e) => '${e['id']}' == id)
            .toList();
        if (!mounted) return;
        if (fit.isEmpty) {
          toastMsg(context, '$name ບໍ່ກົງກັບ Terminal / ຮຸ່ນຕູ້ນີ້');
          continue;
        }
        final stock = num.tryParse('${fit.first['stock']}') ?? 0;
        final next = (_qty[id] ?? 0) + 1;
        if (next > stock) {
          toastMsg(context, 'ສະຕັອກບໍ່ພໍ: $name (ມີ $stock)');
          continue;
        }
        setState(() {
          _parts[id] = Map<String, dynamic>.from(fit.first);
          _qty[id] = next;
        });
        _loadCost(id);
        toastMsg(context, '+1 $name');
      } catch (e) {
        if (mounted) setState(() => _error = '$e');
        return;
      }
    }
  }

  Future<void> _save() async {
    final used = _qty.entries.where((e) => e.value > 0).toList();
    if (used.isEmpty) {
      setState(() => _error = 'ກະລຸນາເລືອກອາໄຫຼ່ກ່ອນ');
      return;
    }
    if (used.isNotEmpty && _branchId == null) {
      setState(() => _error = 'ເລືອກສາຂາທີ່ຈະຕັດສະຕັອກກ່ອນ');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // NOTE: body field names are inferred from the route list; adjust here if the server complains.
      final r = await Api.post('/repair/cases', {
        'barcode': _barcode,
        if (_atm.isNotEmpty) 'atmId': _atm,
        'parts': [
          for (final e in used) {'productId': e.key, 'qty': e.value}
        ],
        if (_note.text.trim().isNotEmpty) 'remark': _note.text.trim(),
      });
      widget.onChanged?.call();
      if (!mounted) return;
      toastMsg(context, 'ສ້າງເຄດສ້ອມແລ້ວ');
      Navigator.pop(context, r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      appBar: AppBar(title: Text('ສ້າງເຄດສ້ອມ · $_barcode')),
      bottomNavigationBar: const ShellBar(),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(
          title: 'ອາໄຫຼ່ທີ່ໃຊ້',
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<dynamic>(
              key: ValueKey('br-${_branches.length}-$_branchId'),
              initialValue:
                  _branches.any((b) => b['id'] == _branchId) ? _branchId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'ຕັດສະຕັອກຈາກສາຂາ'),
              items: [
                for (final b in _branches)
                  DropdownMenuItem(
                      value: b['id'],
                      child: Text(pick(b, ['name', 'branchName', 'id']))),
              ],
              onChanged: (v) => setState(() => _branchId = v),
            ),
            const SizedBox(height: 8),
            if (_parts.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('ຍັງບໍ່ໄດ້ເລືອກອາໄຫຼ່',
                    style: TextStyle(color: p.mut),
                    textAlign: TextAlign.center),
              )
            else
              for (final id in _parts.keys) _partRow(id),
            const SizedBox(height: 8),
            if (_branchId == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text("ເລືອກສາຂາກ່ອນ ຈຶ່ງຈະເພີ່ມອາໄຫຼ່ໄດ້",
                    style: TextStyle(color: p.mut, fontSize: 12),
                    textAlign: TextAlign.center),
              ),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('ສະແກນ'),
                  onPressed: (_busy || _branchId == null) ? null : _scanPart,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('ເລືອກຈາກສິນຄ້າ'),
                  onPressed: (_busy || _branchId == null) ? null : _addPart,
                ),
              ),
            ]),
          ]),
        ),
        AppCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
                controller: _note,
                decoration:
                    const InputDecoration(labelText: 'ໝາຍເຫດ (ບໍ່ບັງຄັບ)')),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, style: TextStyle(color: p.bad))),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('ສ້າງເຄດສ້ອມ'),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _partRow(String id) {
    final p = pal(context);
    final r = _parts[id]!;
    final stock = pick(r, ['stock', 'qty', 'balance', 'available']);
    final q = _qty[id] ?? 1;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration:
          BoxDecoration(border: Border(bottom: BorderSide(color: p.bd))),
      child: Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(pick(r, ['name', 'productName', 'id'])),
            Text(
                [
                  pick(r, ['typeName', 'categoryName']),
                  if (stock.isNotEmpty) 'ສະຕັອກ $stock'
                ].where((e) => e.isNotEmpty).join('  ·  '),
                style: TextStyle(color: p.mut, fontSize: 12)),
            ..._costLines(id, p),
          ]),
        ),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: q > 1
              ? () {
                  setState(() => _qty[id] = q - 1);
                  _loadCost(id);
                }
              : null,
        ),
        Text('$q', style: const TextStyle(fontWeight: FontWeight.bold)),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () {
            final sn = num.tryParse(stock);
            if (sn != null && q + 1 > sn) {
              toastMsg(context, 'ສະຕັອກບໍ່ພໍ (ມີ $stock)');
              return;
            }
            setState(() => _qty[id] = q + 1);
            _loadCost(id);
          },
        ),
        IconButton(
          icon: Icon(Icons.delete_outline, color: p.bad),
          onPressed: () => setState(() {
            _parts.remove(id);
            _qty.remove(id);
          }),
        ),
      ]),
    );
  }
}

/// Product list filtered by  terminal type > ATM brand > ATM model.
/// Tap a row to pick it. Add / edit / delete use the normal product form.
class PickProductPage extends StatefulWidget {
  final String terminalType, terminalTypeId;
  final Map<String, dynamic> atm, terminal;
  final dynamic branchId;
  final bool pickerMode;
  const PickProductPage(
      {super.key,
      this.branchId,
      this.pickerMode = false,
      this.terminalType = '',
      this.terminalTypeId = '',
      this.atm = const {},
      this.terminal = const {}});
  @override
  State<PickProductPage> createState() => _PickProductPageState();
}

class _PickProductPageState extends State<PickProductPage> {
  // 0 = all, 1 = terminal type, 2 = + ATM brand, 3 = + ATM model
  late int _level = _modelLabel.isNotEmpty
      ? 3
      : _brandLabel.isNotEmpty
          ? 2
          : widget.terminalType.isNotEmpty
              ? 1
              : 0;
  final _q = TextEditingController();
  late Future<dynamic> _f = _load();

  final Map<String, num> _branchStock = {};
  String _part = '';
  bool get _hasBranch => widget.branchId != null;

  Future<dynamic> _load() async {
    debugPrint(
        '[PICK] NEW PickProductPage branchId=${widget.branchId} -> GET /products?limit=500 + stock call below');
    if (_hasBranch && widget.pickerMode) {
      try {
        final bal = asList(await Api.get(
            '/stock/balances?branchId=${Uri.encodeQueryComponent('${widget.branchId}')}&limit=2000'));
        _branchStock.clear();
        for (final b in bal) {
          _branchStock[pick(b, ['productId'])] =
              num0(pick(b, ['qtyOnHand', 'qty']));
        }
      } catch (_) {}
    } else if (_hasBranch) {
      try {
        final cp = await Api.get(
            '/repair/parts?barcode=${Uri.encodeQueryComponent(pick(widget.terminal, [
              'barcode'
            ]))}&atmId=${Uri.encodeQueryComponent(pick(widget.atm, [
              'atmId'
            ]))}&branchId=${Uri.encodeQueryComponent('${widget.branchId}')}');
        _branchStock.clear();
        for (final e
            in (cp is Map ? asList(cp['parts']) : <Map<String, dynamic>>[])) {
          _branchStock['${e['id']}'] = num0(e['stock']);
        }
      } catch (_) {}
    }
    return Api.get('/products?limit=500');
  }

  void _reload() => setState(() {
        _f = _load();
      });

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  static String _n(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9ກ-ໝ]'), '');

  late final String _type = _n(widget.terminalType);
  late final String _brandLabel =
      pick(widget.atm, ['atmType', 'atmBrand', 'brandName', 'brand']);
  // ATM model = ATM_VERSION column (atmVersion in the API)
  static const _atmModelKeys = [
    'atmVersion',
    'atm_version',
    'ATM_VERSION',
    'version',
    'atmModel',
    'atmModelName',
    'modelName',
    'model'
  ];
  late final String _modelLabel = pick(widget.atm, _atmModelKeys).isNotEmpty
      ? pick(widget.atm, _atmModelKeys)
      : pick(widget.terminal, ['atmVersion', 'atmModel', 'modelName', 'model']);
  // everything we know about the ATM's brand/model, normalised
  late final String _hay = _n([_brandLabel, _modelLabel].join(' '));

  bool _anyIn(String raw) {
    final toks =
        raw.split(RegExp(r'[,/;|]')).map(_n).where((e) => e.isNotEmpty);
    return toks.any((t) => _hay.contains(t));
  }

  /// model names of a product: models[] / modelNames[] / modelName / model
  String _models(Map<String, dynamic> m) {
    final out = <String>[];
    for (final k in ['models', 'modelNames']) {
      final v = m[k];
      if (v is List) {
        for (final e in v) {
          final t = e is Map ? pick(e, ['name', 'modelName']) : '$e';
          if (t.isNotEmpty && !out.contains(t)) out.add(t);
        }
      } else if (v is String && v.isNotEmpty) {
        out.add(v);
      }
    }
    final one = pick(m, ['modelName', 'model']);
    if (one.isNotEmpty && !out.contains(one)) out.add(one);
    return out.join(', ');
  }

  bool _ok(Map<String, dynamic> m) {
    if (_part.isNotEmpty &&
        (pick(m, ['partType']) == 'PARTIAL') != (_part == 'PARTIAL')) {
      return false;
    }
    if (_level >= 1 && _type.isNotEmpty) {
      final t = _n(pick(m, ['typeName']));
      if (t.isEmpty || !(t.contains(_type) || _type.contains(t))) return false;
    }
    // products with no brand / model set count as generic and always pass
    if (_level >= 2 && _brandLabel.isNotEmpty) {
      final b = pick(m, ['brandName']);
      if (b.trim().isNotEmpty && !_anyIn(b)) return false;
    }
    if (_level >= 3 && _modelLabel.isNotEmpty) {
      final md = _models(m);
      if (md.trim().isNotEmpty && !_anyIn(md)) return false;
    }
    final q = _q.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final text = [
        pick(m, ['name', 'productName']),
        pick(m, ['typeName']),
        pick(m, ['brandName']),
        _models(m),
        pick(m, ['code']),
      ].join(' ').toLowerCase();
      if (!text.contains(q)) return false;
    }
    return true;
  }

  /// Pre-fill the "add product" form from the terminal + ATM (all values can still be changed).
  /// Ids are resolved with loadOptions(), the same way the form builds its dropdowns.
  Future<Map<String, dynamic>> _autoFill() async {
    final init = <String, dynamic>{};
    dynamic find(List<Opt> opts, String name) {
      final nn = _n(name);
      if (nn.isEmpty) return null;
      for (final o in opts) {
        if (_n(o.value) == nn) return o.key;
      }
      return null;
    }

    // TYPE
    try {
      final types =
          await loadOptions('/terminal-types', 'typeId', const ['name']);
      dynamic t;
      if (widget.terminalTypeId.isNotEmpty) {
        for (final o in types) {
          if ('${o.key}' == widget.terminalTypeId) t = o.key;
        }
      }
      t ??= find(types, widget.terminalType) ??
          find(types, pick(widget.terminal, ['typeName']));
      if (t != null) init['typeId'] = t;
    } catch (_) {}

    // BRAND
    dynamic brandId;
    try {
      final brands = await loadOptions('/brands', 'id', const ['name']);
      brandId = find(brands, _brandLabel);
      if (brandId == null && _brandLabel.isNotEmpty) {
        final bn = _n(_brandLabel);
        for (final o in brands) {
          final nm = _n(o.value);
          if (nm.isNotEmpty && bn.contains(nm)) {
            brandId = o.key;
            break;
          }
        }
      }
      if (brandId != null) init['brandId'] = brandId;
    } catch (_) {}

    // MODEL(s): every model whose name appears in the ATM brand/model text
    try {
      if (_hay.isNotEmpty) {
        final models = await loadOptions('/models', 'id', const ['name']);
        final rows = asList(await Api.get('/models'));
        final brandOf = {
          for (final r in rows) _n(pick(r, ['name'])): pick(r, ['brandId'])
        };
        final ids = <dynamic>[];
        for (final o in models) {
          final nm = _n(o.value);
          if (nm.isEmpty) continue;
          final exact = _modelLabel.isNotEmpty && _n(_modelLabel) == nm;
          if (!exact && !(_modelLabel.isNotEmpty && _hay.contains(nm))) {
            continue;
          }
          final rb = brandOf[nm] ?? '';
          if (brandId != null && rb.isNotEmpty && rb != '$brandId') continue;
          ids.add(o.key);
        }
        if (ids.isNotEmpty) init['modelIds'] = ids;
      }
    } catch (_) {}
    return init;
  }

  Future<void> _add(CrudSpec spec) async {
    final init = await _autoFill();
    if (!mounted) return;
    final ok = await Navigator.push<bool>(context,
        MaterialPageRoute(builder: (_) => CrudForm(spec, initial: init)));
    if (ok == true) _reload();
  }

  String _imageUrl(Map<String, dynamic> m) {
    final v = pick(m, ['imageUrl', 'image', 'photo', 'img', 'picture']);
    if (v.isEmpty || v.startsWith('data:') || v.startsWith('http')) return v;
    final base = Api.baseUrl.replaceAll(RegExp(r'/+$'), '');
    return '$base${v.startsWith('/') ? '' : '/'}$v';
  }

  Widget _thumb(BuildContext context, String url) {
    final p = pal(context);
    final fallback = Container(
      width: 48,
      height: 48,
      decoration:
          BoxDecoration(color: p.bd, borderRadius: BorderRadius.circular(8)),
      child: Icon(Icons.settings_input_component_outlined, color: p.mut),
    );
    if (url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(url,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          width: 48,
          height: 48,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback),
    );
  }

  Widget _info(BuildContext context, String k, String v) {
    final p = pal(context);
    return Text('$k: ${v.isEmpty ? '-' : v}',
        style: TextStyle(color: p.mut, fontSize: 13));
  }

  Widget _chip(int lv, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _level == lv,
          onSelected: (_) => setState(() => _level = lv),
        ),
      );

  Widget _tile(BuildContext context, Map<String, dynamic> m, CrudSpec? spec,
      bool canEdit) {
    final pid = pick(m, ['id', 'productId']);
    final branchQty = _branchStock[pid] ?? 0;
    final soldOut = _hasBranch && branchQty <= 0;
    final stock =
        _hasBranch ? fmtNum(branchQty.toDouble()) : pick(m, ['stock', 'qty']);
    return cardBox(
      context,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        isThreeLine: true,
        leading: _thumb(context, _imageUrl(m)),
        title: Text(pick(m, ['name', 'productName', 'id']),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _info(context, 'ປະເພດ', pick(m, ['typeName'])),
          _info(context, 'Brand', pick(m, ['brandName'])),
          _info(context, 'Model', _models(m)),
        ]),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (stock.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(stock,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          if (canEdit && !widget.pickerMode) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 20),
              tooltip: 'ແກ້ໄຂ',
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                final ok = await Navigator.push<bool>(context,
                    MaterialPageRoute(builder: (_) => CrudForm(spec!, row: m)));
                if (ok == true) _reload();
              },
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              tooltip: 'ລຶບ',
              visualDensity: VisualDensity.compact,
              onPressed: () async {
                if (await confirmDelete(context, spec!, m)) _reload();
              },
            ),
          ],
        ]),
        enabled: soldOut == false,
        onTap: soldOut ? null : () => Navigator.pop(context, m),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final spec = crudSpec('prod');
    final canEdit = spec != null && spec.canWrite;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ເລືອກອາໄຫຼ່ / ສິນຄ້າ'),
        actions: [
          if (canEdit && !widget.pickerMode)
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('ເພີ່ມ'),
              onPressed: () => _add(spec),
            ),
        ],
      ),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
          child: Row(children: [
            _chip(0, 'ທັງໝົດ'),
            for (final e in const {
              'FULL': 'ອາໄຫຼ່ເຕັມ',
              'PARTIAL': 'ອາໄຫຼ່ຍ່ອຍ'
            }.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(e.value),
                  selected: _part == e.key,
                  onSelected: (v) => setState(() => _part = v ? e.key : ''),
                ),
              ),
            if (widget.terminalType.isNotEmpty) _chip(1, widget.terminalType),
            if (_brandLabel.isNotEmpty) _chip(2, '› $_brandLabel'),
            if (_modelLabel.isNotEmpty) _chip(3, '› $_modelLabel'),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'ຄົ້ນຫາ',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () => setState(_q.clear),
              ),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder(
            future: _f,
            builder: (c, s) {
              if (s.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (s.hasError) return ErrorView(s.error!, _reload);
              final items = asList(s.data).where(_ok).toList();
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: items.isEmpty
                    ? ListView(children: [
                        const SizedBox(height: 120),
                        Center(
                            child: Text('ບໍ່ມີລາຍການ',
                                style: TextStyle(color: p.mut))),
                      ])
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: items.length,
                        itemBuilder: (_, i) =>
                            _tile(context, items[i], spec, canEdit),
                      ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

/// Parts installed in / removed from this terminal (GET /terminals/<barcode> -> installs).
List<Widget> _installsSection(BuildContext c, Map<String, dynamic> m) {
  final rows = asList(m['installs']);
  if (rows.isEmpty) return const <Widget>[];
  return <Widget>[
    const SizedBox(height: 12),
    AppCard(
      title: 'ອາໄຫຼ່ທີ່ຕິດຕັ້ງ (${rows.length})',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      pick(r, ['productName']).isNotEmpty
                          ? pick(r, ['productName'])
                          : pick(r, ['serialNo', 'productId']),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                      [
                        if (pick(r, ['serialNo']).isNotEmpty)
                          'S/N ${pick(r, ['serialNo'])}',
                        pick(r, ['action']),
                        pick(r, ['userName']),
                        pick(r, ['logDate']),
                      ].where((e) => e.isNotEmpty).join(' · '),
                      style: TextStyle(
                          fontSize: 12, color: Theme.of(c).hintColor)),
                ],
              ),
            ),
        ],
      ),
    ),
  ];
}

String _actTitle(List<Map<String, dynamic>> rows, int i) {
  final st = pick(rows[i], ['status']);
  final atm = pick(rows[i], ['atmId']);
  if (atm.isNotEmpty) return '$st  ·  ATM $atm';
  if (i + 1 < rows.length &&
      pick(rows[i + 1], ['status']).toLowerCase() == 'in use' &&
      pick(rows[i + 1], ['atmId']).isNotEmpty) {
    return '$st  ·  ອອກຈາກ ATM ${pick(rows[i + 1], ['atmId'])}';
  }
  return st;
}

List<Widget> _activitySection(BuildContext c, Map<String, dynamic> m) {
  final rows = asList(m['activities']);
  if (rows.isEmpty) return const <Widget>[];
  String fmt(String raw) {
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
    final l = d.toLocal();
    String t(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${t(l.month)}-${t(l.day)} ${t(l.hour)}:${t(l.minute)}';
  }

  final shown = rows.length > 8 ? rows.sublist(0, 8) : rows;
  final hint = TextStyle(fontSize: 12, color: Theme.of(c).hintColor);
  return <Widget>[
    const SizedBox(height: 12),
    AppCard(
      title: 'ປະຫວັດການໃຊ້ (${rows.length})',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < shown.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_actTitle(rows, i),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                      [
                        fmt(pick(rows[i], ['activityDate'])),
                        pick(rows[i], ['remark']),
                      ].where((e) => e.isNotEmpty).join(' · '),
                      style: hint),
                ],
              ),
            ),
          if (rows.length > shown.length)
            Text('ເບິ່ງທັງໝົດໃນປຸ່ມ ປະຫວັດ', style: hint),
        ],
      ),
    ),
  ];
}

Future<String?> askOldStatus(BuildContext context, String message, String old) {
  var sel = kMA;
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setS) => AlertDialog(
        title: const Text('ຢືນຢັນການປ່ຽນ Terminal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: sel,
              decoration: InputDecoration(labelText: '$old  →'),
              items: [
                for (final s in [kMA, kReady, 'No Use', 'Removed'])
                  DropdownMenuItem(value: s, child: Text(s)),
              ],
              onChanged: (v) => setS(() => sel = v ?? sel),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('ຍົກເລີກ')),
          FilledButton(
              onPressed: () => Navigator.pop(c, sel),
              child: const Text('ຢືນຢັນ')),
        ],
      ),
    ),
  );
}
