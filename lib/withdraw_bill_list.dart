import 'package:flutter/material.dart';
import 'api.dart';
import 'withdraw_bill.dart';
import 'withdraw_page.dart';

/// ລາຍການໃບເບີກ of one terminal (GET /withdrawals, filtered by barcode).
/// The ສ້າງໃບເບີກ button opens a new withdrawal for this terminal;
/// saving it opens its bill and the list reloads.
/// Views: list (cards) or table. Search, branch, date range, status tiles, sort.
class _StepTile {
  final String key, label;
  final IconData icon;
  const _StepTile(this.key, this.label, this.icon);
}

const _kTiles = <_StepTile>[
  _StepTile('s2', 'ອັບເອກະສານ', Icons.upload_file),
  _StepTile('s3', 'ລໍຖ້າອະນຸມັດ', Icons.hourglass_top_outlined),
  _StepTile('s4s', 'ສົ່ງອາໄຫຼ່', Icons.local_shipping_outlined),
  _StepTile('s4', 'ຮັບເຄື່ອງ', Icons.inventory_2_outlined),
  _StepTile('s5', 'ຕິດຕັ້ງ', Icons.build_outlined),
  _StepTile('s6', 'ສົ່ງຄືນ', Icons.undo),
  _StepTile('s7', 'HQ ຮັບຄືນ', Icons.move_to_inbox_outlined),
  _StepTile('closed', 'ປິດເຄດ', Icons.task_alt),
  _StepTile('rej', 'ບໍ່ອະນຸມັດ', Icons.cancel_outlined),
];

const _kSortLabels = <String, String>{
  'date': 'ວັນທີ',
  'no': 'ເລກທີ',
  'stage': 'ຂັ້ນ/ສະຖານະ',
  'branch': 'ສາຂາ',
  'barcode': 'Terminal',
  'atm': 'ATM',
  'items': 'ຈຳນວນລາຍການ',
};

const _kGroupOrder = <String, int>{
  's2': 0,
  's3': 1,
  's4s': 2,
  's4': 3,
  's5': 4,
  's6': 5,
  's7': 6,
  'closed': 7,
  'rej': 8,
};

class WithdrawBillListPage extends StatefulWidget {
  final String barcode, atmId, highlightNo;
  const WithdrawBillListPage(
      {super.key, this.barcode = '', this.atmId = '', this.highlightNo = ''});
  @override
  State<WithdrawBillListPage> createState() => _WithdrawBillListPageState();
}

