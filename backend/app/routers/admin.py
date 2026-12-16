from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from sqlalchemy import func
from sqlalchemy.orm import Session

from ..database import get_db
from ..deps import require_admin
from ..ml.predictor import Predictor, get_predictor
from ..models import Analyse, JournalActivite, Modele, Utilisateur
from ..schemas import (
    AdminUserOut, AdminUserPage, AdminUserUpdate, LogOut, LogPage, ModelOut, OverviewOut, Probabilities,
)
from ..search import ilike_pattern
from ..services.audit import log_action
from .statistics import counts_by_sentiment

# Le rôle est vérifié CÔTÉ SERVEUR pour chaque route de ce routeur.
router = APIRouter(prefix="/api/admin", tags=["administration"], dependencies=[Depends(require_admin)])


def _model_out(db: Session, predictor: Predictor) -> Optional[ModelOut]:
    row = db.query(Modele).filter(Modele.version == predictor.version).first()
    if row is None:
        return ModelOut(version=predictor.version, statut="non enregistré", service_available=predictor.available)
    return ModelOut(
        version=row.version, statut=row.statut, date_entrainement=row.date_entrainement,
        accuracy=row.accuracy, precision_macro=row.precision_macro, recall_macro=row.recall_macro,
        f1_macro=row.f1_macro, service_available=predictor.available,
    )


@router.get("/overview", response_model=OverviewOut)
def overview(db: Session = Depends(get_db), predictor: Predictor = Depends(get_predictor)):
    counts = counts_by_sentiment(db)  # agrégats globaux uniquement, aucun texte
    return OverviewOut(
        users_total=db.query(func.count(Utilisateur.id)).scalar() or 0,
        users_active=db.query(func.count(Utilisateur.id)).filter(Utilisateur.is_active.is_(True)).scalar() or 0,
        analyses_total=sum(counts.values()), counts=Probabilities(**counts),
        model=_model_out(db, predictor), service_available=predictor.available,
    )


@router.get("/model", response_model=ModelOut)
def model_info(db: Session = Depends(get_db), predictor: Predictor = Depends(get_predictor)):
    return _model_out(db, predictor)


@router.get("/users", response_model=AdminUserPage)
def list_users(
    q: Optional[str] = Query(None, max_length=100),
    page: int = Query(1, ge=1), page_size: int = Query(20, ge=1, le=100),
    db: Session = Depends(get_db),
):
    base = db.query(Utilisateur)
    if q and q.strip():
        pattern = ilike_pattern(q.strip())
        base = base.filter(Utilisateur.email.ilike(pattern, escape="\\") | Utilisateur.nom.ilike(pattern, escape="\\"))
    total = base.count()
    users = base.order_by(Utilisateur.created_at.desc(), Utilisateur.id.desc()).offset((page - 1) * page_size).limit(page_size).all()
    counts = dict(
        db.query(Analyse.utilisateur_id, func.count(Analyse.id))
        .filter(Analyse.utilisateur_id.in_([u.id for u in users] or [0]))
        .group_by(Analyse.utilisateur_id).all()
    )
    items = [
        AdminUserOut(**{**AdminUserOut.model_validate(u).model_dump(), "analyses_count": int(counts.get(u.id, 0))})
        for u in users
    ]
    return AdminUserPage(items=items, total=total, page=page, page_size=page_size)


@router.patch("/users/{user_id}", response_model=AdminUserOut)
def update_user(
    user_id: int, data: AdminUserUpdate, admin: Utilisateur = Depends(require_admin), db: Session = Depends(get_db)
):
    target = db.get(Utilisateur, user_id)
    if target is None:
        raise HTTPException(404, "Utilisateur introuvable.")
    if target.id == admin.id and (data.is_active is False or data.role == "user"):
        raise HTTPException(400, "Vous ne pouvez pas retirer vos propres droits ni désactiver votre compte.")
    changes = []
    if data.is_active is not None:
        target.is_active = data.is_active
        changes.append(f"is_active={data.is_active}")
    if data.role is not None:
        target.role = data.role
        changes.append(f"role={data.role}")
    db.commit()
    log_action(db, admin.id, "admin_update_user", f"cible={target.id} " + " ".join(changes))
    return AdminUserOut(**{**AdminUserOut.model_validate(target).model_dump(),
                           "analyses_count": db.query(func.count(Analyse.id)).filter(Analyse.utilisateur_id == target.id).scalar() or 0})


@router.delete("/users/{user_id}", status_code=204)
def delete_user(user_id: int, admin: Utilisateur = Depends(require_admin), db: Session = Depends(get_db)):
    target = db.get(Utilisateur, user_id)
    if target is None:
        raise HTTPException(404, "Utilisateur introuvable.")
    if target.id == admin.id:
        raise HTTPException(400, "Vous ne pouvez pas supprimer votre propre compte ici.")
    db.query(JournalActivite).filter(JournalActivite.utilisateur_id == target.id).update({"utilisateur_id": None})
    db.delete(target)
    db.commit()
    log_action(db, admin.id, "admin_delete_user", f"cible={user_id}")
    return Response(status_code=204)


@router.get("/logs", response_model=LogPage)
def logs(page: int = Query(1, ge=1), page_size: int = Query(30, ge=1, le=100), db: Session = Depends(get_db)):
    total = db.query(func.count(JournalActivite.id)).scalar() or 0
    rows = (
        db.query(JournalActivite, Utilisateur.email)
        .outerjoin(Utilisateur, Utilisateur.id == JournalActivite.utilisateur_id)
        .order_by(JournalActivite.created_at.desc(), JournalActivite.id.desc())
        .offset((page - 1) * page_size).limit(page_size).all()
    )
    items = [
        LogOut(id=j.id, utilisateur_email=email, action=j.action, details_limites=j.details_limites, created_at=j.created_at)
        for j, email in rows
    ]
    return LogPage(items=items, total=total, page=page, page_size=page_size)
