import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/texts.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';

class AnalyzeScreen extends StatefulWidget {
  const AnalyzeScreen({super.key});
  @override
  State<AnalyzeScreen> createState() => _AnalyzeScreenState();
}

class _AnalyzeScreenState extends State<AnalyzeScreen> {
  final _controller = TextEditingController();
  bool _save = true, _busy = false;
  String? _error;
  AnalysisResult? _result;

  static const _examples = {
    'Avis positif': 'Ce produit est excellent, je suis très satisfait.',
    'Avis négatif': 'Le service est lent et je suis déçu.',
    'Texte factuel': 'Le magasin ouvre à huit heures.',
  };

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    final auth = context.read<AuthState>();
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Saisissez un texte à analyser.');
      return;
    }
    if (text.length > auth.maxLength) {
      setState(() => _error = 'Le texte dépasse la limite de ${auth.maxLength} caractères.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await auth.api.analyze(text, save: auth.isAuthenticated && _save);
      if (mounted) setState(() => _result = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _reset() => setState(() {
        _result = null;
        _error = null;
        _controller.clear();
      });

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    if (_result != null) {
      return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
        const PageTitle('Résultat'),
        ResultView(result: _result!, text: _result!.text),
        const SizedBox(height: 16),
        FilledButton(onPressed: _reset, child: const Text('Nouvelle analyse')),
      ]);
    }

    final max = auth.maxLength;
    final len = _controller.text.length;
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
      const PageTitle('Analyser un texte', subtitle: 'Saisissez un avis, un commentaire ou une phrase.'),
      if (!auth.config.serviceAvailable) ...[
        const Banner2("Le service d'analyse est momentanément indisponible.", error: false),
        const SizedBox(height: 12),
      ],
      if (_error != null) ...[Banner2(_error!), const SizedBox(height: 12)],
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Votre texte', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 10),
          TextField(
            controller: _controller,
            minLines: 5,
            maxLines: 8,
            textInputAction: TextInputAction.newline,
            inputFormatters: [LengthLimitingTextInputFormatter(max)],
            decoration: const InputDecoration(hintText: 'Collez ou écrivez votre texte ici…'),
            style: const TextStyle(fontSize: 18, height: 1.35),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Text('$len / $max caractères', style: const TextStyle(color: AppColors.muted)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: AppColors.track, borderRadius: BorderRadius.circular(99)),
              child: const Text('Français', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted)),
            ),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
                value: (len / max).clamp(0.0, 1.0), minHeight: 8, backgroundColor: AppColors.track, valueColor: const AlwaysStoppedAnimation(AppColors.blue)),
          ),
          const Divider(height: 28),
          if (auth.isAuthenticated)
            // Material transparent : la case à cocher doit peindre au-dessus du fond
            // de la carte, sinon l'encre et la coche sont invisibles.
            Material(
              color: Colors.transparent,
              child: CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.trailing,
                value: _save,
                onChanged: (v) => setState(() => _save = v ?? false),
                title: const Text('Enregistrer dans mon historique', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              ),
            )
          else
            const Row(children: [
              Icon(Icons.info_outline, size: 18, color: AppColors.muted),
              SizedBox(width: 8),
              Expanded(child: Text(kGuestNote, style: TextStyle(color: AppColors.muted))),
            ]),
        ]),
      ),
      const SizedBox(height: 16),
      const Text('Essayer un exemple', style: TextStyle(color: AppColors.muted, fontSize: 16)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in _examples.entries)
          ActionChip(
            label: Text(e.key),
            backgroundColor: Colors.white,
            side: const BorderSide(color: AppColors.border),
            onPressed: () => _controller.text = e.value.length > max ? e.value.substring(0, max) : e.value,
          ),
      ]),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy ? null : _analyze,
        child: _busy
            ? const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
                SizedBox(width: 12),
                Text('Analyse en cours…'),
              ])
            : const Text('Analyser le texte'),
      ),
      const SizedBox(height: 12),
      OutlinedButton(onPressed: _busy ? null : _reset, child: const Text('Effacer')),
    ]);
  }
}
