import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';

/// Espace d'administration. L'accès réel est contrôlé par le serveur (403 sinon) :
/// cet écran n'est qu'une commodité d'affichage.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    final pages = [
      _OverviewTab(api: api, onSeeAll: () => setState(() => _tab = 1)),
      _UsersTab(api: api),
      _ModelTab(api: api),
      _LogsTab(api: api),
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        surfaceTintColor: Colors.transparent,
        title: const Text('Administration', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: IndexedStack(index: _tab, children: pages)),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), label: 'Aperçu'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'Comptes'),
          NavigationDestination(icon: Icon(Icons.psychology_outlined), label: 'Modèle'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Journaux'),
        ],
      ),
    );
  }
}

/// Petit utilitaire : charge une ressource et gère chargement / erreur.
class _Loader<T> extends StatefulWidget {
  const _Loader({required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, Future<void> Function() reload) builder;
  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  T? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => _data = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_data != null) {
      return RefreshIndicator(onRefresh: _reload, child: widget.builder(context, _data as T, _reload));
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Banner2(_error ?? 'Erreur de chargement.'),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _reload, child: const Text('Réessayer')),
      ]),
    );
  }
}

String _fmt(double? v) => v == null ? 'Non mesuré' : '${(v * 100).toStringAsFixed(1)} %';
String _date(DateTime? d) => d == null ? 'Non renseigné' : DateFormat('d MMM y', 'fr_FR').format(d);

class _KV extends StatelessWidget {
  const _KV(this.k, this.v, {this.dim = false});
  final String k, v;
  final bool dim;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Text(k, style: const TextStyle(color: AppColors.muted, fontSize: 16)),
          const Spacer(),
          Text(v, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: dim ? AppColors.muted : AppColors.ink)),
        ]),
      );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.ok, this.okText, this.koText);
  final bool ok;
  final String okText, koText;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: ok ? AppColors.greenBg : AppColors.redBg, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ok ? Icons.check_circle_outline : Icons.error_outline, size: 16, color: ok ? AppColors.green : AppColors.redText),
          const SizedBox(width: 6),
          Text(ok ? okText : koText, style: TextStyle(fontWeight: FontWeight.w700, color: ok ? const Color(0xFF0B5A37) : AppColors.redText)),
        ]),
      );
}

