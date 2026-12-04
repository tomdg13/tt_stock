// History of an ATM (all its terminals) or of one terminal:
// status changes (In Use / MA / Ready ...) + spare parts used / installed / removed.
// Uses existing routes: GET /atms/:id, GET /terminals/:barcode (activities) and GET /install/log.
import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

class _Ev {
  final DateTime? at;
  final String kind; // status | part
  final String title, sub;
  final String status, atm, id;
  _Ev(this.at, this.kind, this.title, this.sub,
      {this.status = '', this.atm = '', this.id = ''});
}

class HistoryPage extends StatefulWidget {
  final String? atmId, barcode;
  final String initialFilter;
  const HistoryPage(
      {super.key, this.atmId, this.barcode, this.initialFilter = 'all'});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  late Future<List<_Ev>> _f = _load();
  late String _filter = widget.initialFilter;
  bool _asTable = true;

  bool get _byAtm => widget.atmId != null;
  String get _id => (_byAtm ? widget.atmId : widget.barcode) ?? '';
  void _reload() => setState(() {
        _f = _load();
      });

  String _partTitle(String action, String product) {
    final a = action.toUpperCase();
    final q = RegExp(r'X(\d+)$').firstMatch(a);
    final name = product.isEmpty ? '' : ': $product';
    if (a.startsWith('MA PART')) {
      return 'ໃຊ້ອາໄຫຼ່$name${q == null ? '' : ' × ${q.group(1)}'}';
    }
    if (a.startsWith('INSTALL')) return 'ຕິດຕັ້ງອາໄຫຼ່$name';
    if (a.startsWith('REMOVE')) return 'ເອົາອາໄຫຼ່ອອກ$name';
    return product.isEmpty ? action : '$action$name';
  }

  Future<List<_Ev>> _load() async {
    final enc = Uri.encodeComponent(_id);
    final results = await Future.wait<dynamic>([
      Api.get(_byAtm ? '/atms/$enc' : '/terminals/$enc'),
      Api.get('/install/log?${_byAtm ? 'atmId' : 'barcode'}=$enc&limit=300')
          .catchError((_) => <dynamic>[]),
    ]);
    final base = results[0];
    final acts =
        base is Map ? asList(base['activities']) : <Map<String, dynamic>>[];
    final logs = asList(results[1]);
    final ev = <_Ev>[];
    for (final a in acts) {
      final st = pick(a, ['status']);
      final bc = pick(a, ['tidBarcode', 'barcode']);
      final atm = pick(a, ['atmId']);
      final title =
          _byAtm ? '$st  ·  $bc' : (atm.isEmpty ? st : '$st  ·  ATM $atm');
      final remark = pick(a, ['remark', 'equipmentList']).trim();
      ev.add(_Ev(DateTime.tryParse(pick(a, ['activityDate'])), 'status', title,
          remark,
          status: st, atm: atm, id: pick(a, ['activityId'])));
    }
    for (final l in logs) {
      final action = pick(l, ['action']);
      final up = action.toUpperCase();
      if (!(up.startsWith('MA PART') ||
          up.startsWith('INSTALL') ||
          up.startsWith('REMOVE'))) {
        continue;
      }
      final sub = [
        if (_byAtm) pick(l, ['barcode']),
        pick(l, ['serialNo']),
        pick(l, ['userName'])
      ].where((e) => e.isNotEmpty).join(' · ');
      ev.add(_Ev(DateTime.tryParse(pick(l, ['logDate'])), 'part',
          _partTitle(action, pick(l, ['productName'])), sub));
    }
    final zero = DateTime.fromMillisecondsSinceEpoch(0);
    ev.sort((a, b) => (b.at ?? zero).compareTo(a.at ?? zero));
    return ev;
  }

