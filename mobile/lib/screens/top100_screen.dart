import 'package:flutter/material.dart';
import '../models/quant_models.dart';
import '../services/api_client.dart';
import 'strategy_detail_screen.dart';

class Top100Screen extends StatefulWidget {
  final QuantApiClient api;

  const Top100Screen({super.key, required this.api});

  @override
  State<Top100Screen> createState() => _Top100ScreenState();
}

class _Top100ScreenState extends State<Top100Screen> {
  static const _tabular = [FontFeature.tabularFigures()];

  List<Top100Strategy> _items = [];
  String _year = 'ALL'; // ALL | 2024 | 2025 | 2026 | 连续
  String _timeframe = 'ALL'; // ALL | 1m | 5m | 15m | 30m | 1h
  String _symbol = 'ALL'; // ALL | BTCUSDT | ETHUSDT
  String _direction = 'ALL'; // ALL | LONG | SHORT
  String _sortBy = 'return_pct'; // return_pct | win_rate_pct | max_drawdown_pct | sharpe | trades
  bool _loading = true;
  bool _deployingBatch = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchTop100(
        year: _year,
        timeframe: _timeframe,
        symbol: _symbol,
        direction: _direction,
        sortBy: _sortBy,
        limit: 100,
      );
      if (mounted) setState(() => _items = list);
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _deployBatch() async {
    setState(() => _deployingBatch = true);
    try {
      final n = await widget.api.deployTop100Batch(count: 5, notional: 200);
      await _load();
      _snack('已一键启动 Top $n 策略进入 24h 模拟盘测试！');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _deployingBatch = false);
    }
  }

  Future<void> _deployOne(Top100Strategy s) async {
    try {
      await widget.api.deployTop100One(s.rank, notional: 200);
      await _load();
      _snack('Top#${s.displayRank} ${s.family} (${s.symbol} ${s.timeframe}) 已启动模拟盘！');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bestRet = _items.isEmpty ? 0.0 : _items.map((e) => e.returnPct).reduce((a, b) => a > b ? a : b);
    final mdds = _items.where((e) => e.maxDrawdownPct != null).map((e) => e.maxDrawdownPct!).toList();
    final minMdd = mdds.isEmpty ? null : mdds.reduce((a, b) => a < b ? a : b);
    final wins = _items.where((e) => e.winRatePct != null).map((e) => e.winRatePct!).toList();
    final avgWin = wins.isEmpty ? null : wins.reduce((a, b) => a + b) / wins.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Top 100 策略筛选榜'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _deployingBatch ? null : _deployBatch,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF22C55E),
                foregroundColor: const Color(0xFF041309),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: _deployingBatch
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.rocket_launch_rounded, size: 15),
              label: const Text('一键跑Top5', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Layer 1: Year segmented tabs (2024 / 2025 / 2026 / 连续)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF0E1626),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E2B42)),
            ),
            child: Row(
              children: [
                ('ALL', '全部'),
                ('2024', '24年'),
                ('2025', '25年'),
                ('2026', '26年'),
                ('连续', '连续'),
              ].map((pair) {
                final active = _year == pair.$1;
                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (_year != pair.$1) {
                        setState(() => _year = pair.$1);
                        _load();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFF1E3A5F) : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        pair.$2,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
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

          // Layer 2: Timeframe + Symbol + Direction filter pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                ...['ALL', '1m', '5m', '15m', '30m', '1h'].map((tf) => _pill(
                      label: tf == 'ALL' ? '全部周期' : tf,
                      selected: _timeframe == tf,
                      color: const Color(0xFF38BDF8),
                      onTap: () {
                        setState(() => _timeframe = tf);
                        _load();
                      },
                    )),
                const SizedBox(width: 6),
                ...[('ALL', '全标的'), ('BTCUSDT', 'BTC'), ('ETHUSDT', 'ETH')].map((p) => _pill(
                      label: p.$2,
                      selected: _symbol == p.$1,
                      color: const Color(0xFFFBBF24),
                      onTap: () {
                        setState(() => _symbol = p.$1);
                        _load();
                      },
                    )),
                const SizedBox(width: 6),
                ...[('ALL', '多空'), ('LONG', '仅做多'), ('SHORT', '仅做空')].map((p) => _pill(
                      label: p.$2,
                      selected: _direction == p.$1,
                      color: const Color(0xFF22C55E),
                      onTap: () {
                        setState(() => _direction = p.$1);
                        _load();
                      },
                    )),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Layer 3: Sort Bar + Summary Strip
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF101726),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E2B42)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Text('排序:', style: TextStyle(color: Color(0xFF64748B), fontSize: 11.5)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ('return_pct', '盈利↓'),
                            ('win_rate_pct', '胜率↓'),
                            ('max_drawdown_pct', '回撤↑'),
                            ('sharpe', '夏普↓'),
                            ('trades', '笔数↓'),
                          ].map((s) {
                            final active = _sortBy == s.$1;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  if (_sortBy != s.$1) {
                                    setState(() => _sortBy = s.$1);
                                    _load();
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: active ? const Color(0xFF1E3A5F) : const Color(0xFF0B111E),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: active ? const Color(0xFF38BDF8) : const Color(0xFF1E2B42)),
                                  ),
                                  child: Text(
                                    s.$2,
                                    style: TextStyle(
                                      fontSize: 11.5,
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
                    ),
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
                        Text('命中 ${_items.length} 条', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontFeatures: _tabular)),
                        const SizedBox(width: 12),
                        Text('最高 +${bestRet.toStringAsFixed(1)}%', style: const TextStyle(color: Color(0xFF22C55E), fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: _tabular)),
                        const SizedBox(width: 12),
                        Text('均胜率 ${avgWin != null ? "${avgWin.toStringAsFixed(1)}%" : "—"}', style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontFeatures: _tabular)),
                        const SizedBox(width: 12),
                        Text('最低回撤 ${minMdd != null ? "${minMdd.toStringAsFixed(1)}%" : "—"}', style: const TextStyle(color: Color(0xFFFBBF24), fontSize: 11, fontFeatures: _tabular)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // Layer 4: Ranked Strategy Cards
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _items.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 100),
                              Center(child: Text('当前年份 / 周期筛选条件下暂无历史策略记录', style: TextStyle(color: Color(0xFF64748B)))),
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(14, 2, 14, 24),
                            itemCount: _items.length,
                            itemBuilder: (_, idx) => _buildStrategyCard(_items[idx]),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _pill({required String label, required bool selected, required Color color, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.16) : const Color(0xFF101726),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? color : const Color(0xFF1E2B42)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? color : const Color(0xFF94A3B8),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStrategyCard(Top100Strategy s) {
    final rankBg = s.displayRank == 1
        ? const Color(0xFF422006)
        : (s.displayRank == 2 ? const Color(0xFF1E293B) : (s.displayRank == 3 ? const Color(0xFF3B1D14) : const Color(0xFF141D2E)));
    final rankFg = s.displayRank == 1
        ? const Color(0xFFFBBF24)
        : (s.displayRank == 2 ? const Color(0xFFE2E8F0) : (s.displayRank == 3 ? const Color(0xFFFB923C) : const Color(0xFF94A3B8)));
    final dirColor = s.direction == 'LONG' ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);

    // Highlight the metric matching current sort_by
    String heroVal = '+${s.returnPct.toStringAsFixed(1)}%';
    Color heroColor = const Color(0xFF22C55E);
    String heroSub = '累计收益';
    if (_sortBy == 'win_rate_pct') {
      heroVal = '${s.winRatePct?.toStringAsFixed(1) ?? "—"}%';
      heroColor = const Color(0xFF38BDF8);
      heroSub = '历史胜率';
    } else if (_sortBy == 'max_drawdown_pct') {
      heroVal = '${s.maxDrawdownPct?.toStringAsFixed(1) ?? "—"}%';
      heroColor = const Color(0xFFFBBF24);
      heroSub = '最大回撤';
    } else if (_sortBy == 'sharpe') {
      heroVal = s.sharpe?.toStringAsFixed(2) ?? '—';
      heroColor = const Color(0xFFA78BFA);
      heroSub = '夏普比率';
    } else if (_sortBy == 'trades') {
      heroVal = '${s.trades} 笔';
      heroColor = const Color(0xFF7DD3FC);
      heroSub = '成交笔数';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StrategyDetailScreen(
                api: widget.api,
                top100Rank: s.rank,
                title: '${s.family} · ${s.symbol} (${s.timeframe})',
              ),
            ),
          );
          _load();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: rankBg, borderRadius: BorderRadius.circular(8)),
                  child: Text('#${s.displayRank}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: rankFg, fontFeatures: _tabular)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${s.family} · ${s.symbol}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          _tag(s.year == '连续' ? '跨年连续' : '${s.year}年', const Color(0xFF38BDF8)),
                          _tag(s.timeframe, const Color(0xFFA78BFA)),
                          _tag(s.direction == 'LONG' ? '做多' : '做空', dirColor),
                          _tag('${s.trades}笔', const Color(0xFF38BDF8)),
                          _tag(s.stage, const Color(0xFF94A3B8)),
                          _tag('规则详情 ›', const Color(0xFF7DD3FC)),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(heroVal, style: TextStyle(color: heroColor, fontWeight: FontWeight.w800, fontSize: 18, fontFeatures: _tabular)),
                    Text(heroSub, style: const TextStyle(color: Color(0xFF64748B), fontSize: 10.5)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xFF0B111E), borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  _colStat('收益', '+${s.returnPct.toStringAsFixed(1)}%', const Color(0xFF22C55E)),
                  _colStat('回撤', '${s.maxDrawdownPct?.toStringAsFixed(1) ?? "—"}%', const Color(0xFFFBBF24)),
                  _colStat('胜率', '${s.winRatePct?.toStringAsFixed(1) ?? "—"}%', const Color(0xFF38BDF8)),
                  _colStat('夏普', s.sharpe?.toStringAsFixed(2) ?? '—', const Color(0xFFCBD5E1)),
                  const SizedBox(width: 4),
                  s.deployed
                      ? Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(color: const Color(0xFF052E16), borderRadius: BorderRadius.circular(8)),
                          child: const Text('✓ 模拟中', style: TextStyle(fontSize: 11, color: Color(0xFF4ADE80), fontWeight: FontWeight.w700)),
                        )
                      : FilledButton(
                          onPressed: () => _deployOne(s),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF1E3A5F),
                            foregroundColor: const Color(0xFF7DD3FC),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                            minimumSize: const Size(0, 30),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text('模拟盘', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                        ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(5)),
      child: Text(text, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w600)),
    );
  }

  Widget _colStat(String label, String val, Color color) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(val, maxLines: 1, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700, fontFeatures: _tabular)),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
