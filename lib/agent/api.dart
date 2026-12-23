import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../constants.dart';
import 'auth_lock.dart';
import 'auth_events.dart';
import '../services/api_http_client.dart';

typedef Json = Map<String, dynamic>;

class ApiError implements Exception {
  ApiError(this.message, this.status);
  final String message;
  final int status;
  @override
  String toString() => message;
}

/// Learning state always comes from the API; no local learning database,
/// upload queue or merge path exists. Local view preferences are separate.
class AgentApi extends ChangeNotifier {
  AgentApi({http.Client? client}) : _client = client ?? http.Client() {
    _storageEvents = authStorageEvents().listen((_) async {
      try {
        await _checkAccount();
      } catch (_) {/* Account changes have already cleared the view. */}
    });
  }
  StreamSubscription<void>? _storageEvents;
  @override
  void dispose() {
    _storageEvents?.cancel();
    _client.close();
    super.dispose();
  }

  final http.Client _client;
  final _storage = const FlutterSecureStorage();
  String? _access;
  String? _refresh;
  String? _device;
  Json? profile;
  List<String> get models =>
      (profile?['models'] as List?)?.cast<String>() ??
      const ['gpt-6-luna', 'gpt-5.6-luna', 'gpt-5.6-sol', 'gpt-5.6-terra'];
  List<String> get efforts =>
      (profile?['efforts'] as List?)?.cast<String>() ??
      const ['low', 'medium', 'high', 'xhigh', 'max'];
  String get defaultModel => profile?['default_model'] ?? models.first;
  String get defaultEffort => profile?['default_effort'] ?? 'medium';

  Json studyMode = {};
  Future<void>? _refreshing;
  int _epoch = 0;
  int get accountEpoch => _epoch;
  bool get signedIn => profile != null;
  int get userId => (profile?['user_id'] as num?)?.toInt() ?? 0;
  String get role => profile?['role'] as String? ?? '';
  Uri _uri(String path) => Uri.parse('$kAuthBaseUrl/api$path');

  String _identity(String? token) {
    if (token == null) return '';
    try {
      final claims = jsonDecode(utf8.decode(
          base64Url.decode(base64Url.normalize(token.split('.')[1])))) as Json;
      return '${claims['sub']}:${claims['device_session_nonce']}';
    } catch (_) {
      return '';
    }
  }

  Future<void> _checkAccount({bool locked = false}) =>
      locked ? _readAccount() : authLock(_readAccount);

  Future<void> _readAccount() async {
    final access = await _storage.read(key: 'auth_access_token');
    if (_identity(access) != _identity(_access)) {
      _epoch++;
      _access = access;
      _refresh = await _storage.read(key: 'auth_refresh_token');
      profile = null;
      notifyListeners();
      throw ApiError(
          'Your account changed in another tab. Sign in to continue.', 401);
    }
    // Another tab may already have rotated this same account's tokens.
    _access = access;
    _refresh = await _storage.read(key: 'auth_refresh_token');
  }

  Future<void> restore() async {
    await authLock(() async {
      final access = await _storage.read(key: 'auth_access_token');
      final refresh = await _storage.read(key: 'auth_refresh_token');
      if (_identity(access) != _identity(_access)) {
        _epoch++;
        profile = null;
        notifyListeners();
      }
      _access = access;
      _refresh = refresh;
    });
    if (_access == null && _refresh == null) return;
    final epoch = _epoch;
    try {
      final value = await get('/account/profile') as Json;
      final capabilities = await get('/learning/capabilities') as Json;
      if (capabilities['protocol'] != 3) {
        throw ApiError(
            'Agent Tutor is being updated. Please retry shortly.', 503);
      }
      if (epoch != _epoch) return;
      profile = {...value, ...capabilities};
      notifyListeners();
    } on ApiError catch (e) {
      if (e.status == 401) {
        if (epoch == _epoch) await _clear();
      } else {
        rethrow;
      }
    }
  }

  Future<Json> device() async {
    _device ??= await _storage.read(key: 'auth_device_key');
    if (_device == null) {
      _device = const Uuid().v4();
      await _storage.write(key: 'auth_device_key', value: _device);
    }
    final now = DateTime.now();
    return {
      'device_key': _device,
      'device_name': 'Chrome',
      'platform': 'web',
      'timezone_name': now.timeZoneName,
      'timezone_offset_minutes': now.timeZoneOffset.inMinutes,
      'app_version':
          const String.fromEnvironment('APP_VERSION', defaultValue: '2.0.0')
    };
  }

  Future<void> login(String username, String password) async {
    final reply = await post('/auth/login',
        {'username': username.trim(), 'password': password, ...await device()},
        auth: false) as Json;
    await _acceptAuth(reply);
  }

  Future<void> register(String kind, Json values) async {
    final reply = await post(
            '/auth/register-$kind', {...values, ...await device()}, auth: false)
        as Json;
    await _acceptAuth(reply);
  }

  Future<void> _acceptAuth(Json reply) async {
    final access = reply['access_token'] as String;
    final refresh = reply['refresh_token'] as String;
    await authLock(() async {
      _epoch++;
      profile = null;
      _access = access;
      _refresh = refresh;
      notifyListeners();
      await _storage.write(key: 'auth_access_token', value: access);
      await _storage.write(key: 'auth_refresh_token', value: refresh);
    });
    await restore();
  }

  Future<void> logout() async {
    await _checkAccount();
    final token = _refresh;
    // Clear the view immediately. Server-accepted actions own their lifecycle.
    await _clear();
    if (token != null) {
      await post('/auth/revoke', {'refresh_token': token}, auth: false);
    }
  }

