import 'package:flutter/material.dart';
import 'api.dart';
import 'pages.dart';
import 'widgets.dart';
import 'withdraw_list.dart';
import 'stock_request.dart';
import 'request_status_page.dart';

/// Bottom bar for pushed pages. Shows only what the role is allowed to open.
class ShellBar extends StatefulWidget {
  const ShellBar({super.key});
  @override
  State<ShellBar> createState() => _ShellBarState();
}

class _ShellBarState extends State<ShellBar> {
  int _pending = 0;

  bool get _canReq =>
      Api.can('REQUEST_SEND') || Api.can('REQUEST_APPROVE');

  @override
  void initState() {
    super.initState();
    if (_canReq) _loadPending();
  }

  /// pending requests waiting for MY branch to approve
  Future<void> _loadPending() async {
    try {
      final mine = Api.user?['branchId'];
      final rows = asList(await Api.get('/stock/requests'));
      var n = 0;
      for (final r in rows) {
        if (pick(r, ['status']) == 'pending') {
          if (mine == null || '${r['supBranchId']}' == '$mine') n++;
        }
      }
      if (mounted) setState(() => _pending = n);
    } catch (_) {}
  }

  void _go(BuildContext context, int page) {
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    switch (page) {
      case 0:
        nav.push(MaterialPageRoute(builder: (_) => const StockRequestsPage()));
        break;
      case 1:
        nav.push(MaterialPageRoute(builder: (_) => const WithdrawListPage()));
        break;
      case 2:
        nav.push(MaterialPageRoute(builder: (_) => const HistoryScreen()));
        break;
      case 3:
        nav.push(MaterialPageRoute(builder: (_) => const RequestStatusPage()));
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <int>[];
    final items = <Widget>[];
    if (_canReq) {
      pages.add(0);
      items.add(const NavigationDestination(
          icon: Icon(Icons.list_alt_outlined), label: 'ລາຍການຂໍ'));
    }
    if (Api.can('ISSUE') || Api.can('ATM_MANAGE') || Api.can('REPORT_VIEW')) {
      pages.add(1);
      items.add(const NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined), label: 'ເບີກອາໄຫຼ່'));
    }
    if (Api.can('STOCK_VIEW') || Api.can('REPORT_VIEW')) {
      pages.add(2);
      items.add(const NavigationDestination(
          icon: Icon(Icons.history_outlined), label: 'ປະຫວັດ'));
    }
    if (_canReq) {
      pages.add(3);
      items.add(NavigationDestination(
          icon: Badge(
              isLabelVisible: _pending > 0,
              label: Text('$_pending'),
              child: const Icon(Icons.fact_check_outlined)),
          label: 'ສະຖານະ'));
    }
    if (items.length < 2) return const SizedBox.shrink();
    return NavigationBar(
      selectedIndex: 0,
      onDestinationSelected: (i) => _go(context, pages[i]),
      destinations: items,
    );
  }
}
