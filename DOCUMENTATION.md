# Sentiment FR — Documentation complète

> Projet de licence : **analyse des sentiments de textes français**
> Python · TensorFlow/Keras · FastAPI · SQLAlchemy · PostgreSQL/SQLite · Flutter (web + Android)

Le programme classe un texte français en **positif**, **negatif** ou **neutre**.
Le résultat est une **estimation du modèle statistique, jamais une certitude** : c'est
pourquoi l'interface affiche systématiquement un niveau de confiance, un seuil
d'incertitude et un avertissement quand la confiance est faible.

---

## Sommaire

1. [Vue d'ensemble](#1-vue-densemble)
2. [Arborescence du projet](#2-arborescence-du-projet)
3. [Base de données](#3-base-de-données)
4. [Backend — l'API FastAPI](#4-backend--lapi-fastapi)
5. [Sécurité](#5-sécurité)
6. [Le modèle d'intelligence artificielle](#6-le-modèle-dintelligence-artificielle)
7. [Frontend — l'application Flutter](#7-frontendlapplication-flutter)
8. [Tests automatisés](#8-tests-automatisés)
9. [Démarrage rapide (cette machine)](#9-démarrage-rapide-cette-machine)
10. [Corrections et refactoring appliqués](#10-corrections-et-refactoring-appliqués)
11. [Limites connues et pistes d'amélioration](#11-limites-connues-et-pistes-damélioration)

---

## 1. Vue d'ensemble

```
┌──────────────────────────┐        HTTP + JSON (Bearer JWT)        ┌──────────────────────────┐
│  Application Flutter     │ ─────────────────────────────────────► │  API FastAPI             │
│  web (Chrome) / Android  │ ◄───────────────────────────────────── │  Python 3.14             │
│  lib/screens, services   │                                        │  app/routers, app/ml     │
└──────────────────────────┘                                        └────────────┬─────────────┘
                                                                                 │
                                                              ┌──────────────────┼──────────────────┐
                                                              ▼                  ▼                  ▼
                                                       ┌────────────┐   ┌─────────────────┐  ┌──────────────┐
                                                       │ SQLite /   │   │ Modèle Keras    │  │ Journal      │
                                                       │ PostgreSQL │   │ artifacts/      │  │ d'activité   │
                                                       │ (SQLAlchemy│   │ model.keras     │  │ (sans texte) │
                                                       └────────────┘   └─────────────────┘  └──────────────┘
```

**Principes directeurs**

| Principe | Mise en œuvre |
|---|---|
| Rôles vérifiés côté serveur | `deps.py` : `get_current_user`, `require_admin` (le rôle est relu en base à chaque requête) |
| Ne jamais faire confiance au client | Filtrage systématique par `utilisateur_id`, validation Pydantic de toutes les entrées |
| Prétraitement unique | `app/ml/text.py` partagé entre l'entraînement et l'inférence |
| Évaluation honnête | Seuil réglé sur la validation, test évalué une seule fois, baseline de comparaison |
| Traçabilité | Table `modeles` synchronisée avec les artefacts, journal sans donnée personnelle |
| Accessibilité | Icône **et** libellé pour chaque sentiment (jamais la couleur seule), `Semantics` |

---

## 2. Arborescence du projet

```
sentiment-fr/
├── docker-compose.yml          PostgreSQL 16 de développement (port 5432)
├── DOCUMENTATION.md            Ce document
├── README.md                   Notice d'installation
├── backend/
│   ├── .env                    Configuration secrète (jamais committée)
│   ├── .env.example            Modèle de configuration
│   ├── requirements.txt        Dépendances Python
│   ├── sentiment.db            Base SQLite de développement (générée)
│   ├── app/                    ── l'API ──
│   │   ├── main.py             Création de l'app, CORS, gestionnaires d'erreurs, lifespan
│   │   ├── config.py           `Settings` (pydantic-settings) + cache
│   │   ├── database.py         Moteur SQLAlchemy, session, `get_db`
│   │   ├── models.py           4 tables : Utilisateur, Modele, Analyse, JournalActivite
│   │   ├── schemas.py          Schémas Pydantic (validation + sérialisation)
│   │   ├── deps.py             Dépendances FastAPI (authentification, rôle admin)
│   │   ├── security.py         bcrypt, JWT, codes de réinitialisation
│   │   ├── rate_limit.py       Limitation des requêtes (fenêtre glissante en mémoire)
│   │   ├── search.py           Échappement des motifs LIKE (source unique)
│   │   ├── routers/
│   │   │   ├── auth.py         Inscription, connexion, profil, mot de passe oublié
│   │   │   ├── analyses.py     Analyse, historique, suppression
│   │   │   statistics.py       Statistiques personnelles
│   │   │   └── admin.py        Vue d'ensemble, comptes, modèle, journaux
│   │   ├── ml/
│   │   │   ├── text.py         Normalisation du texte (partagée)
│   │   │   └── predictor.py    Chargement du modèle + prédiction
│   │   └── services/
│   │       ├── audit.py        Journalisation limitée
│   │       ├── email.py        Envoi SMTP (ou simulation en console)
│   │       └── model_registry.py  Synchronisation de la table `modeles`
│   ├── training/
│   │   ├── train.py            Entraînement, évaluation, sauvegarde
│   │   └── data/sample_fr.csv  60 phrases de démonstration (aucune valeur scientifique)
│   ├── artifacts/<version>/    model.keras, metadata.json, metrics.json
│   └── tests/                  21 tests pytest (TF-01 → TF-08, auth, admin, stats)
├── frontend/                   ── code source Flutter (copié dans sentiment_fr/) ──
│   ├── pubspec.yaml
│   └── lib/
│       ├── main.dart           Point d'entrée, localisation fr_FR, AuthGate
│       ├── core/               config.dart, theme.dart, texts.dart, validators.dart
│       ├── models/models.dart  Modèles JSON immuables
│       ├── services/api_client.dart  Client REST unique
│       ├── state/auth_state.dart     Session, visiteur, configuration serveur
│       ├── screens/            welcome, auth, analyze, history, stats, profile, admin, home_shell
│       └── widgets/common.dart Composants partagés (AppCard, ResultView, SearchField…)
└── sentiment_fr/               Projet Flutter généré (plateformes android/ + web/) — ignoré par git
```

---

## 3. Base de données

Moteur : **PostgreSQL** en production (`docker-compose.yml`), **SQLite** en développement
sur cette machine (`DATABASE_URL=sqlite:///./sentiment.db`). Le schéma est créé au
démarrage par `Base.metadata.create_all` — en production, préférer **Alembic**.

### 3.1 `utilisateurs`

| Colonne | Type | Rôle |
|---|---|---|
| `id` | PK | |
| `nom` | varchar(100) | |
| `email` | varchar(255), unique, indexé | toujours en minuscules |
| `password_hash` | varchar(255) | bcrypt |
| `role` | varchar(20) | `user` \| `admin` (contrainte CHECK) |
| `is_active` | boolean | un compte désactivé perd l'accès immédiatement |
| `created_at` | timestamptz | |
| `reset_code_hash` | varchar(64) nullable | SHA-256 du code, jamais en clair |
| `reset_code_expires` | timestamptz nullable | expiration 15 min |
| `reset_attempts` | integer | plafond de 5 essais |

### 3.2 `modeles` (traçabilité)

`id`, `version` (unique), `chemin_artifact`, `date_entrainement`, `accuracy`,
`precision_macro`, `recall_macro`, `f1_macro`, `statut` (`actif` | `archive`).
Une seule version est `actif` : les autres sont archivées automatiquement
(`services/model_registry.py`).

### 3.3 `analyses`

`id`, `utilisateur_id` (FK, suppression en cascade), `texte`, `sentiment`,
`score_positif`, `score_negatif`, `score_neutre`, `modele_id` (FK), `created_at`.
Index composite `(utilisateur_id, created_at)` pour l'historique paginé.

### 3.4 `journaux_activite`

`id`, `utilisateur_id` (FK `ON DELETE SET NULL`), `action`, `details_limites` (255 car.),
`created_at`. **Jamais de texte analysé, de mot de passe ni de jeton** : la règle est
vérifiée par un test (`test_api.py`).

---

## 4. Backend — l'API FastAPI

### 4.1 Configuration (`app/config.py`)

Variable | Défaut | Rôle
---|---|---
`DATABASE_URL` | PostgreSQL local | Chaîne de connexion
`SECRET_KEY` | `change-me-in-.env` | Signature JWT + hachage des codes (refusée en production)
`ACCESS_TOKEN_MINUTES` | 1440 | Durée de vie du jeton (24 h)
`MAX_TEXT_LENGTH` | 1000 | Longueur maximale pour un compte connecté
`GUEST_MAX_TEXT_LENGTH` | 300 | Longueur maximale pour un visiteur
`LOW_CONFIDENCE_THRESHOLD` | 0.60 | Seuil de repli si `metadata.json` n'en contient pas
`CORS_ORIGINS` | `*` | Origines autorisées (séparées par des virgules)
`ADMIN_EMAIL` / `ADMIN_PASSWORD` | — | Compte admin créé au démarrage
`SMTP_*` | — | Si `SMTP_HOST` est vide, le code de reset s'affiche dans la console
Limites de débit | 10 logins/5 min, 10 analyses/min (visiteur), 60/min (compte) | 

### 4.2 Points d'accès

**Publics**

| Méthode | Chemin | Description |
|---|---|---|
| GET | `/api/health` | `{"status":"ok"}` |
| GET | `/api/config` | Limites de texte, disponibilité du service, version du modèle |
| GET | `/docs` | Documentation interactive OpenAPI |

**Authentification** (`/api/auth`)

| Méthode | Chemin | Accès | Description |
|---|---|---|---|
| POST | `/register` | public | Création de compte → `201` + jeton (409 si e-mail pris) |
| POST | `/login` | public | Connexion (401 identifiants invalides, 403 compte désactivé, 429 trop d'essais) |
| GET | `/me` | connecté | Profil courant |
| PATCH | `/me` | connecté | Modification du nom |
| POST | `/change-password` | connecté | Changement de mot de passe (vérifie l'ancien) |
| DELETE | `/me` | connecté | **Suppression du compte et de toutes ses analyses** (204) |
| POST | `/forgot-password` | public | Envoi d'un code à 6 chiffres (réponse identique que le compte existe ou non) |
| POST | `/reset-password` | public | Réinitialisation (code valable 15 min, 5 essais, usage unique) |

**Analyse** (`/api`)

| Méthode | Chemin | Accès | Description |
|---|---|---|---|
| POST | `/analyze` | visiteur ou connecté | Analyse ; `save: true` n'enregistre que pour un compte |
| GET | `/analyses` | connecté | Historique paginé, filtres `sentiment`, `q` (recherche), `page`, `page_size` |
| GET | `/analyses/{id}` | connecté | Détail d'une analyse (403 si elle appartient à un autre compte) |
| DELETE | `/analyses/{id}` | connecté | Suppression unitaire (204) |
| DELETE | `/analyses` | connecté | Suppression de tout l'historique (204) |

**Statistiques** (`/api/statistics?period=7d|30d|all`) — connecté :
compteurs, pourcentages et activité quotidienne sur 7 jours (jours UTC complets).

**Administration** (`/api/admin`, toutes protégées par `require_admin`)

| Méthode | Chemin | Description |
|---|---|---|
| GET | `/overview` | Utilisateurs, analyses par sentiment, modèle en service |
| GET | `/model` | Métriques de la version en service |
| GET | `/users` | Comptes paginés + nombre d'analyses, recherche par e-mail/nom |
| PATCH | `/users/{id}` | Activer/désactiver, changer de rôle (interdit sur son propre compte) |
| DELETE | `/users/{id}` | Suppression d'un compte (204, jamais le sien) |
| GET | `/logs` | Journaux d'activité paginés (aucun texte analysé) |

### 4.3 Gestion des erreurs

* Validation Pydantic → **400** avec message français lisible (`main.py`).
* Erreur non prévue → **500** avec message générique, détail journalisé côté serveur
  (jamais de pile d'appel dans la réponse).
* 429 → en-tête `Retry-After`.
* 503 si le modèle n'est pas chargé.

### 4.4 Limitation des requêtes (`rate_limit.py`)

Fenêtre glissante en mémoire, verrouillage par thread, **écouvignonage périodique des
clés expirées** (mémoire bornée). Clés : IP pour les visiteurs, `id` utilisateur pour
les comptes, e-mail pour les demandes de code (3 / 15 min). En multi-instances,
remplacer par Redis.

---

## 5. Sécurité

| Menace | Protection |
|---|---|
| Vol de mot de passe | bcrypt (`hashpw`/`checkpw`), 72 octets max validés, temps de réponse constant via un hachage factice quand l'e-mail n'existe pas |
| Usurpation de jeton | JWT **HS256** signé par `SECRET_KEY`, ne contient que `sub` + `iat` + `exp` ; le rôle n'est jamais dans le jeton |
| Énumération de comptes | Réponse identique sur `forgot-password` ; message unique « Adresse e-mail ou mot de passe incorrect » |
| Force brute | 10 tentatives / 5 min par IP sur connexion et inscription ; codes : 5 essais puis verrouillage |
| Fuite de code de reset | Code haché (SHA-256 `secret:email:code`), expiration 15 min, comparaison en temps constant (`hmac.compare_digest`) |
| Injection SQL | Requêtes SQLAlchemy paramétrées ; motifs `LIKE` échappés via `app/search.py` |
| Lecture d'autrui | Filtrage permanent par `utilisateur_id` + 403/404 |
| CSRF | Pas de cookie : jeton envoyé uniquement dans l'en-tête `Authorization` |
| Fuite de données dans les journaux | Journal technique sans texte ni secret (test automatisé) |
| CORS | Origines configurables, `allow_credentials=False` |
| Production | Refus de démarrer si `SECRET_KEY` par défaut et `ENVIRONMENT=production` |

**Reste à faire en production** : HTTPS obligatoire, `CORS_ORIGINS` restreint,
rotation des identifiants par défaut, Redis pour la limitation, Alembic pour les
migrations, revue des dépendances.

---

## 6. Le modèle d'intelligence artificielle

### 6.1 Prétraitement (`app/ml/text.py`) — identique à l'entraînement

```
NFKC → apostrophes typographiques → minuscules → URL remplacées par « url »
     → « l'analyse » devient « l' analyse » → ponctuation isolée en jetons → espaces normalisés
```
Ni les négations, ni la ponctuation expressive, ni les emojis ne sont supprimés :
ils sont seulement isolés en jetons séparés.

### 6.2 Entraînement (`training/train.py`)

```bash
python -m training.train --data training/data/sample_fr.csv --version sentiment-fr-v1
```

Étape | Détail
---|---
Chargement | Colonnes `text,label`, normalisation, retrait des vides, des **annotations contradictoires** et des doublons
Séparation | **70 / 15 / 15 stratifiée**, effectuée avant toute expérimentation (graine 42)
Baseline | TF-IDF (1-2 grams) + régression logistique équilibrée — référence de comparaison
Modèle | `TextVectorization` (20 000 jetons, séquence de 64, vocabulaire appris **sur l'entraînement seul**) → `Embedding` (64, `mask_zero`) → `Bidirectional(LSTM 64)` → Dropout 0.4 → Dense 64 ReLU → Dropout 0.3 → Dense 3 softmax
Optimisation | Adam 1e-3, entropie croisée catégorielle, **poids de classe équilibrés**, EarlyStopping (patience 4, restauration des meilleures poids)
Seuil d'incertitude | Choisi sur la **validation** : plus petit seuil dont les prédictions retenues atteignent 90 % de précision avec au moins 30 % des exemples ; repli 0.60
Évaluation | **Une seule fois sur le test** : accuracy, precision, recall, F1 macro, matrice de confusion, rapport détaillé
Sauvegarde | `artifacts/<version>/` : `model.keras`, `metadata.json` (version, seuil, métriques, SHA-256 du corpus, paramètres, versions TF/Python), `metrics.json`

### 6.3 Inférence dans l'API (`app/ml/predictor.py`)

* Chargement paresseux au démarrage ; **l'API démarre même sans TensorFlow ni modèle**
  (l'analyse renvoie alors 503).
* Verrouillage des prédictions (thread-safe), normalisation des probabilités,
  calcul de la confiance = probabilité maximale.
* `low_confidence = confiance < seuil` → le serveur ajoute un message d'avertissement.
* La vectorisation est **intégrée au modèle sauvegardé** : rien à recalculer côté API.

> ⚠️ `sample_fr.csv` ne contient que **60 phrases** : la chaîne fonctionne de bout en
> bout, mais les scores n'ont **aucune valeur scientifique**. Pour un mémoire, utiliser
> un vrai corpus (plusieurs milliers d'exemples par classe), vérifier sa licence et
> documenter sa provenance (avis Allociné, avis produits avec notes, etc.).

---

## 7. Frontend — l'application Flutter

### 7.1 Architecture

| Couche | Fichier | Rôle |
|---|---|---|
| Point d'entrée | `main.dart` | Localisation `fr_FR`, thème, `AuthGate` (chargement → accueil → coquille) |
| Configuration | `core/config.dart` | URL de l'API via `--dart-define=API_URL`, limites par défaut |
| Thème | `core/theme.dart` | Couleurs, `SentimentStyle` (icône + libellé + couleur par sentiment) |
| Textes | `core/texts.dart` | Phrases réutilisées (avertissement, mode visiteur) — source unique |
| Validations | `core/validators.dart` | E-mail, nom, mot de passe — alignés sur les schémas serveur |
| Modèles | `models/models.dart` | `User`, `AnalysisResult`, `Stats`, `AdminUser`… décodage JSON défensif |
| Service réseau | `services/api_client.dart` | **Unique** : GET/POST/PATCH/DELETE, timeout 20 s, UTF-8, messages d'erreur centralisés, détection 401 |
| État global | `state/auth_state.dart` | Session, mode visiteur, `ServerConfig`, stockage sécurisé du jeton |
| Écrans | `screens/*` | `welcome`, `auth`, `analyze`, `history`, `stats`, `profile`, `admin`, `home_shell` |
| Composants | `widgets/common.dart` | `AppCard`, `Banner2`, `ResultView`, `SearchField`, `confirmDialog` |

**Navigation** : `HomeShell` avec `IndexedStack` (les onglets conservent leur état) et
`NavigationBar` à 4 destinations : Analyser · Historique · Statistiques · Profil.
L'espace d'administration est accessible depuis le profil (et le serveur refuse tout
accès à un non-admin).

**Gestion d'état** : `provider` avec deux `ChangeNotifier` seulement
(`AuthState`, `ShellController`) — volontairement simple au vu de la taille de l'app.

### 7.2 Écrans

* **Welcome** — présentation, démo, avertissement, entrée en compte ou visiteur.
* **Auth** — connexion/inscription (segmenté), dialogue « mot de passe oublié » en 2 étapes.
* **Analyze** — zone de texte, compteur + barre de progression, exemples cliquables,
  case « Enregistrer dans mon historique », résultat (sentiment, anneau de confiance,
  trois barres de probabilités, texte analysé, version du modèle).
* **History** — recherche debouncée (350 ms), filtres par sentiment, regroupement par
  jour (aujourd'hui / hier / date), pagination infinie, feuille de détail + suppression.
* **Stats** — période 7 j / 30 j / tout, compteurs, pourcentages, anneau de répartition,
  histogramme d'activité sur 7 jours.
* **Profile** — profil, changement de nom, changement de mot de passe, suppression du
  compte (avec confirmation), lien administration.
* **Admin** — 4 onglets : vue d'ensemble, comptes (activation, suppression), modèle
  (métriques), journaux.

### 7.3 Accessibilité et robustesse

* Icône **et** libellé pour chaque sentiment ; `Semantics(liveRegion: true)` sur les
  bandeaux d'erreur ; libellé sémantique sur l'interrupteur d'activation de compte.
* `mounted` vérifié après chaque `await` ; jeton de séquence sur l'historique pour
  ignorer les réponses obsolètes.
* Confirmation systématique des actions destructrices.
* `utf8.decode(res.bodyBytes)` : les accents sont corrects quel que soit le code page.

---

## 8. Tests automatisés

```bash
cd backend
pytest -q          # 21 tests
```

Base SQLite jetable (`test_api.db`), **prédicteur factice injecté** (aucun TensorFlow
nécessaire pour les tests d'API), compte admin de test, limitation remise à zéro entre
les tests.

Couverture : analyse visiteur (TF-01), texte vide (TF-02), limites de longueur (TF-03),
accès sans connexion (TF-04), isolation entre comptes (TF-05), service indisponible
(TF-08), inscription/connexion, mots de passe faibles, jeton invalide, réinitialisation
du mot de passe (code à usage unique), non-divulgation de compte, limitation de
connexion, historique + filtres + échappement `%`, statistiques, résultat incertain,
droits admin (403 pour un utilisateur simple), gestion des comptes, journaux sans
texte, suppression de compte, configuration publique.

---

## 9. Démarrage rapide (cette machine)

```powershell
# 1. Base de données — Docker est indisponible ici : SQLite est déjà configuré dans .env
#    (pour PostgreSQL : docker compose up -d puis rétablir l'URL dans backend\.env)

# 2. Environnement Python (déjà créé)
cd C:\wamp64\www\sentiment-fr\backend
.\.venv\Scripts\python.exe -m pip install -r requirements.txt

# 3. Entraîner le modèle (obligatoire avant la première analyse)
.\.venv\Scripts\python.exe -m training.train --data training/data/sample_fr.csv --version sentiment-fr-v1

# 4. Lancer l'API (port 8000)
.\.venv\Scripts\python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
#    Documentation : http://localhost:8000/docs

# 5. Tests
.\.venv\Scripts\python.exe -m pytest -q

# 6. Application web (port 8080, déjà autorisé dans CORS_ORIGINS)
cd ..\sentiment_fr
C:\src\flutter\bin\flutter.bat run -d chrome --web-port=8080 --dart-define=API_URL=http://localhost:8000
```

**Compte administrateur** (dans `backend\.env`) :

```
ADMIN_EMAIL=amensontoulass@gmail.com
ADMIN_PASSWORD=amenson9381@
```

Autres commandes utiles :

```powershell
C:\src\flutter\bin\flutter.bat analyze      # analyse statique du code Dart
C:\src\flutter\bin\flutter.bat test         # tests Flutter (aucun pour l'instant)
```

---

## 10. Corrections et refactoring appliqués

### 10.1 Backend

Fichier | Correction
---|---
`app/routers/auth.py` | Capture d'`IntegrityError` à l'inscription → **409 au lieu de 500** en cas de double soumission simultanée ; nouveau limiteur **par adresse e-mail** sur `forgot-password` (3 / 15 min)
`app/rate_limit.py` | En-tête **`Retry-After`** sur les 429 ; **écouvignonage** des clés expirées (mémoire bornée)
`app/routers/analyses.py` | `joinedload(Analyse.modele)` : suppression du chargement **N+1** de l'historique
`app/routers/statistics.py` | Fenêtres `7d`/`30d` alignées sur les **jours calendaires UTC** (compteurs = graphique)
`app/search.py` (nouveau) | Échappement `LIKE` en **source unique** (était dupliqué dans `analyses.py` et `admin.py`)
`tests/conftest.py` | Remise à zéro du nouveau limiteur
`.env` | `SECRET_KEY` forte générée (était `change-me-in-.env`) ; `DATABASE_URL` en SQLite ; identifiants administrateur demandés

### 10.2 Frontend

Fichier | Correction
---|---
`core/validators.dart` (nouveau) | `validatePassword` / `validateEmail` / `validateNom` sortis de l'écran d'authentification (fin du couplage écran → écran)
`core/texts.dart` (nouveau) | Phrases réutilisées en source unique (avertissement, mode visiteur, avertissement d'incertitude)
`widgets/common.dart` | Nouveau composant **`SearchField`** (champ + anti-rebond + longueur bornée)
`state/auth_state.dart` | Le jeton n'est **plus effacé** sur une erreur réseau/serveur (seul un 401 le supprime) — le commentaire et le code contradictoires étaient un bug
`services/api_client.dart` | `jsonDecode` enveloppé → `ApiException('Réponse invalide du serveur')` au lieu d'une `FormatException` non interceptée ; contrôle des champs `access_token`/`user`/`message` ; `jsonEncode` et la validation de méthode sortis du `catch` générique (fin du message « Impossible de joindre le serveur » sur un bug local)
`screens/auth_screen.dart` | `mounted` avant chaque `setState` après `await` (dialogue mot de passe oublié) ; fermeture du dialogue via `_popWithMessage` (pas de `BuildContext` après un `await`)
`screens/history_screen.dart` | **Jeton de séquence** : une réponse de pagination obsolète ne peut plus se mêler à un rechargement (fin des doublons) ; erreurs de chargement affichées au lieu d'être avalées ; `mounted` après la feuille de détail
`screens/admin_screen.dart` | Garde `mounted` dans `_load` ; verrou anti double-clic sur l'interrupteur ; `Semantics` sur l'interrupteur
`tous` | `flutter analyze` : **0 anomalie** (était 3)

### 10.3 État vérifié

* `pytest -q` → **21 tests passés**
* `flutter analyze` → **No issues found**
* API : `/api/health` ok, modèle `sentiment-fr-v1` chargé, analyse de bout en bout,
  isolation 403 entre comptes, 403 admin pour un utilisateur simple,
  connexion admin avec les identifiants demandés → `role=admin`
* Application Flutter lancée sur `http://localhost:8080` (Chrome)

---

## 11. Limites connues et pistes d'amélioration

**Limites assumées (documentées dans le README)**

* Limiteur de requêtes **en mémoire** → Redis en déploiement multi-instances.
* JWT sans liste de révocation : la déconnexion est côté client ; un compte désactivé
  perd l'accès immédiatement car le serveur relit la base.
* Sarcasme, ironie, argot et textes très courts restent difficiles pour le modèle.
* Corpus de démonstration de 60 phrases : aucune valeur scientifique.

**Pistes**

1. Alembic pour les migrations de schéma.
2. Tests Flutter (`flutter_test`) : le dossier `test/` n'existe pas encore.
3. Gestion des rôles dans l'interface d'administration (l'API le supporte déjà).
4. Thème sombre, gestion du `textScaler` (tailles de police fixes actuelles).
5. Jour UTC vs jour local dans le graphique d'activité (décalage d'une heure la nuit).
6. Pourcentages arrondis indépendamment : la somme peut afficher 101 %.
7. `/logout` côté serveur (liste noire de jetons) si la sécurité doit être renforcée.
8. Remplacer la recherche `ILIKE` par un index de recherche plein texte (PostgreSQL FTS).
