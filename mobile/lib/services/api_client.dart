import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/quant_models.dart';

class QuantApiClient {
  String baseUrl = '';
  String token = '';
  bool faceIdEnabled = false;
  int rememberDays = 30;
  String rememberUntil = '';
  Map<String, dynamic> hotConfig = {};
  final LocalAuthentication _localAuth = LocalAuthentication();
  WebSocketChannel? _channel;
  final StreamController<Map<String, dynamic>> _eventController = StreamController.broadcast();
  Stream<Map<String, dynamic>> get events => _eventController.stream;
  bool wsLive = false;

  Future<bool> canUseBiometrics() async {
    try {
      return await _localAuth.canCheckBiometrics || await _localAuth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateFaceId({String reason = '使用面容 ID 解锁 CryptoQuant'}) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasRememberedSession() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString('cq_server_url') ?? '';
    token = prefs.getString('cq_jwt_token') ?? '';
    faceIdEnabled = prefs.getBool('cq_faceid_enabled') ?? false;
    rememberDays = prefs.getInt('cq_remember_days') ?? 30;
    rememberUntil = prefs.getString('cq_remember_until') ?? '';
    if (baseUrl.isEmpty || token.isEmpty) return false;
    if (rememberUntil.isNotEmpty) {
      final exp = DateTime.tryParse(rememberUntil);
      if (exp != null && DateTime.now().isAfter(exp)) return false;
    }
    return true;
  }

  Future<bool> restoreSession({bool requireFaceId = true}) async {
    if (!await hasRememberedSession()) return false;
    if (requireFaceId && faceIdEnabled) {
      final passed = await authenticateFaceId();
      if (!passed) return false;
    }
    try {
      await fetchDashboard();
      await fetchHotConfig();
      connectWebSocket();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> login(
    String serverUrl,
    String username,
    String password, {
    int days = 30,
    bool enableFaceId = false,
  }) async {
    final cleaned = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final resp = await http
        .post(
          Uri.parse('$cleaned/api/v1/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'username': username.trim(),
            'password': password,
            'remember_days': days,
            'device_name': 'iPhone (Apple ID)',
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception(_extractError(resp));
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    baseUrl = cleaned;
    token = data['access_token'] as String;
    rememberDays = days;
    faceIdEnabled = enableFaceId;
    final until = DateTime.now().add(Duration(days: days)).toIso8601String();
    rememberUntil = until;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cq_server_url', baseUrl);
    await prefs.setString('cq_jwt_token', token);
    await prefs.setInt('cq_remember_days', days);
    await prefs.setBool('cq_faceid_enabled', enableFaceId);
    await prefs.setString('cq_remember_until', until);
    await fetchHotConfig();
    connectWebSocket();
  }

  Future<void> setFaceIdEnabled(bool enabled) async {
    if (enabled) {
      final ok = await authenticateFaceId(reason: '验证面容 ID 以开启快速登录');
      if (!ok) throw Exception('面容 ID 验证未通过或当前设备不支持');
    }
    faceIdEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('cq_faceid_enabled', enabled);
  }

  Future<Map<String, dynamic>> fetchHotConfig() async {
    try {
      hotConfig = await _get('/api/v1/app/config');
    } catch (_) {}
    return hotConfig;
  }

  Future<void> logout() async {
    disconnectWebSocket();
    token = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cq_jwt_token');
    await prefs.remove('cq_remember_until');
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

  void connectWebSocket() {
    disconnectWebSocket();
    if (baseUrl.isEmpty || token.isEmpty) return;
    final wsBase = baseUrl.startsWith('https://')
        ? baseUrl.replaceFirst('https://', 'wss://')
        : baseUrl.replaceFirst('http://', 'ws://');
    final uri = Uri.parse('$wsBase/ws/v1/stream?token=${Uri.encodeComponent(token)}');
    try {
      _channel = WebSocketChannel.connect(uri);
      wsLive = true;
      _channel!.stream.listen(
        (raw) {
          try {
            final msg = jsonDecode(raw.toString()) as Map<String, dynamic>;
            _eventController.add(msg);
          } catch (_) {}
        },
        onError: (_) {
          wsLive = false;
        },
        onDone: () {
          wsLive = false;
        },
      );
    } catch (_) {
      wsLive = false;
    }
  }

  void disconnectWebSocket() {
    wsLive = false;
    _channel?.sink.close();
    _channel = null;
  }

  String _extractError(http.Response resp) {
    try {
      final j = jsonDecode(resp.body);
      if (j is Map && j['detail'] != null) return j['detail'].toString();
    } catch (_) {}
    return '请求失败 (HTTP ${resp.statusCode})';
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final resp = await http.get(Uri.parse('$baseUrl$path'), headers: _headers).timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) throw Exception(_extractError(resp));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _post(String path, [Map<String, dynamic>? body]) async {
    final resp = await http
        .post(Uri.parse('$baseUrl$path'), headers: _headers, body: body != null ? jsonEncode(body) : null)
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) throw Exception(_extractError(resp));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _patch(String path, Map<String, dynamic> body) async {
    final resp = await http
        .patch(Uri.parse('$baseUrl$path'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) throw Exception(_extractError(resp));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _delete(String path) async {
    final resp = await http.delete(Uri.parse('$baseUrl$path'), headers: _headers).timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) throw Exception(_extractError(resp));
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<DashboardSnapshot> fetchDashboard() async => DashboardSnapshot.fromJson(await _get('/api/v1/dashboard'));

  Future<Map<String, dynamic>> fetchSystemMetrics() async => _get('/api/v1/system/metrics');

  Future<DashboardSnapshot> resetEquityBaseline() async =>
      DashboardSnapshot.fromJson(await _post('/api/v1/control/reset-equity-baseline'));

  Future<Map<String, dynamic>> fetchEquityCurve({String range = '1d', String? since, int limit = 240}) async {
    final q = <String, String>{'limit': '$limit', 'range': range};
    if (since != null && since.isNotEmpty) q['since'] = since;
    final qs = Uri(queryParameters: q).query;
    final data = await _get('/api/v1/equity-curve?$qs');
    final pts = ((data['items'] as List?) ?? []).map((e) => EquityPoint.fromJson(Map<String, dynamic>.from(e))).toList();
    return {
      ...data,
      'points': pts,
    };
  }

  Future<Map<String, dynamic>> fetchTop100Detail(int rank) async => _get('/api/v1/top100/$rank/detail');

  Future<Map<String, dynamic>> fetchStrategyDetail(String strategyId) async => _get('/api/v1/strategies/$strategyId/detail');

  Future<List<StrategyItem>> fetchStrategies() async {
    final data = await _get('/api/v1/strategies');
    return ((data['items'] as List?) ?? []).map((e) => StrategyItem.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<Map<String, dynamic>> fetchModelsCatalog() async => _get('/api/v1/models');

  Future<StrategyItem> createStrategy({
    required String name,
    required String kind,
    required String symbol,
    required String timeframe,
    required String sourcePath,
    Map<String, dynamic>? params,
    bool enabled = false,
  }) async {
    final data = await _post('/api/v1/strategies', {
      'name': name,
      'kind': kind,
      'symbol': symbol,
      'timeframe': timeframe,
      'source_path': sourcePath,
      'params': params ?? {},
      'enabled': enabled,
    });
    return StrategyItem.fromJson(data);
  }

  Future<StrategyItem> toggleStrategy(String id, bool start) async {
    final data = await _post('/api/v1/strategies/$id/${start ? 'start' : 'stop'}');
    return StrategyItem.fromJson(data);
  }

  Future<StrategyItem> updateStrategyParams(String id, Map<String, dynamic> params) async {
    final data = await _patch('/api/v1/strategies/$id/params', {'params': params});
    return StrategyItem.fromJson(data);
  }

  Future<void> removeStrategy(String id) async {
    await _delete('/api/v1/strategies/$id');
  }

  Future<Map<String, dynamic>> fetchPositionHistory({String symbol = 'ALL', int limit = 100}) async {
    final qs = Uri(queryParameters: {'symbol': symbol, 'limit': '$limit'}).query;
    return _get('/api/v1/positions/history?$qs');
  }

  Future<List<Map<String, dynamic>>> fetchTrades() async {
    final data = await _get('/api/v1/trades?limit=100');
    return ((data['items'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> fetchOrders() async {
    final data = await _get('/api/v1/orders?limit=100');
    return ((data['items'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> fetchAlerts() async {
    final data = await _get('/api/v1/alerts?limit=100');
    return ((data['items'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<DashboardSnapshot> setPaused(bool paused) async {
    return DashboardSnapshot.fromJson(await _post('/api/v1/control/${paused ? 'pause' : 'resume'}'));
  }

  Future<DashboardSnapshot> triggerKillSwitch(String pin, {bool closePositions = false, String reason = '手机端紧急停止'}) async {
    return DashboardSnapshot.fromJson(await _post('/api/v1/control/kill-switch', {
      'pin': pin,
      'close_positions': closePositions,
      'reason': reason,
    }));
  }

  Future<DashboardSnapshot> resetKillSwitch(String pin) async {
    return DashboardSnapshot.fromJson(await _post('/api/v1/control/reset-kill-switch', {'pin': pin}));
  }

  Future<DashboardSnapshot> setLiveArmed(bool arm, {String pin = ''}) async {
    if (arm) {
      return DashboardSnapshot.fromJson(await _post('/api/v1/control/arm-live', {'pin': pin}));
    }
    return DashboardSnapshot.fromJson(await _post('/api/v1/control/disarm-live'));
  }

  Future<Map<String, dynamic>> updateRiskLimits(String pin, Map<String, dynamic> updates) async {
    return _patch('/api/v1/risk/limits', {'pin': pin, 'updates': updates});
  }

  Future<DashboardSnapshot> closePosition(String symbol, {String? strategyId}) async {
    final qs = (strategyId != null && strategyId.isNotEmpty)
        ? '?${Uri(queryParameters: {'strategy_id': strategyId}).query}'
        : '';
    final res = await _post('/api/v1/positions/$symbol/close$qs');
    return DashboardSnapshot.fromJson(Map<String, dynamic>.from(res['dashboard']));
  }

  Future<void> updatePositionStops(String symbol, {double? stopLoss, double? takeProfit, String? strategyId}) async {
    final qs = (strategyId != null && strategyId.isNotEmpty)
        ? '?${Uri(queryParameters: {'strategy_id': strategyId}).query}'
        : '';
    await _patch('/api/v1/positions/$symbol/stops$qs', {
      'stop_loss': stopLoss,
      'take_profit': takeProfit,
    });
  }

  Future<List<Top100Strategy>> fetchTop100({
    String year = 'ALL',
    String timeframe = 'ALL',
    String symbol = 'ALL',
    String direction = 'ALL',
    String sortBy = 'return_pct',
    int limit = 100,
  }) async {
    final qs = Uri(queryParameters: {
      'year': year,
      'timeframe': timeframe,
      'symbol': symbol,
      'direction': direction,
      'sort_by': sortBy,
      'limit': limit.toString(),
    }).query;
    final data = await _get('/api/v1/top100?$qs');
    return ((data['items'] as List?) ?? [])
        .map((e) => Top100Strategy.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> deployTop100One(int rank, {double notional = 200}) async {
    await _post('/api/v1/top100/$rank/deploy?notional_usdt=$notional');
  }

  Future<int> deployTop100Batch({int count = 5, double notional = 200}) async {
    final res = await _post('/api/v1/top100/deploy-top', {
      'count': count,
      'notional_usdt': notional,
      'stop_loss_pct': 1.5,
      'take_profit_pct': 3.5,
    });
    return (res['deployed_count'] as num?)?.toInt() ?? 0;
  }

  Future<DashboardSnapshot> updateServerExpiry(String dateStr) async {
    final res = await _patch('/api/v1/server/expiry', {'server_expires_at': dateStr});
    return DashboardSnapshot.fromJson(Map<String, dynamic>.from(res['dashboard']));
  }
}
