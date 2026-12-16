import logging
from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Request, Response
from sqlalchemy.orm import Session, joinedload

from ..config import get_settings
from ..database import get_db
from ..deps import get_current_user, get_current_user_optional
from ..ml.predictor import Predictor, get_predictor
from ..models import Analyse, Modele, Utilisateur
from ..rate_limit import RateLimiter, client_ip
from ..schemas import AnalyseOut, AnalysePage, AnalyzeIn, AnalyzeOut, AnalyzeResult, Probabilities
from ..search import ilike_pattern
from ..services.model_registry import sync_model_row

logger = logging.getLogger("sentiment.analyses")
router = APIRouter(prefix="/api", tags=["analyses"])

_s = get_settings()
guest_limiter = RateLimiter(_s.guest_analyze_per_minute, 60)
user_limiter = RateLimiter(_s.user_analyze_per_minute, 60)

UNCERTAIN = "Résultat incertain : le texte peut être ambigu ou hors du domaine d'apprentissage."


def _to_out(a: Analyse, threshold: float) -> AnalyseOut:
    probs = Probabilities(positif=a.score_positif, negatif=a.score_negatif, neutre=a.score_neutre)
    conf = max(a.score_positif, a.score_negatif, a.score_neutre)
    return AnalyseOut(
        id=a.id, texte=a.texte, sentiment=a.sentiment, confidence=conf, probabilities=probs,
        model_version=a.modele.version if a.modele else "inconnue",
        low_confidence=conf < threshold, created_at=a.created_at,
    )


@router.post("/analyze", response_model=AnalyzeOut)
def analyze(
    payload: AnalyzeIn,
    request: Request,
    db: Session = Depends(get_db),
    user: Optional[Utilisateur] = Depends(get_current_user_optional),
    predictor: Predictor = Depends(get_predictor),
):
    s = get_settings()
    limit = s.max_text_length if user else s.guest_max_text_length
    if len(payload.text) > limit:
        raise HTTPException(400, f"Le texte dépasse la limite de {limit} caractères.")
    if user:
        user_limiter.check(f"user:{user.id}")
    else:
        guest_limiter.check(f"ip:{client_ip(request)}")
    if not predictor.available:
        raise HTTPException(503, "Le service d'analyse est momentanément indisponible.")
    try:
        pred = predictor.predict(payload.text)
    except Exception:
        logger.exception("Erreur d'inférence")
        raise HTTPException(500, "Une erreur interne est survenue lors de l'analyse.")

    saved, analysis_id = False, None
    if user is not None and payload.save:
        modele = db.query(Modele).filter(Modele.version == predictor.version).first() or sync_model_row(db, predictor)
        row = Analyse(
            utilisateur_id=user.id, texte=payload.text, sentiment=pred.sentiment,
            score_positif=pred.probabilities["positif"], score_negatif=pred.probabilities["negatif"],
            score_neutre=pred.probabilities["neutre"], modele_id=modele.id,
        )
        db.add(row)
        db.commit()
        saved, analysis_id = True, row.id

    return AnalyzeOut(
        result=AnalyzeResult(
            sentiment=pred.sentiment, confidence=pred.confidence,
            probabilities=Probabilities(**pred.probabilities), model_version=predictor.version,
            low_confidence=pred.low_confidence, saved=saved, analysis_id=analysis_id,
            warning=UNCERTAIN if pred.low_confidence else None,
        )
    )


@router.get("/analyses", response_model=AnalysePage)
def list_analyses(
    sentiment: Optional[Literal["positif", "negatif", "neutre"]] = None,
    q: Optional[str] = Query(None, max_length=100),
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    user: Utilisateur = Depends(get_current_user),
    db: Session = Depends(get_db),
    predictor: Predictor = Depends(get_predictor),
):
    query = (
        db.query(Analyse)
        .filter(Analyse.utilisateur_id == user.id)  # uniquement SES analyses
        .options(joinedload(Analyse.modele))  # évite un chargement par ligne (N+1)
    )
    if sentiment:
        query = query.filter(Analyse.sentiment == sentiment)
    if q and q.strip():
        query = query.filter(Analyse.texte.ilike(ilike_pattern(q.strip()), escape="\\"))
    total = query.count()
    rows = (
        query.order_by(Analyse.created_at.desc(), Analyse.id.desc())
        .offset((page - 1) * page_size).limit(page_size).all()
    )
    return AnalysePage(
        items=[_to_out(a, predictor.threshold) for a in rows], total=total, page=page, page_size=page_size
    )


def _own_or_404(db: Session, user: Utilisateur, analysis_id: int) -> Analyse:
    a = db.get(Analyse, analysis_id)
    if a is None:
        raise HTTPException(404, "Analyse introuvable.")
    if a.utilisateur_id != user.id:
        raise HTTPException(403, "Accès interdit.")
    return a


@router.get("/analyses/{analysis_id}", response_model=AnalyseOut)
def get_analysis(
    analysis_id: int, user: Utilisateur = Depends(get_current_user),
    db: Session = Depends(get_db), predictor: Predictor = Depends(get_predictor),
):
    return _to_out(_own_or_404(db, user, analysis_id), predictor.threshold)


@router.delete("/analyses/{analysis_id}", status_code=204)
def delete_analysis(analysis_id: int, user: Utilisateur = Depends(get_current_user), db: Session = Depends(get_db)):
    db.delete(_own_or_404(db, user, analysis_id))
    db.commit()
    return Response(status_code=204)


@router.delete("/analyses", status_code=204)
def delete_all_analyses(user: Utilisateur = Depends(get_current_user), db: Session = Depends(get_db)):
    db.query(Analyse).filter(Analyse.utilisateur_id == user.id).delete(synchronize_session=False)
    db.commit()
    return Response(status_code=204)
