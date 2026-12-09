import 'package:flutter/material.dart';
import '../services/api_client.dart';

class ActivityScreen extends StatefulWidget {
  final QuantApiClient api;

  const ActivityScreen({super.key, required this.api});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  List<Map<String, dynamic>> _trades = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _alerts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Future.wait([
        widget.api.fetchTrades(),
        widget.api.fetchOrders(),
        widget.api.fetchAlerts(),
      ]);
      if (mounted) {
        setState(() {
          _trades = res[0];
          _orders = res[1];
          _alerts = res[2];
        });
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('成交与告警日志'),
          bottom: const TabBar(
            tabs: [Tab(text: '成交记录'), Tab(text: '委托单'), Tab(text: '风控/告警')],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildList(_trades, (t) {
                    final pnl = double.tryParse(t['realized_pnl']?.toString() ?? '0') ?? 0;
                    return ListTile(
                      title: Text('${t['symbol']} · ${t['action']} (${t['mode']})'),
                      subtitle: Text('价格 ${t['price']} · 数量 ${t['quantity']} · ${t['reason'] ?? ''}'),
                      trailing: Text(
                        pnl == 0 ? '—' : '${pnl > 0 ? "+" : ""}${pnl.toStringAsFixed(2)}',
                        style: TextStyle(color: pnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFEF4444), fontWeight: FontWeight.bold),
                      ),
                    );
                  }),
                  _buildList(_orders, (o) => ListTile(
                        title: Text('${o['symbol']} ${o['side']} ${o['order_type']} · ${o['status']}'),
                        subtitle: Text('数量 ${o['quantity']} @ ${o['price']} · ${o['created_at']}'),
                      )),
                  _buildList(_alerts, (a) => ListTile(
                        leading: Icon(
                          a['level'] == 'CRITICAL' || a['level'] == 'ERROR' ? Icons.error_outline : Icons.notifications_active_outlined,
                          color: a['level'] == 'CRITICAL' || a['level'] == 'ERROR' ? const Color(0xFFEF4444) : Colors.amber,
                        ),
                        title: Text('[${a['level']}] ${a['title']}'),
                        subtitle: Text('${a['message']}\n${a['timestamp']}'),
                      )),
                ],
              ),
      ),
    );
  }

  Widget _buildList(List<Map<String, dynamic>> items, Widget Function(Map<String, dynamic>) builder) {
    return RefreshIndicator(
      onRefresh: _load,
      child: items.isEmpty
          ? ListView(children: const [SizedBox(height: 120), Center(child: Text('暂无记录', style: TextStyle(color: Colors.white54)))])
          : ListView.separated(
              padding: const EdgeInsets.all(10),
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF1F2A3D)),
              itemBuilder: (_, i) => builder(items[i]),
            ),
    );
  }
}
