import 'dart:async';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../models/quant_models.dart';
import '../services/api_client.dart';
import 'strategy_detail_screen.dart';

class DashboardScreen extends StatefulWidget {
  final QuantApiClient api;

  const DashboardScreen({super.key, required this.api});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _tabular = [FontFeature.tabularFigures()];
  DashboardSnapshot? _snap;
  List<EquityPoint> _curve = [];
  String _curveRange = '1d'; // 1d | 7d | 1m | 3m | 1y | all | custom
  String? _customSince;
  double _periodPnl = 0.0;
  double _periodRetPct = 0.0;
  double _periodMaxDdPct = 0.0;
  bool _curveLoading = false;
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
      final results = await Future.wait([
        widget.api.fetchDashboard(),
        widget.api.fetchEquityCurve(range: _curveRange == 'custom' ? 'all' : _curveRange, since: _curveRange == 'custom' ? _customSince : null),
      ]);
      if (mounted) {
        final curveData = results[1] as Map<String, dynamic>;
        setState(() {
          _snap = results[0] as DashboardSnapshot;
          _curve = List<EquityPoint>.from(curveData['points'] ?? []);
          _periodPnl = ((curveData['period_pnl'] ?? 0) as num).toDouble();
          _periodRetPct = ((curveData['period_return_pct'] ?? 0) as num).toDouble();
          _periodMaxDdPct = ((curveData['period_max_drawdown_pct'] ?? 0) as num).toDouble();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectCurveRange(String rangeKey) async {
    if (rangeKey == 'custom') {
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        initialDate: _customSince != null ? (DateTime.tryParse(_customSince!) ?? now.subtract(const Duration(days: 7))) : now.subtract(const Duration(days: 7)),
        firstDate: DateTime(2024, 1, 1),
        lastDate: now,
        helpText: '选择起始日期（自该日起展示权益变化）',
      );
      if (picked == null) return;
      final ds = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      setState(() {
        _curveRange = 'custom';
        _customSince = ds;
        _curveLoading = true;
      });
    } else {
      setState(() {
        _curveRange = rangeKey;
        _curveLoading = true;
      });
    }
    try {
      final curveData = await widget.api.fetchEquityCurve(
        range: _curveRange == 'custom' ? 'all' : _curveRange,
        since: _curveRange == 'custom' ? _customSince : null,
      );
      if (mounted) {
        setState(() {
          _curve = List<EquityPoint>.from(curveData['points'] ?? []);
          _periodPnl = ((curveData['period_pnl'] ?? 0) as num).toDouble();
          _periodRetPct = ((curveData['period_return_pct'] ?? 0) as num).toDouble();
          _periodMaxDdPct = ((curveData['period_max_drawdown_pct'] ?? 0) as num).toDouble();
        });
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _curveLoading = false);
    }
  }

  String _fmtAxisTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    if (_curveRange == '1d') {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _fmtTooltipTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _togglePause() async {
    if (_snap == null) return;
    try {
      final updated = await widget.api.setPaused(!_snap!.pausedNewEntries);
      if (mounted) setState(() => _snap = updated);
      _snack(updated.pausedNewEntries ? '已暂停全部新开仓' : '已恢复新开仓');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _openKillSwitchDialog() async {
    final pinCtrl = TextEditingController();
    bool closeAll = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          backgroundColor: const Color(0xFF101726),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFF43F5E)),
              SizedBox(width: 8),
              Text('紧急急停 (Kill Switch)', style: TextStyle(color: Color(0xFFF43F5E), fontSize: 17)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('将立即暂停全部策略新开仓并锁定实盘写权限。', style: TextStyle(color: Color(0xFFCBD5E1))),
              const SizedBox(height: 10),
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
                decoration: const InputDecoration(labelText: '6 位安全控制 PIN 码', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF43F5E)),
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
        _snack('已触发紧急急停');
      } catch (e) {
        _snack(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _closeSinglePosition(PositionItem pos) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF101726),
        title: Text('市价平仓 ${pos.symbol}'),
        content: Text('确定按当前标记价 ${pos.markPrice} 立即平掉 ${pos.side == 'LONG' ? '多单' : '空单'} (${pos.quantity}) 吗？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF43F5E)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认平仓'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        final updated = await widget.api.closePosition(pos.symbol, strategyId: pos.strategyId);
        if (mounted) setState(() => _snap = updated);
        _snack('已平仓 ${pos.symbol}');
      } catch (e) {
        _snack(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _editPositionStops(PositionItem pos) async {
    final slCtrl = TextEditingController(text: pos.stopLoss ?? '');
    final tpCtrl = TextEditingController(text: pos.takeProfit ?? '');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF101726),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(left: 20, right: 20, top: 20, bottom: MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('调整止损 / 止盈 · ${pos.symbol}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('开仓价 ${pos.entryPrice} · 当前标记价 ${pos.markPrice}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
            const SizedBox(height: 16),
            TextField(
              controller: slCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: '止损价 (SL)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.shield_outlined, color: Color(0xFFF43F5E))),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tpCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: '止盈价 (TP)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.flag_outlined, color: Color(0xFF22C55E))),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存最新止损止盈'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      try {
        await widget.api.updatePositionStops(
          pos.symbol,
          stopLoss: double.tryParse(slCtrl.text.trim()),
          takeProfit: double.tryParse(tpCtrl.text.trim()),
          strategyId: pos.strategyId,
        );
        await _refresh();
        _snack('止损/止盈已更新');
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
    final s = _snap;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.api.wsLive ? const Color(0xFF22C55E) : const Color(0xFFFBBF24),
              ),
            ),
            const SizedBox(width: 8),
            const Text('CryptoQuant'),
          ],
        ),
        actions: [
          if (s != null)
            Container(
              margin: const EdgeInsets.only(right: 14),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: s.tradingMode == 'LIVE'
                    ? const Color(0xFF4C0519)
                    : const Color(0xFF0E2A47),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: s.tradingMode == 'LIVE' ? const Color(0xFFF43F5E) : const Color(0xFF38BDF8),
                ),
              ),
              child: Text(
                s.tradingMode == 'PAPER' ? 'PAPER 模拟盘' : (s.tradingMode == 'TESTNET' ? 'TESTNET 测试网' : 'LIVE 实盘'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: s.tradingMode == 'LIVE' ? const Color(0xFFFDA4AF) : const Color(0xFF7DD3FC),
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                children: [
                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: const Color(0xFF3F1D2B), borderRadius: BorderRadius.circular(12)),
                      child: Text(_error!, style: const TextStyle(color: Color(0xFFFDA4AF))),
                    ),
                  if (s != null) ...[
                    if ((widget.api.hotConfig['announcement'] ?? '').toString().isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0E2A47),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.campaign_rounded, size: 17, color: Color(0xFF38BDF8)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                widget.api.hotConfig['announcement'].toString(),
                                style: const TextStyle(fontSize: 12, color: Color(0xFFE0F2FE)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    _buildHeroEquityCard(s),
                    const SizedBox(height: 12),
                    _buildEmergencyBar(s),
                    const SizedBox(height: 14),
                    _buildEquityChart(),
                    const SizedBox(height: 16),
                    _buildPositionsHeader(s),
                    const SizedBox(height: 10),
                    if (s.positions.isEmpty)
                      _buildEmptyPositionsCard(s)
                    else
                      ...s.positions.map(_buildProPositionCard),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildHeroEquityCard(DashboardSnapshot s) {
    final pnlPos = s.dailyPnl >= 0;
    final pnlColor = pnlPos ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);
    final dayPct = s.equity > 0 ? (s.dailyPnl / s.equity * 100) : 0.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF13223A), Color(0xFF0D1526)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF233654)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('账户总权益 (USDT)', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w500)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: s.killSwitchActive
                      ? const Color(0xFF4C0519)
                      : (s.pausedNewEntries ? const Color(0xFF422006) : const Color(0xFF052E16)),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  s.killSwitchActive ? '急停中' : (s.pausedNewEntries ? '已暂停开仓' : '运行中 · ${s.strategiesActive}策略'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: s.killSwitchActive
                        ? const Color(0xFFF43F5E)
                        : (s.pausedNewEntries ? const Color(0xFFFBBF24) : const Color(0xFF4ADE80)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            s.equity.toStringAsFixed(2),
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -0.5, fontFeatures: _tabular),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: pnlColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '今日 ${pnlPos ? "+" : ""}${s.dailyPnl.toStringAsFixed(2)} (${pnlPos ? "+" : ""}${dayPct.toStringAsFixed(2)}%)',
                  style: TextStyle(color: pnlColor, fontSize: 12, fontWeight: FontWeight.w700, fontFeatures: _tabular),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '回撤 ${(s.drawdownPct * 100).toStringAsFixed(2)}%',
                  style: TextStyle(
                    color: s.drawdownPct > 0.05 ? const Color(0xFFF43F5E) : const Color(0xFFCBD5E1),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: _tabular,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFF1E2F4A)),
          const SizedBox(height: 12),
          Row(
            children: [
              _miniMetric('可用余额', s.balance.toStringAsFixed(2), Colors.white),
              _miniMetric('浮动盈亏', '${s.unrealizedPnl >= 0 ? "+" : ""}${s.unrealizedPnl.toStringAsFixed(2)}',
                  s.unrealizedPnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E)),
              _miniMetric('当前敞口', s.totalExposure.toStringAsFixed(1), const Color(0xFF38BDF8)),
            ],
          ),
        ],
      ),
    );
  }

  String _fmtPrice(String? raw) {
    if (raw == null || raw.isEmpty) return '未设';
    final v = double.tryParse(raw);
    if (v == null) return raw;
    return v.abs() >= 10 ? v.toStringAsFixed(2) : v.toStringAsFixed(4);
  }

  Widget _miniMetric(String label, String val, Color color) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                val,
                maxLines: 1,
                style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700, fontFeatures: _tabular),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmergencyBar(DashboardSnapshot s) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _togglePause,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              side: BorderSide(color: s.pausedNewEntries ? const Color(0xFF22C55E) : const Color(0xFFFBBF24)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: Icon(s.pausedNewEntries ? Icons.play_arrow_rounded : Icons.pause_rounded,
                color: s.pausedNewEntries ? const Color(0xFF22C55E) : const Color(0xFFFBBF24)),
            label: Text(
              s.pausedNewEntries ? '恢复新开仓' : '紧急暂停开仓',
              style: TextStyle(color: s.pausedNewEntries ? const Color(0xFF22C55E) : const Color(0xFFFBBF24), fontWeight: FontWeight.w600),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _openKillSwitchDialog,
            icon: const Icon(Icons.gpp_bad_outlined, size: 19),
            label: const Text('紧急急停/平仓', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }

  Widget _buildEquityChart() {
    final isUp = _periodPnl >= 0;
    final lineColor = isUp ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);
    final ranges = [
      ('1d', '近1天'),
      ('7d', '近7天'),
      ('1m', '近1月'),
      ('3m', '近3月'),
      ('1y', '近1年'),
      ('all', '全部'),
      ('custom', _curveRange == 'custom' && _customSince != null ? '自${_customSince!.substring(5)}' : '自选日'),
    ];

    double minY = 0;
    double maxY = 100;
    if (_curve.isNotEmpty) {
      minY = _curve.map((e) => e.equity).reduce((a, b) => a < b ? a : b);
      maxY = _curve.map((e) => e.equity).reduce((a, b) => a > b ? a : b);
      final pad = (maxY - minY).abs() < 1e-6 ? (maxY * 0.002 + 1.0) : (maxY - minY) * 0.14;
      minY -= pad;
      maxY += pad;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('权益变化曲线', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (_curve.length >= 2)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: lineColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${isUp ? "+" : ""}${_periodPnl.toStringAsFixed(2)}U (${isUp ? "+" : ""}${_periodRetPct.toStringAsFixed(2)}%)',
                      style: TextStyle(color: lineColor, fontSize: 11.5, fontWeight: FontWeight.w700, fontFeatures: _tabular),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ranges.map((pair) {
                  final active = _curveRange == pair.$1;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _selectCurveRange(pair.$1),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: active ? const Color(0xFF1E3A5F) : const Color(0xFF0B111E),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: active ? const Color(0xFF38BDF8) : const Color(0xFF1E2B42)),
                        ),
                        child: Text(
                          pair.$2,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                            color: active ? const Color(0xFF7DD3FC) : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 185,
              child: _curveLoading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                  : _curve.length < 2
                      ? const Center(child: Text('该时间段暂无足够权益快照，引擎每 30 秒自动记录', style: TextStyle(color: Color(0xFF64748B), fontSize: 12)))
                      : LineChart(
                          LineChartData(
                            minY: minY,
                            maxY: maxY,
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              getDrawingHorizontalLine: (_) => const FlLine(color: Color(0xFF1A253A), strokeWidth: 1),
                            ),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 52,
                                  interval: ((maxY - minY) / 3).clamp(0.1, 1e9).toDouble(),
                                  getTitlesWidget: (val, meta) {
                                    if (val <= minY + 1e-6 || val >= maxY - 1e-6) return const SizedBox.shrink();
                                    return Text(
                                      val >= 1000 ? '${(val / 1000).toStringAsFixed(2)}k' : val.toStringAsFixed(1),
                                      style: const TextStyle(color: Color(0xFF64748B), fontSize: 9.5, fontFeatures: _tabular),
                                    );
                                  },
                                ),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 22,
                                  interval: ((_curve.length - 1) / 3).clamp(1.0, 1e9).toDouble(),
                                  getTitlesWidget: (val, meta) {
                                    final idx = val.round().clamp(0, _curve.length - 1).toInt();
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        _fmtAxisTime(_curve[idx].timestamp),
                                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 9.5, fontFeatures: _tabular),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            lineTouchData: LineTouchData(
                              touchTooltipData: LineTouchTooltipData(
                                getTooltipItems: (spots) => spots.map((s) {
                                  final idx = s.x.round().clamp(0, _curve.length - 1).toInt();
                                  final pt = _curve[idx];
                                  final diff = pt.equity - _curve.first.equity;
                                  return LineTooltipItem(
                                    '${_fmtTooltipTime(pt.timestamp)}\n${pt.equity.toStringAsFixed(2)} U (${diff >= 0 ? "+" : ""}${diff.toStringAsFixed(2)})',
                                    const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                                  );
                                }).toList(),
                              ),
                            ),
                            lineBarsData: [
                              LineChartBarData(
                                spots: [for (int i = 0; i < _curve.length; i++) FlSpot(i.toDouble(), _curve[i].equity)],
                                isCurved: true,
                                preventCurveOverShooting: true,
                                color: lineColor,
                                barWidth: 2.2,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(
                                  show: true,
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [lineColor.withValues(alpha: 0.24), lineColor.withValues(alpha: 0.0)],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
            ),
            if (_curve.length >= 2) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('区间最大回撤 ${_periodMaxDdPct.toStringAsFixed(2)}%', style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
                  Text('${_curve.length} 个采样点 · 长按图表查看精确时间', style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPositionsHeader(DashboardSnapshot s) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('模拟盘实时持仓 (${s.positions.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const Text('含开仓逻辑与止损轨道', style: TextStyle(color: Color(0xFF64748B), fontSize: 11)),
      ],
    );
  }

  Widget _buildEmptyPositionsCard(DashboardSnapshot s) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(
          children: [
            const Icon(Icons.radar_rounded, size: 36, color: Color(0xFF38BDF8)),
            const SizedBox(height: 10),
            const Text('当前空仓 · 策略正在 24h 盯盘中', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 4),
            Text(
              s.strategiesActive > 0
                  ? '已有 ${s.strategiesActive} 个策略运行中，触发信号后将自动模拟开仓并显示止损位'
                  : '前往底部「Top100」标签页，一键启动历史高收益策略模拟盘',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProPositionCard(PositionItem p) {
    final pnl = double.tryParse(p.unrealizedPnl) ?? 0.0;
    final isLong = p.side == 'LONG';
    final sideColor = isLong ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);
    final pnlColor = pnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);

    // Compute normalized position of markPrice between SL and TP (0.0 = at SL, 1.0 = at TP)
    double? progress;
    final sl = double.tryParse(p.stopLoss ?? '');
    final tp = double.tryParse(p.takeProfit ?? '');
    final mark = double.tryParse(p.markPrice);
    if (sl != null && tp != null && mark != null && (tp - sl).abs() > 1e-9) {
      progress = ((mark - sl) / (tp - sl)).clamp(0.0, 1.0);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Symbol + Direction + Leverage + PnL/ROE
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: sideColor.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
                  child: Text('${isLong ? "做多" : "做空"} ${p.leverage}x', style: TextStyle(color: sideColor, fontWeight: FontWeight.w700, fontSize: 12)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GestureDetector(
                    onTap: p.strategyId.isEmpty
                        ? null
                        : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => StrategyDetailScreen(api: widget.api, strategyId: p.strategyId, title: p.strategyName),
                              ),
                            ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.symbol, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        Row(
                          children: [
                            Flexible(
                              child: Text(p.strategyName, style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11), overflow: TextOverflow.ellipsis),
                            ),
                            if (p.strategyId.isNotEmpty) const Icon(Icons.chevron_right, size: 13, color: Color(0xFF38BDF8)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${pnl >= 0 ? "+" : ""}${pnl.toStringAsFixed(2)} USDT',
                      style: TextStyle(color: pnlColor, fontSize: 15, fontWeight: FontWeight.w800, fontFeatures: _tabular),
                    ),
                    Text(
                      '${p.roePct >= 0 ? "+" : ""}${p.roePct.toStringAsFixed(2)}%',
                      style: TextStyle(color: pnlColor, fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: _tabular),
                    ),
                  ],
                ),
              ],
            ),

            // Row 2: Entry Reason box (怎么开的仓)
            if (p.entryReason.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF162033),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF233552)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFF38BDF8)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '开仓逻辑：${p.entryReason}',
                        style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Row 3: Price strip
            const SizedBox(height: 12),
            Row(
              children: [
                _miniMetric('开仓均价', _fmtPrice(p.entryPrice), Colors.white),
                _miniMetric('当前标记价', _fmtPrice(p.markPrice), const Color(0xFF38BDF8)),
                _miniMetric('仓位名义(U)', _fmtPrice(p.notional), Colors.white),
              ],
            ),

            // Row 4: Visual SL <-> TP Track Bar (止损到哪里)
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0B111E),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '止损 SL${p.distanceToSlPct != null ? " (距${p.distanceToSlPct}%)" : ""}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFFFB7185), fontSize: 10.5, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _fmtPrice(p.stopLoss),
                                style: const TextStyle(color: Color(0xFFF43F5E), fontSize: 13, fontWeight: FontWeight.w800, fontFeatures: _tabular),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '止盈 TP${p.distanceToTpPct != null ? " (距${p.distanceToTpPct}%)" : ""}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFF4ADE80), fontSize: 10.5, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                _fmtPrice(p.takeProfit),
                                style: const TextStyle(color: Color(0xFF22C55E), fontSize: 13, fontWeight: FontWeight.w800, fontFeatures: _tabular),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (progress != null) ...[
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor: const Color(0xFF3F1D2B),
                        valueColor: AlwaysStoppedAnimation<Color>(progress < 0.25 ? const Color(0xFFF43F5E) : const Color(0xFF22C55E)),
                      ),
                    ),
                  ],
                  if (p.stopLossRule.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text('止损规则：${p.stopLossRule}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                  ],
                ],
              ),
            ),

            // Row 5: Single-position quick actions
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _editPositionStops(p),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      side: const BorderSide(color: Color(0xFF2A3B58)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.tune, size: 16),
                    label: const Text('调止损/止盈', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _closeSinglePosition(p),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF3F1D2B),
                      foregroundColor: const Color(0xFFFDA4AF),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('一键平仓', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
