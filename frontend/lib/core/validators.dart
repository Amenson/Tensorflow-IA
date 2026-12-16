import 'dart:convert';

/// Validations d'entrée — source unique, alignées sur les schémas du serveur
/// (`backend/app/schemas.py`) pour éviter un rejet inattendu en 400.
final RegExp _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');

bool isValidEmail(String value) => _emailRe.hasMatch(value.trim());

String? validateEmail(String? value) =>
    (value == null || !isValidEmail(value)) ? 'Adresse e-mail invalide.' : null;

String? validateNom(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Le nom est obligatoire.';
  if (v.length > 100) return '100 caractères maximum.';
  return null;
}

String? validatePassword(String? v) {
  if (v == null || v.length < 8) return 'Au moins 8 caractères.';
  if (utf8.encode(v).length > 72) return 'Mot de passe trop long (72 octets maximum).';
  if (!v.contains(RegExp(r'[A-Za-zÀ-ÿ]')) || !v.contains(RegExp(r'[0-9]'))) {
    return 'Au moins une lettre et un chiffre.';
  }
  return null;
}
