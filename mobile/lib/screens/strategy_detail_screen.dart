import 'package:flutter/material.dart';
import '../services/api_client.dart';

class StrategyDetailScreen extends StatefulWidget {
  final QuantApiClient api;
  final int? top100Rank;
  final String? strategyId;
  final String title;

  const StrategyDetailScreen({
    super.key,
    required this.api,
    this.top100Rank,
    this.strategyId,
    required this.title,
  });

  @override
  State<StrategyDetailScreen> createState() => _StrategyDetailScreenState();
}

class _StrategyDetailScreenState extends State<StrategyDetailScreen> {
  static const _tabular = [FontFeature.tabularFigures()];
  Map<String, dynamic>? _detail;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = widget.top100Rank != null
          ? await widget.api.fetchTop100Detail(widget.top100Rank!)
          : await widget.api.fetchStrategyDetail(widget.strategyId!);
      if (mounted) setState(() => _detail = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deployOrToggle() async {
    final d = _detail;
    if (d == null) return;
    setState(() => _busy = true);
    try {
      final deployed = d['deployed'] == true;
      if (!deployed && widget.top100Rank != null) {
        await widget.api.deployTop100One(widget.top100Rank!, notional: 200);
        _snack('已加入模拟盘并开始 24h 盯盘');
      } else if (deployed && d['deployed_id'] != null) {
        final next = !(d['enabled'] == true);
        await widget.api.toggleStrategy(d['deployed_id'].toString(), next);
        _snack(next ? '策略已启动运行' : '策略已暂停');
      }
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: Color(0xFFF43F5E))),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _load, child: const Text('重试')),
                    ],
                  ),
                )
              : d == null
                  ? const SizedBox.shrink()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 90),
                        children: [
                          _buildHeaderCard(d),
                          const SizedBox(height: 12),
                          _buildLivePerformanceCard(d),
                          const SizedBox(height: 12),
                          _buildPositionHistorySection(d),
                          const SizedBox(height: 12),
                          _buildRuleSection(
                            title: '开仓进场条件',
                            subtitle: '满足以下条件时自动开仓',
                            icon: Icons.login_rounded,
                            accent: const Color(0xFF22C55E),
                            rules: List<Map<String, dynamic>>.from(d['entry_rules'] ?? []),
                          ),
                          const SizedBox(height: 12),
                          _buildRuleSection(
                            title: '止盈与止损离场规则',
                            subtitle: '风控保护与平仓条件',
                            icon: Icons.shield_outlined,
                            accent: const Color(0xFFF43F5E),
                            rules: List<Map<String, dynamic>>.from(d['exit_rules'] ?? []),
                          ),
                          const SizedBox(height: 12),
                          _buildRuleSection(
                            title: '手续费与执行方式',
                            subtitle: '挂单/市价与滑点口径',
                            icon: Icons.receipt_long_outlined,
                            accent: const Color(0xFF38BDF8),
                            rules: List<Map<String, dynamic>>.from(d['execution_rules'] ?? []),
                          ),
                          const SizedBox(height: 12),
                          _buildParamsCard(Map<String, dynamic>.from(d['params'] ?? {})),
                          if ((d['recent_trades'] as List?)?.isNotEmpty == true) ...[
                            const SizedBox(height: 12),
                            _buildRecentTradesCard(List<Map<String, dynamic>>.from(d['recent_trades'])),
                          ],
                          if ((d['source_preview'] ?? '').toString().isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _buildSourceCard(d['source_preview'].toString()),
                          ],
                        ],
                      ),
                    ),
      bottomNavigationBar: d == null
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: const BoxDecoration(
                  color: Color(0xFF0B111E),
                  border: Border(top: BorderSide(color: Color(0xFF1E2B42))),
                ),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _deployOrToggle,
                  style: FilledButton.styleFrom(
                    backgroundColor: d['deployed'] == true
                        ? (d['enabled'] == true ? const Color(0xFF78350F) : const Color(0xFF16A34A))
                        : const Color(0xFF0EA5E9),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: Icon(
                    d['deployed'] == true
                        ? (d['enabled'] == true ? Icons.pause_circle_outline : Icons.play_circle_outline)
                        : Icons.rocket_launch_rounded,
                  ),
                  label: Text(
                    _busy
                        ? '处理中...'
                        : (d['deployed'] == true
                            ? (d['enabled'] == true ? '暂停该策略运行' : '恢复该策略运行')
                            : '一键加入模拟盘运行 (200U)'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildHeaderCard(Map<String, dynamic> d) {
    final meta = d['top100_meta'] is Map ? Map<String, dynamic>.from(d['top100_meta']) : null;
    final dir = (d['direction'] ?? 'BOTH').toString();
    final dirColor = dir == 'LONG' ? const Color(0xFF22C55E) : (dir == 'SHORT' ? const Color(0xFFF43F5E) : const Color(0xFF38BDF8));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text((d['name'] ?? '').toString(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _badge((d['symbol'] ?? '').toString(), const Color(0xFFFBBF24)),
                _badge((d['timeframe'] ?? '').toString(), const Color(0xFFA78BFA)),
                _badge((d['direction_cn'] ?? dir).toString(), dirColor),
                _badge('家族 ${d['family'] ?? ''}', const Color(0xFF38BDF8)),
                if (meta != null && meta['year'] != null)
                  _badge(meta['year'] == '连续' ? '跨年连续' : '${meta['year']}年回测', const Color(0xFF94A3B8)),
                if (meta != null && meta['trades'] != null) _badge('${meta['trades']}笔样本', const Color(0xFF38BDF8)),
              ],
            ),
            if (meta != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xFF0B111E), borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    _metric('历史收益', '+${((meta['return_pct'] ?? 0) as num).toStringAsFixed(1)}%', const Color(0xFF22C55E)),
                    _metric('最大回撤', meta['max_drawdown_pct'] != null ? '${(meta['max_drawdown_pct'] as num).toStringAsFixed(1)}%' : '—', const Color(0xFFFBBF24)),
                    _metric('历史胜率', meta['win_rate_pct'] != null ? '${(meta['win_rate_pct'] as num).toStringAsFixed(1)}%' : '—', const Color(0xFF38BDF8)),
                    _metric('夏普', meta['sharpe'] != null ? (meta['sharpe'] as num).toStringAsFixed(2) : '—', const Color(0xFFE2E8F0)),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _fmtTs(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildLivePerformanceCard(Map<String, dynamic> d) {
    final perf = d['performance_summary'] is Map ? Map<String, dynamic>.from(d['performance_summary']) : <String, dynamic>{};
    final isLive = (d['execution_mode']?.toString().toUpperCase() == 'LIVE');
    final baseCap = ((perf['base_capital_u'] ?? 200) as num).toDouble();
    final safeCap = baseCap >= 1.0 ? baseCap : 200.0;
    final totalPnl = ((perf['total_pnl'] ?? 0) as num).toDouble();
    final returnPct = perf['return_pct'] != null ? (perf['return_pct'] as num).toDouble() : (totalPnl / safeCap * 100.0);
    final realized = ((perf['realized_pnl'] ?? 0) as num).toDouble();
    final realizedPct = perf['realized_return_pct'] != null ? (perf['realized_return_pct'] as num).toDouble() : (realized / safeCap * 100.0);
    final unrealized = ((perf['unrealized_pnl'] ?? 0) as num).toDouble();
    final unrealizedPct = perf['unrealized_return_pct'] != null ? (perf['unrealized_return_pct'] as num).toDouble() : (unrealized / safeCap * 100.0);
    final closedCnt = ((perf['closed_count'] ?? 0) as num).toInt();
    final openCnt = ((perf['open_count'] ?? 0) as num).toInt();
    final wins = ((perf['wins'] ?? 0) as num).toInt();
    final losses = ((perf['losses'] ?? 0) as num).toInt();
    final winRate = perf['win_rate_pct'] != null ? (perf['win_rate_pct'] as num).toDouble() : null;
    final maxDdU = ((perf['max_drawdown_u'] ?? 0) as num).toDouble();
    final maxDdPct = perf['max_drawdown_pct'] != null ? (perf['max_drawdown_pct'] as num).toDouble() : (maxDdU / safeCap * 100.0);
    final sharpe = perf['sharpe'] != null ? (perf['sharpe'] as num).toDouble() : null;
    final fees = ((perf['total_fees'] ?? 0) as num).toDouble();
    final curvePts = ((d['pnl_curve_points'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
    final pnlColor = returnPct >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: isLive ? const Color(0x88EF4444) : const Color(0xFF1E293B), width: isLive ? 1.2 : 0.8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.analytics_outlined, color: isLive ? const Color(0xFFF87171) : const Color(0xFF38BDF8), size: 18),
                    const SizedBox(width: 6),
                    const Text('收益率曲线', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 6),
                    _badge(isLive ? '实盘 LIVE' : '模拟盘 PAPER', isLive ? const Color(0xFFEF4444) : const Color(0xFF0EA5E9)),
                  ],
                ),
                Text(
                  openCnt > 0 ? '持仓 $openCnt · 已平 $closedCnt 笔' : '已平 $closedCnt 笔',
                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                const Text('累计盈利率 ', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                Text(
                  '${returnPct >= 0 ? "+" : ""}${returnPct.toStringAsFixed(2)}%',
                  style: TextStyle(color: pnlColor, fontSize: 24, fontWeight: FontWeight.w800, fontFeatures: _tabular),
                ),
                const SizedBox(width: 8),
                Text(
                  '(${totalPnl >= 0 ? "+" : ""}${totalPnl.toStringAsFixed(2)}U / 本金${safeCap.toStringAsFixed(0)}U)',
                  style: const TextStyle(color: Color(0xFF64748B), fontSize: 11.5),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(color: const Color(0xFF0B111E), borderRadius: BorderRadius.circular(10)),
              child: Column(
                children: [
                  Row(
                    children: [
                      _metric('实测夏普', sharpe != null ? sharpe.toStringAsFixed(2) : '—', const Color(0xFFA78BFA)),
                      _metric('最大回撤', '${maxDdPct.toStringAsFixed(2)}%', const Color(0xFFFBBF24)),
                      _metric('实测胜率', winRate != null ? '${winRate.toStringAsFixed(1)}% ($wins/$losses)' : '—', const Color(0xFF38BDF8)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _metric('已实现', '${realizedPct >= 0 ? "+" : ""}${realizedPct.toStringAsFixed(2)}%', realizedPct >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E)),
                      _metric('当前浮盈', '${unrealizedPct >= 0 ? "+" : ""}${unrealizedPct.toStringAsFixed(2)}%', unrealizedPct >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E)),
                      _metric('累计手续费', '${fees.toStringAsFixed(2)} U', const Color(0xFFCBD5E1)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _InteractiveStrategyCurve(
              points: curvePts,
              totalReturnPct: returnPct,
              baseCapitalU: safeCap,
              fmtTs: _fmtTs,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPositionHistorySection(Map<String, dynamic> d) {
    final history = ((d['position_history'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.history_rounded, color: Color(0xFFFBBF24), size: 18),
                    SizedBox(width: 6),
                    Text('该策略仓位历史 (每笔盈亏)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ],
                ),
                Text('${history.length} 笔', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11.5)),
              ],
            ),
            const SizedBox(height: 10),
            if (history.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                decoration: BoxDecoration(color: const Color(0xFF0B111E), borderRadius: BorderRadius.circular(10)),
                child: const Text(
                  '该策略自启动以来尚无已平仓记录，触发止盈/止损或反转平仓后会按笔记录在这里。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
                ),
              )
            else
              ...history.map((h) {
                final isLong = (h['side'] ?? 'LONG').toString().toUpperCase() == 'LONG';
                final sideColor = isLong ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);
                final pnl = ((h['realized_pnl'] ?? 0) as num).toDouble();
                final roe = ((h['roe_pct'] ?? 0) as num).toDouble();
                final pnlColor = pnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B111E),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF1E2B42)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: sideColor, borderRadius: BorderRadius.circular(4)),
                            child: Text(isLong ? '买' : '卖', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
                          ),
                          const SizedBox(width: 6),
                          Text('${h['symbol']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          const SizedBox(width: 6),
                          Text('持仓 ${h['holding_text'] ?? "—"}', style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
                          const Spacer(),
                          Text(
                            '${pnl >= 0 ? "+" : ""}${pnl.toStringAsFixed(2)} U (${roe >= 0 ? "+" : ""}${roe.toStringAsFixed(2)}%)',
                            style: TextStyle(color: pnlColor, fontWeight: FontWeight.w800, fontSize: 12.5, fontFeatures: _tabular),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('开 ${h['entry_price']} → 平 ${h['close_price']}', style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 11.5, fontFeatures: _tabular)),
                          Text('量 ${h['quantity']} · 费 ${h['total_fee']}', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontFeatures: _tabular)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${_fmtTs(h['opened_at']?.toString())} → ${_fmtTs(h['closed_at']?.toString())}',
                              style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontFeatures: _tabular)),
                        ],
                      ),
                      if ((h['close_reason'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(h['close_reason'].toString(), style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5), maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildRuleSection({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required List<Map<String, dynamic>> rules,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: accent, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      Text(subtitle, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...rules.asMap().entries.map((entry) {
              final idx = entry.key + 1;
              final r = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B111E),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: accent.withValues(alpha: 0.22)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: accent.withValues(alpha: 0.16), shape: BoxShape.circle),
                      child: Text('$idx', style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((r['title'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          const SizedBox(height: 4),
                          Text((r['detail'] ?? '').toString(), style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12, height: 1.45)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildParamsCard(Map<String, dynamic> params) {
    const labels = {
      'lookback': '突破回看K线数',
      'ema_fast': '快线 EMA 周期',
      'ema_slow': '慢线 EMA 周期',
      'volume_window': '均量窗口周期',
      'volume_threshold': '放量倍数阈值',
      'stop_loss_pct': '止损百分比 (%)',
      'take_profit_pct': '止盈百分比 (%)',
      'notional': '单笔名义仓位 (U)',
      'direction': '交易方向',
    };
    final entries = params.entries.where((e) => e.key != 'rank' && e.key != 'family').toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.tune_rounded, color: Color(0xFFFBBF24), size: 18),
                SizedBox(width: 8),
                Text('策略核心参数明细', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: entries.map((e) {
                final k = labels[e.key] ?? e.key;
                return Container(
                  width: 152,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFF0B111E), borderRadius: BorderRadius.circular(8)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k, style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, fontFeatures: _tabular)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentTradesCard(List<Map<String, dynamic>> trades) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('该策略近期模拟盘成交 (${trades.length})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            ...trades.take(10).map((t) {
              final pnl = double.tryParse((t['realized_pnl'] ?? '0').toString()) ?? 0.0;
              final ts = (t['created_at'] ?? '').toString();
              final shortTs = ts.length >= 16 ? ts.substring(5, 16).replaceAll('T', ' ') : ts;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFF0B111E), borderRadius: BorderRadius.circular(8)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('${t['action']} · ${t['price']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, fontFeatures: _tabular)),
                        Text(shortTs, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('手续费 ${t['fee']} U', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                        if (pnl != 0)
                          Text(
                            '净盈亏 ${pnl >= 0 ? "+" : ""}${pnl.toStringAsFixed(2)} U',
                            style: TextStyle(color: pnl >= 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E), fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                    if ((t['reason'] ?? '').toString().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(t['reason'].toString(), style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                    ],
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceCard(String code) {
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
          leading: const Icon(Icons.code_rounded, color: Color(0xFF94A3B8), size: 18),
          title: const Text('查看策略核心源码 (Python)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFF070B14), borderRadius: BorderRadius.circular(8)),
              child: SelectableText(
                code,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFFCBD5E1), height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }

  Widget _metric(String label, String val, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(val, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w800, fontFeatures: _tabular)),
          ),
        ],
      ),
    );
  }
}

class _InteractiveStrategyCurve extends StatefulWidget {
  final List<Map<String, dynamic>> points;
  final double totalReturnPct;
  final double baseCapitalU;
  final String Function(String?) fmtTs;

  const _InteractiveStrategyCurve({
    required this.points,
    required this.totalReturnPct,
    required this.baseCapitalU,
    required this.fmtTs,
  });

  @override
  State<_InteractiveStrategyCurve> createState() => _InteractiveStrategyCurveState();
}

class _InteractiveStrategyCurveState extends State<_InteractiveStrategyCurve> {
  int? _selectedIndex;

  double _pointRetPct(Map<String, dynamic> e) {
    if (e['ret_pct'] != null) return (e['ret_pct'] as num).toDouble();
    final pnl = ((e['pnl'] ?? 0) as num).toDouble();
    return pnl / (widget.baseCapitalU >= 1.0 ? widget.baseCapitalU : 200.0) * 100.0;
  }

  double _pointDeltaPct(Map<String, dynamic> e) {
    if (e['delta_pct'] != null) return (e['delta_pct'] as num).toDouble();
    final d = ((e['delta'] ?? 0) as num).toDouble();
    return d / (widget.baseCapitalU >= 1.0 ? widget.baseCapitalU : 200.0) * 100.0;
  }

  void _updateSelection(double dx, double width, int count) {
    if (count < 2 || width <= 0) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    final idx = (ratio * (count - 1)).round().clamp(0, count - 1);
    if (_selectedIndex != idx) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pts = widget.points.length >= 2
        ? widget.points
        : [
            {'t': '', 'pnl': 0.0, 'delta': 0.0, 'ret_pct': 0.0, 'delta_pct': 0.0, 'label': '起始基准'},
            {'t': '', 'pnl': 0.0, 'delta': 0.0, 'ret_pct': 0.0, 'delta_pct': 0.0, 'label': '暂未开仓 (0.00%)'},
          ];
    final hasActivity = widget.points.length >= 2;
    final vals = pts.map(_pointRetPct).toList();
    double minV = 0.0;
    double maxV = 0.0;
    for (final v in vals) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    final activeIdx = (_selectedIndex ?? (pts.length - 1)).clamp(0, pts.length - 1);
    final sel = pts[activeIdx];
    final selRet = _pointRetPct(sel);
    final selDeltaPct = _pointDeltaPct(sel);
    final selLabel = (sel['label'] ?? '').toString();
    final selTime = widget.fmtTs(sel['t']?.toString());
    final lineColor = !hasActivity || widget.totalReturnPct == 0
        ? const Color(0xFF64748B)
        : (widget.totalReturnPct > 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E));

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B111E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E2B42)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _selectedIndex != null
                      ? '$selTime · $selLabel'
                      : (hasActivity ? '手指左右拖动曲线查看每笔盈利率' : '暂未开仓，开仓后可拖动查看盈利率'),
                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '累计 ${selRet >= 0 ? "+" : ""}${selRet.toStringAsFixed(2)}%'
                '${selDeltaPct != 0 ? " (单笔 ${selDeltaPct >= 0 ? "+" : ""}${selDeltaPct.toStringAsFixed(2)}%)" : ""}',
                style: TextStyle(
                  color: selRet > 0
                      ? const Color(0xFF22C55E)
                      : (selRet < 0 ? const Color(0xFFF43F5E) : const Color(0xFFCBD5E1)),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (ctx, box) {
              final w = box.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _updateSelection(d.localPosition.dx, w, pts.length),
                onHorizontalDragStart: (d) => _updateSelection(d.localPosition.dx, w, pts.length),
                onHorizontalDragUpdate: (d) => _updateSelection(d.localPosition.dx, w, pts.length),
                child: SizedBox(
                  height: 150,
                  width: w,
                  child: CustomPaint(
                    size: Size(w, 150),
                    painter: _DetailCurvePainter(
                      vals: vals,
                      color: lineColor,
                      minV: minV,
                      maxV: maxV,
                      selectedIndex: _selectedIndex,
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(widget.fmtTs(pts.first['t']?.toString()), style: const TextStyle(color: Color(0xFF64748B), fontSize: 10)),
              Text(
                '最高 ${maxV >= 0 ? "+" : ""}${maxV.toStringAsFixed(2)}%  |  最低 ${minV >= 0 ? "+" : ""}${minV.toStringAsFixed(2)}%',
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 10),
              ),
              Text(widget.fmtTs(pts.last['t']?.toString()), style: const TextStyle(color: Color(0xFF64748B), fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailCurvePainter extends CustomPainter {
  final List<double> vals;
  final Color color;
  final double minV;
  final double maxV;
  final int? selectedIndex;

  _DetailCurvePainter({
    required this.vals,
    required this.color,
    required this.minV,
    required this.maxV,
    required this.selectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const padTop = 10.0;
    const padBottom = 10.0;
    final chartH = (h - padTop - padBottom).clamp(20.0, h);
    final span = (maxV - minV).abs();

    double yFor(double v) {
      if (span < 1e-6) return padTop + chartH * 0.5;
      return padTop + chartH * (1.0 - (v - minV) / span);
    }

    // Dashed 0.00 baseline
    final zeroY = yFor(0.0);
    final zeroPaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;
    for (double x = 0; x < w; x += 7) {
      canvas.drawLine(Offset(x, zeroY), Offset((x + 4).clamp(0.0, w), zeroY), zeroPaint);
    }

    final linePath = Path();
    final fillPath = Path();
    final stepX = w / (vals.length - 1);
    final pts = <Offset>[];
    for (int i = 0; i < vals.length; i++) {
      final pt = Offset(i * stepX, yFor(vals[i]));
      pts.add(pt);
      if (i == 0) {
        linePath.moveTo(pt.dx, pt.dy);
        fillPath.moveTo(pt.dx, zeroY);
        fillPath.lineTo(pt.dx, pt.dy);
      } else {
        linePath.lineTo(pt.dx, pt.dy);
        fillPath.lineTo(pt.dx, pt.dy);
      }
    }
    fillPath.lineTo(pts.last.dx, zeroY);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.30), color.withValues(alpha: 0.02)],
      ).createShader(Rect.fromLTWH(0, padTop, w, chartH));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    // Draw crosshair if user is touching/dragging
    final hiIdx = selectedIndex ?? (pts.length - 1);
    final hiPt = pts[hiIdx.clamp(0, pts.length - 1)];
    if (selectedIndex != null) {
      final crossPaint = Paint()
        ..color = const Color(0xFF38BDF8).withValues(alpha: 0.75)
        ..strokeWidth = 1.2;
      canvas.drawLine(Offset(hiPt.dx, 0), Offset(hiPt.dx, h), crossPaint);
      canvas.drawLine(Offset(0, hiPt.dy), Offset(w, hiPt.dy), crossPaint..color = const Color(0xFF38BDF8).withValues(alpha: 0.35));
      canvas.drawCircle(hiPt, 6.0, Paint()..color = const Color(0xFF38BDF8).withValues(alpha: 0.25));
      canvas.drawCircle(hiPt, 3.6, Paint()..color = const Color(0xFF38BDF8));
    } else {
      canvas.drawCircle(hiPt, 3.4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _DetailCurvePainter old) =>
      old.vals != vals || old.selectedIndex != selectedIndex || old.color != color;
}
