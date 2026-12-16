import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/texts.dart';
import '../core/theme.dart';
import '../core/validators.dart';
import '../services/api_client.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false, _busy = false, _obscure = true;
  String? _error;

  @override
  void dispose() {
    _nom.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = context.read<AuthState>();
    final nav = Navigator.of(context);
    try {
      if (_register) {
        await auth.register(_nom.text, _email.text, _password.text);
      } else {
        await auth.login(_email.text, _password.text);
      }
      nav.popUntil((r) => r.isFirst);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: AppColors.bg, surfaceTintColor: Colors.transparent, title: const Row(children: [AppLogo(size: 34), SizedBox(width: 10), Text('Sentiment FR', style: TextStyle(fontWeight: FontWeight.w800))])),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.all(20), children: [
              PageTitle(_register ? 'Créer un compte' : 'Content de vous revoir',
                  subtitle: _register ? 'Gardez votre historique et vos statistiques.' : 'Connectez-vous pour retrouver votre historique.'),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: AppColors.track, borderRadius: BorderRadius.circular(16)),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: SegmentedButton.styleFrom(side: BorderSide.none, minimumSize: const Size.fromHeight(46)),
                  segments: const [ButtonSegment(value: false, label: Text('Connexion')), ButtonSegment(value: true, label: Text('Inscription'))],
                  selected: {_register},
                  onSelectionChanged: (s) => setState(() {
                    _register = s.first;
                    _error = null;
                  }),
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null) ...[Banner2(_error!), const SizedBox(height: 16)],
              Form(
                key: _formKey,
                child: AppCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (_register) ...[
                      const _Label('Nom'),
                      TextFormField(
                        controller: _nom,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        inputFormatters: [LengthLimitingTextInputFormatter(100)], // champ `nom` du serveur
                        decoration: const InputDecoration(hintText: 'Votre nom'),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Le nom est obligatoire.'
                            : (v.trim().length > 100 ? '100 caractères maximum.' : null),
                      ),
                      const SizedBox(height: 16),
                    ],
                    const _Label('Adresse e-mail'),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(hintText: 'nom@exemple.com'),
                      validator: validateEmail,
                    ),
                    const SizedBox(height: 16),
                    Row(children: [
                      const _Label('Mot de passe'),
                      const Spacer(),
                      if (!_register)
                        TextButton(
                          onPressed: () => showDialog(context: context, builder: (_) => const _ResetDialog()),
                          child: const Text('Mot de passe oublié ?', style: TextStyle(decoration: TextDecoration.underline)),
                        ),
                    ]),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                      onFieldSubmitted: (_) => _busy ? null : _submit(),
                      decoration: InputDecoration(
                        suffixIcon: IconButton(
                          tooltip: _obscure ? 'Afficher le mot de passe' : 'Masquer le mot de passe',
                          icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: _register ? validatePassword : (v) => (v == null || v.isEmpty) ? 'Saisissez votre mot de passe.' : null,
                    ),
                    if (_register)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('8 caractères minimum, avec au moins une lettre et un chiffre.', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                      ),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : Text(_register ? 'Créer mon compte' : 'Se connecter'),
              ),
              const SizedBox(height: 14),
              const Row(children: [
                Expanded(child: Divider()),
                Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('ou', style: TextStyle(color: AppColors.muted))),
                Expanded(child: Divider()),
              ]),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () {
                  context.read<AuthState>().continueAsGuest();
                  Navigator.of(context).popUntil((r) => r.isFirst);
                },
                child: const Text('Continuer sans compte'),
              ),
              const SizedBox(height: 12),
              const Center(
                child: Text(kGuestNote, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      );
}

/// Réinitialisation en deux étapes : demande du code par e-mail, puis nouveau mot de passe.
class _ResetDialog extends StatefulWidget {
  const _ResetDialog();
  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _pwd = TextEditingController();
  bool _codeSent = false, _busy = false;
  String? _info, _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Referme le dialogue et confirme par un message.
  /// À appeler uniquement après une vérification de `mounted` (pas d'`await` ici).
  void _popWithMessage(String msg) {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthState>().api;
    return AlertDialog(
      title: const Text('Mot de passe oublié'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (_error != null) ...[Banner2(_error!), const SizedBox(height: 12)],
          if (_info != null) ...[Text(_info!, style: const TextStyle(color: AppColors.green)), const SizedBox(height: 12)],
          TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              enabled: !_codeSent,
              decoration: const InputDecoration(labelText: 'Adresse e-mail')),
          if (_codeSent) ...[
            const SizedBox(height: 12),
            TextField(controller: _code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Code à 6 chiffres', counterText: '')),
            const SizedBox(height: 12),
            TextField(controller: _pwd, obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau mot de passe')),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(140, 44)),
          onPressed: _busy
              ? null
              : () => _run(() async {
                    if (!_codeSent) {
                      final msg = await api.forgotPassword(_email.text.trim());
                      if (!mounted) return; // le dialogue peut avoir été fermé pendant l'appel
                      setState(() {
                        _codeSent = true;
                        _info = msg;
                      });
                    } else {
                      final pwdError = validatePassword(_pwd.text);
                      if (pwdError != null) throw ApiException(pwdError);
                      final msg = await api.resetPassword(_email.text.trim(), _code.text.trim(), _pwd.text);
                      if (mounted) _popWithMessage(msg);
                    }
                  }),
          child: Text(_codeSent ? 'Réinitialiser' : 'Envoyer le code'),
        ),
      ],
    );
  }
}
