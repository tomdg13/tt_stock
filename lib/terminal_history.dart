import 'type_image.dart'; // History of an ATM (all its terminals) or of one terminal:
// status changes (In Use / MA / Ready ...) + spare parts used / installed / removed.
// Uses existing routes: GET /atms/:id, GET /terminals/:barcode (activities) and GET /install/log.
import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'widgets.dart';
import 'withdraw_bill_list.dart';

class _Ev {
  final DateTime? at;
  final String kind; // status | part
  final String title, sub;
  final String status, atm, id;
  String bill = '';
  String proc = '';
  DateTime? closed;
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
  String _stFilter = '';
  List<Map<String, dynamic>> _stays = [];
  final Map<String, String> _atmLoc = {};

  bool get _byAtm => widget.atmId != null;
  String get _id => (_byAtm ? widget.atmId : widget.barcode) ?? '';
  late final Future<dynamic> _now = Api.get('/terminals?limit=5000');

  Widget _currentAtm() => FutureBuilder<dynamic>(
        future: _now,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          if (s.hasError) return Text('${s.error}');
          var state = '', atm = '', since = '';
          for (final e in asList(s.data)) {
            final m = Map<String, dynamic>.from(e as Map);
            if (pick(m, ['barcode']) == _id) {
              state = pick(m, ['state']);
              atm = pick(m, ['atmId']);
              final d = DateTime.tryParse(pick(m, ['stateSince']))?.toLocal();
              if (d != null) since = d.toString().substring(0, 10);
              break;
            }
          }
          final inUse = state == 'In Use' && atm.isNotEmpty;
          return ListTile(
            dense: true,
            leading: Icon(inUse ? Icons.atm : Icons.inventory_2_outlined),
            title: Text(
                state.isEmpty
                    ? 'ບໍ່ພົບສະຖານະປັດຈຸບັນ'
                    : inUse
                        ? 'ຕອນນີ້ໃຊ້ຢູ່ ATM $atm'
                        : 'ຕອນນີ້ບໍ່ໄດ້ໃຊ້ຢູ່ຕູ້ · $state',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: since.isEmpty ? null : Text('ຕັ້ງແຕ່ $since'),
            trailing: inUse ? const Icon(Icons.chevron_right) : null,
            onTap: inUse
                ? () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => HistoryPage(atmId: atm)))
                : null,
          );
        },
      );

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
    if (_byAtm && base is Map) {
      _stays = asList(base["stays"]);
      String d(DateTime? v) =>
          v == null ? '-' : v.toLocal().toString().substring(0, 16);
      for (final x in asList(base['stays'])) {
        final out = DateTime.tryParse(pick(x, ['dateOut']));
        if (out == null) continue;
        final into = DateTime.tryParse(pick(x, ['dateIn']));
        final next = pick(x, ['nextStatus']);
        ev.add(_Ev(out, 'status', 'ເອົາອອກ  ·  ${pick(x, ['tidBarcode'])}',
            'ເຂົ້າ ${d(into)} → ອອກ ${d(out)} · $next',
            status: next, atm: _id, id: ''));
      }
    }
    for (final a in acts) {
      final st = pick(a, ['status']);
      final bc = pick(a, ['tidBarcode', 'barcode']);
      final atm = pick(a, ['atmId']);
      final title = _byAtm
          ? (st == "In Use" ? "ເອົາເຂົ້າ  ·  $bc" : "$st  ·  $bc")
          : (atm.isEmpty ? st : '$st  ·  ATM $atm');
      final remark = pick(a, ['remark', 'equipmentList']).trim();
      ev.add(_Ev(
          DateTime.tryParse(pick(a, ['activityDate'])), 'status', title, remark,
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
    if (!_byAtm) {
      try {
        final wd = await Api.get('/withdrawals');
        final bills = <Map<String, dynamic>>[];
        for (final w in asList(wd)) {
          if (pick(w, ['barcode']) == _id) {
            bills.add(Map<String, dynamic>.from(w));
          }
        }
        DateTime? cr(Map<String, dynamic> w) =>
            DateTime.tryParse(pick(w, ['createdAt']))?.toLocal();
        final asc = ev.where((e) => e.kind == 'status').toList().reversed;
        DateTime? start;
        for (final e in asc) {
          final k = e.status.toLowerCase();
          if (k == 'in use') {
            start = e.at?.toLocal();
            continue;
          }
          if ((k != 'ma' && k != 'ready') || e.at == null) continue;
          final at = e.at!.toLocal();
          final end = at.add(const Duration(days: 1));
          final from = start?.subtract(const Duration(days: 1));
          Map<String, dynamic>? best;
          for (final w in bills) {
            final c = cr(w);
            if (c == null || c.isAfter(end)) continue;
            if (from != null && c.isBefore(from)) continue;
            if (best == null) {
              best = w;
              continue;
            }
            final bc = cr(best)!;
            if (k == 'ma') {
              if (c.difference(at).abs() < bc.difference(at).abs()) best = w;
            } else if (c.isAfter(bc)) {
              best = w;
            }
          }
          if (best != null) e.bill = pick(best, ['withdrawNo', 'id']);
        }
        for (final w in bills) {
          final no = pick(w, ['withdrawNo', 'id']);
          final n = w['items'] is List ? (w['items'] as List).length : 0;
          final b = _Ev(
              DateTime.tryParse(pick(w, ['createdAt'])),
              'bill',
              'ສ້າງໃບເບີກ',
              'ຂັ້ນ ${pick(w, ['stage'])} · ${pick(w, [
                    'status'
                  ])} · $n ລາຍການ');
          b.bill = no;
          b.proc = _procOf(w);
          b.closed = DateTime.tryParse(pick(w, ['closedAt']));
          ev.add(b);
        }
        ev.sort((a, b) => (b.at ?? zero).compareTo(a.at ?? zero));
      } catch (_) {}
    }
    final ids = <String>{
      for (final e in ev)
        if (e.atm.isNotEmpty) e.atm
    };
    if (base is Map) {
      final a = pick(Map<String, dynamic>.from(base), ['atmId']);
      if (a.isNotEmpty) ids.add(a);
    }
    for (final id in ids) {
      if (_atmLoc.containsKey(id)) continue;
      try {
        final a = await Api.get('/atms/${Uri.encodeComponent(id)}');
        if (a is Map) _atmLoc[id] = '${a['atmLocation'] ?? ''}';
      } catch (_) {}
    }
    return ev;
  }

  void _openBill(_Ev e) {
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                WithdrawBillListPage(barcode: _id, highlightNo: e.bill)));
  }

  String _stOf(Map<String, dynamic> r) =>
      pick(r, ['dateOut']).isEmpty ? 'In Use' : pick(r, ['nextStatus']);

  Widget _stChips() {
    int count(String s) => _stays.where((r) => _stOf(r) == s).length;
    final names = [
      '',
      'In Use',
      'Ready',
      'MA',
      for (final s in ['No Use', 'Removed'])
        if (count(s) > 0) s,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final s in names)
          ChoiceChip(
            label: Text(
                s.isEmpty ? 'ທັງໝົດ (${_stays.length})' : '$s (${count(s)})'),
            selected: _stFilter == s,
            onSelected: (_) => setState(() => _stFilter = s),
          ),
      ]),
    );
  }

  void _showSwap(dynamic row) {
    final code = pick(row, ['tidBarcode']);
    final kind = code.split('-').first;
    DateTime? at(dynamic r, String k) => DateTime.tryParse(pick(r, [k]));
    String day(dynamic r, String k) {
      final v = at(r, k);
      return v == null ? '-' : v.toLocal().toString().substring(0, 16);
    }

    final out = at(row, 'dateOut');
    final into = at(row, 'dateIn');
    const slack = Duration(hours: 1);
    final found = _stays.where((r) {
      final other = pick(r, ['tidBarcode']);
      if (other == code || other.split('-').first != kind) return false;
      if (out != null) {
        final i = at(r, 'dateIn');
        return i != null && !i.isBefore(out.subtract(slack));
      }
      final o = at(r, 'dateOut');
      return o != null && into != null && !o.isAfter(into.add(slack));
    }).toList()
      ..sort((x, y) => out != null
          ? pick(x, ['dateIn']).compareTo(pick(y, ['dateIn']))
          : pick(y, ['dateOut']).compareTo(pick(x, ['dateOut'])));
    final other = found.isEmpty ? null : found.first;

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) {
        Widget item(String label, dynamic r) => ListTile(
              leading: typeThumb(c, pick(r, ['typeImage']), size: 44),
              title: Text('$label: ${pick(r, ['tidBarcode'])}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle:
                  Text('ເຂົ້າ ${day(r, 'dateIn')} • ອອກ ${day(r, 'dateOut')}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(c);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            HistoryPage(barcode: pick(r, ['tidBarcode']))));
              },
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            item('ໂຕທີ່ເລືອກ', row),
            const Divider(height: 1),
            _swapBills(code),
            const Divider(height: 1),
            _swapParts(code),
            const Divider(height: 1),
            if (other != null)
              item(out != null ? 'ໂຕທີ່ມາແທນ' : 'ໂຕທີ່ຖືກປ່ຽນອອກ', other)
            else
              ListTile(
                  title: Text(out != null
                      ? 'ຍັງບໍ່ມີໂຕມາແທນ'
                      : 'ບໍ່ພົບໂຕທີ່ຖືກປ່ຽນອອກ')),
          ]),
        );
      },
    );
  }

  Widget _swapParts(String code) {
    final f = Api.get(
        '/install/log?barcode=${Uri.encodeQueryComponent(code)}&limit=300');
    return FutureBuilder<dynamic>(
      future: f,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (s.hasError) return ListTile(title: Text('${s.error}'));
        final list = asList(s.data).where((l) {
          final a = pick(l, ['action']).toUpperCase();
          return a.startsWith('MA PART') ||
              a.startsWith('INSTALL') ||
              a.startsWith('REMOVE');
        }).toList();
        if (list.isEmpty) {
          return const ListTile(
              leading: Icon(Icons.build_outlined),
              title: Text('ບໍ່ມີບັນທຶກອາໄຫຼ່ທີ່ໃຊ້ແປງ'));
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: ListView(shrinkWrap: true, children: [
            for (final l in list)
              ListTile(
                dense: true,
                leading: const Icon(Icons.build_outlined),
                title: Text(
                    _partTitle(pick(l, ['action']), pick(l, ['productName']))),
                subtitle: Text([
                  DateTime.tryParse(pick(l, ['logDate']))
                          ?.toLocal()
                          .toString()
                          .substring(0, 16) ??
                      '',
                  pick(l, ['serialNo']),
                  pick(l, ['userName']),
                ].where((v) => v.isNotEmpty).join(' • ')),
              ),
          ]),
        );
      },
    );
  }

  Widget _swapBills(String code) {
    final f = Api.get('/withdrawals');
    return FutureBuilder<dynamic>(
      future: f,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (s.hasError) return ListTile(title: Text('${s.error}'));
        final bills = asList(s.data)
            .where((w) => pick(w, ['barcode']) == code)
            .toList()
          ..sort((a, b) =>
              pick(b, ['createdAt']).compareTo(pick(a, ['createdAt'])));
        if (bills.isEmpty) {
          return const ListTile(
              leading: Icon(Icons.receipt_long_outlined),
              title: Text('ບໍ່ມີໃບເບີກຂອງ terminal ນີ້'));
        }
        return ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.3),
          child: ListView(shrinkWrap: true, children: [
            for (final w in bills) ...[
              ListTile(
                dense: true,
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(
                    'ໃບເບີກ ${pick(w, ['withdrawNo', 'id'])} • ${pick(w, [
                          'status'
                        ])}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => WithdrawBillListPage(
                            barcode: code,
                            highlightNo: pick(w, ['withdrawNo', 'id'])))),
              ),
              for (final i in asList(w['items']))
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 56, right: 16),
                  title: Text(pick(i, ['productName', 'name', 'productId'])),
                  trailing: Text('× ${pick(i, ['qty', 'quantity'])}'),
                ),
            ],
          ]),
        );
      },
    );
  }

  Future<void> _openRow(dynamic row) async {
    final code = pick(row, ['tidBarcode']);
    final out = DateTime.tryParse(pick(row, ['dateOut']));
    final into = DateTime.tryParse(pick(row, ['dateIn']));
    if (pick(row, ['nextStatus']) != 'MA' || out == null) {
      _showSwap(row);
      return;
    }
    try {
      String? no;
      Duration? best;
      for (final w in asList(await Api.get('/withdrawals'))) {
        if (pick(w, ['barcode']) != code) continue;
        final at = DateTime.tryParse(pick(w, ['createdAt']));
        if (at == null) continue;
        if (into != null &&
            at.isBefore(into.subtract(const Duration(days: 1)))) {
          continue;
        }
        final gap = at.difference(out).abs();
        if (best == null || gap < best) {
          best = gap;
          no = pick(w, ['withdrawNo', 'id']);
        }
      }
      if (!mounted) return;
      if (no == null) {
        _showSwap(row);
        return;
      }
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  WithdrawBillListPage(barcode: code, highlightNo: no!)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Widget _stayTable() {
    String d(String s) {
      final v = DateTime.tryParse(s);
      return v == null ? '-' : v.toLocal().toString().substring(0, 16);
    }

    const hs = TextStyle(fontWeight: FontWeight.w700, fontSize: 12);
    const cs = TextStyle(fontSize: 12);
    final rows = _stays
        .where((r) => _stFilter.isEmpty || _stOf(r) == _stFilter)
        .toList()
      ..sort((a, b) => pick(b, ['dateIn']).compareTo(pick(a, ['dateIn'])));
    return cardBox(
      context,
      margin: const EdgeInsets.only(bottom: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 24,
          dataRowMinHeight: 52,
          dataRowMaxHeight: 56,
          showCheckboxColumn: false,
          horizontalMargin: 10,
          columns: const [
            DataColumn(label: Text('Terminal', style: hs)),
            DataColumn(label: Text('ເອົາເຂົ້າ', style: hs)),
            DataColumn(label: Text('ເອົາອອກ', style: hs)),
            DataColumn(label: Text('ສະຖານະ', style: hs)),
          ],
          rows: [
            for (final r in rows)
              DataRow(onSelectChanged: (_) => _openRow(r), cells: [
                DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                  typeThumb(context, pick(r, ['typeImage']), size: 40),
                  const SizedBox(width: 8),
                  Text(pick(r, ['tidBarcode']), style: cs)
                ])),
                DataCell(Text(d(pick(r, ['dateIn'])), style: cs)),
                DataCell(Text(d(pick(r, ['dateOut'])), style: cs)),
                DataCell(Text(
                    pick(r, ['dateOut']).isEmpty
                        ? 'In Use'
                        : pick(r, ['nextStatus']),
                    style: cs)),
              ]),
          ],
        ),
      ),
    );
  }

  void _showCycle(_Cycle r) {
    final data = Future.wait<dynamic>([
      Api.get('/withdrawals'),
      Api.get(
          '/install/log?barcode=${Uri.encodeQueryComponent(_id)}&limit=300'),
    ]);
    final nos = r.bills.map((e) => e.bill).toSet();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SizedBox(
        height: MediaQuery.of(c).size.height * 0.7,
        child: FutureBuilder<List<dynamic>>(
          future: data,
          builder: (c, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (s.hasError) return Center(child: Text('${s.error}'));
            final bills = asList(s.data![0])
                .where((w) =>
                    pick(w, ['barcode']) == _id &&
                    (pick(w, ['atmId']) == r.atm ||
                        nos.contains(pick(w, ['withdrawNo', 'id']))))
                .toList();
            final parts = asList(s.data![1]).where((l) {
              final a = pick(l, ['action']).toUpperCase();
              return pick(l, ['atmId']) == r.atm &&
                  (a.startsWith('MA PART') ||
                      a.startsWith('INSTALL') ||
                      a.startsWith('REMOVE'));
            }).toList();
            const bold = TextStyle(fontWeight: FontWeight.bold);
            return ListView(children: [
              ListTile(
                leading: const Icon(Icons.atm),
                title: Text('$_id • ATM ${r.atm}', style: bold),
                subtitle: Text(_atmLoc[r.atm] ?? r.loc),
              ),
              const Divider(height: 1),
              if (bills.isEmpty)
                const ListTile(
                    leading: Icon(Icons.receipt_long_outlined),
                    title: Text('ບໍ່ມີໃບເບີກ')),
              for (final w in bills) ...[
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text(
                      'ໃບເບີກ ${pick(w, ['withdrawNo', 'id'])} • ${pick(w, [
                            'status'
                          ])}',
                      style: bold),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => WithdrawBillListPage(
                              barcode: _id,
                              highlightNo: pick(w, ['withdrawNo', 'id'])))),
                ),
                for (final x in asList(w['items']))
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 56, right: 16),
                    title: Text(pick(x, ['productName', 'productId'])),
                    trailing: Text('× ${pick(x, ['qty'])}'),
                  ),
              ],
              const Divider(height: 1),
              if (parts.isEmpty)
                const ListTile(
                    leading: Icon(Icons.build_outlined),
                    title: Text('ບໍ່ມີບັນທຶກອາໄຫຼ່')),
              for (final l in parts)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.build_outlined),
                  title: Text(_partTitle(
                      pick(l, ['action']), pick(l, ['productName']))),
                  subtitle: Text(pick(l, ['serialNo'])),
                ),
            ]);
          },
        ),
      ),
    );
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
          showCheckboxColumn: false,
          dataRowMinHeight: 40,
          dataRowMaxHeight: 56,
          columns: [
            col('ATM ID'),
            col('location'),
            col('Use date'),
            col('MA date'),
            col('Ready date'),
            col('ວັນທີຂໍອາໄຫຼ່'),
            col('ເອກະສານ'),
            col('ຂະບວນການ'),
          ],
          rows: [
            for (final r in rows)
              for (var i = 0; i < (r.bills.isEmpty ? 1 : r.bills.length); i++)
                DataRow(onSelectChanged: (_) => _showCycle(r), cells: [
                  DataCell(Text(r.atm.isEmpty ? '-' : r.atm, style: cs)),
                  DataCell(ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                        (_atmLoc[r.atm] ?? '').isNotEmpty
                            ? _atmLoc[r.atm]!
                            : (r.loc.isEmpty ? '-' : r.loc),
                        style: cs,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                  )),
                  DataCell(Text(d(r.use), style: cs)),
                  DataCell(Text(r.bills.isEmpty ? d(r.ma) : d(r.bills[i].at),
                      style: cs)),
                  DataCell(Text(
                      r.bills.isEmpty ? d(r.ready) : d(r.bills[i].closed),
                      style: cs)),
                  DataCell(Text(r.bills.isEmpty ? '-' : d(r.bills[i].at),
                      style: cs)),
                  DataCell(
                      r.bills.isEmpty
                          ? Text('-', style: cs)
                          : Text(r.bills[i].bill,
                              style: cs.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  decoration: TextDecoration.underline)),
                      onTap:
                          r.bills.isEmpty ? null : () => _openBill(r.bills[i])),
                  DataCell(Text(
                      r.bills.isEmpty ? '-' : 'ສ້າງໃບເບີກ · ${r.bills[i].proc}',
                      style: cs)),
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
        bottom: _byAtm
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: SizedBox(height: 64, child: _currentAtm())),
        actions: [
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
            _chip('bill', 'ໃບເບີກ'),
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
              final tableOn =
                  (cyc.isNotEmpty || (_byAtm && _stays.isNotEmpty)) &&
                      _asTable &&
                      (_filter == 'all' || _filter == 'status');
              final items = all.where((e) {
                if (_filter != 'all' && e.kind != _filter) return false;
                if (tableOn && e.kind == 'bill') return false;
                return true;
              }).toList();
              return RefreshIndicator(
                onRefresh: () async => _reload(),
                child: (items.isEmpty && !tableOn)
                    ? ListView(children: [
                        const SizedBox(height: 120),
                        Center(
                            child: Text('ຍັງບໍ່ມີປະຫວັດ',
                                style: TextStyle(color: p.mut))),
                      ])
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: items.length + (tableOn ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (tableOn && i == 0)
                            return _byAtm
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [_stChips(), _stayTable()])
                                : _cycleTable(cyc);
                          final e = items[tableOn ? i - 1 : i];
                          return cardBox(
                            context,
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: Icon(e.kind == 'part'
                                  ? Icons.build_outlined
                                  : e.kind == 'bill'
                                      ? Icons.receipt_long_outlined
                                      : Icons.swap_horiz),
                              title: Text(
                                  e.bill.isEmpty
                                      ? e.title
                                      : '${e.title}  ·  ໃບເບີກ ${e.bill}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              subtitle: e.sub.isEmpty
                                  ? null
                                  : Text(e.sub,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: p.mut, fontSize: 13)),
                              onTap: e.bill.isEmpty ? null : () => _openBill(e),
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
  final List<_Ev> bills = [];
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
  final bl = evs.where((e) => e.kind == 'bill').toList()
    ..sort((a, b) => (a.at ?? zero).compareTo(b.at ?? zero));
  if (out.isNotEmpty) {
    for (final b in bl) {
      var target = out.first;
      for (final c in out) {
        final u = c.use;
        if (u != null &&
            !(b.at ?? zero).isBefore(u.subtract(const Duration(days: 1)))) {
          target = c;
        }
      }
      target.bills.add(b);
    }
  }
  return out.reversed.toList();
}

String _procOf(Map<String, dynamic> w) {
  final st = pick(w, ['status']);
  final sg = int.tryParse(pick(w, ['stage'])) ?? 0;
  if (st == 'closed') return 'ປິດເຄດ';
  if (st == 'requested') return sg == 3 ? 'ລໍຖ້າອະນຸມັດ' : 'ອັບເອກະສານ';
  if (sg == 4) {
    return pick(w, ['shippedAt']).isEmpty ? 'ສົ່ງອາໄຫຼ່' : 'ຮັບເຄື່ອງ';
  }
  if (sg == 5) return 'ຕິດຕັ້ງ';
  if (sg == 6) return 'ສົ່ງຄືນ';
  if (sg == 7) return 'HQ ຮັບຄືນ';
  return 'ເປີດຢູ່';
}
