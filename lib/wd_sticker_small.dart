import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:barcode/barcode.dart' as bwb;
import 'package:pdf/pdf.dart' as bpdf;
import 'package:pdf/widgets.dart' as bw;
import 'package:printing/printing.dart' show PdfGoogleFonts;

/// 48 mm wide sticker for the 58 mm P10 roll. Large Lao text, no addresses.
Future<Uint8List> buildWithdrawalStickerSmall(Map<String, dynamic> w,
    {bool back = false}) async {
  String g(String k) => w[k] == null ? '' : '${w[k]}';
  final reg =
      bw.Font.ttf(await rootBundle.load('assets/fonts/Phetsarath-OT.ttf'));
  final bold =
      bw.Font.ttf(await rootBundle.load('assets/fonts/Phetsarath-OT-Bold.ttf'));
  final latin = await PdfGoogleFonts.notoSansRegular();
  final latinBold = await PdfGoogleFonts.notoSansBold();
  final no = g('withdrawNo').isEmpty ? g('id') : g('withdrawNo');
  final d = DateTime.tryParse(g('createdAt'))?.toLocal();
  String t2(int n) => n.toString().padLeft(2, '0');
  final date = d == null ? '' : '${d.year}-${t2(d.month)}-${t2(d.day)}';
  final from0 = g('branchName');
  final to0 = g('requestBranchName').isEmpty ? from0 : g('requestBranchName');
  final fromName = back ? to0 : from0;
  final toName = back ? from0 : to0;
  final fromTel = back ? g('receiverPhone') : g('senderPhone');
  final toTel = back ? g('senderPhone') : g('receiverPhone');
  final fromAddr = back ? g('toAddress') : g('fromAddress');
  final toAddr = back ? g('fromAddress') : g('toAddress');
  final items = w['items'] is List ? (w['items'] as List) : const [];
  const mm = bpdf.PdfPageFormat.mm;

  bw.TextStyle st(double s, {bool b = false}) => bw.TextStyle(
      font: b ? bold : reg, fontFallback: [b ? latinBold : latin], fontSize: s);

  bw.Widget party(String label, String name, String addr, String tel) =>
      bw.Column(crossAxisAlignment: bw.CrossAxisAlignment.start, children: [
        bw.Text(label, style: st(11)),
        bw.Text(name, style: st(16, b: true)),
        if (addr.isNotEmpty)
          for (final part in addr.split('|'))
            if (part.trim().isNotEmpty) bw.Text(part.trim(), style: st(12)),
        if (tel.isNotEmpty) bw.Text(tel, style: st(15, b: true)),
        bw.SizedBox(height: 3),
        bw.Divider(thickness: 0.6, height: 4),
      ]);

  final doc = bw.Document();
  doc.addPage(bw.Page(
    pageFormat:
        const bpdf.PdfPageFormat(48 * mm, 150 * mm, marginAll: 0.5 * mm),
    build: (_) =>
        bw.Column(crossAxisAlignment: bw.CrossAxisAlignment.stretch, children: [
      bw.Text(no, style: st(17, b: true)),
      bw.Text('${back ? 'ສົ່ງຄືນ' : 'ສົ່ງໄປ'}   $date', style: st(11)),
      bw.Divider(thickness: 0.6, height: 5),
      party('ຈາກ', fromName, fromAddr, fromTel),
      party('ຫາ', toName, toAddr, toTel),
      bw.Text('ລາຍການ', style: st(11)),
      for (final it in items.take(12))
        bw.Row(children: [
          bw.Expanded(
              child: bw.Text(
                  '${(it is Map ? (it['productName'] ?? it['name'] ?? it['description'] ?? '') : '')}'
                      .replaceAll('\\', ' '),
                  maxLines: 1,
                  overflow: bw.TextOverflow.clip,
                  style: st(9))),
          bw.Text(' x${(it is Map ? (it['qty'] ?? it['quantity'] ?? '') : '')}',
              style: st(10, b: true)),
        ]),
      if (items.length > 12)
        bw.Text('ແລະອີກ ${items.length - 12} ລາຍການ', style: st(11)),
      bw.SizedBox(height: 4),
      bw.Center(
          child: bw.BarcodeWidget(
              barcode: bwb.Barcode.code128(),
              data: no,
              width: 47 * mm,
              height: 12 * mm,
              drawText: false)),
    ]),
  ));
  return doc.save();
}
