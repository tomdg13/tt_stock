import 'package:flutter/material.dart';
import 'api.dart';
import 'widgets.dart';

const _labels = {
  'INSTALLED': 'ຕິດແລ້ວ',
  'NOT_INSTALLED': 'ບໍ່ທັນຕິດ',
  'REPAIR': 'ແກ້ໄຂ',
};

const _colors = {
  'INSTALLED': Colors.green,
  'NOT_INSTALLED': Colors.red,
  'REPAIR': Colors.amber,
};

class PartStatusChip extends StatelessWidget {
  final Map<String, dynamic> t;
  final String atmId;
  final VoidCallback onChanged;
  const PartStatusChip(this.t,
      {super.key, required this.atmId, required this.onChanged});

  Future<void> _save(BuildContext context, String status) async {
    final messenger = ScaffoldMessenger.of(context);
    final barcode = pick(t, ['barcode']);
    try {
      await Api.put(
          '/atms/${Uri.encodeComponent(atmId)}/parts/${Uri.encodeComponent(barcode)}/status',
          {'status': status});
      messenger.showSnackBar(const SnackBar(content: Text('ບັນທຶກແລ້ວ')));
      onChanged();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    var status = pick(t, ['partStatus']);
    if (_labels.containsKey(status) == false) {
      status = pick(t, ['state']).toLowerCase() == 'ma' ? 'REPAIR' : 'INSTALLED';
    }
    final color = _colors[status] ?? Colors.grey;
    return PopupMenuButton<String>(
      enabled: Api.can('ATM_MANAGE'),
      tooltip: 'ປ່ຽນສະຖານະ',
      onSelected: (v) => _save(context, v),
      itemBuilder: (_) => [
        for (final e in _labels.entries)
          PopupMenuItem(value: e.key, child: Text(e.value)),
      ],
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.18),
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(_labels[status] ?? status,
            style: const TextStyle(fontSize: 12)),
      ),
    );
  }
}
