"""Entraînement, évaluation et sauvegarde du modèle (cahier des charges, section 8).

Usage (depuis le dossier backend/) :
    python -m training.train --data training/data/sample_fr.csv --version sentiment-fr-v1

Le CSV doit contenir deux colonnes : `text` et `label` (positif | negatif | neutre).
Les métriques de TEST ne servent qu'à rapporter les résultats : le réglage des
paramètres et du seuil d'incertitude se fait uniquement sur la VALIDATION.
"""
import argparse
import hashlib
import json
import platform
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
import pandas as pd
import tensorflow as tf
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score, classification_report, confusion_matrix, precision_recall_fscore_support,
)
from sklearn.model_selection import train_test_split
from sklearn.utils.class_weight import compute_class_weight

from app.ml.text import LABEL_TO_ID, LABELS, normalize_text

SEED = 42


def load_dataset(path: str) -> pd.DataFrame:
    df = pd.read_csv(path)
    if not {"text", "label"} <= set(df.columns):
        raise SystemExit("Le CSV doit contenir les colonnes 'text' et 'label'.")
    n0 = len(df)
    df = df.dropna(subset=["text", "label"]).copy()
    df["label"] = df["label"].astype(str).str.strip().str.lower()
    df["label"] = df["label"].replace({"négatif": "negatif", "positive": "positif", "negative": "negatif", "neutral": "neutre"})
    df = df[df["label"].isin(LABELS)]
    df["norm"] = df["text"].astype(str).map(normalize_text)
    df = df[df["norm"].str.len() > 0]
    # Annotations contradictoires : on retire tous les exemples concernés ; doublons : on garde un seul.
    nb_labels = df.groupby("norm")["label"].nunique()
    df = df[~df["norm"].isin(nb_labels[nb_labels > 1].index)].drop_duplicates("norm")
    print(f"Jeu de données : {n0} lignes lues -> {len(df)} exemples retenus")
    print(df["label"].value_counts().to_string(), "\n")
    return df.reset_index(drop=True)


def split(df: pd.DataFrame):
    """70 % / 15 % / 15 %, stratifié, effectué AVANT toute expérimentation."""
    train, tmp = train_test_split(df, test_size=0.30, stratify=df["label"], random_state=SEED)
    val, test = train_test_split(tmp, test_size=0.50, stratify=tmp["label"], random_state=SEED)
    return train, val, test


def to_dataset(frame: pd.DataFrame, batch: int, shuffle: bool = False) -> tf.data.Dataset:
    ds = tf.data.Dataset.from_tensor_slices(
        (frame["norm"].tolist(), frame["label"].map(LABEL_TO_ID).to_numpy().astype("int32"))
    )
    if shuffle:
        ds = ds.shuffle(len(frame), seed=SEED)
    return ds.batch(batch).prefetch(tf.data.AUTOTUNE)


