import 'package:flutter/foundation.dart' show kIsWeb;

/// URL de l'API. Surchargez-la au lancement :
///   flutter run --dart-define=API_URL=https://api.mondomaine.com
/// - Émulateur Android : 10.0.2.2 désigne l'ordinateur hôte.
/// - Téléphone réel : utilisez l'adresse IP locale de votre PC (ex. http://192.168.1.20:8000).
class AppConfig {
  static const String _fromEnv = String.fromEnvironment('API_URL');

  static String get apiUrl {
    if (_fromEnv.isNotEmpty) return _fromEnv;
    return kIsWeb ? 'http://localhost:8000' : 'http://10.0.2.2:8000';
  }

  static const int defaultMaxLength = 1000;
  static const int defaultGuestMaxLength = 300;
}
