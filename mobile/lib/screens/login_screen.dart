import 'package:flutter/material.dart';
import '../services/api_client.dart';

class LoginScreen extends StatefulWidget {
  final QuantApiClient api;
  final VoidCallback onLoggedIn;

  const LoginScreen({super.key, required this.api, required this.onLoggedIn});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _urlCtrl = TextEditingController(text: 'https://43-160-210-223.sslip.io');
  final _userCtrl = TextEditingController(text: 'admin');
  final _passCtrl = TextEditingController();
  int _rememberDays = 30;
  bool _enableFaceId = true;
  bool _canFaceIdQuickLogin = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkQuickUnlock();
  }

  Future<void> _checkQuickUnlock() async {
    final hasSession = await widget.api.hasRememberedSession();
    final bio = await widget.api.canUseBiometrics();
    if (mounted) {
      setState(() {
        if (widget.api.baseUrl.isNotEmpty) _urlCtrl.text = widget.api.baseUrl;
        _rememberDays = widget.api.rememberDays;
        _canFaceIdQuickLogin = hasSession && bio;
      });
    }
  }

  Future<void> _quickFaceIdLogin() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ok = await widget.api.restoreSession(requireFaceId: true);
      if (ok) {
        widget.onLoggedIn();
      } else {
        setState(() => _error = '面容 ID 验证未通过或登录已过期，请用密码登录');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await widget.api.login(
        _urlCtrl.text,
        _userCtrl.text,
        _passCtrl.text,
        days: _rememberDays,
        enableFaceId: _enableFaceId,
      );
      widget.onLoggedIn();
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.5),
            radius: 1.1,
            colors: [Color(0xFF102038), Color(0xFF070B14)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(color: const Color(0xFF38BDF8).withValues(alpha: 0.25), blurRadius: 24, spreadRadius: 2),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: Image.asset('assets/icon/app_icon.png', fit: BoxFit.cover),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'CryptoQuant Pro',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: 0.4),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '24h 云端 AI 量化监控 · 支持面容 ID 与热更新',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                    ),
                    const SizedBox(height: 22),
                    if (_canFaceIdQuickLogin) ...[
                      FilledButton.icon(
                        onPressed: _loading ? null : _quickFaceIdLogin,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0E2A47),
                          foregroundColor: const Color(0xFF7DD3FC),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: Color(0xFF38BDF8)),
                          ),
                        ),
                        icon: const Icon(Icons.face_retouching_natural_rounded, size: 22),
                        label: const Text('使用面容 ID 一键解锁本设备', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _urlCtrl,
                              decoration: const InputDecoration(
                                labelText: '新加坡服务器地址',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.dns_outlined),
                              ),
                              keyboardType: TextInputType.url,
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _userCtrl,
                              decoration: const InputDecoration(
                                labelText: '用户名',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _passCtrl,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: '登录密码',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.lock_outline),
                              ),
                              onSubmitted: (_) => _submit(),
                            ),
                            const SizedBox(height: 14),
                            const Text('记住本 Apple 设备免密时长', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [7, 30, 90].map((d) {
                                return ChoiceChip(
                                  label: Text('$d 天'),
                                  selected: _rememberDays == d,
                                  onSelected: (_) => setState(() => _rememberDays = d),
                                );
                              }).toList(),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('启用面容 ID (Face ID) 快速解锁', style: TextStyle(fontSize: 13)),
                              value: _enableFaceId,
                              onChanged: (v) => setState(() => _enableFaceId = v),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 6),
                              Text(_error!, style: const TextStyle(color: Color(0xFFF43F5E), fontSize: 13)),
                            ],
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _loading ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF22C55E),
                                foregroundColor: const Color(0xFF041309),
                                padding: const EdgeInsets.symmetric(vertical: 15),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: _loading
                                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Text('安全登录并记住设备', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