// ---------------------------------------------------------------- Aperçu
class _OverviewTab extends StatelessWidget {
  const _OverviewTab({required this.api, required this.onSeeAll});
  final ApiClient api;
  final VoidCallback onSeeAll;
  @override
  Widget build(BuildContext context) => _Loader<Overview>(
        load: api.adminOverview,
        builder: (context, o, _) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(20), children: [
          Row(children: [
            const Expanded(child: Text('Vue d\'ensemble', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))),
            _StatusPill(o.serviceAvailable, 'Service disponible', 'Service indisponible'),
          ]),
          const SizedBox(height: 16),
          AppCard(
            child: Column(children: [
              Row(children: [
                const Text('Modèle en service', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Spacer(),
                _StatusPill(o.model?.statut == 'actif', 'Actif', o.model?.statut ?? 'Aucun'),
              ]),
              const Divider(height: 24),
              _KV('Version', o.model?.version ?? '—'),
              _KV('Entraîné le', _date(o.model?.trainedAt), dim: o.model?.trainedAt == null),
              _KV('F1 macro (test)', _fmt(o.model?.f1), dim: o.model?.f1 == null),
            ]),
          ),
          const SizedBox(height: 14),
          AppCard(
            child: Column(children: [
              _KV('Comptes', '${o.usersTotal}  (${o.usersActive} actifs)'),
              _KV('Analyses enregistrées', '${o.analysesTotal}'),
              for (final s in SentimentStyle.all) _KV('· ${s.label}', '${o.counts.of(s.key).round()}'),
            ]),
          ),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: onSeeAll, child: const Text('Gérer les comptes')),
          const SizedBox(height: 10),
          const Text('Accès réservé aux administrateurs, vérifié côté serveur. Aucun texte analysé n’est visible ici.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ]),
      );
}

// ---------------------------------------------------------------- Comptes
class _UsersTab extends StatefulWidget {
  const _UsersTab({required this.api});
  final ApiClient api;
  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final _search = TextEditingController();
  List<AdminUser> _users = [];
  int _total = 0;
  bool _loading = true, _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await widget.api.adminUsers(q: _search.text.trim());
      if (mounted) {
        setState(() {
          _users = r.$1;
          _total = r.$2;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(AdminUser u, bool active) async {
    if (_saving) return; // évite deux PATCH concurrents sur un double-clic
    setState(() => _saving = true);
    try {
      await widget.api.adminSetActive(u.user.id, active);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(AdminUser u) async {
    final ok = await confirmDialog(context,
        title: 'Supprimer ce compte ?', message: '${u.user.email}\nSes ${u.analysesCount} analyse(s) seront supprimées définitivement.', confirm: 'Supprimer', danger: true);
    if (!ok || !mounted) return;
    try {
      await widget.api.adminDeleteUser(u.user.id);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: _load,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(20), children: [
          Row(children: [
            const Expanded(child: Text('Comptes', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))),
            Text('$_total', style: const TextStyle(color: AppColors.muted, fontSize: 16)),
          ]),
          const SizedBox(height: 12),
          SearchField(
            hint: 'Rechercher un compte',
            controller: _search,
            onChanged: (_) => _load(),
          ),
          const SizedBox(height: 12),
          if (_error != null) Banner2(_error!),
          if (_loading && _users.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _users.isEmpty && _error == null) const EmptyState(icon: Icons.people_outline, title: 'Aucun compte trouvé'),
          for (final u in _users)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  CircleAvatar(backgroundColor: AppColors.track, child: Text('U${u.user.id}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.muted))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u.user.email, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      Text('${u.user.nom} · ${u.analysesCount} analyse(s)${u.user.isAdmin ? ' · admin' : ''}',
                          overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      const SizedBox(height: 4),
                      _StatusPill(u.user.isActive, 'Actif', 'Désactivé'),
                    ]),
                  ),
                  Semantics(
                    label: 'Compte actif de ${u.user.email}',
                    child: Switch(value: u.user.isActive, onChanged: _saving ? null : (v) => _toggle(u, v)),
                  ),
                  IconButton(tooltip: 'Supprimer', onPressed: () => _delete(u), icon: const Icon(Icons.delete_outline, color: AppColors.red)),
                ]),
              ),
            ),
        ]),
      );
}

// ---------------------------------------------------------------- Modèle
class _ModelTab extends StatelessWidget {
  const _ModelTab({required this.api});
  final ApiClient api;
  @override
  Widget build(BuildContext context) => _Loader<ModelInfo>(
        load: api.adminModel,
        builder: (context, m, _) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(20), children: [
          const Text('Modèle', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          AppCard(
            child: Column(children: [
              _KV('Version', m.version),
              _KV('Statut', m.statut),
              _KV('Service', m.serviceAvailable ? 'Disponible' : 'Indisponible'),
              _KV('Entraîné le', _date(m.trainedAt), dim: m.trainedAt == null),
              const Divider(height: 24),
              _KV('Accuracy (test)', _fmt(m.accuracy), dim: m.accuracy == null),
              _KV('Precision macro', _fmt(m.precision), dim: m.precision == null),
              _KV('Recall macro', _fmt(m.recall), dim: m.recall == null),
              _KV('F1 macro', _fmt(m.f1), dim: m.f1 == null),
            ]),
          ),
          const SizedBox(height: 12),
          const Text('Les métriques proviennent de l’évaluation réelle sur le jeu de test (fichier metadata.json produit par l’entraînement).',
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ]),
      );
}

// ---------------------------------------------------------------- Journaux
class _LogsTab extends StatelessWidget {
  const _LogsTab({required this.api});
  final ApiClient api;
  @override
  Widget build(BuildContext context) => _Loader<List<LogEntry>>(
        load: api.adminLogs,
        builder: (context, logs, _) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(20), children: [
          const Text('Journaux', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          if (logs.isEmpty) const EmptyState(icon: Icons.receipt_long_outlined, title: 'Aucune entrée'),
          if (logs.isNotEmpty)
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(children: [
                for (var i = 0; i < logs.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(logs[i].action, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text([if (logs[i].email != null) logs[i].email!, if (logs[i].details.isNotEmpty) logs[i].details].join(' · '),
                              style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                        ]),
                      ),
                      Text(logs[i].at == null ? '' : DateFormat('d/MM HH:mm').format(logs[i].at!), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ]),
                  ),
                ],
              ]),
            ),
        ]),
      );
}
