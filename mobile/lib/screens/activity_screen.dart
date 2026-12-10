import 'package:flutter/material.dart';
import '../services/api_client.dart';

class ActivityScreen extends StatefulWidget {
  final QuantApiClient api;

  const ActivityScreen({super.key, required this.api});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  static const _tabular = [FontFeature.tabularFigures()];
  List<Map<String, dynamic>> _posHistory = [];
  int _histCount = 0;
  double? _histWinRate;
  double _histTotalPnl = 0.0;
  String _histSymbol = 'ALL';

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
        widget.api.fetchPositionHistory(symbol: _histSymbol),
        widget.api.fetchTrades(),
        widget.api.fetchOrders(),
        widget.api.fetchAlerts(),
      ]);
      if (mounted) {
        final hist = res[0] as Map<String, dynamic>;
        setState(() {
          _posHistory = ((hist['items'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
          _histCount = ((hist['count'] ?? _posHistory.length) as num).toInt();
          _histWinRate = hist['win_rate_pct'] != null ? (hist['win_rate_pct'] as num).toDouble() : null;
          _histTotalPnl = ((hist['total_pnl'] ?? 0) as num).toDouble();
          _trades = res[1] as List<Map<String, dynamic>>;
          _orders = res[2] as List<Map<String, dynamic>>;
          _alerts = res[3] as List<Map<String, dynamic>>;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _fmtTime(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('仓位历史与流水', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          bottom: const TabBar(
            isScrollable: false,
            indicatorColor: Color(0xFFFBBF24),
            labelColor: Colors.white,
            unselectedLabelColor: Color(0xFF94A3B8),
            labelStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            tabs: [
              Tab(text: '仓位历史'),
              Tab(text: '历史成交'),
              Tab(text: '委托单'),
              Tab(text: '风控告警'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildPositionHistoryTab(),
                  _buildList(_trades, (t) {
                    final pnl = double.tryParse(t['realized_pnl']?.toString() ?? '0') ?? 0;
                    return ListTile(
                      title: Text('${t['symbol']} · ${t['action']} (${t['mode']})', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                      subtitle: Text('价格 ${t['price']} · 数量 ${t['quantity']} · 手续费 ${t['fee'] ?? 0}\n${t['reason'] ?? ''}',
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                      trailing: Text(
                        pnl == 0 ? '—' : '${pnl > 0 ? "+" : ""}${pnl.toStringAsFixed(2)}',
                        style: TextStyle(color: pnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E), fontWeight: FontWeight.bold, fontFeatures: _tabular),
                      ),
                    );
                  }),
                  _buildList(_orders, (o) => ListTile(
                        title: Text('${o['symbol']} ${o['side']} ${o['order_type']} · ${o['status']}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                        subtitle: Text('数量 ${o['quantity']} @ ${o['price']} · ${_fmtTime(o['created_at']?.toString())}',
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                      )),
                  _buildList(_alerts, (a) => ListTile(
                        leading: Icon(
                          a['level'] == 'CRITICAL' || a['level'] == 'ERROR' ? Icons.error_outline : Icons.notifications_active_outlined,
                          color: a['level'] == 'CRITICAL' || a['level'] == 'ERROR' ? const Color(0xFFF43F5E) : Colors.amber,
                        ),
                        title: Text('[${a['level']}] ${a['title']}', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                        subtitle: Text('${a['message']}\n${_fmtTime(a['timestamp']?.toString())}',
                            style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                      )),
                ],
              ),
      ),
    );
  }

  Widget _buildPositionHistoryTab() {
    final pnlPos = _histTotalPnl >= 0;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: const BoxDecoration(
            color: Color(0xFF0B111E),
            border: Border(bottom: BorderSide(color: Color(0xFF1E2B42))),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  ...[('ALL', '全部合约'), ('BTCUSDT', 'BTC'), ('ETHUSDT', 'ETH')].map((p) {
                    final active = _histSymbol == p.$1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          if (_histSymbol != p.$1) {
                            setState(() => _histSymbol = p.$1);
                            _load();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: active ? const Color(0xFF1E3A5F) : const Color(0xFF101726),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: active ? const Color(0xFF38BDF8) : const Color(0xFF1E2B42)),
                          ),
                          child: Text(
                            p.$2,
                            style: TextStyle(fontSize: 11.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: active ? const Color(0xFF7DD3FC) : const Color(0xFF94A3B8)),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      Text('已平仓 $_histCount 笔', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontFeatures: _tabular)),
                      const SizedBox(width: 14),
                      Text('胜率 ${_histWinRate != null ? "${_histWinRate!.toStringAsFixed(1)}%" : "—"}',
                          style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11.5, fontWeight: FontWeight.w600, fontFeatures: _tabular)),
                      const SizedBox(width: 14),
                      Text(
                        '累计净盈亏 ${pnlPos ? "+" : ""}${_histTotalPnl.toStringAsFixed(2)} U',
                        style: TextStyle(
                          color: pnlPos ? const Color(0xFF22C55E) : const Color(0xFFF43F5E),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _posHistory.isEmpty
                ? ListView(
                    children: const [
                      SizedBox(height: 120),
                      Center(child: Text('暂无已平仓历史记录，策略触发止盈/止损后将自动归档到这里', style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5))),
                    ],
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                    itemCount: _posHistory.length,
                    itemBuilder: (_, idx) => _buildPositionHistoryCard(_posHistory[idx]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildPositionHistoryCard(Map<String, dynamic> h) {
    final isLong = (h['side'] ?? 'LONG').toString().toUpperCase() == 'LONG';
    final sideColor = isLong ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);
    final pnl = ((h['realized_pnl'] ?? 0) as num).toDouble();
    final roe = ((h['roe_pct'] ?? 0) as num).toDouble();
    final pnlColor = pnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row (Binance minimalist style)
            Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: sideColor, borderRadius: BorderRadius.circular(5)),
                  child: Text(isLong ? '买' : '卖', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 8),
                Text((h['symbol'] ?? '').toString(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(4)),
                  child: Text((h['mode'] ?? 'PAPER') == 'PAPER' ? '模拟盘 1X' : '永续 1X', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10)),
                ),
                const Spacer(),
                Text((h['status'] ?? '完全平仓').toString(), style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5, fontWeight: FontWeight.w600)),
              ],
            ),
            if ((h['strategy_name'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 5),
              Text('策略：${h['strategy_name']}', style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 12),

            // Metric Row 1: Realized PnL | ROE | Closed Qty
            Row(
              children: [
                _histCol('已实现盈亏 (USDT)', '${pnl >= 0 ? "+" : ""}${pnl.toStringAsFixed(2)}', pnlColor, CrossAxisAlignment.start),
                _histCol('收益率', '${roe >= 0 ? "+" : ""}${roe.toStringAsFixed(2)}%', pnlColor, CrossAxisAlignment.center),
                _histCol('已平仓量', '${h['quantity'] ?? 0}', Colors.white, CrossAxisAlignment.end),
              ],
            ),
            const SizedBox(height: 10),

            // Metric Row 2: Entry Price | Close Price | Total Fee
            Row(
              children: [
                _histCol('开仓均价', '${h['entry_price'] ?? 0}', Colors.white, CrossAxisAlignment.start),
                _histCol('平仓均价', '${h['close_price'] ?? 0}', Colors.white, CrossAxisAlignment.center),
                _histCol('往返手续费(U)', '${h['total_fee'] ?? 0}', const Color(0xFFCBD5E1), CrossAxisAlignment.end),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: Color(0xFF1E2B42)),
            const SizedBox(height: 8),

            // Timestamps + Holding Duration
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('开仓时间', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                Text(_fmtTime(h['opened_at']?.toString()), style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontFeatures: _tabular)),
              ],
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('已平仓 (持仓：${h['holding_text'] ?? "—"})', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                Text(_fmtTime(h['closed_at']?.toString()), style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontFeatures: _tabular)),
              ],
            ),
            if ((h['close_reason'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 5),
              Text('平仓说明：${h['close_reason']}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5), maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
          ],
        ),
      ),
    );
  }

  Widget _histCol(String label, String val, Color color, CrossAxisAlignment align) {
    final alignment = align == CrossAxisAlignment.start
        ? Alignment.centerLeft
        : (align == CrossAxisAlignment.end ? Alignment.centerRight : Alignment.center);
    return Expanded(
      child: Column(
        crossAxisAlignment: align,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: alignment,
            child: Text(val, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700, fontFeatures: _tabular)),
          ),
        ],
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
