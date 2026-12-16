"""Prétraitement UNIQUE, partagé par l'entraînement et l'inférence (cahier des charges 8.3).

On ne supprime ni les négations, ni la ponctuation expressive, ni les emojis :
on les isole simplement en jetons séparés.
"""
import re
import unicodedata

LABELS = ["positif", "negatif", "neutre"]
LABEL_TO_ID = {l: i for i, l in enumerate(LABELS)}

_URL = re.compile(r"https?://\S+|www\.\S+")
_PUNCT = re.compile(r"([^\w\s'])")
_APOS = re.compile(r"(\w)'(\w)")
_SPACES = re.compile(r"\s+")


def normalize_text(text: str) -> str:
    text = unicodedata.normalize("NFKC", text or "")
    text = text.replace("’", "'").replace("‘", "'")
    text = text.lower()
    text = _URL.sub(" url ", text)
    text = _APOS.sub(r"\1' \2", text)  # "l'analyse" -> "l' analyse"
    text = _PUNCT.sub(r" \1 ", text)  # "super!!" -> "super ! !"
    return _SPACES.sub(" ", text).strip()
