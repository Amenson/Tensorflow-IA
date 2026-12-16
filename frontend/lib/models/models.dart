double _d(dynamic v) => (v as num?)?.toDouble() ?? 0.0;
int _i(dynamic v) => (v as num?)?.toInt() ?? 0;
DateTime? _dt(dynamic v) => v == null ? null : DateTime.parse(v as String).toLocal();

class User {
  final int id;
  final String nom, email, role;
  final bool isActive;
  final DateTime? createdAt;
  User({required this.id, required this.nom, required this.email, required this.role,
      required this.isActive, this.createdAt});
  bool get isAdmin => role == 'admin';
  factory User.fromJson(Map<String, dynamic> j) => User(
      id: _i(j['id']), nom: j['nom'] ?? '', email: j['email'] ?? '', role: j['role'] ?? 'user',
      isActive: j['is_active'] ?? true, createdAt: _dt(j['created_at']));
}

class Probabilities {
  final double positif, negatif, neutre;
  const Probabilities(this.positif, this.negatif, this.neutre);
  factory Probabilities.fromJson(Map<String, dynamic> j) =>
      Probabilities(_d(j['positif']), _d(j['negatif']), _d(j['neutre']));
  double of(String key) => key == 'positif' ? positif : key == 'negatif' ? negatif : neutre;
}

class AnalysisResult {
  final String sentiment, modelVersion;
  final double confidence;
  final Probabilities probabilities;
  final bool lowConfidence, saved;
  final int? analysisId;
  final String? warning, text;
  final DateTime? createdAt;
  AnalysisResult({required this.sentiment, required this.confidence, required this.probabilities,
      required this.modelVersion, required this.lowConfidence, this.saved = false,
      this.analysisId, this.warning, this.text, this.createdAt});

  factory AnalysisResult.fromJson(Map<String, dynamic> j, {String? text}) => AnalysisResult(
      sentiment: j['sentiment'], confidence: _d(j['confidence']),
      probabilities: Probabilities.fromJson(j['probabilities']),
      modelVersion: j['model_version'] ?? '', lowConfidence: j['low_confidence'] ?? false,
      saved: j['saved'] ?? false, analysisId: j['analysis_id'], warning: j['warning'], text: text);

  /// Élément de l'historique (`AnalyseOut`).
  factory AnalysisResult.fromHistory(Map<String, dynamic> j) => AnalysisResult(
      sentiment: j['sentiment'], confidence: _d(j['confidence']),
      probabilities: Probabilities.fromJson(j['probabilities']),
      modelVersion: j['model_version'] ?? '', lowConfidence: j['low_confidence'] ?? false,
      saved: true, analysisId: j['id'], text: j['texte'], createdAt: _dt(j['created_at']));
}

class AnalysisPage {
  final List<AnalysisResult> items;
  final int total, page;
  AnalysisPage(this.items, this.total, this.page);
  factory AnalysisPage.fromJson(Map<String, dynamic> j) => AnalysisPage(
      (j['items'] as List).map((e) => AnalysisResult.fromHistory(e)).toList(),
      _i(j['total']), _i(j['page']));
}

class Stats {
  final int total;
  final Probabilities counts, percentages;
  final List<MapEntry<DateTime, int>> daily;
  Stats(this.total, this.counts, this.percentages, this.daily);
  factory Stats.fromJson(Map<String, dynamic> j) => Stats(
      _i(j['total']), Probabilities.fromJson(j['counts']), Probabilities.fromJson(j['percentages']),
      (j['daily'] as List)
          .map((e) => MapEntry(DateTime.parse(e['date'] as String), _i(e['count'])))
          .toList());
}

class ServerConfig {
  final int maxLength, guestMaxLength;
  final bool serviceAvailable;
  ServerConfig(this.maxLength, this.guestMaxLength, this.serviceAvailable);
  factory ServerConfig.fromJson(Map<String, dynamic> j) => ServerConfig(
      _i(j['max_text_length']), _i(j['guest_max_text_length']), j['service_available'] ?? false);
}

class ModelInfo {
  final String version, statut;
  final DateTime? trainedAt;
  final double? accuracy, precision, recall, f1;
  final bool serviceAvailable;
  ModelInfo({required this.version, required this.statut, this.trainedAt, this.accuracy,
      this.precision, this.recall, this.f1, required this.serviceAvailable});
  factory ModelInfo.fromJson(Map<String, dynamic> j) => ModelInfo(
      version: j['version'] ?? '', statut: j['statut'] ?? '', trainedAt: _dt(j['date_entrainement']),
      accuracy: (j['accuracy'] as num?)?.toDouble(), precision: (j['precision_macro'] as num?)?.toDouble(),
      recall: (j['recall_macro'] as num?)?.toDouble(), f1: (j['f1_macro'] as num?)?.toDouble(),
      serviceAvailable: j['service_available'] ?? false);
}

class Overview {
  final int usersTotal, usersActive, analysesTotal;
  final Probabilities counts;
  final ModelInfo? model;
  final bool serviceAvailable;
  Overview(this.usersTotal, this.usersActive, this.analysesTotal, this.counts, this.model, this.serviceAvailable);
  factory Overview.fromJson(Map<String, dynamic> j) => Overview(
      _i(j['users_total']), _i(j['users_active']), _i(j['analyses_total']),
      Probabilities.fromJson(j['counts']),
      j['model'] == null ? null : ModelInfo.fromJson(j['model']), j['service_available'] ?? false);
}

class AdminUser {
  final User user;
  final int analysesCount;
  AdminUser(this.user, this.analysesCount);
  factory AdminUser.fromJson(Map<String, dynamic> j) => AdminUser(User.fromJson(j), _i(j['analyses_count']));
}

class LogEntry {
  final String action, details;
  final String? email;
  final DateTime? at;
  LogEntry(this.action, this.details, this.email, this.at);
  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
      j['action'] ?? '', j['details_limites'] ?? '', j['utilisateur_email'], _dt(j['created_at']));
}
