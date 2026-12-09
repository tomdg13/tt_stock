import 'package:flutter/material.dart';
import 'api.dart';
import 'receive_home.dart' show openPoByNo;
import 'theme.dart';
import 'widgets.dart';

/// Choose a stock count, then open the PO table with its quantities.
Future<void> openPoCountCompare(BuildContext context, Set<String> pos) async {
  try {
    final audits = asList(await Api.get('/stock/audits?limit=100'));
    if (!context.mounted) return;
    final a = await showDialog<Map>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('ເລືອກການນັບ'),
        children: [
          for (final x in audits)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, x),
              child:
                  Text('${x['countNo']} · ${x['branchName']} · ${x['status']}'),
            ),
        ],
      ),
    );
    if (a == null) return;
    final d = await Api.get('/stock/audits/${a['id']}');
    final lines = (d['lines'] ?? d['data']['lines']) as List;
    if (!context.mounted) return;
    final l = pos.toList();
    await openPoByNo(context, l.first,
        startMode: 2,
        lockMode: true,
        more: l.sublist(1),
        countLines: {for (final x in lines) '${x['productId']}': x});
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
  }
}
