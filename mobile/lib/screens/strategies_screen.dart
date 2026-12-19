import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/quant_models.dart';
import '../services/api_client.dart';
import 'strategy_detail_screen.dart';

class StrategiesScreen extends StatefulWidget {
  final QuantApiClient api;

  const StrategiesScreen({super.key, required this.api});

  @override
  State<StrategiesScreen> createState() => _StrategiesScreenState();
}

class _StrategiesScreenState extends State<StrategiesScreen> {
  List<StrategyItem> _items = [];
  String _modeTab = 'PAPER'; // PAPER | LIVE
  bool _modeInitialized = false;
  String _filter = 'ALL'; // ALL | RULE | ML | RL
  String _symbolFilter = 'ALL'; // ALL | BTCUSDT | ETHUSDT | ...
  String _sortBy = 'PNL_DESC'; // PNL_DESC | SHARPE_DESC | DD_ASC | WIN_RATE_DESC | PNL_ASC | TRADES_DESC | DEFAULT
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.api.fetchStrategies();
      if (mounted) {
        setState(() {
          _items = list;
          if (!_modeInitialized) {
            _modeInitialized = true;
            final hasLive = list.any((e) => e.isLive);
            _modeTab = hasLive ? 'LIVE' : 'PAPER';
          }
        });
      }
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