class _WithdrawBillListPageState extends State<WithdrawBillListPage> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  final TextEditingController _qc = TextEditingController();
  final GlobalKey _hlKey = GlobalKey();
  bool _scrolled = false;

  String _filter = ''; // status tile
  String _q = ''; // search text
  String _branch = ''; // branch filter
  DateTimeRange? _range; // created-date filter
  int _view = 0; // 0 = list, 1 = table, 2 = group
  String _groupBy = 'status';
  String _sortKey = 'date';
  bool _asc = false;

  @override
  void dispose() {
    _qc.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final d = await Api.get('/withdrawals');
    final out = <Map<String, dynamic>>[];
    if (d is List) {
      for (final w in d) {
        if (w is! Map) continue;
        if (widget.barcode.isNotEmpty &&
            '${w['barcode'] ?? ''}' != widget.barcode) {
          continue;
        }
        if (widget.atmId.isNotEmpty && '${w['atmId'] ?? ''}' != widget.atmId) {
          continue;
        }
        out.add(Map<String, dynamic>.from(w));
      }
    }
    return out;
  }

  // ---------------------------------------------------------------------
  // Status helpers
  // ---------------------------------------------------------------------
  static String _group(Map<String, dynamic> w) {
    final st = '${w['status'] ?? ''}';
    final sg = int.tryParse('${w['stage'] ?? ''}') ?? 0;
    if (st == 'closed') return 'closed';
    if (st == 'requested') {
      if (sg == 3) return 's3';
      return '${w['rejectNote'] ?? ''}'.isNotEmpty ? 'rej' : 's2';
    }
    if (sg == 4 && '${w['shippedAt'] ?? ''}'.isEmpty) return 's4s';
    if (sg >= 4 && sg <= 7) return 's$sg';
    return 'other';
  }

  static int _stageOf(Map<String, dynamic> w) =>
      int.tryParse('${w['stage'] ?? ''}') ?? 0;

  /// Status label + colour (shared by the list chip and the table cell).
  (String, Color) _stat(Map<String, dynamic> w) {
    final st = '${w['status'] ?? ''}';
    final sg = _stageOf(w);
    final hasReject = '${w['rejectNote'] ?? ''}'.isNotEmpty;
    if (st == 'closed') return ('ປິດເຄດ', Colors.green);
    if (st == 'requested' && sg == 3) return ('ລໍຖ້າອະນຸມັດ', Colors.orange);
    if (st == 'requested') {
      return hasReject
          ? ('ບໍ່ອະນຸມັດ', Colors.red)
          : ('ອັບເອກະສານ', Colors.grey);
    }
    if (sg == 4 && '${w['shippedAt'] ?? ''}'.isEmpty) {
      return ('ສົ່ງອາໄຫຼ່', Colors.teal);
    }
    if (sg == 4) return ('ຮັບເຄື່ອງ', Colors.blue);
    if (sg == 5) return ('ຕິດຕັ້ງ', Colors.blue);
    if (sg == 6) return ('ສົ່ງຄືນ', Colors.blue);
    if (sg == 7) return ('HQ ຮັບຄືນ', Colors.deepPurple);
    return ('ເປີດຢູ່', Colors.grey);
  }

  Widget _docChip(Map<String, dynamic> w) {
    final s = _stat(w);
    return Chip(
      label: Text(s.$1, style: const TextStyle(fontSize: 12)),
      backgroundColor: s.$2.withValues(alpha: 0.15),
      side: BorderSide(color: s.$2),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
    );
  }

  // ---------------------------------------------------------------------
  // Filtering + sorting
  // ---------------------------------------------------------------------
  static DateTime? _created(Map<String, dynamic> w) =>
      DateTime.tryParse('${w['createdAt'] ?? ''}')?.toLocal();

  bool _match(Map<String, dynamic> w) {
    if (_filter.isNotEmpty && _group(w) != _filter) return false;
    if (_branch.isNotEmpty && '${w['branchName'] ?? ''}' != _branch) {
      return false;
    }
    if (_range != null) {
      final d = _created(w);
      if (d == null) return false;
      final from =
          DateTime(_range!.start.year, _range!.start.month, _range!.start.day);
      final to = DateTime(_range!.end.year, _range!.end.month, _range!.end.day)
          .add(const Duration(days: 1));
      if (d.isBefore(from) || !d.isBefore(to)) return false;
    }
    if (_q.isNotEmpty) {
      final hay = [
        w['withdrawNo'],
        w['id'],
        w['barcode'],
        w['atmId'],
        w['branchName'],
        w['createdBy'],
      ].map((e) => '${e ?? ''}'.toLowerCase()).join(' ');
      if (!hay.contains(_q.toLowerCase())) return false;
    }
    return true;
  }

  static int _count(Map<String, dynamic> w) =>
      w['items'] is List ? (w['items'] as List).length : 0;

  int _cmp(Map<String, dynamic> a, Map<String, dynamic> b) {
    int r;
    if (_sortKey == 'no') {
      r = '${a['withdrawNo'] ?? a['id']}'
          .compareTo('${b['withdrawNo'] ?? b['id']}');
    } else if (_sortKey == 'branch') {
      r = '${a['branchName'] ?? ''}'.compareTo('${b['branchName'] ?? ''}');
    } else if (_sortKey == 'barcode') {
      r = '${a['barcode'] ?? ''}'.compareTo('${b['barcode'] ?? ''}');
    } else if (_sortKey == 'atm') {
      r = '${a['atmId'] ?? ''}'.compareTo('${b['atmId'] ?? ''}');
    } else if (_sortKey == 'items') {
      r = _count(a).compareTo(_count(b));
    } else if (_sortKey == 'stage') {
      r = (_kGroupOrder[_group(a)] ?? 9)
          .compareTo(_kGroupOrder[_group(b)] ?? 9);
    } else {
      final da = _created(a)?.millisecondsSinceEpoch ?? 0;
      final db = _created(b)?.millisecondsSinceEpoch ?? 0;
      r = da.compareTo(db);
    }
    if (r == 0) {
      final ia = int.tryParse('${a['id']}') ?? 0;
      final ib = int.tryParse('${b['id']}') ?? 0;
      r = ia.compareTo(ib);
    }
    return _asc ? r : -r;
  }

  bool get _anyFilter =>
      _filter.isNotEmpty ||
      _q.isNotEmpty ||
      _branch.isNotEmpty ||
      _range != null;

  void _clearFilters() {
    _qc.clear();
    setState(() {
      _filter = '';
      _q = '';
      _branch = '';
      _range = null;
    });
  }

  static String _d(DateTime d) {
    String t(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${t(d.month)}-${t(d.day)}';
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _range,
    );
    if (r != null && mounted) setState(() => _range = r);
  }

  // ---------------------------------------------------------------------
  // Widgets
  // ---------------------------------------------------------------------
  Widget _tile(_StepTile t, int n) {
    final cs = Theme.of(context).colorScheme;
    final on = _filter == t.key;
    final c = on ? cs.primary : cs.onSurface;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _filter = on ? '' : t.key),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
            color: on ? cs.primaryContainer : null,
            borderRadius: BorderRadius.circular(8)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Badge(
            isLabelVisible: t.key == 'closed' ? false : n > 0,
            label: Text('$n'),
            child: Icon(t.icon, size: 28, color: c),
          ),
          const SizedBox(height: 4),
          Text(t.label,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: c)),
        ]),
      ),
    );
  }

  Widget _tiles(List<Map<String, dynamic>> all) {
    final cnt = <String, int>{};
    for (final w in all) {
      final g = _group(w);
      cnt[g] = (cnt[g] ?? 0) + 1;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
              child: Text('ສະຖານະໃບເບີກ',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          TextButton(
              onPressed:
                  _filter.isEmpty ? null : () => setState(() => _filter = ''),
              child: const Text('ເບິ່ງທັງໝົດ ›')),
        ]),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final t in _kTiles)
              SizedBox(width: 84, child: _tile(t, cnt[t.key] ?? 0)),
          ]),
        ),
      ]),
    );
  }

  Widget _toolbar(List<Map<String, dynamic>> all, int shown) {
    final mut = Theme.of(context).hintColor;
    final branches = <String>{
      for (final w in all)
        if ('${w['branchName'] ?? ''}'.isNotEmpty) '${w['branchName']}'
    }.toList()
      ..sort();
    final branchVal = branches.contains(_branch) ? _branch : '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          controller: _qc,
          decoration: InputDecoration(
            isDense: true,
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.search),
            hintText: 'ຄົ້ນຫາ: ເລກໃບເບີກ, Terminal, ATM, ສາຂາ',
            suffixIcon: _q.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _qc.clear();
                      setState(() => _q = '');
                    }),
          ),
          onChanged: (v) => setState(() => _q = v.trim()),
        ),
        const SizedBox(height: 6),
        Wrap(
            spacing: 8,
            runSpacing: 0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Text('ລຽງ: ', style: TextStyle(color: mut)),
                DropdownButton<String>(
                  value: _sortKey,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final e in _kSortLabels.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _sortKey = v ?? 'date'),
                ),
                IconButton(
                  tooltip: _asc
                      ? 'ນ້ອຍ → ໃຫຍ່ / ເກົ່າ → ໃໝ່'
                      : 'ໃຫຍ່ → ນ້ອຍ / ໃໝ່ → ເກົ່າ',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(_asc ? Icons.arrow_upward : Icons.arrow_downward),
                  onPressed: () => setState(() => _asc = !_asc),
                ),
              ]),
              if (_view == 2)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('ຈັດກຸ່ມ: ', style: TextStyle(color: mut)),
                  DropdownButton<String>(
                    value: _groupBy,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 'status', child: Text('ສະຖານະ')),
                      DropdownMenuItem(value: 'branch', child: Text('ສາຂາ')),
                      DropdownMenuItem(
                          value: 'barcode', child: Text('Terminal')),
                      DropdownMenuItem(value: 'atm', child: Text('ATM')),
                      DropdownMenuItem(value: 'month', child: Text('ເດືອນ')),
                    ],
                    onChanged: (v) => setState(() => _groupBy = v ?? 'status'),
                  ),
                ]),
              if (branches.length > 1)
                DropdownButton<String>(
                  value: branchVal,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('ທຸກສາຂາ')),
                    for (final b in branches)
                      DropdownMenuItem(value: b, child: Text(b)),
                  ],
                  onChanged: (v) => setState(() => _branch = v ?? ''),
                ),
              InputChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(_range == null
                    ? 'ຊ່ວງວັນທີ'
                    : '${_d(_range!.start)} → ${_d(_range!.end)}'),
                onPressed: _pickRange,
                onDeleted:
                    _range == null ? null : () => setState(() => _range = null),
              ),
            ]),
        Row(children: [
          Expanded(
              child: Text('$shown / ${all.length} ລາຍການ',
                  style: TextStyle(color: mut))),
          if (_anyFilter)
            TextButton(
                onPressed: _clearFilters, child: const Text('ລ້າງຕົວກອງ')),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(
                  value: 0, icon: Icon(Icons.view_list), tooltip: 'ລາຍການ'),
              ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.table_chart_outlined),
                  tooltip: 'ຕາຕະລາງ'),
              ButtonSegment(
                  value: 2,
                  icon: Icon(Icons.folder_copy_outlined),
                  tooltip: 'ຈັດກຸ່ມ'),
            ],
            selected: {_view},
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
        ]),
      ]),
    );
  }

  void _reload() => setState(() {
        _f = _load();
      });

  Future<void> _create() async {
    final r = await Navigator.push<dynamic>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                WithdrawPage(barcode: widget.barcode, atmId: widget.atmId)));
    if (r == true && mounted) _reload();
  }

  Future<void> _open(Map<String, dynamic> w) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => WithdrawBillPage(w)));
    if (mounted) _reload();
  }

  /// Second line (terminal / ATM) only in the all-bills list.
  String _sub(Map<String, dynamic> w, int n) {
    final base = '${_when(w['createdAt'])} · ${_stageText(w)} · $n ລາຍການ';
    final bc = '${w['barcode'] ?? ''}';
    if (widget.barcode.isNotEmpty || bc.isEmpty) return base;
    return '$base\n$bc · ATM ${w['atmId'] ?? ''}';
  }

  static String _when(dynamic v) {
    final s = v == null ? '' : '$v';
    final d = DateTime.tryParse(s);
    if (d == null) return s;
    final l = d.toLocal();
    String t(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${t(l.month)}-${t(l.day)} ${t(l.hour)}:${t(l.minute)}';
  }

  /// Short step text for the list subtitle.
  String _stageText(Map<String, dynamic> w) {
    final st = '${w['status'] ?? ''}';
    if (st == 'closed') return 'ປິດເຄດແລ້ວ';
    final sg = _stageOf(w);
    return sg >= 2 ? 'ຂັ້ນ $sg' : st;
  }

  void _showItems(Map<String, dynamic> w) {
    final items = w['items'] is List ? w['items'] as List : const [];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              title: Text('ໃບເບີກ ${w['withdrawNo'] ?? w['id']}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                  '${w['barcode'] ?? ''} • ATM ${w['atmId'] ?? '-'} • ${_when(w['createdAt'])}'),
              trailing: _docChip(w),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                if (items.isEmpty)
                  const ListTile(title: Text('ບໍ່ມີລາຍການອາໄຫຼ່')),
                for (final i in items)
                  ListTile(
                    leading: const Icon(Icons.build_outlined),
                    title: Text('${i['productName'] ?? i['productId']}'),
                    subtitle: Text(
                        'ໃຊ້ ${i['qtyUsed'] ?? 0} • ສົ່ງຄືນ ${i['qtyReturned'] ?? 0}'),
                    trailing: Text('× ${i['qty'] ?? 0}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.icon(
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('ເປີດໃບເບີກ'),
                onPressed: () {
                  Navigator.pop(c);
                  _open(w);
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _listRow(Map<String, dynamic> w) {
    final n = _count(w);
    final hl = widget.highlightNo.isNotEmpty &&
        '${w['withdrawNo'] ?? w['id']}' == widget.highlightNo;
    if (hl && !_scrolled) {
      _scrolled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _hlKey.currentContext;
        if (c != null) Scrollable.ensureVisible(c, alignment: 0.3);
      });
    }
    final tile = ListTile(
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text('${w['withdrawNo'] ?? w['id']} · ${w['branchName'] ?? ''}'),
      isThreeLine: widget.barcode.isEmpty,
      subtitle: _group(w) != 'rej'
          ? Text(_sub(w, n))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_sub(w, n)),
              Text('ເຫດຜົນ: ${w['rejectNote']}',
                  style: const TextStyle(
                      color: Colors.red, fontWeight: FontWeight.w700)),
            ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        _docChip(w),
        const Icon(Icons.chevron_right),
      ]),
      onTap: () => _showItems(w),
    );
    if (!hl) return tile;
    return Container(
      key: _hlKey,
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.18),
        border: Border.all(color: Colors.amber, width: 2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: tile,
    );
  }

  String _gKey(Map<String, dynamic> w) {
    if (_groupBy == 'branch') {
      final b = '${w['branchName'] ?? ''}';
      return b.isEmpty ? '-' : b;
    }
    if (_groupBy == 'barcode') {
      final b = '${w['barcode'] ?? ''}';
      return b.isEmpty ? '-' : b;
    }
    if (_groupBy == 'atm') {
      final b = '${w['atmId'] ?? ''}';
      return b.isEmpty ? '-' : b;
    }
    if (_groupBy == 'month') {
      final d = _created(w);
      return d == null ? '-' : _d(d).substring(0, 7);
    }
    return _group(w);
  }

  String _gLabel(String k) {
    if (_groupBy == 'atm') return k == '-' ? '-' : 'ATM $k';
    if (_groupBy != 'status') return k;
    for (final t in _kTiles) {
      if (t.key == k) return t.label;
    }
    return 'ອື່ນໆ';
  }

  IconData _gIcon(String k) {
    if (_groupBy == 'status') {
      for (final t in _kTiles) {
        if (t.key == k) return t.icon;
      }
    }
    return Icons.folder_outlined;
  }

  Widget _groupView(List<Map<String, dynamic>> rows) {
    final m = <String, List<Map<String, dynamic>>>{};
    for (final w in rows) {
      m.putIfAbsent(_gKey(w), () => <Map<String, dynamic>>[]).add(w);
    }
    final keys = m.keys.toList();
    if (_groupBy == 'status') {
      keys.sort(
          (a, b) => (_kGroupOrder[a] ?? 9).compareTo(_kGroupOrder[b] ?? 9));
    } else if (_groupBy == 'month') {
      keys.sort((a, b) => b.compareTo(a));
    } else {
      keys.sort();
    }
    return Column(children: [
      const Divider(height: 1),
      for (final k in keys)
        ExpansionTile(
          key: PageStorageKey('g_${_groupBy}_$k'),
          initiallyExpanded: true,
          leading: Icon(_gIcon(k)),
          title: Text(_gLabel(k),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${m[k]!.length} ໃບເບີກ'),
          children: [for (final w in m[k]!) _listRow(w)],
        ),
    ]);
  }

  Widget _tableView(List<Map<String, dynamic>> rows) {
    const cols = ['no', 'date', 'branch', 'barcode', 'atm', 'stage', 'items'];
    const labels = [
      'ເລກທີ',
      'ວັນທີ',
      'ສາຂາ',
      'Terminal',
      'ATM',
      'ສະຖານະ',
      'ລາຍການ'
    ];
    final idx = cols.indexOf(_sortKey);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        sortColumnIndex: idx < 0 ? null : idx,
        sortAscending: _asc,
        showCheckboxColumn: false,
        columnSpacing: 20,
        headingRowHeight: 42,
        dataRowMinHeight: 44,
        dataRowMaxHeight: 52,
        columns: [
          for (var i = 0; i < cols.length; i++)
            DataColumn(
              label: Text(labels[i],
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              numeric: cols[i] == 'items',
              onSort: (c, asc) => setState(() {
                _sortKey = cols[c];
                _asc = asc;
              }),
            ),
        ],
        rows: [
          for (final w in rows)
            DataRow(
              onSelectChanged: (_) => _showItems(w),
              cells: [
                DataCell(Text('${w['withdrawNo'] ?? w['id']}')),
                DataCell(Text(_when(w['createdAt']))),
                DataCell(Text('${w['branchName'] ?? ''}')),
                DataCell(Text('${w['barcode'] ?? ''}')),
                DataCell(Text('${w['atmId'] ?? ''}')),
                DataCell(_group(w) != 'rej'
                    ? _docChip(w)
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        _docChip(w),
                        const SizedBox(width: 8),
                        Text('${w['rejectNote']}',
                            style: const TextStyle(color: Colors.red)),
                      ])),
                DataCell(Text('${_count(w)}')),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mut = Theme.of(context).hintColor;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.barcode.isEmpty
              ? 'ລາຍການໃບເບີກ'
              : 'ໃບເບີກ · ${widget.barcode}')),
      floatingActionButton: widget.barcode.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add),
              label: const Text('ສ້າງໃບເບີກ'),
            ),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (c, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text('${snap.error}'),
                    TextButton(onPressed: _reload, child: const Text('ລອງໃໝ່')),
                  ]);
            }
            final all = snap.data ?? [];
            if (all.isEmpty) {
              return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(32),
                  children: [
                    Center(
                        child: Text('ຍັງບໍ່ມີໃບເບີກ',
                            style: TextStyle(color: mut))),
                  ]);
            }
            final rows = all.where(_match).toList()..sort(_cmp);
            // 0 = tiles, 1 = toolbar, then rows (list) or one table / empty text
            final body = rows.isEmpty ? 1 : (_view == 0 ? rows.length : 1);
            return ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: 2 + body,
              itemBuilder: (_, i) {
                if (i == 0) return _tiles(all);
                if (i == 1) return _toolbar(all, rows.length);
                if (rows.isEmpty) {
                  return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                          child: Text('ບໍ່ມີລາຍການທີ່ກົງກັບເງື່ອນໄຂ',
                              style: TextStyle(color: mut))));
                }
                if (_view == 1) return _tableView(rows);
                if (_view == 2) return _groupView(rows);
                return Column(children: [
                  const Divider(height: 1),
                  _listRow(rows[i - 2]),
                ]);
              },
            );
          },
        ),
      ),
    );
  }
}