  Widget _cycleTable(List<_Cycle> rows) {
    String d(DateTime? v) {
      if (v == null) return '-';
      final l = v.toLocal();
      String t(int n) => n.toString().padLeft(2, '0');
      return '${l.year}-${t(l.month)}-${t(l.day)}';
    }

    const hs = TextStyle(fontWeight: FontWeight.w700, fontSize: 12);
    const cs = TextStyle(fontSize: 12);
    DataColumn col(String t) => DataColumn(label: Text(t, style: hs));
    return cardBox(
      context,
      margin: const EdgeInsets.only(bottom: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 12,
          horizontalMargin: 10,
          headingRowHeight: 40,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 56,
          columns: [
            col('ATM ID'),
            col('location'),
            col('Use date'),
            col('MA date'),
            col('Ready date'),
          ],
          rows: [
            for (final r in rows)
              DataRow(cells: [
                DataCell(Text(r.atm.isEmpty ? '-' : r.atm, style: cs)),
                DataCell(ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(r.loc.isEmpty ? '-' : r.loc,
                      style: cs, maxLines: 2, overflow: TextOverflow.ellipsis),
                )),
                DataCell(Text(d(r.use), style: cs)),
                DataCell(Text(d(r.ma), style: cs)),
                DataCell(Text(d(r.ready), style: cs)),
              ]),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime? d) {
    if (d == null) return '';
    final l = d.toLocal();
    String t(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${t(l.month)}-${t(l.day)}\n${t(l.hour)}:${t(l.minute)}';
  }

  Widget _chip(String k, String label) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _filter == k,
          onSelected: (_) => setState(() => _filter = k),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('ປະຫວັດ · $_id'),
        actions: [
          if (!_byAtm)
            IconButton(
              tooltip: _asTable ? 'ເບິ່ງແບບລາຍການ' : 'ເບິ່ງແບບຕາຕະລາງ',
              icon: Icon(_asTable
                  ? Icons.view_list_outlined
                  : Icons.table_chart_outlined),
              onPressed: () => setState(() => _asTable = !_asTable),
            ),
        ],
      ),
      body: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
          child: Row(children: [
            _chip('all', 'ທັງໝົດ'),
            _chip('status', 'ການປ່ຽນ Terminal'),
            _chip('part', 'ອາໄຫຼ່'),
          ]),
        ),
        Expanded(
          child: FutureBuilder<List<_Ev>>(
            future: _f,
            builder: (c, s) {
              if (s.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (s.hasError) return ErrorView(s.error!, _reload);
              final all = s.data ?? <_Ev>[];
              final cyc = _byAtm ? <_Cycle>[] : _cycles(all);
              final tableOn = cyc.isNotEmpty &&
                  _asTable &&
                  (_filter == 'all' || _filter == 'status');
              final items = all.where((e) {
                if (_filter != 'all' && e.kind != _filter) return false;
                if (tableOn && e.kind == 'status') {
                  return false;
                }
                return true;
              }).toList();
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: (items.isEmpty && !tableOn) ? ListView(children: [
                        const SizedBox(height: 120),
                        Center(
                            child: Text('ຍັງບໍ່ມີປະຫວັດ',
                                style: TextStyle(color: p.mut))),
                      ])
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: items.length + (tableOn ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (tableOn && i == 0) return _cycleTable(cyc);
                          final e = items[tableOn ? i - 1 : i];
                          return cardBox(
                            context,
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: Icon(e.kind == 'part'
                                  ? Icons.build_outlined
                                  : Icons.swap_horiz),
                              title: Text(e.title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              subtitle: e.sub.isEmpty
                                  ? null
                                  : Text(e.sub,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: p.mut, fontSize: 13)),
                              trailing: Text(_fmt(e.at),
                                  textAlign: TextAlign.right,
                                  style: TextStyle(color: p.mut, fontSize: 12)),
                            ),
                          );
                        },
                      ),
              );
            },
          ),
        ),
      ]),
    );
  }
}


class _Cycle {
  final String atm, loc;
  final DateTime? use;
  DateTime? ma, ready;
  _Cycle(this.atm, this.loc, this.use);
}

/// One row per In Use: the first MA after it, then the first Ready after that.
List<_Cycle> _cycles(List<_Ev> evs) {
  int cmpId(String a, String b) {
    if (a.length != b.length) return a.length.compareTo(b.length);
    return a.compareTo(b);
  }

  final zero = DateTime.fromMillisecondsSinceEpoch(0);
  final st = evs.where((e) => e.kind == 'status').toList()
    ..sort((a, b) {
      final c = (a.at ?? zero).compareTo(b.at ?? zero);
      return c != 0 ? c : cmpId(a.id, b.id);
    });
  final out = <_Cycle>[];
  _Cycle? cur;
  for (final e in st) {
    final k = e.status.toLowerCase();
    if (k == 'in use') {
      cur = _Cycle(e.atm, e.sub, e.at);
      out.add(cur);
    } else if (cur != null) {
      if (k == 'ma' && cur.ma == null && cur.ready == null) {
        cur.ma = e.at;
      } else if (k == 'ready' && cur.ready == null) {
        cur.ready = e.at;
      }
    }
  }
  return out.reversed.toList();
}
