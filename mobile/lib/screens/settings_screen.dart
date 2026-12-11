import 'package:flutter/material.dart';
import '../models/quant_models.dart';
import '../services/api_client.dart';

class SettingsScreen extends StatefulWidget {
  final QuantApiClient api;
  final VoidCallback onLogout;

  const SettingsScreen({super.key, required this.api, required this.onLogout});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  DashboardSnapshot? _snap;
  Map<String, dynamic>? _metrics;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final s = await widget.api.fetchDashboard();
      Map<String, dynamic>? m;
      try {
        m = await widget.api.fetchSystemMetrics();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _snap = s;
          _metrics = m;
        });
      }
    } catch (_) {} finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<String?> _askPin(String title) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: '输入安全控制 PIN 码', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('确认')),
        ],
      ),
    );
  }

  Future<void> _toggleLiveArm(bool arm) async {
    try {
      if (arm) {
        final pin = await _askPin('解锁币安实盘下单权限');
        if (pin == null || pin.isEmpty) return;
        final updated = await widget.api.setLiveArmed(true, pin: pin);
        if (mounted) setState(() => _snap = updated);
        _snack('实盘交易已解锁');
      } else {
        final updated = await widget.api.setLiveArmed(false);
        if (mounted) setState(() => _snap = updated);
        _snack('实盘交易已锁定');
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _editServerExpiry() async {
    final ctrl = TextEditingController(text: _snap?.serverExpiresAt ?? '2027-01-09');
    final newDate = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF101726),
        title: const Text('更新服务器到期时间'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: '到期日期 (YYYY-MM-DD)',
            hintText: '2027-01-09',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('保存')),
        ],
      ),
    );
    if (newDate == null || newDate.isEmpty) return;
    try {
      final updated = await widget.api.updateServerExpiry(newDate);
      if (mounted) setState(() => _snap = updated);
      _snack('服务器到期时间已更新为 $newDate');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _resetKillSwitch() async {
    final pin = await _askPin('解除急停状态');
    if (pin == null || pin.isEmpty) return;
    try {
      final updated = await widget.api.resetKillSwitch(pin);
      if (mounted) setState(() => _snap = updated);
      _snack('急停状态已解除');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _resetEquityBaseline() async {
    try {
      final updated = await widget.api.resetEquityBaseline();
      if (mounted) setState(() => _snap = updated);
      _snack('回撤与日损基准已重置为当前净值');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Widget _metricBar(String label, String valueText, double pct, Color color) {
    final ratio = (pct / 100.0).clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5)),
              Text(valueText, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: const Color(0xFF1E293B),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServerMonitorCard() {
    final m = _metrics;
    if (m == null) return const SizedBox.shrink();
    final cpuPct = (m['cpu_load_pct'] as num?)?.toDouble() ?? 0.0;
    final memUsed = (m['mem_used_mb'] as num?)?.toDouble() ?? 0.0;
    final memTotal = (m['mem_total_mb'] as num?)?.toDouble() ?? 4096.0;
    final memPct = (m['mem_used_pct'] as num?)?.toDouble() ?? 0.0;
    final procRss = (m['proc_rss_mb'] as num?)?.toDouble() ?? 0.0;
    final diskUsed = (m['disk_used_gb'] as num?)?.toDouble() ?? 0.0;
    final diskTotal = (m['disk_total_gb'] as num?)?.toDouble() ?? 60.0;
    final diskFree = (m['disk_free_gb'] as num?)?.toDouble() ?? 48.0;
    final diskPct = (m['disk_used_pct'] as num?)?.toDouble() ?? 0.0;
    final enCnt = (m['strategies_enabled'] as num?)?.toInt() ?? 0;
    final mlCnt = (m['ml_enabled'] as num?)?.toInt() ?? 0;
    final rlCnt = (m['rl_enabled'] as num?)?.toInt() ?? 0;
    final ruleCnt = (m['rule_enabled'] as num?)?.toInt() ?? 0;
    final extraMl = (m['est_extra_ml_models'] as num?)?.toInt() ?? 0;
    final extraRl = (m['est_extra_rl_models'] as num?)?.toInt() ?? 0;
    final wsOk = m['ws_connected'] == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.dns_outlined, size: 18, color: Color(0xFF38BDF8)),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text('新加坡服务器实时监控', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: wsOk ? const Color(0xFF064E3B) : const Color(0xFF7F1D1D),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    wsOk ? 'WS 实时在线' : 'REST 兜底中',
                    style: TextStyle(color: wsOk ? const Color(0xFF34D399) : const Color(0xFFFCA5A5), fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 19),
                  tooltip: '刷新服务器状态',
                  onPressed: _load,
                ),
              ],
            ),
            const SizedBox(height: 8),
            _metricBar(
              'CPU 负载 (${m['cpu_cores'] ?? 2} 核)',
              '${cpuPct.toStringAsFixed(1)}% (load ${m['cpu_load_1m'] ?? 0})',
              cpuPct,
              cpuPct > 80 ? const Color(0xFFF43F5E) : const Color(0xFF38BDF8),
            ),
            _metricBar(
              '整机内存 (引擎占 ${procRss.toStringAsFixed(0)} MB)',
              '${(memUsed / 1024).toStringAsFixed(2)} / ${(memTotal / 1024).toStringAsFixed(1)} GB (${memPct.toStringAsFixed(0)}%)',
              memPct,
              memPct > 80 ? const Color(0xFFF43F5E) : const Color(0xFF22C55E),
            ),
            _metricBar(
              '系统盘空间 (剩 ${diskFree.toStringAsFixed(1)} GB)',
              '${diskUsed.toStringAsFixed(1)} / ${diskTotal.toStringAsFixed(1)} GB (${diskPct.toStringAsFixed(0)}%)',
              diskPct,
              diskPct > 85 ? const Color(0xFFF43F5E) : const Color(0xFFA78BFA),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0B111E),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '运行中策略：$enCnt 个（ML $mlCnt · RL $rlCnt · 规则 $ruleCnt）',
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'AI 容量余量：还可稳定新增约 $extraMl 个 ML 或 $extraRl 个纯 NumPy RL 推理模型',
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _snap;
    return Scaffold(
      appBar: AppBar(title: const Text('风控与服务器设置')),
      body: _loading || s == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  _buildServerMonitorCard(),
                  Card(
                    child: Column(
                      children: [
                        ListTile(title: const Text('服务器地址'), subtitle: Text(widget.api.baseUrl)),
                        ListTile(
                          title: const Text('服务器到期时间'),
                          subtitle: Text(
                            s.serverDaysRemaining != null
                                ? '${s.serverExpiresAt}（剩余 ${s.serverDaysRemaining} 天）'
                                : s.serverExpiresAt,
                            style: TextStyle(
                              color: (s.serverDaysRemaining ?? 30) <= 3
                                  ? const Color(0xFFF43F5E)
                                  : ((s.serverDaysRemaining ?? 30) <= 7 ? const Color(0xFFFBBF24) : const Color(0xFF4ADE80)),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.edit_calendar_outlined, size: 20),
                            tooltip: '续费后更新到期时间',
                            onPressed: _editServerExpiry,
                          ),
                        ),
                        SwitchListTile(
                          title: const Text('面容 ID (Face ID) 解锁'),
                          subtitle: Text(
                            widget.api.rememberUntil.isNotEmpty
                                ? '本设备免密有效至 ${widget.api.rememberUntil.substring(0, 10)}（记住 ${widget.api.rememberDays} 天）'
                                : '开启后每次打开 App 用面容 ID 快速进入',
                          ),
                          value: widget.api.faceIdEnabled,
                          onChanged: (v) async {
                            try {
                              await widget.api.setFaceIdEnabled(v);
                              if (mounted) setState(() {});
                              _snack(v ? '已开启面容 ID 解锁' : '已关闭面容 ID 解锁');
                            } catch (e) {
                              _snack(e.toString().replaceFirst('Exception: ', ''));
                            }
                          },
                        ),
                        ListTile(
                          title: const Text('云端热更新配置'),
                          subtitle: Text('版本 ${widget.api.hotConfig['config_version'] ?? '已同步'} · 下拉即可拉取最新云端功能'),
                          trailing: TextButton(
                            onPressed: () async {
                              await widget.api.fetchHotConfig();
                              if (mounted) setState(() {});
                              _snack('已从新加坡服务器拉取最新热更新配置');
                            },
                            child: const Text('检查热更'),
                          ),
                        ),
                        ListTile(title: const Text('运行模式'), trailing: Text(s.tradingMode, style: const TextStyle(fontWeight: FontWeight.bold))),
                        if (s.tradingMode == 'LIVE')
                          SwitchListTile(
                            title: const Text('实盘下单解锁 (ARM LIVE)'),
                            subtitle: Text(s.liveEnvGateOpen ? '环境变量门禁已就绪' : '环境变量门禁未开启'),
                            value: s.liveArmed,
                            onChanged: s.liveEnvGateOpen ? _toggleLiveArm : null,
                          ),
                        if (s.killSwitchActive)
                          ListTile(
                            title: const Text('急停状态生效中', style: TextStyle(color: Color(0xFFEF4444))),
                            trailing: OutlinedButton(onPressed: _resetKillSwitch, child: const Text('解除急停')),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('当前风控上限', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 10),
                          ...s.riskLimits.entries.map((e) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(e.key, style: const TextStyle(color: Colors.white70)),
                                    Text(e.value.toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              )),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _resetEquityBaseline,
                              icon: const Icon(Icons.restart_alt, size: 18),
                              label: const Text('出入金后重置回撤基准'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  OutlinedButton.icon(
                    onPressed: widget.onLogout,
                    icon: const Icon(Icons.logout),
                    label: const Text('退出登录'),
                  ),
                ],
              ),
            ),
    );
  }
}
