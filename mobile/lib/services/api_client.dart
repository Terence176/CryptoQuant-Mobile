import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/quant_models.dart';

class QuantApiClient {
  String baseUrl = '';
  String token = '';
  WebSocketChannel? _channel;
  final StreamController<Map<String, dynamic>> _eventController = StreamController.broadcast();
  Stream<Map<String, dynamic>> get events => _eventController.stream;
  bool wsLive = false;

  Future<bool> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString('cq_server_url') ?? '';
    token = prefs.getString('cq_jwt_token') ?? '';
    if (baseUrl.isEmpty || token.isEmpty) return false;
    try {
      await fetchDashboard();
      connectWebSocket();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> login(String serverUrl, String username, String password) async {
    final cleaned = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final resp = await http
        .post(
          Uri.parse('$cleaned/api/v1/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) {
      throw Exception(_extractError(resp));
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    baseUrl = cleaned;
    token = data['access_token'] as String;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cq_server_url', baseUrl);
    await prefs.setString('cq_jwt_token', token);
    connectWebSocket();
  }

  Future<void> logout() async {
    disconnectWebSocket();
    token = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('cq_jwt_token');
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

  Future<DashboardSnapshot> fetchDashboard() async => DashboardSnapshot.fromJson(await _get('/api/v1/dashboard'));

  Future<List<EquityPoint>> fetchEquityCurve() async {
    final data = await _get('/api/v1/equity-curve?limit=200');
    return ((data['items'] as List?) ?? []).map((e) => EquityPoint.fromJson(Map<String, dynamic>.from(e))).toList();
  }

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

  Future<DashboardSnapshot> closePosition(String symbol) async {
    final res = await _post('/api/v1/positions/$symbol/close');
    return DashboardSnapshot.fromJson(Map<String, dynamic>.from(res['dashboard']));
  }

  Future<void> updatePositionStops(String symbol, {double? stopLoss, double? takeProfit}) async {
    await _patch('/api/v1/positions/$symbol/stops', {
      'stop_loss': stopLoss,
      'take_profit': takeProfit,
    });
  }

  Future<List<Top100Strategy>> fetchTop100() async {
    final data = await _get('/api/v1/top100?limit=100');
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
