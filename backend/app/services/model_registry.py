from datetime import datetime, timezone

from sqlalchemy.orm import Session

from ..ml.predictor import Predictor
from ..models import Modele


def sync_model_row(db: Session, predictor: Predictor) -> Modele:
    """Garantit une ligne `modeles` pour la version en service (traçabilité 8.8)."""
    row = db.query(Modele).filter(Modele.version == predictor.version).first()
    if row is None:
        row = Modele(version=predictor.version)
        db.add(row)
    meta = predictor.meta or {}
    row.chemin_artifact = str(predictor.path)
    if meta.get("trained_at"):
        try:
            dt = datetime.fromisoformat(meta["trained_at"])
            row.date_entrainement = dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
        except ValueError:
            pass
    for field in ("accuracy", "precision_macro", "recall_macro", "f1_macro"):
        if meta.get(field) is not None:
            setattr(row, field, float(meta[field]))
    db.query(Modele).filter(Modele.version != predictor.version).update({"statut": "archive"})
    row.statut = "actif"
    db.commit()
    return row