  Future<void> _clear() async {
    final access = _access;
    await authLock(() async {
      if (_identity(_access) != _identity(access)) return;
      _epoch++;
      _access = null;
      _refresh = null;
      profile = null;
      notifyListeners();
      if (_identity(await _storage.read(key: 'auth_access_token')) ==
          _identity(access)) {
        await _storage.delete(key: 'auth_access_token');
        await _storage.delete(key: 'auth_refresh_token');
      }
    });
  }

  Future<void> _renew() async {
    final expiredAccess = _access;
    await authLock(() async {
      await _checkAccount(locked: true);
      if (_access != expiredAccess) return;
      final token = _refresh;
      final epoch = _epoch;
      if (token == null) throw ApiError('Please sign in again.', 401);
      final reply =
          await post('/auth/refresh', {'refresh_token': token}, auth: false)
              as Json;
      if (epoch != _epoch)
        throw ApiError('Your account changed. Please retry.', 401);
      _access = reply['access_token'] as String;
      _refresh = reply['refresh_token'] as String;
      await _storage.write(key: 'auth_access_token', value: _access);
      await _storage.write(key: 'auth_refresh_token', value: _refresh);
    });
  }

  Future<void> heartbeat() async {
    if (role != 'student') return;
    final now = DateTime.now();
    studyMode = await post('/student/device/heartbeat', {
      ...await device(),
      'local_weekday': now.weekday,
      'local_minute_of_day': now.hour * 60 + now.minute,
      'current_study_mode_enabled': studyMode['effective_enabled'] == true
    }) as Json;
    notifyListeners();
  }

  Future<List<Json>> sessions(String path) async {
    final all = <Json>[];
    var cursor = '';
    while (true) {
      final page = objects(await get(path + cursor));
      all.addAll(page);
      if (page.length < 100) return all;
      final last = page.last;
      cursor =
          '&before=${Uri.encodeComponent(text(last['updated_at']))}&before_id=${Uri.encodeComponent(text(last['id']))}';
    }
  }

  Future<List<Json>> mistakes(String path) async {
    final all = <Json>[];
    var cursor = '';
    while (true) {
      final page = objects(await get(path + cursor));
      all.addAll(page);
      if (page.length < 100) return all;
      cursor = '&before_id=${Uri.encodeComponent(text(page.last['id']))}';
    }
  }

  Future<dynamic> get(String path) => request('GET', path);
  Future<dynamic> post(String path, Json data, {bool auth = true}) =>
      request('POST', path, body: data, auth: auth);
  Future<dynamic> request(String method, String path,
          {Json? body, bool auth = true}) async =>
      _decode(await _request(method, path, body: body, auth: auth));

  Future<Uint8List> download(String path) async {
    final response =
        await _request('GET', path, timeout: const Duration(minutes: 2));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      _decode(response);
    }
    return response.bodyBytes;
  }

  Future<http.Response> _request(String method, String path,
      {Json? body,
      bool auth = true,
      Duration timeout = const Duration(seconds: 15)}) async {
    if (auth) await _checkAccount();
    final epoch = _epoch;
    Future<http.Response> send() => sendFirstPartyMetadataRequest(
        client: _client,
        method: method,
        uri: _uri(path),
        timeout: timeout,
        headers: {
          'Content-Type': 'application/json',
          'X-Tutor-Protocol': '3',
          if (auth && _access != null) 'Authorization': 'Bearer $_access'
        },
        body: body == null ? null : jsonEncode(body));
    var response = await send();
    if (auth && response.statusCode == 401) {
      try {
        _refreshing ??= _renew().whenComplete(() => _refreshing = null);
        await _refreshing;
        response = await send();
      } on ApiError catch (e) {
        if (e.status == 401 && epoch == _epoch) await _clear();
        rethrow;
      }
    }
    if (auth) await _checkAccount();
    if (auth && epoch != _epoch)
      throw ApiError('Your account changed. Please reopen this page.', 401);
    return response;
  }

  dynamic _decode(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = response.body;
      try {
        final decoded = jsonDecode(message);
        if (decoded is Map)
          message = '${decoded['message'] ?? decoded['error'] ?? message}';
      } catch (_) {}
      if (message.length > 500)
        message = 'The request failed (${response.statusCode}). Please retry.';
      throw ApiError(message, response.statusCode);
    }
    return response.body.isEmpty ? null : jsonDecode(response.body);
  }

  Future<dynamic> upload(String path, String filename, Uint8List bytes) async {
    await _checkAccount();
    final epoch = _epoch;
    Future<http.Response> send() => sendFirstPartyMultipartRequest(
        client: _client,
        uri: _uri(path),
        configure: (request) {
          request.headers.addAll(
              {'Authorization': 'Bearer $_access', 'X-Tutor-Protocol': '3'});
          request.files.add(http.MultipartFile.fromBytes('bundle', bytes,
              filename: filename));
        });
    var response = await send();
    if (response.statusCode == 401) {
      _refreshing ??= _renew().whenComplete(() => _refreshing = null);
      await _refreshing;
      response = await send();
    }
    await _checkAccount();
    if (epoch != _epoch) throw ApiError('Your account changed.', 401);
    return _decode(response);
  }
}

List<Json> objects(dynamic value) =>
    (value as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
String text(dynamic value) => value?.toString() ?? '';
int integer(dynamic value) => (value as num?)?.toInt() ?? 0;
