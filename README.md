# Sentiment FR — analyse des sentiments de textes français

Projet de licence : **Python · TensorFlow/Keras · FastAPI · PostgreSQL · Flutter (web + Android)**.
Classes : `positif`, `negatif`, `neutre`. Le résultat est une **estimation du modèle, pas une certitude**.

```
sentiment-fr/
├── docker-compose.yml        PostgreSQL de développement
├── backend/
│   ├── app/                  API FastAPI (auth, analyse, historique, statistiques, admin)
│   ├── training/             entraînement + évaluation du modèle TensorFlow
│   ├── tests/                tests automatisés de l'API (pytest)
│   └── artifacts/            modèles versionnés (créés par l'entraînement)
└── frontend/                 application Flutter (lib/ + pubspec.yaml)
```

## 1. Base de données
```bash
docker compose up -d          # PostgreSQL sur localhost:5432
```
Les tables (`utilisateurs`, `analyses`, `modeles`, `journaux_activite`) sont créées au démarrage de l'API.
En production, utilisez Alembic pour les migrations.

## 2. Backend
```bash
cd backend
python -m venv .venv && source .venv/bin/activate      # Windows : .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env                                   # puis éditez SECRET_KEY, ADMIN_*, etc.
```

### Entraîner le modèle (obligatoire avant la première analyse)
```bash
python -m training.train --data training/data/sample_fr.csv --version sentiment-fr-v1
```
> ⚠️ `sample_fr.csv` ne contient que **60 phrases** : il sert à vérifier que la chaîne fonctionne.
> Ses scores n'ont **aucune valeur scientifique**. Pour votre mémoire, utilisez un vrai corpus
> (plusieurs milliers d'exemples par classe), **vérifiez sa licence** et documentez sa provenance.
> Pistes à étudier : avis Allociné (positif/négatif), avis de produits en français avec notes
> (les avis à 3 étoiles peuvent alimenter « neutre »), ou un corpus annoté par vos soins.
> Format attendu : CSV avec les colonnes `text,label`.

Le script : nettoie et dédoublonne, sépare 70/15/15 de façon stratifiée, entraîne une baseline
TF-IDF + régression logistique **et** le réseau Embedding + BiLSTM, choisit le seuil d'incertitude
**sur la validation**, évalue **une seule fois sur le test** (accuracy, precision, recall, F1,
matrice de confusion) et écrit dans `artifacts/<version>/` : `model.keras`, `metadata.json`, `metrics.json`.
Le prétraitement (`app/ml/text.py`) est partagé entre l'entraînement et l'API ; la vectorisation
est intégrée au modèle sauvegardé.

### Lancer l'API
```bash
uvicorn app.main:app --reload --port 8000
```
Documentation interactive : http://localhost:8000/docs
Un compte administrateur est créé au démarrage si `ADMIN_EMAIL` / `ADMIN_PASSWORD` sont définis.
Sans `SMTP_HOST`, le code de réinitialisation du mot de passe s'affiche dans la console du serveur.

### Tests
```bash
pytest -q        # 21 tests : TF-01 à TF-08, authentification, droits, historique, statistiques, admin
```

## 3. Application Flutter
Les dossiers `android/` et `web/` ne sont pas fournis : générez-les puis copiez le code.
```bash
flutter create sentiment_fr --platforms=android,web --org com.exemple
cp -r frontend/lib frontend/pubspec.yaml frontend/analysis_options.yaml sentiment_fr/
cd sentiment_fr && flutter pub get
```
**Android** — dans `android/app/src/main/AndroidManifest.xml` :
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<application android:usesCleartextTraffic="true" ...>   <!-- HTTP en développement uniquement -->
```
Et dans `android/app/build.gradle` : `minSdkVersion 23` (requis par `flutter_secure_storage`).

**Lancer**
```bash
flutter run -d chrome --dart-define=API_URL=http://localhost:8000
flutter run -d <émulateur>                  # utilise http://10.0.2.2:8000 par défaut
flutter run --dart-define=API_URL=http://192.168.1.20:8000   # téléphone réel (IP de votre PC)
```
Ajoutez l'origine web (ex. `http://localhost:5000`) dans `CORS_ORIGINS` si vous fixez un port avec `--web-port`.
En production : HTTPS obligatoire, retirez `usesCleartextTraffic`, restreignez `CORS_ORIGINS`.

## Correspondance avec le cahier des charges
| Exigence | Où |
|---|---|
| Règles 38–45 (texte vide, longueur max, propriété, version du modèle, seuil d'incertitude) | `routers/analyses.py`, `schemas.py`, `models.py` |
| Rôles vérifiés côté serveur | `deps.py` (`require_admin`), `routers/admin.py` |
| Mots de passe hachés (bcrypt), jetons JWT à durée limitée, limitation des requêtes | `security.py`, `rate_limit.py` |
| Journalisation sans texte ni secret | `services/audit.py` |
| Droit à l'effacement (analyse, historique, compte) | `DELETE /api/analyses…`, `DELETE /api/auth/me` |
| Accessibilité : libellé + icône en plus de la couleur | `core/theme.dart`, `widgets/common.dart` |

## Limites connues
- Limiteur de requêtes **en mémoire** (un seul processus) : utilisez Redis en déploiement multi-instances.
- Jeton JWT sans liste de révocation : la déconnexion supprime le jeton côté client ; un compte désactivé perd l'accès immédiatement (le serveur relit la base).
- Sarcasme, ironie, argot et textes très courts restent difficiles pour le modèle.
