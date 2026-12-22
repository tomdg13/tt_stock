import 'package:flutter/material.dart';
import 'terminal_fix_docs.dart';

/// "ແຈ້ງເສຍ" on the terminal page.
/// In Use: 1) fix at the branch (withdraw parts), 2) swap + send the broken one to HQ.
/// MA: send to HQ with documents.
Future<void> showFaultMenu(
  BuildContext context, {
  required String barcode,
  required bool isMa,
  required VoidCallback onBill,
  required VoidCallback onChange,
  required VoidCallback onSent,
}) async {
  final pick = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('ແຈ້ງເສຍ $barcode',
                style: const TextStyle(fontSize: 18)),
          ),
        ),
        if (isMa)
          ListTile(
            leading: const Icon(Icons.move_to_inbox_outlined),
            title: const Text('ສົ່ງ HQ'),
            subtitle: const Text('Terminal ເປັນ MA ແລ້ວ: ແນບຮູບ ແລະ ສົ່ງມາ HQ'),
            onTap: () => Navigator.pop(c, 'send'),
          )
        else ...[
          ListTile(
            leading: const Icon(Icons.build_outlined),
            title: const Text('ແປງເອງທີ່ສາຂາ (ເສຍເລັກນ້ອຍ)'),
            subtitle: const Text('ເບີກອາໄຫຼ່ຈາກສະຕັອກສາຂາດ້ວຍໃບເບີກ'),
            onTap: () => Navigator.pop(c, 'bill'),
          ),
          ListTile(
            leading: const Icon(Icons.swap_horiz),
            title: const Text('ສົ່ງ HQ ແລະ ປ່ຽນໂຕໃໝ່ (ເສຍຫຼາຍ)'),
            subtitle: const Text(
                'ປ່ຽນ terminal ໂຕສຳຮອງໃສ່ຕູ້ກ່ອນ. ໂຕເສຍຈະເປັນ MA ແລ້ວສົ່ງ HQ ໄດ້ ໃນເມນູສ້ອມແປງ'),
            onTap: () => Navigator.pop(c, 'change'),
          ),
        ],
      ]),
    ),
  );
  if (pick == null || context.mounted == false) return;
  if (pick == 'bill') {
    onBill();
  } else if (pick == 'change') {
    onChange();
  } else if (pick == 'send') {
    final ok = await openSendHq(context, barcode);
    if (ok) onSent();
  }
}
