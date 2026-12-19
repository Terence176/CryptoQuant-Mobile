class DashboardSnapshot {
  final String serverTime;
  final String serverExpiresAt;
  final int? serverDaysRemaining;
  final String tradingMode;
  final bool liveEnvGateOpen;
  final bool liveArmed;
  final bool pausedNewEntries;
  final bool killSwitchActive;
  final bool wsConnected;
  final double equity;
  final double balance;
  final double unrealizedPnl;
  final double realizedPnl;
  final double dailyPnl;
  final double drawdownPct;
  final double totalExposure;
  final List<PositionItem> positions;
  final int strategiesTotal;
  final int strategiesActive;
  final Map<String, dynamic> riskLimits;

  DashboardSnapshot({
    required this.serverTime,
    required this.serverExpiresAt,
    this.serverDaysRemaining,
    required this.tradingMode,
    required this.liveEnvGateOpen,
    required this.liveArmed,
    required this.pausedNewEntries,
    required this.killSwitchActive,
    required this.wsConnected,
    required this.equity,
    required this.balance,
    required this.unrealizedPnl,
    required this.realizedPnl,
    required this.dailyPnl,
    required this.drawdownPct,
    required this.totalExposure,
    required this.positions,
    required this.strategiesTotal,
    required this.strategiesActive,
    required this.riskLimits,
  });

  factory DashboardSnapshot.fromJson(Map<String, dynamic> j) {
    return DashboardSnapshot(
      serverTime: j['server_time']?.toString() ?? '',
      serverExpiresAt: j['server_expires_at']?.toString() ?? '2027-01-09',
      serverDaysRemaining: (j['server_days_remaining'] as num?)?.toInt(),
      tradingMode: j['trading_mode']?.toString() ?? 'PAPER',
      liveEnvGateOpen: j['live_env_gate_open'] == true,
      liveArmed: j['live_armed'] == true,
      pausedNewEntries: j['paused_new_entries'] == true,
      killSwitchActive: j['kill_switch_active'] == true,
      wsConnected: j['ws_connected'] == true,
      equity: (j['equity'] as num?)?.toDouble() ?? 0.0,
      balance: (j['balance'] as num?)?.toDouble() ?? 0.0,
      unrealizedPnl: (j['unrealized_pnl'] as num?)?.toDouble() ?? 0.0,
      realizedPnl: (j['realized_pnl'] as num?)?.toDouble() ?? 0.0,
      dailyPnl: (j['daily_pnl'] as num?)?.toDouble() ?? 0.0,
      drawdownPct: (j['drawdown_pct'] as num?)?.toDouble() ?? 0.0,
      totalExposure: (j['total_exposure'] as num?)?.toDouble() ?? 0.0,
      positions: ((j['positions'] as List?) ?? [])
          .map((e) => PositionItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      strategiesTotal: (j['strategies_total'] as num?)?.toInt() ?? 0,
      strategiesActive: (j['strategies_active'] as num?)?.toInt() ?? 0,
      riskLimits: Map<String, dynamic>.from(j['risk_limits'] ?? {}),
    );
  }
}

class PositionItem {
  final String symbol;
  final String side;
  final String quantity;
  final String entryPrice;
  final String markPrice;
  final String notional;
  final String unrealizedPnl;
  final double roePct;
  final String? stopLoss;
  final String? takeProfit;
  final double? distanceToSlPct;
  final double? distanceToTpPct;
  final String strategyId;
  final String strategyName;
  final String entryReason;
  final String stopLossRule;
  final int leverage;
  final String openedAt;

  PositionItem({
    required this.symbol,
    required this.side,
    required this.quantity,
    required this.entryPrice,
    required this.markPrice,
    required this.notional,
    required this.unrealizedPnl,
    required this.roePct,
    this.stopLoss,
    this.takeProfit,
    this.distanceToSlPct,
    this.distanceToTpPct,
    required this.strategyId,
    required this.strategyName,
    required this.entryReason,
    required this.stopLossRule,
    required this.leverage,
    required this.openedAt,
  });

  factory PositionItem.fromJson(Map<String, dynamic> j) {
    return PositionItem(
      symbol: j['symbol']?.toString() ?? '',
      side: j['side']?.toString() ?? 'FLAT',
      quantity: j['quantity']?.toString() ?? '0',
      entryPrice: j['entry_price']?.toString() ?? '0',
      markPrice: j['mark_price']?.toString() ?? '0',
      notional: j['notional']?.toString() ?? '0',
      unrealizedPnl: j['unrealized_pnl']?.toString() ?? '0',
      roePct: (j['roe_pct'] as num?)?.toDouble() ?? 0.0,
      stopLoss: j['stop_loss']?.toString(),
      takeProfit: j['take_profit']?.toString(),
      distanceToSlPct: (j['distance_to_sl_pct'] as num?)?.toDouble(),
      distanceToTpPct: (j['distance_to_tp_pct'] as num?)?.toDouble(),
      strategyId: j['strategy_id']?.toString() ?? '',
      strategyName: j['strategy_name']?.toString() ?? j['strategy_id']?.toString() ?? '',
      entryReason: j['entry_reason']?.toString() ?? '',
      stopLossRule: j['stop_loss_rule']?.toString() ?? '',
      leverage: (j['leverage'] as num?)?.toInt() ?? 1,
      openedAt: j['opened_at']?.toString() ?? '',
    );
  }
}

class Top100Strategy {
  final int rank;
  final int displayRank;
  final String sid;
  final String stage;
  final String family;
  final String symbol;
  final String timeframe;
  final String direction;
  final String year;
  final String period;
  final double returnPct;
  final double? maxDrawdownPct;
  final int trades;
  final double? winRatePct;
  final double? sharpe;
  final String stopId;
  final bool deployed;

  Top100Strategy({
    required this.rank,
    required this.displayRank,
    required this.sid,
    required this.stage,
    required this.family,
    required this.symbol,
    required this.timeframe,
    required this.direction,
    required this.year,
    required this.period,
    required this.returnPct,
    this.maxDrawdownPct,
    required this.trades,
    this.winRatePct,
    this.sharpe,
    required this.stopId,
    required this.deployed,
  });

  factory Top100Strategy.fromJson(Map<String, dynamic> j) {
    final r = (j['rank'] as num?)?.toInt() ?? 0;
    return Top100Strategy(
      rank: r,
      displayRank: (j['display_rank'] as num?)?.toInt() ?? r,
      sid: j['sid']?.toString() ?? '',
      stage: j['stage']?.toString() ?? '',
      family: j['family']?.toString() ?? '',
      symbol: j['symbol']?.toString() ?? 'BTCUSDT',
      timeframe: j['timeframe']?.toString() ?? '15m',
      direction: j['direction']?.toString() ?? 'BOTH',
      year: j['year']?.toString() ?? '连续',
      period: j['period']?.toString() ?? '',
      returnPct: (j['return_pct'] as num?)?.toDouble() ?? 0.0,
      maxDrawdownPct: (j['max_drawdown_pct'] as num?)?.toDouble(),
      trades: (j['trades'] as num?)?.toInt() ?? 0,
      winRatePct: (j['win_rate_pct'] as num?)?.toDouble(),
      sharpe: (j['sharpe'] as num?)?.toDouble(),
      stopId: j['stop_id']?.toString() ?? 'S0',
      deployed: j['deployed'] == true,
    );
  }
}

class StrategyItem {
  final String id;
  final String name;
  final String kind;
  final String symbol;
  final String timeframe;
  final String sourcePath;
  final bool enabled;
  final Map<String, dynamic> params;
  final Map<String, dynamic>? lastSignal;
  final String lastError;
  final String updatedAt;
  final String executionMode; // PAPER | LIVE
  final int liveClosedTrades;
  final int liveOpenPositions;
  final double? liveWinRatePct;
  final double liveBaseCapitalU;
  final double liveTotalPnl;
  final double liveReturnPct;
  final double liveMaxDrawdownU;
  final double liveMaxDrawdownPct;
  final double? liveSharpe;
  final List<double> livePnlCurve;
  final List<double> livePnlCurvePct;

  StrategyItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.symbol,
    required this.timeframe,
    required this.sourcePath,
    required this.enabled,
    required this.params,
    this.lastSignal,
    required this.lastError,
    required this.updatedAt,
    this.executionMode = 'PAPER',
    this.liveClosedTrades = 0,
    this.liveOpenPositions = 0,
    this.liveWinRatePct,
    this.liveBaseCapitalU = 200.0,
    this.liveTotalPnl = 0.0,
    this.liveReturnPct = 0.0,
    this.liveMaxDrawdownU = 0.0,
    this.liveMaxDrawdownPct = 0.0,
    this.liveSharpe,
    this.livePnlCurve = const [0.0, 0.0],
    this.livePnlCurvePct = const [0.0, 0.0],
  });

  factory StrategyItem.fromJson(Map<String, dynamic> j) {
    final ls = j['live_stats'] is Map ? Map<String, dynamic>.from(j['live_stats']) : const <String, dynamic>{};
    final baseCap = (ls['base_capital_u'] as num?)?.toDouble() ?? 200.0;
    final safeCap = baseCap >= 1.0 ? baseCap : 200.0;
    final totalPnl = (ls['total_pnl'] as num?)?.toDouble() ?? 0.0;
    final maxDdU = (ls['max_drawdown_u'] as num?)?.toDouble() ?? 0.0;
    final rawCurve = ls['pnl_curve'];
    final curve = (rawCurve is List && rawCurve.length >= 2)
        ? rawCurve.map((e) => (e as num?)?.toDouble() ?? 0.0).toList()
        : const [0.0, 0.0];
    final rawCurvePct = ls['pnl_curve_pct'];
    final curvePct = (rawCurvePct is List && rawCurvePct.length >= 2)
        ? rawCurvePct.map((e) => (e as num?)?.toDouble() ?? 0.0).toList()
        : curve.map((v) => double.parse((v / safeCap * 100.0).toStringAsFixed(2))).toList();
    return StrategyItem(
      id: j['id']?.toString() ?? '',
      name: j['name']?.toString() ?? '',
      kind: j['kind']?.toString() ?? 'RULE',
      symbol: j['symbol']?.toString() ?? '',
      timeframe: j['timeframe']?.toString() ?? '5m',
      sourcePath: j['source_path']?.toString() ?? '',
      enabled: j['enabled'] == true,
      params: Map<String, dynamic>.from(j['params'] ?? {}),
      lastSignal: j['last_signal'] != null ? Map<String, dynamic>.from(j['last_signal']) : null,
      lastError: j['last_error']?.toString() ?? '',
      updatedAt: j['updated_at']?.toString() ?? '',
      executionMode: (j['execution_mode']?.toString().toUpperCase() == 'LIVE') ? 'LIVE' : 'PAPER',
      liveClosedTrades: (ls['closed_trades'] as num?)?.toInt() ?? 0,
      liveOpenPositions: (ls['open_positions'] as num?)?.toInt() ?? 0,
      liveWinRatePct: (ls['win_rate_pct'] as num?)?.toDouble(),
      liveBaseCapitalU: safeCap,
      liveTotalPnl: totalPnl,
      liveReturnPct: (ls['return_pct'] as num?)?.toDouble() ?? (totalPnl / safeCap * 100.0),
      liveMaxDrawdownU: maxDdU,
      liveMaxDrawdownPct: (ls['max_drawdown_pct'] as num?)?.toDouble() ?? (maxDdU / safeCap * 100.0),
      liveSharpe: (ls['sharpe'] as num?)?.toDouble(),
      livePnlCurve: curve,
      livePnlCurvePct: curvePct,
    );
  }

  bool get isLive => executionMode == 'LIVE';

  String get kindLabel {
    switch (kind) {
      case 'RL':
        return '强化学习 RL';
      case 'ML':
        return '机器学习 ML';
      default:
        return '规则策略';
    }
  }
}

class EquityPoint {
  final String timestamp;
  final double equity;
  final double drawdownPct;

  EquityPoint({required this.timestamp, required this.equity, required this.drawdownPct});

  factory EquityPoint.fromJson(Map<String, dynamic> j) {
    return EquityPoint(
      timestamp: j['timestamp']?.toString() ?? '',
      equity: (j['equity'] as num?)?.toDouble() ?? 0.0,
      drawdownPct: (j['drawdown_pct'] as num?)?.toDouble() ?? 0.0,
    );
  }
}
