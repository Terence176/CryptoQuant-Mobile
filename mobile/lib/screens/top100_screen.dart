import 'package:flutter/material.dart';
import '../models/quant_models.dart';
import '../services/api_client.dart';

class Top100Screen extends StatefulWidget {
  final QuantApiClient api;

  const Top100Screen({super.key, required this.api});

  @override
  State<Top100Screen> createState() => _Top100ScreenState();
}

class _Top100ScreenState extends State<Top100Screen> {
  List<Top100Strategy> _items = [];
  String _filter = 'ALL'; // ALL | BTCUSDT | ETHUSDT | LONG | SHORT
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
      final list = await widget.api.fetchTop100();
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
      _snack('Top#${s.rank} ${s.family} (${s.symbol}) 已启动模拟盘！');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _items.where((e) {
      if (_filter == 'BTCUSDT' || _filter == 'ETHUSDT') return e.symbol == _filter;
      if (_filter == 'LONG' || _filter == 'SHORT') return e.direction == _filter;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('历史收益 Top 100 榜'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: FilledButton.icon(
              onPressed: _deployingBatch ? null : _deployBatch,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF22C55E),
                foregroundColor: const Color(0xFF041309),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: _deployingBatch
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.rocket_launch_rounded, size: 16),
              label: const Text('一键跑Top5', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                ('ALL', '全部 (${_items.length})'),
                ('BTCUSDT', 'BTCUSDT'),
                ('ETHUSDT', 'ETHUSDT'),
                ('LONG', '做多'),
                ('SHORT', '做空'),
              ].map((pair) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(pair.$2),
                    selected: _filter == pair.$1,
                    onSelected: (_) => setState(() => _filter = pair.$1),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                      itemCount: visible.length,
                      itemBuilder: (_, idx) {
                        final s = visible[idx];
                        final isTop3 = s.rank <= 3;
                        final dirColor = s.direction == 'LONG' ? const Color(0xFF22C55E) : const Color(0xFFF43F5E);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 26,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: isTop3 ? const Color(0xFF422006) : const Color(0xFF162033),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        '#${s.rank}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                          color: isTop3 ? const Color(0xFFFBBF24) : const Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('${s.stage} · ${s.family} · ${s.symbol}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                          Text('${s.timeframe} · ${s.period} · 交易 ${s.trades} 笔', style: const TextStyle(color: Color(0xFF64748B), fontSize: 11)),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '+${s.returnPct.toStringAsFixed(1)}%',
                                      style: const TextStyle(color: Color(0xFF22C55E), fontWeight: FontWeight.w800, fontSize: 17),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(color: dirColor.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
                                      child: Text(s.direction == 'LONG' ? '做多' : '做空', style: TextStyle(color: dirColor, fontSize: 11, fontWeight: FontWeight.w700)),
                                    ),
                                    const SizedBox(width: 8),
                                    Text('回撤 ${s.maxDrawdownPct?.toStringAsFixed(1) ?? "—"}%', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                                    const SizedBox(width: 10),
                                    Text('胜率 ${s.winRatePct?.toStringAsFixed(1) ?? "—"}%', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                                    const Spacer(),
                                    s.deployed
                                        ? const Chip(
                                            label: Text('模拟运行中', style: TextStyle(fontSize: 11, color: Color(0xFF4ADE80))),
                                            backgroundColor: Color(0xFF052E16),
                                            visualDensity: VisualDensity.compact,
                                          )
                                        : OutlinedButton(
                                            onPressed: () => _deployOne(s),
                                            style: OutlinedButton.styleFrom(
                                              visualDensity: VisualDensity.compact,
                                              side: const BorderSide(color: Color(0xFF38BDF8)),
                                            ),
                                            child: const Text('加入模拟盘', style: TextStyle(fontSize: 12, color: Color(0xFF38BDF8))),
                                          ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
