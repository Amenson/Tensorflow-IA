/// Textes réutilisés dans plusieurs écrans : une seule source de vérité.
library;

/// Avertissement obligatoire affiché sous chaque résultat.
const String kDisclaimer = 'Le résultat est une estimation du modèle, pas une certitude.';

/// Rappel des limites du mode visiteur.
const String kGuestNote = "Sans compte, l'analyse est limitée et rien n'est enregistré.";

/// Message renvoyé par le serveur quand la confiance est faible
/// (identique à `UNCERTAIN` dans `backend/app/routers/analyses.py`).
const String kUncertainWarning =
    "Résultat incertain : le texte peut être ambigu ou hors du domaine d'apprentissage.";
