import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/config.dart';
import '../models/models.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, [this.statusCode]);
  @override
  String toString() => message;
}

/// Client REST unique pour toute l'application (web et Android).
class ApiClient {
  ApiClient({http.Client? client}) : _http = client ?? http.Client();

  final http.Client _http;
  String? token;

  /// Appelé quand le serveur répond 401 alors qu'un jeton était envoyé (session expirée).
  void Function()? onUnauthorized;

  Future<dynamic> _request(String method, String path,
      {Map<String, dynamic>? body, Map<String, String?>? query}) async {
    final params = <String, String>{
      for (final e in (query ?? {}).entries)
        if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
    };
    final uri = Uri.parse('${AppConfig.apiUrl}$path').replace(queryParameters: params.isEmpty ? null : params);
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    if (method != 'GET' && method != 'POST' && method != 'PATCH' && method != 'DELETE') {
      throw ArgumentError(method); // hors du try : ce n'est pas une erreur réseau
    }
    final String? enc;
    try {
      enc = body == null ? null : jsonEncode(body);
    } catch (_) {
      throw ApiException('Requête invalide : données non sérialisables.');
    }
    http.Response res;
    try {
      final req = switch (method) {
        'GET' => _http.get(uri, headers: headers),
        'POST' => _http.post(uri, headers: headers, body: enc),
        'PATCH' => _http.patch(uri, headers: headers, body: enc),
        'DELETE' => _http.delete(uri, headers: headers),
        _ => throw ArgumentError(method),
      };
      res = await req.timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw ApiException('Le serveur met trop de temps à répondre. Réessayez dans un instant.');
    } catch (_) {
      throw ApiException('Impossible de joindre le serveur. Vérifiez votre connexion.');
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (res.body.isEmpty) return null;
      try {
        return jsonDecode(utf8.decode(res.bodyBytes));
      } on FormatException {
        // Réponse 2xx non JSON (proxy, page HTML…) : jamais propage telle quelle.
        throw ApiException('Réponse invalide du serveur.', res.statusCode);
      }
    }
    if (res.statusCode == 401 && token != null) onUnauthorized?.call();
    throw ApiException(_errorMessage(res), res.statusCode);
  }

  String _errorMessage(http.Response res) {
    try {
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      final detail = data is Map ? data['detail'] : null;
      if (detail is String && detail.isNotEmpty) return detail;
      if (detail is List && detail.isNotEmpty && detail.first is Map) {
        return (detail.first['msg'] ?? 'Requête invalide.').toString();
      }
    } catch (_) {}
    return switch (res.statusCode) {
      429 => 'Trop de requêtes. Veuillez patienter quelques instants.',
      503 => "Le service d'analyse est momentanément indisponible.",
      >= 500 => 'Une erreur interne est survenue. Réessayez plus tard.',
      _ => 'Une erreur est survenue.',
    };
  }

  // ----- Système -----
  Future<ServerConfig> config() async => ServerConfig.fromJson(await _request('GET', '/api/config'));

  // ----- Authentification -----
  /// Décodage d'une réponse de session, avec contrôle explicite des champs attendus.
  (String, User) _session(dynamic j) {
    if (j is! Map || j['access_token'] is! String || j['user'] == null) {
      throw ApiException('Réponse invalide du serveur.', 500);
    }
    return (j['access_token'] as String, User.fromJson(j['user']));
  }

  String _message(dynamic j) =>
      (j is Map && j['message'] is String) ? j['message'] as String : 'Requête effectuée.';

  Future<(String, User)> login(String email, String password) async =>
      _session(await _request('POST', '/api/auth/login', body: {'email': email, 'password': password}));

  Future<(String, User)> register(String nom, String email, String password) async =>
      _session(await _request('POST', '/api/auth/register',
          body: {'nom': nom, 'email': email, 'password': password}));

  Future<User> me() async => User.fromJson(await _request('GET', '/api/auth/me'));
  Future<User> updateName(String nom) async =>
      User.fromJson(await _request('PATCH', '/api/auth/me', body: {'nom': nom}));
  Future<void> changePassword(String current, String next) =>
      _request('POST', '/api/auth/change-password', body: {'current_password': current, 'new_password': next});
  Future<void> deleteAccount() => _request('DELETE', '/api/auth/me');
  Future<String> forgotPassword(String email) async =>
      _message(await _request('POST', '/api/auth/forgot-password', body: {'email': email}));
  Future<String> resetPassword(String email, String code, String password) async =>
      _message(await _request('POST', '/api/auth/reset-password',
          body: {'email': email, 'code': code, 'new_password': password}));

  // ----- Analyse -----
  Future<AnalysisResult> analyze(String text, {bool save = false}) async {
    final j = await _request('POST', '/api/analyze', body: {'text': text, 'save': save});
    return AnalysisResult.fromJson(j['result'], text: text);
  }

  Future<AnalysisPage> history({String? sentiment, String? q, int page = 1}) async =>
      AnalysisPage.fromJson(await _request('GET', '/api/analyses',
          query: {'sentiment': sentiment, 'q': q, 'page': '$page', 'page_size': '20'}));

  Future<void> deleteAnalysis(int id) => _request('DELETE', '/api/analyses/$id');
  Future<void> deleteAllAnalyses() => _request('DELETE', '/api/analyses');

  Future<Stats> statistics(String period) async =>
      Stats.fromJson(await _request('GET', '/api/statistics', query: {'period': period}));

  // ----- Administration -----
  Future<Overview> adminOverview() async => Overview.fromJson(await _request('GET', '/api/admin/overview'));
  Future<ModelInfo> adminModel() async => ModelInfo.fromJson(await _request('GET', '/api/admin/model'));

  Future<(List<AdminUser>, int)> adminUsers({String? q, int page = 1}) async {
    final j = await _request('GET', '/api/admin/users', query: {'q': q, 'page': '$page', 'page_size': '30'});
    return ((j['items'] as List).map((e) => AdminUser.fromJson(e)).toList(), (j['total'] as num).toInt());
  }

  Future<void> adminSetActive(int id, bool active) =>
      _request('PATCH', '/api/admin/users/$id', body: {'is_active': active});
  Future<void> adminDeleteUser(int id) => _request('DELETE', '/api/admin/users/$id');

  Future<List<LogEntry>> adminLogs() async {
    final j = await _request('GET', '/api/admin/logs', query: {'page_size': '50'});
    return (j['items'] as List).map((e) => LogEntry.fromJson(e)).toList();
  }
}
