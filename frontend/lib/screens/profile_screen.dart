import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/validators.dart';
import '../services/api_client.dart';
import '../state/auth_state.dart';
import '../widgets/common.dart';
import 'admin_screen.dart';
import 'auth_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final user = auth.user;

    if (user == null) {
      return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
        const PageTitle('Profil'),
        AppCard(
          child: Column(children: [
            const Icon(Icons.person_outline, size: 48, color: AppColors.muted),
            const SizedBox(height: 10),
            const Text('Mode visiteur', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text("Créez un compte pour enregistrer vos analyses, consulter votre historique et vos statistiques.",
                textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 16)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthScreen())),
              child: const Text('Se connecter ou créer un compte'),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: auth.logout, child: const Text("Retour à l'accueil")),
      ]);
    }

    final initials = user.nom.trim().isEmpty ? '?' : user.nom.trim().split(RegExp(r'\s+')).take(2).map((p) => p[0].toUpperCase()).join();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
      const PageTitle('Profil'),
      AppCard(
        child: Row(children: [
          CircleAvatar(radius: 30, backgroundColor: AppColors.track, child: Text(initials, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.blue))),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(user.nom, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text(user.email, style: const TextStyle(color: AppColors.muted, fontSize: 15)),
              if (user.isAdmin)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Administrateur', style: TextStyle(color: AppColors.blue, fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      AppCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          if (user.isAdmin) ...[
            _Tile(Icons.admin_panel_settings_outlined, 'Administration', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen()))),
            const Divider(height: 1),
          ],
          _Tile(Icons.edit_outlined, 'Modifier mon nom', () => showDialog(context: context, builder: (_) => const _NameDialog())),
          const Divider(height: 1),
          _Tile(Icons.lock_outline, 'Changer mon mot de passe', () => showDialog(context: context, builder: (_) => const _PasswordDialog())),
          const Divider(height: 1),
          _Tile(Icons.delete_sweep_outlined, 'Supprimer tout mon historique', () async {
            final api = auth.api;
            final ok = await confirmDialog(context,
                title: "Supprimer l'historique ?", message: 'Toutes vos analyses enregistrées seront supprimées définitivement.', confirm: 'Tout supprimer', danger: true);
            if (!ok || !context.mounted) return;
            try {
              await api.deleteAllAnalyses();
              if (context.mounted) showSnack(context, 'Historique supprimé.');
            } on ApiException catch (e) {
              if (context.mounted) showSnack(context, e.message);
            }
          }),
        ]),
      ),
      const SizedBox(height: 14),
      const AppCard(
        child: Text(
          "Vos textes ne sont enregistrés que si la case « Enregistrer dans mon historique » est cochée. Vous pouvez les supprimer à tout moment, ainsi que votre compte.",
          style: TextStyle(color: AppColors.muted, height: 1.4),
        ),
      ),
      const SizedBox(height: 14),
      OutlinedButton.icon(onPressed: auth.logout, icon: const Icon(Icons.logout), label: const Text('Se déconnecter')),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
        onPressed: () async {
          final ok = await confirmDialog(context,
              title: 'Supprimer mon compte ?', message: 'Votre compte et toutes vos analyses seront supprimés définitivement.', confirm: 'Supprimer mon compte', danger: true);
          if (!ok || !context.mounted) return;
          try {
            await auth.deleteAccount();
          } on ApiException catch (e) {
            if (context.mounted) showSnack(context, e.message);
          }
        },
        icon: const Icon(Icons.person_remove_outlined),
        label: const Text('Supprimer mon compte'),
      ),
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent, // l'encre doit peindre au-dessus du fond de la carte
        child: ListTile(
          leading: Icon(icon, color: AppColors.blue),
          title: Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: onTap,
        ),
      );
}

class _NameDialog extends StatefulWidget {
  const _NameDialog();
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _c = TextEditingController(text: context.read<AuthState>().user?.nom ?? '');
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_c.text.trim().isEmpty) {
      setState(() => _error = 'Le nom est obligatoire.');
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthState>().updateName(_c.text);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Modifier mon nom'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_error != null) ...[Banner2(_error!), const SizedBox(height: 12)],
          TextField(controller: _c, textCapitalization: TextCapitalization.words, inputFormatters: [LengthLimitingTextInputFormatter(100)], decoration: const InputDecoration(labelText: 'Nom')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(120, 44)), onPressed: _busy ? null : _save, child: const Text('Enregistrer')),
        ],
      );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();
  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final err = validatePassword(_next.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<AuthState>().api.changePassword(_current.text, _next.text);
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Mot de passe modifié.'), behavior: SnackBarBehavior.floating));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Changer mon mot de passe'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_error != null) ...[Banner2(_error!), const SizedBox(height: 12)],
            TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'Mot de passe actuel')),
            const SizedBox(height: 12),
            TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'Nouveau mot de passe')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(120, 44)), onPressed: _busy ? null : _save, child: const Text('Modifier')),
        ],
      );
}
