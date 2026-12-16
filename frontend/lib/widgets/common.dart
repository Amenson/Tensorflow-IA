import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/texts.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../screens/auth_screen.dart';
import '../state/auth_state.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: AppColors.blue, borderRadius: BorderRadius.circular(size * 0.3)),
        child: Icon(Icons.monitor_heart_outlined, color: Colors.white, size: size * 0.6),
      );
}

/// En-tête commun : logo + nom + avatar (ouvre l'onglet Profil).
class AppHeader extends StatelessWidget {
  const AppHeader({super.key});
  @override
  Widget build(BuildContext context) {
    final shell = context.read<ShellController>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(children: [
        const AppLogo(),
        const SizedBox(width: 12),
        const Text('Sentiment FR', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const Spacer(),
        Semantics(
          button: true,
          label: 'Profil',
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => shell.select(3),
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: AppColors.track, shape: BoxShape.circle),
              child: const Icon(Icons.person_outline, color: AppColors.muted),
            ),
          ),
        ),
      ]),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.color});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFE6EAF5)),
        ),
        child: child,
      );
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, height: 1.1)),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(subtitle!, style: const TextStyle(fontSize: 16, color: AppColors.muted)),
                ),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

class SentimentBadge extends StatelessWidget {
  const SentimentBadge(this.sentiment, {super.key});
  final String sentiment;
  @override
  Widget build(BuildContext context) {
    final s = SentimentStyle.of(sentiment);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: s.background, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(s.icon, size: 16, color: s.text),
        const SizedBox(width: 6),
        Text(s.label, style: TextStyle(color: s.text, fontWeight: FontWeight.w700, fontSize: 14)),
      ]),
    );
  }
}

class Banner2 extends StatelessWidget {
  const Banner2(this.message, {super.key, this.error = true, this.icon});
  final String message;
  final bool error;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final bg = error ? AppColors.redBg : AppColors.amberBg;
    final fg = error ? AppColors.redText : AppColors.amberText;
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon ?? (error ? Icons.error_outline : Icons.info_outline), color: fg, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: TextStyle(color: fg, fontSize: 15, height: 1.35, fontWeight: FontWeight.w500))),
        ]),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle, this.action});
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 48, color: AppColors.muted),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 15)),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

class LoginPrompt extends StatelessWidget {
  const LoginPrompt({super.key, required this.what});
  final String what;
  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.lock_outline,
            title: 'Connectez-vous pour accéder $what',
            subtitle: kGuestNote,
            action: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(220, 50)),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthScreen())),
              child: const Text('Se connecter'),
            ),
          ),
        ),
      );
}

/// Ligne « Positif ........ 91 % » avec barre de progression.
class ProbabilityRow extends StatelessWidget {
  const ProbabilityRow({super.key, required this.sentiment, required this.value});
  final String sentiment;
  final double value;
  @override
  Widget build(BuildContext context) {
    final s = SentimentStyle.of(sentiment);
    final pct = (value * 100).round();
    return Semantics(
      label: '${s.label} $pct pour cent',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(children: [
          Row(children: [
            Icon(s.icon, size: 18, color: s.color),
            const SizedBox(width: 8),
            Text(s.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('$pct %', style: const TextStyle(fontSize: 18)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: AppColors.track,
              valueColor: AlwaysStoppedAnimation(s.color),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Anneau de confiance (CustomPaint, sans dépendance externe).
class ConfidenceRing extends StatelessWidget {
  const ConfidenceRing({super.key, required this.value, required this.color, this.size = 92});
  final double value;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(value, color),
          child: Center(child: Text('${(value * 100).round()} %', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double value;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = size.width * 0.11;
    final r = rect.deflate(stroke / 2);
    final track = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = AppColors.track;
    final arc = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..strokeCap = StrokeCap.round..color = color;
    canvas.drawArc(r, 0, math.pi * 2, false, track);
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value.clamp(0.0, 1.0), false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

/// Détail d'un résultat — utilisé par l'écran d'analyse et par le détail de l'historique.
class ResultView extends StatelessWidget {
  const ResultView({super.key, required this.result, this.text, this.showSaved = true});
  final AnalysisResult result;
  final String? text;
  final bool showSaved;

  @override
  Widget build(BuildContext context) {
    final s = SentimentStyle.of(result.sentiment);
    final level = result.lowConfidence
        ? 'Confiance faible'
        : result.confidence >= 0.8
            ? 'Confiance élevée'
            : 'Confiance moyenne';
    final shown = text ?? result.text ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AppCard(
        child: Column(children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Sentiment dominant', style: TextStyle(color: AppColors.muted, fontSize: 15)),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(s.icon, color: s.color, size: 30),
                  const SizedBox(width: 8),
                  Text(s.label, style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: s.text)),
                ]),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: result.lowConfidence ? AppColors.amberBg : s.background,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(level,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: result.lowConfidence ? AppColors.amberText : s.text)),
                ),
              ]),
            ),
            ConfidenceRing(value: result.confidence, color: s.color),
          ]),
          const Divider(height: 28),
          for (final st in SentimentStyle.all)
            ProbabilityRow(sentiment: st.key, value: result.probabilities.of(st.key)),
        ]),
      ),
      if (shown.isNotEmpty) ...[
        const SizedBox(height: 14),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Texte analysé', style: TextStyle(color: AppColors.muted, fontSize: 15)),
            const SizedBox(height: 6),
            SelectableText('« $shown »', style: const TextStyle(fontSize: 18, height: 1.4)),
            const SizedBox(height: 10),
            Text('Modèle ${result.modelVersion}', style: const TextStyle(color: AppColors.muted, fontSize: 14)),
          ]),
        ),
      ],
      if (result.lowConfidence) ...[
        const SizedBox(height: 14),
        Banner2(
          result.warning ?? "Résultat incertain : le texte peut être ambigu ou hors du domaine d'apprentissage.",
          error: false,
          icon: Icons.warning_amber_rounded,
        ),
      ],
      if (showSaved) ...[
        const SizedBox(height: 14),
        Row(children: [
          Icon(result.saved ? Icons.check : Icons.info_outline, color: result.saved ? AppColors.green : AppColors.muted, size: 20),
          const SizedBox(width: 8),
          Text(result.saved ? 'Enregistré dans votre historique' : "Cette analyse n'a pas été enregistrée",
              style: const TextStyle(color: AppColors.muted, fontSize: 15)),
        ]),
      ],
      const SizedBox(height: 10),
      const Text(kDisclaimer, style: TextStyle(color: AppColors.muted, fontSize: 13)),
    ]);
  }
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String message, String confirm = 'Confirmer', bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(
          style: FilledButton.styleFrom(
              minimumSize: const Size(100, 44), backgroundColor: danger ? AppColors.red : AppColors.blue),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
}

/// Champ de recherche avec anti-rebond intégré (350 ms par défaut) et
/// longueur bornée sur celle du serveur. Utilisé par l'historique et l'admin.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.debounce = const Duration(milliseconds: 350),
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final Duration debounce;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        inputFormatters: [LengthLimitingTextInputFormatter(100)],
        decoration: InputDecoration(hintText: widget.hint, prefixIcon: const Icon(Icons.search)),
        onChanged: (value) {
          _timer?.cancel();
          _timer = Timer(widget.debounce, () => widget.onChanged(value));
        },
      );
}
