from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from .database import get_db
from .models import Utilisateur
from .security import decode_access_token

bearer = HTTPBearer(auto_error=False)


def _unauthorized(msg: str) -> HTTPException:
    return HTTPException(status_code=401, detail=msg, headers={"WWW-Authenticate": "Bearer"})


def get_current_user_optional(
    creds: HTTPAuthorizationCredentials | None = Depends(bearer),
    db: Session = Depends(get_db),
) -> Utilisateur | None:
    if creds is None:
        return None
    user_id = decode_access_token(creds.credentials)
    if user_id is None:
        raise _unauthorized("Session expirée ou invalide. Veuillez vous reconnecter.")
    user = db.get(Utilisateur, user_id)
    if user is None or not user.is_active:
        raise _unauthorized("Session expirée ou invalide. Veuillez vous reconnecter.")
    return user


def get_current_user(user: Utilisateur | None = Depends(get_current_user_optional)) -> Utilisateur:
    if user is None:
        raise _unauthorized("Authentification requise.")
    return user


def require_admin(user: Utilisateur = Depends(get_current_user)) -> Utilisateur:
    # Le rôle est relu en base à chaque requête : jamais fait confiance au client.
    if user.role != "admin":
        raise HTTPException(status_code=403, detail="Accès réservé aux administrateurs.")
    return user