def build_model(train_texts, vocab_size, seq_len, embed_dim, lstm_units) -> tf.keras.Model:
    # Le vocabulaire est appris UNIQUEMENT sur l'entraînement, puis figé dans le modèle.
    vectorizer = tf.keras.layers.TextVectorization(
        max_tokens=vocab_size, output_mode="int", output_sequence_length=seq_len,
        standardize=None, split="whitespace",  # texte déjà normalisé par normalize_text
    )
    vectorizer.adapt(tf.constant(train_texts))
    inputs = tf.keras.Input(shape=(), dtype=tf.string, name="text")
    x = vectorizer(inputs)
    x = tf.keras.layers.Embedding(vectorizer.vocabulary_size(), embed_dim, mask_zero=True)(x)
    x = tf.keras.layers.Bidirectional(tf.keras.layers.LSTM(lstm_units))(x)
    x = tf.keras.layers.Dropout(0.4)(x)
    x = tf.keras.layers.Dense(64, activation="relu")(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    outputs = tf.keras.layers.Dense(len(LABELS), activation="softmax", name="probabilities")(x)
    model = tf.keras.Model(inputs, outputs, name="sentiment_fr")
    model.compile(optimizer=tf.keras.optimizers.Adam(1e-3), loss="sparse_categorical_crossentropy", metrics=["accuracy"])
    return model


def predict_probs(model, frame) -> np.ndarray:
    return model.predict(tf.constant(frame["norm"].tolist()), verbose=0)


def choose_threshold(probs: np.ndarray, y: np.ndarray, target: float = 0.90) -> float:
    """Seuil d'incertitude choisi sur la VALIDATION : plus petit seuil dont les prédictions
    retenues atteignent `target` de précision (avec assez d'exemples). Repli : 0.60."""
    conf, pred = probs.max(axis=1), probs.argmax(axis=1)
    for t in np.arange(0.50, 0.96, 0.05):
        mask = conf >= t
        if mask.sum() >= max(5, int(0.3 * len(y))) and (pred[mask] == y[mask]).mean() >= target:
            return round(float(t), 2)
    return 0.60


def macro_scores(y_true, y_pred) -> dict:
    p, r, f1, _ = precision_recall_fscore_support(y_true, y_pred, average="macro", zero_division=0)
    return {"accuracy": float(accuracy_score(y_true, y_pred)), "precision_macro": float(p),
            "recall_macro": float(r), "f1_macro": float(f1)}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--version", default="sentiment-fr-v1")
    ap.add_argument("--out", default="artifacts")
    ap.add_argument("--epochs", type=int, default=30)
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--vocab", type=int, default=20000)
    ap.add_argument("--seq-len", type=int, default=64)
    ap.add_argument("--embed-dim", type=int, default=64)
    ap.add_argument("--lstm-units", type=int, default=64)
    args = ap.parse_args()

    tf.keras.utils.set_random_seed(SEED)
    df = load_dataset(args.data)
    train, val, test = split(df)
    print(f"Séparation : train={len(train)}  validation={len(val)}  test={len(test)}\n")

    # --- Baseline TF-IDF + régression logistique (référence de comparaison, 8.4) ---
    tfidf = TfidfVectorizer(ngram_range=(1, 2), min_df=1)
    base = LogisticRegression(max_iter=1000, class_weight="balanced")
    base.fit(tfidf.fit_transform(train["norm"]), train["label"].map(LABEL_TO_ID))
    base_pred = base.predict(tfidf.transform(test["norm"]))
    y_test = test["label"].map(LABEL_TO_ID).to_numpy()
    baseline = macro_scores(y_test, base_pred)
    print(f"Baseline TF-IDF + LR (test) : {baseline}\n")

    # --- Modèle TensorFlow ---
    model = build_model(train["norm"].tolist(), args.vocab, args.seq_len, args.embed_dim, args.lstm_units)
    model.summary()
    y_train = train["label"].map(LABEL_TO_ID).to_numpy()
    cw = compute_class_weight("balanced", classes=np.arange(len(LABELS)), y=y_train)
    callbacks = [tf.keras.callbacks.EarlyStopping(monitor="val_loss", patience=4, restore_best_weights=True)]
    history = model.fit(
        to_dataset(train, args.batch, shuffle=True), validation_data=to_dataset(val, args.batch),
        epochs=args.epochs, class_weight={i: float(w) for i, w in enumerate(cw)}, callbacks=callbacks, verbose=2,
    )

    # Seuil réglé sur la validation ; évaluation finale UNE fois sur le test.
    y_val = val["label"].map(LABEL_TO_ID).to_numpy()
    threshold = choose_threshold(predict_probs(model, val), y_val)
    probs_test = predict_probs(model, test)
    y_pred = probs_test.argmax(axis=1)
    scores = macro_scores(y_test, y_pred)
    print("\n=== Évaluation sur le jeu de TEST ===")
    print(classification_report(y_test, y_pred, target_names=LABELS, zero_division=0))
    cm = confusion_matrix(y_test, y_pred, labels=range(len(LABELS)))
    print("Matrice de confusion (lignes = réel, colonnes = prédit) :\n", cm, "\n")

    # --- Sauvegarde versionnée (8.8) ---
    out = Path(args.out) / args.version
    out.mkdir(parents=True, exist_ok=True)
    model.save(out / "model.keras")
    data_sha = hashlib.sha256(Path(args.data).read_bytes()).hexdigest()
    meta = {
        "version": args.version, "labels": LABELS, "threshold": threshold,
        "trained_at": datetime.now(timezone.utc).isoformat(), **scores,
        "dataset": {"path": args.data, "sha256": data_sha, "n_train": len(train), "n_val": len(val),
                    "n_test": len(test), "class_counts": df["label"].value_counts().to_dict()},
        "params": {k: v for k, v in vars(args).items() if k not in ("data", "out")},
        "epochs_run": len(history.history["loss"]),
        "tensorflow": tf.__version__, "python": platform.python_version(),
    }
    (out / "metadata.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False), encoding="utf-8")
    metrics = {
        "test": scores, "baseline_tfidf_lr_test": baseline, "confusion_matrix": cm.tolist(),
        "report": classification_report(y_test, y_pred, target_names=LABELS, output_dict=True, zero_division=0),
        "history": {k: [float(x) for x in v] for k, v in history.history.items()},
    }
    (out / "metrics.json").write_text(json.dumps(metrics, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Modèle sauvegardé dans {out}  (seuil d'incertitude = {threshold})")
    print("Ces métriques sont celles de VOTRE jeu de données : ne les remplacez jamais par des chiffres annoncés d'avance.")


if __name__ == "__main__":
    main()
