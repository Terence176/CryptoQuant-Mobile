import 'dart:async';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../models/quant_models.dart';
import '../services/api_client.dart';

class DashboardScreen extends StatefulWidget {
  final QuantApiClient api;

  const DashboardScreen({super.key, required this.api});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardSnapshot? _snap;
  List<EquityPoint> _curve = [];
  bool _loading = true;
  String? _error;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _refresh();
    _sub = widget.api.events.listen((event) {
      final t = event['type'];
      if ((t == 'dashboard_tick' || t == 'heartbeat' || t == 'kill_switch') && event['data'] is Map) {
        if (mounted) {
          setState(() => _snap = DashboardSnapshot.fromJson(Map<String, dynamic>.from(event['data'])));
        }
      } else if (t == 'trade_executed') {
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = _snap == null;
      _error = null;
    });
    try {
      final results = await Future.wait([widget.api.fetchDashboard(), widget.api.fetchEquityCurve()]);
      if (mounted) {
        setState(() {
          _snap = results[0] as DashboardSnapshot;
          _curve = results[1] as List<EquityPoint>;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _togglePause() async {
    if (_snap == null) return;
    try {
      final updated = await widget.api.setPaused(!_snap!.pausedNewEntries);
      if (mounted) setState(() => _snap = updated);
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _openKillSwitchDialog() async {
    final pinCtrl = TextEditingController();
    bool closeAll = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('紧急停止 (Kill Switch)', style: TextStyle(color: Color(0xFFEF4444))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('将立即停止所有策略新开仓并锁定实盘写权限。'),
              const SizedBox(height: 12),
              CheckboxListTile(
                value: closeAll,
                contentPadding: EdgeInsets.zero,
                title: const Text('同时市价平掉所有当前持仓'),
                onChanged: (v) => setModal(() => closeAll = v ?? false),
              ),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '安全控制 PIN 码', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认急停'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      try {
        final updated = await widget.api.triggerKillSwitch(pinCtrl.text.trim(), closePositions: closeAll);
        if (mounted) setState(() => _snap = updated);
        _snack('已触发紧急停止');
      } catch (e) {
        _snack(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('CryptoQuant 总览'),
        actions: [
          if (_snap != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                label: Text(_snap!.tradingMode, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                backgroundColor: _snap!.tradingMode == 'LIVE'
                    ? (_snap!.liveArmed ? const Color(0xFFEF4444) : Colors.orange)
                    : const Color(0xFF1E3A5F),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  if (_error != null)
                    Card(
                      color: const Color(0xFF3F1D2B),
                      child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
                    ),
                  if (_snap != null) ...[
                    _buildStatusBanner(_snap!),
                    const SizedBox(height: 12),
                    _buildMetricsGrid(_snap!),
                    const SizedBox(height: 12),
                    _buildQuickControls(_snap!),
                    const SizedBox(height: 14),
                    _buildEquityChart(),
                    const SizedBox(height: 14),
                    _buildPositionsSection(_snap!),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildStatusBanner(DashboardSnapshot s) {
    final isKill = s.killSwitchActive;
    final color = isKill ? const Color(0xFFEF4444) : (s.pausedNewEntries ? Colors.orange : const Color(0xFF22C55E));
    final text = isKill
        ? '急停生效中（所有交易已阻断）'
        : (s.pausedNewEntries ? '已暂停新开仓（持仓保护中）' : '24h 引擎运行正常 · 活跃策略 ${s.strategiesActive}/${s.strategiesTotal}');
    return Card(
      child: ListTile(
        leading: Icon(Icons.circle, color: color, size: 14),
        title: Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text('实时推送: ${widget.api.wsLive ? "已连接" : "轮询"} · 敞口: ${s.totalExposure.toStringAsFixed(2)} USDT'),
      ),
    );
  }

  Widget _buildMetricsGrid(DashboardSnapshot s) {
    Widget tile(String label, String value, Color valueColor) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
              const SizedBox(height: 6),
              Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: valueColor)),
            ],
          ),
        ),
      );
    }

    Color pnlColor(double v) => v > 0 ? const Color(0xFF22C55E) : (v < 0 ? const Color(0xFFEF4444) : Colors.white);

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 1.95,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: [
        tile('总权益 (USDT)', s.equity.toStringAsFixed(2), Colors.white),
        tile('当日盈亏', '${s.dailyPnl >= 0 ? "+" : ""}${s.dailyPnl.toStringAsFixed(2)}', pnlColor(s.dailyPnl)),
        tile('浮动盈亏', '${s.unrealizedPnl >= 0 ? "+" : ""}${s.unrealizedPnl.toStringAsFixed(2)}', pnlColor(s.unrealizedPnl)),
        tile('当前回撤', '${(s.drawdownPct * 100).toStringAsFixed(2)}%', s.drawdownPct > 0.05 ? const Color(0xFFEF4444) : Colors.amber),
      ],
    );
  }

  Widget _buildQuickControls(DashboardSnapshot s) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _togglePause,
            icon: Icon(s.pausedNewEntries ? Icons.play_arrow : Icons.pause),
            label: Text(s.pausedNewEntries ? '恢复新开仓' : '暂停新开仓'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: _openKillSwitchDialog,
            icon: const Icon(Icons.warning_amber_rounded),
            label: const Text('紧急急停'),
          ),
        ),
      ],
    );
  }

  Widget _buildEquityChart() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('净值曲线', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 12),
            SizedBox(
              height: 170,
              child: _curve.length < 2
                  ? const Center(child: Text('等待更多净值快照...', style: TextStyle(color: Colors.white54)))
                  : LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: true, drawVerticalLine: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: [for (int i = 0; i < _curve.length; i++) FlSpot(i.toDouble(), _curve[i].equity)],
                            isCurved: true,
                            color: const Color(0xFF38BDF8),
                            barWidth: 2.2,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(show: true, color: const Color(0xFF38BDF8).withValues(alpha: 0.14)),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPositionsSection(DashboardSnapshot s) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('当前持仓 (${s.positions.length})', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 8),
            if (s.positions.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: Text('当前空仓', style: TextStyle(color: Colors.white54))),
              )
            else
              ...s.positions.map((p) {
                final pnl = double.tryParse(p.unrealizedPnl) ?? 0;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Row(
                    children: [
                      Text(p.symbol, style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: p.side == 'LONG' ? const Color(0xFF14532D) : const Color(0xFF7F1D1D),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(p.side == 'LONG' ? '多' : '空', style: const TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                  subtitle: Text('开仓 ${p.entryPrice} · 标记 ${p.markPrice} · 数量 ${p.quantity}'),
                  trailing: Text(
                    '${pnl >= 0 ? "+" : ""}${pnl.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: pnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFEF4444),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
