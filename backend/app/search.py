"""Échappement des motifs de recherche (LIKE / ILIKE).

Source unique pour tous les routeurs : un motif non échappé laisserait
`%` et `_` agir comme des jokers (et casserait le test de non-divulgation).
"""


def escape_like(term: str) -> str:
    """Échappe antislash, `%` et `_` pour un LIKE avec ``escape='\\'``."""
    return term.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


def ilike_pattern(term: str) -> str:
    """Motif contenant pour une recherche partielle insensible à la casse."""
    return f"%{escape_like(term)}%"
