import 'package:flutter/material.dart';
import 'theme.dart';

class PermRow {
  const PermRow(this.codes, this.child);
  final List<String> codes;
  final Widget child;
}

class _Node {
  const _Node(this.title, this.items);
  final String title;
  final List<Object> items;
}

const _tree = <_Node>[
  _Node('ພາບລວມ', [
    'REPORT_VIEW',
    'CAMERA_VIEW',
    'FORECAST_VIEW',
    'SEARCH_VIEW',
    _Node('ລາຍງານ', [
      'RPT_STOCK',
      'RPT_ATM',
      'RPT_TRANSFER',
      'RPT_USAGE',
      'RPT_PRICE',
      'RPT_PO'
    ]),
    'BUDGET_VIEW',
    _Node('ໂອນສາຂາ', ['TRANSFER_SEND', 'TRANSFER_RECEIVE']),
    'STOCK_COUNT',
    _Node('ໃບເບີກອາໄຫຼ່',
        ['WD_S2', 'WD_S3', 'WD_S4', 'WD_S5', 'WD_S6', 'WD_S7']),
    'BARCODE_VIEW',
  ]),
  _Node('ສະຕັອກ', ['STOCK_VIEW', 'BIN_MANAGE']),
  _Node('ຮັບເຂົ້າ', ['RECEIVE']),
  _Node('ເອົາອອກ', ['ISSUE']),
  _Node('ເພີ່ມເຕີມ', [
    _Node('ເມນູຂ້າງ', ['MENU_SERVER', 'MENU_HIST', 'MENU_SER', 'MENU_ACTREP', 'MENU_TTYPES', 'MENU_BINS', 'MENU_WDCHECK', 'MENU_RQALL', 'MENU_RQBR',
        'MENU_REQ', 'MENU_PROD', 'MENU_ATMS', 'MENU_TERMS']),
    _Node('ຂໍອາໄຫຼ່', ['REQUEST_SEND', 'REQUEST_APPROVE']),
    _Node('ສິນຄ້າ', ['PRODUCT_MANAGE', 'SERIAL_MANAGE']),
    'PO_MANAGE',
    'ATM_MANAGE',
    _Node('ຜູ້ໃຊ້ ແລະ ສາຂາ',
        ['USER_MANAGE', 'ROLE_MANAGE', 'BRANCH_MANAGE']),
  ]),
];

class _Res {
  _Res(this.title);
  final String title;
  final kids = <Object>[];
  List<PermRow> get rows => [
        for (final k in kids)
          if (k is _Res) ...k.rows else k as PermRow
      ];
}

class PermGroups extends StatefulWidget {
  const PermGroups(
      {super.key,
      required this.rows,
      required this.state,
      required this.toggle});
  final List<PermRow> rows;
  final bool? Function(List<String>) state;
  final void Function(List<String>) toggle;
  @override
  State<PermGroups> createState() => _PermGroupsState();
}

class _PermGroupsState extends State<PermGroups> {
  final _open = <String>{};

  _Res _resolve(_Node n, Set<PermRow> used) {
    final res = _Res(n.title);
    for (final item in n.items) {
      if (item is _Node) {
        final sub = _resolve(item, used);
        if (sub.kids.isNotEmpty) res.kids.add(sub);
      } else {
        for (final r in widget.rows) {
          if (r.codes.contains(item) && used.add(r)) res.kids.add(r);
        }
      }
    }
    return res;
  }

  Widget _indent(int depth, Widget child) =>
      Padding(padding: EdgeInsets.only(left: depth * 24.0), child: child);

  List<Widget> _build(_Res n, int depth) {
    final p = pal(context);
    final rows = n.rows;
    final codes = {for (final r in rows) ...r.codes}.toList();
    final open = _open.contains(n.title);
    final on = rows.where((r) => widget.state(r.codes) == true).length;
    return [
      InkWell(
        onTap: () => setState(() {
          if (open) {
            _open.remove(n.title);
          } else {
            _open.add(n.title);
          }
        }),
        child: _indent(
          depth,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Checkbox(
                tristate: true,
                value: widget.state(codes),
                visualDensity: VisualDensity.compact,
                onChanged: (_) => widget.toggle(codes),
              ),
              Expanded(
                  child: Text(n.title,
                      style: TextStyle(
                          fontSize: depth == 0 ? 15 : 14,
                          fontWeight: FontWeight.w700))),
              Text('$on/${rows.length}',
                  style: TextStyle(color: p.mut, fontSize: 12)),
              const SizedBox(width: 8),
              Icon(open ? Icons.expand_less : Icons.expand_more,
                  color: p.mut),
            ]),
          ),
        ),
      ),
      if (open)
        for (final k in n.kids)
          if (k is _Res)
            ..._build(k, depth + 1)
          else
            _indent(depth + 1, (k as PermRow).child),
      if (depth == 0) Divider(height: 1, color: p.bd),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final used = <PermRow>{};
    final top = [for (final n in _tree) _resolve(n, used)];
    final rest = _Res('ອື່ນໆ');
    rest.kids.addAll(widget.rows.where((r) => used.contains(r) == false));
    top.add(rest);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final n in top)
        if (n.kids.isNotEmpty) ..._build(n, 0),
    ]);
  }
}
