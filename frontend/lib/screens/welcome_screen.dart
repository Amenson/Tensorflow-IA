import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/texts.dart';
import '../core/theme.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';
import 'auth_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.all(20), children: [
              const Row(children: [
                AppLogo(),
                SizedBox(width: 12),
                Text('Sentiment FR', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 16),
              if (auth.sessionMessage != null) ...[
                Banner2(auth.sessionMessage!, error: false),
                const SizedBox(height: 12),
              ],
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(28)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(color: const Color(0xFF24366B), borderRadius: BorderRadius.circular(99)),
                    child: const Text('Analyse de textes en français',
                        style: TextStyle(color: Color(0xFFC9D4FF), fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 18),
                  const Text("Comprenez l'opinion derrière chaque texte",
                      style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800, height: 1.1)),
                  const SizedBox(height: 14),
                  const Text('Positif, négatif ou neutre : une estimation claire, avec la probabilité de chaque classe.',
                      style: TextStyle(color: Color(0xFFB7C2E3), fontSize: 17, height: 1.4)),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Column(children: [
                      Row(children: [
                        const Expanded(child: Text('« Le service est excellent… »', style: TextStyle(color: AppColors.muted, fontSize: 16))),
                        const SentimentBadge('positif'),
                      ]),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: const LinearProgressIndicator(
                            value: 0.91, minHeight: 8, backgroundColor: AppColors.track, valueColor: AlwaysStoppedAnimation(AppColors.green)),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: auth.continueAsGuest, child: const Text('Analyser un texte')),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthScreen())),
                child: const Text('Se connecter'),
              ),
              const SizedBox(height: 16),
              const AppCard(
                padding: EdgeInsets.all(18),
                child: Column(children: [
                  _Point('Simple', ' : collez un texte, lancez l’analyse.'),
                  _Point('Transparent', ' : scores et version du modèle.'),
                  _Point('Maîtrisé', ' : historique enregistré si vous le voulez.'),
                ]),
              ),
              const SizedBox(height: 14),
              const Center(
                child: Text(kDisclaimer, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 14)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point(this.bold, this.rest);
  final String bold, rest;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.check, color: AppColors.green, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: bold, style: const TextStyle(fontWeight: FontWeight.w800)),
              TextSpan(text: rest),
            ]), style: const TextStyle(fontSize: 17, height: 1.3)),
          ),
        ]),
      );
}
