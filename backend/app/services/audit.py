from sqlalchemy.orm import Session

from ..models import JournalActivite


def log_action(db: Session, user_id: int | None, action: str, details: str = "") -> None:
    """Journalisation limitée : jamais de texte analysé, de mot de passe ou de jeton."""
    db.add(JournalActivite(utilisateur_id=user_id, action=action, details_limites=details[:255]))
    db.commit()