  Future<void> _toggle(StrategyItem item, bool start) async {
    try {
      await widget.api.toggleStrategy(item.id, start);
      await _load();
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _removeStrategy(StrategyItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF101726),
        title: const Text('从列表移除该策略？', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: Text(
          '将停止「${item.name}」并从当前界面移除。\n\n后端的策略源码、模型与历史成交记录均完整保留，随时可重新添加。',
          style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 13, height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE11D48)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认移除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await widget.api.removeStrategy(item.id);
        await _load();
        _snack('已从界面移除（后端文件与记录仍保留）');
      } catch (e) {
        _snack(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _editParams(StrategyItem item) async {
    final controllers = <String, TextEditingController>{};
    item.params.forEach((k, v) {
      controllers[k] = TextEditingController(text: v.toString());
    });
    final jsonCtrl = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(item.params));

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF131A26),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 18,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('参数优化 · ${item.name}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('${item.kindLabel} · ${item.symbol} (${item.timeframe})', style: const TextStyle(color: Colors.white60, fontSize: 12)),
              const SizedBox(height: 14),
              if (controllers.isNotEmpty)
                ...controllers.entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextField(
                        controller: entry.value,
                        decoration: InputDecoration(labelText: entry.key, border: const OutlineInputBorder()),
                      ),
                    ))
              else
                TextField(
                  controller: jsonCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: '参数 JSON', border: OutlineInputBorder()),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('保存并热更新到服务器'),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true) {
      try {
        Map<String, dynamic> updatedParams;
        if (controllers.isNotEmpty) {
          updatedParams = {};
          for (final entry in controllers.entries) {
            final raw = entry.value.text.trim();
            final orig = item.params[entry.key];
            if (orig is bool) {
              updatedParams[entry.key] = raw.toLowerCase() == 'true';
            } else if (orig is int) {
              updatedParams[entry.key] = int.tryParse(raw) ?? orig;
            } else if (orig is double || orig is num) {
              updatedParams[entry.key] = double.tryParse(raw) ?? orig;
            } else {
              updatedParams[entry.key] = raw;
            }
          }
        } else {
          updatedParams = Map<String, dynamic>.from(jsonDecode(jsonCtrl.text));
        }
        await widget.api.updateStrategyParams(item.id, updatedParams);
        await _load();
        _snack('参数已热更新');
      } catch (e) {
        _snack(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  Future<void> _addStrategyDialog() async {
    Map<String, dynamic> catalog = {};
    try {
      catalog = await widget.api.fetchModelsCatalog();
    } catch (_) {}

    final nameCtrl = TextEditingController();
    final symbolCtrl = TextEditingController(text: 'BTCUSDT');
    final tfCtrl = TextEditingController(text: '5m');
    final pathCtrl = TextEditingController();
    String kind = 'RL';

    final models = List<Map<String, dynamic>>.from(catalog['models'] ?? []);
    final rules = List<Map<String, dynamic>>.from(catalog['rule_strategies'] ?? []);

    if (!mounted) return;
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final candidates = kind == 'RULE'
              ? rules
              : models.where((m) => m['kind'] == kind).toList();
          return AlertDialog(
            title: const Text('部署新策略 / AI 模型'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'RULE', label: Text('规则')),
                      ButtonSegment(value: 'ML', label: Text('ML')),
                      ButtonSegment(value: 'RL', label: Text('RL')),
                    ],
                    selected: {kind},
                    onSelectionChanged: (s) => setModal(() {
                      kind = s.first;
                      pathCtrl.clear();
                    }),
                  ),
                  const SizedBox(height: 12),
                  if (candidates.isNotEmpty)
                    DropdownButtonFormField<String>(
                      decoration: const InputDecoration(labelText: '选择服务器上的文件/模型', border: OutlineInputBorder()),
                      items: candidates
                          .map((c) => DropdownMenuItem<String>(
                                value: c['path'].toString(),
                                child: Text((c['id'] ?? c['name']).toString(), overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          pathCtrl.text = v;
                          if (nameCtrl.text.isEmpty) {
                            nameCtrl.text = v.split(RegExp(r'[/\\]')).last;
                          }
                        }
                      },
                    ),
                  const SizedBox(height: 10),
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: '策略名称', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: pathCtrl, decoration: const InputDecoration(labelText: '服务器路径', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: symbolCtrl, decoration: const InputDecoration(labelText: '标的', border: OutlineInputBorder()))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: tfCtrl, decoration: const InputDecoration(labelText: '周期', border: OutlineInputBorder()))),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('创建')),
            ],
          );
        },
      ),
    );

    if (created == true && pathCtrl.text.trim().isNotEmpty) {
      try {
        await widget.api.createStrategy(
          name: nameCtrl.text.trim().isEmpty ? '$kind-${symbolCtrl.text}' : nameCtrl.text.trim(),
          kind: kind,
          symbol: symbolCtrl.text.trim().toUpperCase(),
          timeframe: tfCtrl.text.trim(),
          sourcePath: pathCtrl.text.trim(),
          enabled: false,
        );
        await _load();
        _snack('策略已添加（默认关闭，可手动启动）');
      } catch (e) {
        _snack(e.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveItems = _items.where((e) => e.isLive).toList();
    final paperItems = _items.where((e) => !e.isLive).toList();
    final byMode = _modeTab == 'LIVE' ? liveItems : paperItems;
    final byKind = _filter == 'ALL' ? byMode : byMode.where((e) => e.kind == _filter).toList();
    final symbolCounts = <String, int>{};
    for (final e in byKind) {
      final sym = e.symbol.toUpperCase();
      symbolCounts[sym] = (symbolCounts[sym] ?? 0) + 1;
    }
    final symbols = symbolCounts.keys.toList()..sort();
    final effectiveSymbol = (_symbolFilter != 'ALL' && symbolCounts.containsKey(_symbolFilter)) ? _symbolFilter : 'ALL';
    final visible = List<StrategyItem>.from(
      effectiveSymbol == 'ALL'
          ? byKind
          : byKind.where((e) => e.symbol.toUpperCase() == effectiveSymbol),
    );
    // Unopened strategies have liveReturnPct == 0.0 and liveClosedTrades == 0 (strictly counted as 0)
    if (_sortBy == 'PNL_DESC') {
      visible.sort((a, b) {
        final cmp = b.liveReturnPct.compareTo(a.liveReturnPct);
        if (cmp != 0) return cmp;
        return b.liveClosedTrades.compareTo(a.liveClosedTrades);
      });
    } else if (_sortBy == 'PNL_ASC') {
      visible.sort((a, b) {
        final cmp = a.liveReturnPct.compareTo(b.liveReturnPct);
        if (cmp != 0) return cmp;
        return b.liveClosedTrades.compareTo(a.liveClosedTrades);
      });
    } else if (_sortBy == 'SHARPE_DESC') {
      visible.sort((a, b) {
        final sa = a.liveSharpe ?? 0.0;
        final sb = b.liveSharpe ?? 0.0;
        final cmp = sb.compareTo(sa);
        if (cmp != 0) return cmp;
        return b.liveReturnPct.compareTo(a.liveReturnPct);
      });
    } else if (_sortBy == 'DD_ASC') {
      visible.sort((a, b) {
        final cmp = a.liveMaxDrawdownPct.compareTo(b.liveMaxDrawdownPct);
        if (cmp != 0) return cmp;
        return b.liveReturnPct.compareTo(a.liveReturnPct);
      });
    } else if (_sortBy == 'WIN_RATE_DESC') {
      visible.sort((a, b) {
        final wa = a.liveWinRatePct ?? 0.0;
        final wb = b.liveWinRatePct ?? 0.0;
        final cmp = wb.compareTo(wa);
        if (cmp != 0) return cmp;
        return b.liveReturnPct.compareTo(a.liveReturnPct);
      });
    } else if (_sortBy == 'TRADES_DESC') {
      visible.sort((a, b) {
        final cmp = (b.liveClosedTrades + b.liveOpenPositions).compareTo(a.liveClosedTrades + a.liveOpenPositions);
        if (cmp != 0) return cmp;
        return b.liveReturnPct.compareTo(a.liveReturnPct);
      });
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('策略与 AI 模型'),
        actions: [
          IconButton(onPressed: _addStrategyDialog, icon: const Icon(Icons.add_circle_outline), tooltip: '添加策略/模型'),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: const Color(0xFF0B111E),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _modeTab = 'LIVE'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _modeTab == 'LIVE' ? const Color(0xFF991B1B) : Colors.transparent,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 15,
                              color: _modeTab == 'LIVE' ? const Color(0xFFFCA5A5) : const Color(0xFF94A3B8),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '实盘策略 (${liveItems.length})',
                              style: TextStyle(
                                color: _modeTab == 'LIVE' ? Colors.white : const Color(0xFF94A3B8),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _modeTab = 'PAPER'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _modeTab == 'PAPER' ? const Color(0xFF0C4A6E) : Colors.transparent,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.science_outlined,
                              size: 15,
                              color: _modeTab == 'PAPER' ? const Color(0xFF7DD3FC) : const Color(0xFF94A3B8),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '模拟盘 (${paperItems.length})',
                              style: TextStyle(
                                color: _modeTab == 'PAPER' ? Colors.white : const Color(0xFF94A3B8),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['ALL', 'RULE', 'ML', 'RL'].map((k) {
                  final label = k == 'ALL' ? '全部' : (k == 'RULE' ? '规则' : (k == 'ML' ? '机器学习' : '强化学习'));
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _filter == k,
                      onSelected: (_) => setState(() => _filter = k),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          if (symbols.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('全部标的 (${byKind.length})', style: const TextStyle(fontSize: 12)),
                        selected: effectiveSymbol == 'ALL',
                        selectedColor: const Color(0xFF1E3A5F),
                        onSelected: (_) => setState(() => _symbolFilter = 'ALL'),
                      ),
                    ),
                    ...symbols.map((sym) {
                      final shortSym = sym.endsWith('USDT') ? sym.substring(0, sym.length - 4) : sym;
                      final cnt = symbolCounts[sym] ?? 0;
                      final isSel = effectiveSymbol == sym;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text('$shortSym ($cnt)', style: const TextStyle(fontSize: 12)),
                          selected: isSel,
                          selectedColor: sym == 'ETHUSDT'
                              ? const Color(0xFF0E7490)
                              : (sym == 'BTCUSDT' ? const Color(0xFFB45309) : const Color(0xFF1E3A5F)),
                          onSelected: (_) => setState(() => _symbolFilter = sym),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text('排序:', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 6),
                  ...[
                    ('PNL_DESC', '收益率最高'),
                    ('SHARPE_DESC', '夏普最高'),
                    ('DD_ASC', '回撤最小'),
                    ('WIN_RATE_DESC', '胜率最高'),
                    ('PNL_ASC', '收益率最低'),
                    ('TRADES_DESC', '交易最多'),
                    ('DEFAULT', '默认'),
                  ].map((opt) {
                    final isSel = _sortBy == opt.$1;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(opt.$2, style: const TextStyle(fontSize: 11.5)),
                        selected: isSel,
                        selectedColor: const Color(0xFF1D4ED8),
                        onSelected: (_) => setState(() => _sortBy = opt.$1),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: visible.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            children: [
                              const SizedBox(height: 80),
                              Icon(
                                _modeTab == 'LIVE' ? Icons.shield_outlined : Icons.science_outlined,
                                size: 42,
                                color: _modeTab == 'LIVE' ? const Color(0xFFF87171) : const Color(0xFF38BDF8),
                              ),
                              const SizedBox(height: 12),
                              Center(
                                child: Text(
                                  _modeTab == 'LIVE' ? '当前暂无运行中的实盘策略' : '当前筛选下暂无模拟盘策略',
                                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Center(
                                child: Text(
                                  _modeTab == 'LIVE'
                                      ? '所有正在测试的策略都在「模拟盘」中赛马。等挑出盈利率高、回撤小的胜出策略后，再开启实盘接管，绝不会和模拟盘混在一起。'
                                      : '点击右上角 + 可部署规则 / ML / RL 模型',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5, height: 1.5),
                                ),
                              ),
                              if (_modeTab == 'LIVE' && paperItems.isNotEmpty) ...[
                                const SizedBox(height: 18),
                                Center(
                                  child: ElevatedButton.icon(
                                    onPressed: () => setState(() => _modeTab = 'PAPER'),
                                    icon: const Icon(Icons.science_outlined, size: 16),
                                    label: Text('去模拟盘查看 ${paperItems.length} 个策略'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0C4A6E),
                                      foregroundColor: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.all(14),
                            itemCount: visible.length,
                            itemBuilder: (_, idx) {
                              final s = visible[idx];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: s.isLive ? const Color(0x88EF4444) : const Color(0xFF1E293B),
                                    width: s.isLive ? 1.2 : 0.8,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: GestureDetector(
                                              onTap: () async {
                                                await Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder: (_) => StrategyDetailScreen(
                                                      api: widget.api,
                                                      strategyId: s.id,
                                                      title: s.name,
                                                    ),
                                                  ),
                                                );
                                                _load();
                                              },
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      if (_sortBy != 'DEFAULT') ...[
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                          margin: const EdgeInsets.only(right: 6),
                                                          decoration: BoxDecoration(
                                                            color: idx < 3
                                                                ? const Color(0xFF14532D)
                                                                : const Color(0xFF1E293B),
                                                            borderRadius: BorderRadius.circular(5),
                                                          ),
                                                          child: Text(
                                                            '#${idx + 1}',
                                                            style: TextStyle(
                                                              color: idx < 3 ? const Color(0xFF4ADE80) : const Color(0xFF94A3B8),
                                                              fontSize: 11,
                                                              fontWeight: FontWeight.w800,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                      Expanded(
                                                        child: Text(
                                                          s.name,
                                                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                                                          maxLines: 2,
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Row(
                                                    children: [
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                                        margin: const EdgeInsets.only(right: 6),
                                                        decoration: BoxDecoration(
                                                          color: s.isLive ? const Color(0x33EF4444) : const Color(0x220EA5E9),
                                                          borderRadius: BorderRadius.circular(4),
                                                          border: Border.all(
                                                            color: s.isLive ? const Color(0xAAEF4444) : const Color(0x660EA5E9),
                                                            width: 0.7,
                                                          ),
                                                        ),
                                                        child: Text(
                                                          s.isLive ? '实盘' : '模拟',
                                                          style: TextStyle(
                                                            color: s.isLive ? const Color(0xFFFCA5A5) : const Color(0xFF7DD3FC),
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.w800,
                                                          ),
                                                        ),
                                                      ),
                                                      Expanded(
                                                        child: Text(
                                                          '${s.kindLabel} · ${s.symbol} · ${s.timeframe}',
                                                          style: const TextStyle(color: Colors.white60, fontSize: 12),
                                                          overflow: TextOverflow.ellipsis,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          Switch(value: s.enabled, onChanged: (v) => _toggle(s, v)),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0B111E),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: GestureDetector(
                                          onTap: () async {
                                            await Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => StrategyDetailScreen(
                                                  api: widget.api,
                                                  strategyId: s.id,
                                                  title: s.name,
                                                ),
                                              ),
                                            );
                                            _load();
                                          },
                                          child: Column(
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      alignment: Alignment.centerLeft,
                                                      child: Text(
                                                        '盈利率 ${s.liveReturnPct >= 0 ? "+" : ""}${s.liveReturnPct.toStringAsFixed(2)}%',
                                                        style: TextStyle(
                                                          color: s.liveReturnPct > 0
                                                              ? const Color(0xFF22C55E)
                                                              : (s.liveReturnPct < 0 ? const Color(0xFFF43F5E) : const Color(0xFF94A3B8)),
                                                          fontSize: 12.5,
                                                          fontWeight: FontWeight.w800,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    '回撤 ${s.liveMaxDrawdownPct.toStringAsFixed(1)}%',
                                                    style: const TextStyle(color: Color(0xFFFBBF24), fontSize: 11, fontWeight: FontWeight.w600),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    '夏普 ${s.liveSharpe != null ? s.liveSharpe!.toStringAsFixed(2) : "—"}',
                                                    style: const TextStyle(color: Color(0xFFA78BFA), fontSize: 11, fontWeight: FontWeight.w600),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Text(
                                                    '胜率 ${s.liveWinRatePct != null ? "${s.liveWinRatePct!.toStringAsFixed(0)}%" : "—"}',
                                                    style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11, fontWeight: FontWeight.w600),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              _StrategyPnlSparkline(
                                                points: s.livePnlCurvePct,
                                                totalPnl: s.liveReturnPct,
                                                hasActivity: s.liveClosedTrades > 0 || s.liveOpenPositions > 0,
                                                tradesLabel: s.liveOpenPositions > 0
                                                    ? '持仓${s.liveOpenPositions} · 已平${s.liveClosedTrades}笔 · 点曲线查看'
                                                    : (s.liveClosedTrades == 0 ? '暂未开仓 (计0%)' : '已平${s.liveClosedTrades}笔 · 点曲线拖动'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (s.lastSignal != null) ...[
                                        const SizedBox(height: 8),
                                        Text(
                                          '最新信号: ${s.lastSignal!['action']} · ${s.lastSignal!['reason'] ?? ''}',
                                          style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12),
                                        ),
                                      ],
                                      if (s.lastError.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text('错误: ${s.lastError}', style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
                                      ],
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          TextButton.icon(
                                            onPressed: () => _removeStrategy(s),
                                            style: TextButton.styleFrom(foregroundColor: const Color(0xFFF43F5E)),
                                            icon: const Icon(Icons.delete_outline, size: 17),
                                            label: const Text('移除'),
                                          ),
                                          const Spacer(),
                                          TextButton.icon(
                                            onPressed: () async {
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) => StrategyDetailScreen(
                                                    api: widget.api,
                                                    strategyId: s.id,
                                                    title: s.name,
                                                  ),
                                                ),
                                              );
                                              _load();
                                            },
                                            icon: const Icon(Icons.menu_book_outlined, size: 17),
                                            label: const Text('查看规则'),
                                          ),
                                          TextButton.icon(
                                            onPressed: () => _editParams(s),
                                            icon: const Icon(Icons.tune, size: 18),
                                            label: const Text('调参'),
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

class _StrategyPnlSparkline extends StatelessWidget {
  final List<double> points;
  final double totalPnl;
  final bool hasActivity;
  final String tradesLabel;

  const _StrategyPnlSparkline({
    required this.points,
    required this.totalPnl,
    required this.hasActivity,
    this.tradesLabel = '',
  });

  @override
  Widget build(BuildContext context) {
    final color = !hasActivity || totalPnl == 0
        ? const Color(0xFF64748B)
        : (totalPnl > 0 ? const Color(0xFF22C55E) : const Color(0xFFF43F5E));
    final safePts = points.length >= 2 ? points : const [0.0, 0.0];
    double minV = 0.0;
    double maxV = 0.0;
    for (final v in safePts) {
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }

    return SizedBox(
      height: 50,
      width: double.infinity,
      child: Stack(
        children: [
          CustomPaint(
            size: const Size(double.infinity, 50),
            painter: _SparklinePainter(points: safePts, color: color, minV: minV, maxV: maxV),
          ),
          if (tradesLabel.isNotEmpty)
            Positioned(
              left: 2,
              top: 0,
              child: Text(tradesLabel, style: const TextStyle(color: Color(0xFF64748B), fontSize: 9.5)),
            ),
          Positioned(
            right: 2,
            top: 0,
            child: Text(
              hasActivity
                  ? '高 ${maxV >= 0 ? "+" : ""}${maxV.toStringAsFixed(1)}% / 低 ${minV >= 0 ? "+" : ""}${minV.toStringAsFixed(1)}%'
                  : '0.00% 基线',
              style: const TextStyle(color: Color(0xFF64748B), fontSize: 9.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;
  final double minV;
  final double maxV;

  _SparklinePainter({
    required this.points,
    required this.color,
    required this.minV,
    required this.maxV,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const padTop = 12.0;
    const padBottom = 4.0;
    final chartH = (h - padTop - padBottom).clamp(8.0, h);
    final span = (maxV - minV).abs();

    double yFor(double v) {
      if (span < 1e-6) return padTop + chartH * 0.5;
      final norm = (v - minV) / span;
      return padTop + chartH * (1.0 - norm);
    }

    // Dashed zero baseline
    final zeroY = yFor(0.0);
    final zeroPaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 1.0;
    for (double x = 0; x < w; x += 6) {
      canvas.drawLine(Offset(x, zeroY), Offset((x + 3).clamp(0.0, w), zeroY), zeroPaint);
    }

    final linePath = Path();
    final fillPath = Path();
    final stepX = w / (points.length - 1);
    Offset lastPt = Offset(0, zeroY);
    for (int i = 0; i < points.length; i++) {
      final pt = Offset(i * stepX, yFor(points[i]));
      if (i == 0) {
        linePath.moveTo(pt.dx, pt.dy);
        fillPath.moveTo(pt.dx, zeroY);
        fillPath.lineTo(pt.dx, pt.dy);
      } else {
        linePath.lineTo(pt.dx, pt.dy);
        fillPath.lineTo(pt.dx, pt.dy);
      }
      lastPt = pt;
    }
    fillPath.lineTo(lastPt.dx, zeroY);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withOpacity(0.28), color.withOpacity(0.02)],
      ).createShader(Rect.fromLTWH(0, padTop, w, chartH));
    canvas.drawPath(fillPath, fillPaint);

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    canvas.drawCircle(lastPt, 2.8, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}
