import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/config.dart';
import '../models/models.dart';
import '../services/api_client.dart';

/// État global : session, mode visiteur, limites fournies par le serveur.
class AuthState extends ChangeNotifier {
  AuthState(this.api) {
    api.onUnauthorized = () => _expire();
  }

  final ApiClient api;
  final _storage = const FlutterSecureStorage();
  static const _tokenKey = 'access_token';

  User? user;
  bool guest = false;
  bool ready = false;
  String? sessionMessage;
  ServerConfig config = ServerConfig(AppConfig.defaultMaxLength, AppConfig.defaultGuestMaxLength, true);

  bool get isAuthenticated => user != null;
  int get maxLength => isAuthenticated ? config.maxLength : config.guestMaxLength;

  Future<void> init() async {
    try {
      config = await api.config();
    } catch (_) {}
    try {
      final saved = await _storage.read(key: _tokenKey);
      if (saved != null) {
        api.token = saved;
        user = await api.me();
      }
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        await _clearToken(); // jeton refusé par le serveur : on l'efface
      }
      // erreur réseau ou serveur : on garde le jeton et on retombe sur l'accueil
      // (il sera revérifié au prochain lancement ou à la prochaine requête).
    } catch (_) {
      // erreur inattendue : on garde également le jeton.
    }
    ready = true;
    notifyListeners();
  }

  Future<void> _clearToken() async {
    api.token = null;
    user = null;
    try {
      await _storage.delete(key: _tokenKey);
    } catch (_) {}
  }

  void _expire() {
    if (user == null) return;
    _clearToken();
    guest = false;
    sessionMessage = 'Votre session a expiré. Veuillez vous reconnecter.';
    notifyListeners();
  }

  Future<void> _startSession((String, User) r) async {
    api.token = r.$1;
    user = r.$2;
    guest = false;
    sessionMessage = null;
    try {
      await _storage.write(key: _tokenKey, value: r.$1);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> login(String email, String password) async =>
      _startSession(await api.login(email.trim(), password));

  Future<void> register(String nom, String email, String password) async =>
      _startSession(await api.register(nom.trim(), email.trim(), password));

  void continueAsGuest() {
    guest = true;
    notifyListeners();
  }

  Future<void> logout() async {
    await _clearToken();
    guest = false;
    notifyListeners();
  }

  Future<void> updateName(String nom) async {
    user = await api.updateName(nom.trim());
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    await api.deleteAccount();
    await logout();
  }
}

/// Onglet sélectionné dans la barre de navigation (permet aux écrans de se rafraîchir).
class ShellController extends ChangeNotifier {
  int index = 0;
  void select(int i) {
    if (i == index) return;
    index = i;
    notifyListeners();
  }
}
