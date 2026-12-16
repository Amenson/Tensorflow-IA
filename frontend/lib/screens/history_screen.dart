import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late final ShellController _shell;
  final List<AnalysisResult> _items = [];
  String? _filter; // null = tous
  int _total = 0, _page = 1;
  int _seq = 0; // jeton de séquence : ignore les réponses d'une requête obsolète
  bool _loading = false, _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _shell = context.read<ShellController>();
    _shell.addListener(_onTab);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 200) _loadMore();
    });
  }

  @override
  void dispose() {
    _shell.removeListener(_onTab);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onTab() {
    if (_shell.index == 1 && context.read<AuthState>().isAuthenticated) _reload();
  }

  Future<void> _reload() async {
    final api = context.read<AuthState>().api;
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      final p = await api.history(sentiment: _filter, q: _search.text.trim());
      if (!mounted || seq != _seq) return;
      setState(() {
        _items
          ..clear()
          ..addAll(p.items);
        _total = p.total;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _error = 'Une erreur est survenue.');
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _items.length >= _total) return;
    final api = context.read<AuthState>().api;
    final seq = _seq; // si un rechargement démarre pendant la requête, on abandonne
    setState(() => _loadingMore = true);
    try {
      final p = await api.history(sentiment: _filter, q: _search.text.trim(), page: _page + 1);
      if (!mounted || seq != _seq) return;
      setState(() {
        _page += 1;
        _items.addAll(p.items);
      });
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    } catch (_) {
      if (mounted && seq == _seq) setState(() => _error = 'Une erreur est survenue.');
    } finally {
      if (mounted && seq == _seq) setState(() => _loadingMore = false);
    }
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return "AUJOURD'HUI";
    if (diff == 1) return 'HIER';
    return DateFormat('d MMMM y', 'fr_FR').format(d).toUpperCase();
  }

  Future<void> _open(AnalysisResult item) async {
    final deleted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      showDragHandle: true,
      builder: (ctx) => _DetailSheet(item: item),
    );
    if (deleted == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    if (!auth.isAuthenticated) return const LoginPrompt(what: 'à votre historique');

    final children = <Widget>[];
    String? lastLabel;
    List<Widget> group = [];
    void flush() {
      final label = lastLabel;
      if (label == null) return;
      children
        ..add(Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Text(label, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700, letterSpacing: .5))))
        ..add(AppCard(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6), child: Column(children: group)));
    }

    for (final it in _items) {
      final label = _dayLabel(it.createdAt ?? DateTime.now());
      if (label != lastLabel) {
        flush();
        lastLabel = label;
        group = [];
      } else {
        group.add(const Divider(height: 1));
      }
      group.add(_HistoryTile(item: it, onTap: () => _open(it)));
    }
    flush();

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(controller: _scroll, physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
        PageTitle('Historique', trailing: Text('$_total analyse${_total > 1 ? 's' : ''}', style: const TextStyle(color: AppColors.muted, fontSize: 16))),
        SearchField(
          hint: 'Rechercher dans mes analyses',
          controller: _search,
          onChanged: (_) => _reload(),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final f in <(String?, String)>[(null, 'Tous'), ('positif', 'Positif'), ('negatif', 'Négatif'), ('neutre', 'Neutre')])
            ChoiceChip(
              label: Text(f.$2),
              selected: _filter == f.$1,
              showCheckmark: false,
              selectedColor: AppColors.navy,
              labelStyle: TextStyle(color: _filter == f.$1 ? Colors.white : AppColors.ink, fontWeight: FontWeight.w600),
              backgroundColor: Colors.white,
              side: const BorderSide(color: AppColors.border),
              onSelected: (_) {
                setState(() => _filter = f.$1);
                _reload();
              },
            ),
        ]),
        if (_error != null) ...[const SizedBox(height: 12), Banner2(_error!)],
        if (_loading && _items.isEmpty)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
        else if (_items.isEmpty && _error == null)
          const EmptyState(
              icon: Icons.history_toggle_off,
              title: 'Aucune analyse pour le moment',
              subtitle: "Vos analyses enregistrées apparaîtront ici."),
        ...children,
        if (_loadingMore) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
      ]),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.item, required this.onTap});
  final AnalysisResult item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SentimentBadge(item.sentiment),
              const SizedBox(width: 10),
              Text('${(item.confidence * 100).round()} %', style: const TextStyle(color: AppColors.muted)),
              const Spacer(),
              Text(item.createdAt == null ? '' : DateFormat('HH:mm').format(item.createdAt!), style: const TextStyle(color: AppColors.muted, fontSize: 16)),
            ]),
            const SizedBox(height: 8),
            Text(item.text ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, height: 1.3)),
          ]),
        ),
      );
}

class _DetailSheet extends StatefulWidget {
  const _DetailSheet({required this.item});
  final AnalysisResult item;
  @override
  State<_DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends State<_DetailSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _delete() async {
    final ok = await confirmDialog(context,
        title: 'Supprimer cette analyse ?', message: 'Cette action est définitive.', confirm: 'Supprimer', danger: true);
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthState>().api.deleteAnalysis(widget.item.analysisId!);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .9,
      maxChildSize: .95,
      builder: (_, controller) => ListView(controller: controller, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        PageTitle('Détail', subtitle: it.createdAt == null ? null : DateFormat("d MMMM y 'à' HH:mm", 'fr_FR').format(it.createdAt!)),
        if (_error != null) ...[Banner2(_error!), const SizedBox(height: 12)],
        ResultView(result: it, showSaved: false),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
          onPressed: _busy ? null : _delete,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Supprimer cette analyse'),
        ),
      ]),
    );
  }
}
