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
      if (mounted) setState(() => _snap = s);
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
