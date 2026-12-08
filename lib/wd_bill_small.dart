import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart' as bpdf;
import 'package:pdf/widgets.dart' as bw;
import 'package:printing/printing.dart' show PdfGoogleFonts;

/// 48 mm wide withdrawal bill for the 58 mm P10 roll.
Future<Uint8List> buildWithdrawalBillSmall(Map<String, dynamic> w) async {
  String g(List<String> ks) {
    for (final k in ks) {
      final v = w[k];
      if (v != null && '$v'.isNotEmpty) return '$v';
    }
    return '';
  }

  final reg =
      bw.Font.ttf(await rootBundle.load('assets/fonts/Phetsarath-OT.ttf'));
  final bold =
      bw.Font.ttf(await rootBundle.load('assets/fonts/Phetsarath-OT-Bold.ttf'));
  final latin = await PdfGoogleFonts.notoSansRegular();
  final latinBold = await PdfGoogleFonts.notoSansBold();
  bw.TextStyle st(double s, {bool b = false}) => bw.TextStyle(
      font: b ? bold : reg, fontFallback: [b ? latinBold : latin], fontSize: s);

  final no = g(['withdrawNo', 'id']);
  final d = DateTime.tryParse(g(['createdAt']))?.toLocal();
  String t2(int n) => n.toString().padLeft(2, '0');
  final date = d == null
      ? ''
      : '${d.year}-${t2(d.month)}-${t2(d.day)} ${t2(d.hour)}:${t2(d.minute)}';
  final items = w['items'] is List ? (w['items'] as List) : const [];
  const mm = bpdf.PdfPageFormat.mm;

  bw.Widget kv(String k, String v) => v.isEmpty
      ? bw.SizedBox()
      : bw.Padding(
          padding: const bw.EdgeInsets.only(bottom: 2),
          child: bw.Column(
              crossAxisAlignment: bw.CrossAxisAlignment.start,
              children: [
                bw.Text(k, style: st(10)),
                bw.Text(v, style: st(14, b: true)),
              ]));

  final doc = bw.Document();
  doc.addPage(bw.Page(
    pageFormat:
        const bpdf.PdfPageFormat(48 * mm, 170 * mm, marginAll: 0.5 * mm),
    build: (_) =>
        bw.Column(crossAxisAlignment: bw.CrossAxisAlignment.stretch, children: [
      bw.Center(child: bw.Text('ໃບເບີກອາໄຫຼ່', style: st(16, b: true))),
      bw.Center(child: bw.Text(no, style: st(15, b: true))),
      bw.Divider(thickness: 0.6, height: 6),
      kv('ວັນທີ', date),
      kv('ສາຂາ', g(['branchName'])),
      kv('ຜູ້ບັນທຶກ', g(['userName', 'createdBy', 'requestedBy'])),
      kv('ສະຖານະ', g(['statusText', 'statusName', 'status'])),
      kv('ຕູ້ ATM', g(['atmId'])),
      kv('Terminal', g(['barcode', 'terminalBarcode', 'terminal'])),
      bw.Divider(thickness: 0.6, height: 6),
      bw.Text('ລາຍການອາໄຫຼ່ທີ່ເບີກ', style: st(11)),
      for (final it in items.take(15))
        bw.Padding(
            padding: const bw.EdgeInsets.only(top: 2),
            child: bw.Row(children: [
              bw.Expanded(
                  child: bw.Text(
                      '${it is Map ? (it['productName'] ?? it['name'] ?? it['description'] ?? '') : ''}'
                          .replaceAll('\n', ' '),
                      maxLines: 1,
                      overflow: bw.TextOverflow.clip,
                      style: st(9))),
              bw.Text(
                  ' x${it is Map ? (it['qty'] ?? it['quantity'] ?? '') : ''}',
                  style: st(10, b: true)),
            ])),
      if (items.length > 15)
        bw.Text('ແລະອີກ ${items.length - 15} ລາຍການ', style: st(12)),
      bw.SizedBox(height: 24),
      bw.Text('ຜູ້ເບີກ ......................', style: st(12)),
      bw.SizedBox(height: 22),
      bw.Text('ຜູ້ອະນຸມັດ ..................', style: st(12)),
      bw.SizedBox(height: 14),
    ]),
  ));
  return doc.save();
}
