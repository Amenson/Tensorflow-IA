"""Chargement du modèle Keras sauvegardé et prédiction."""
import json
import logging
import threading
from dataclasses import dataclass
from pathlib import Path

from ..config import get_settings
from .text import LABELS, normalize_text

logger = logging.getLogger("sentiment.predictor")


@dataclass
class Prediction:
    sentiment: str
    confidence: float
    probabilities: dict
    low_confidence: bool


class Predictor:
    def __init__(self, artifacts_dir: str, version: str):
        self.version = version
        self.path = Path(artifacts_dir) / version
        self.model = None
        self.meta: dict = {}
        self.labels = list(LABELS)
        self.threshold = get_settings().low_confidence_threshold
        self._lock = threading.Lock()

    @property
    def available(self) -> bool:
        return self.model is not None

    def load(self) -> bool:
        model_file = self.path / "model.keras"
        if not model_file.exists():
            logger.warning("Modèle introuvable : %s (lancez l'entraînement)", model_file)
            return False
        try:
            import tensorflow as tf  # import tardif : l'API démarre même sans TF

            self.model = tf.keras.models.load_model(model_file)
            meta_file = self.path / "metadata.json"
            if meta_file.exists():
                self.meta = json.loads(meta_file.read_text(encoding="utf-8"))
                self.labels = self.meta.get("labels", self.labels)
                self.threshold = float(self.meta.get("threshold", self.threshold))
            logger.info("Modèle %s chargé (seuil d'incertitude %.2f)", self.version, self.threshold)
            return True
        except Exception:  # ne jamais exposer le détail à l'utilisateur
            logger.exception("Échec du chargement du modèle")
            self.model = None
            return False

    def predict(self, text: str) -> Prediction:
        import tensorflow as tf

        x = tf.constant([normalize_text(text)])
        with self._lock:
            probs = self.model(x, training=False).numpy()[0]
        total = float(probs.sum()) or 1.0
        values = [float(p) / total for p in probs]  # somme exactement proche de 1
        best = max(range(len(values)), key=values.__getitem__)
        return Prediction(
            sentiment=self.labels[best],
            confidence=round(values[best], 4),
            probabilities={l: round(v, 4) for l, v in zip(self.labels, values)},
            low_confidence=values[best] < self.threshold,
        )


_settings = get_settings()
predictor = Predictor(_settings.artifacts_dir, _settings.model_version)


def get_predictor() -> Predictor:
    return predictor
