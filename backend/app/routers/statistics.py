from datetime import datetime, timedelta
from typing import Literal

from fastapi import APIRouter, Depends
from sqlalchemy import func
from sqlalchemy.orm import Session

from ..database import get_db
from ..deps import get_current_user
from ..models import Analyse, Utilisateur, utcnow
from ..schemas import DailyCount, Probabilities, StatsOut

router = APIRouter(prefix="/api/statistics", tags=["statistiques"])


def counts_by_sentiment(db: Session, user_id: int | None = None, since=None) -> dict:
    q = db.query(Analyse.sentiment, func.count(Analyse.id))
    if user_id is not None:
        q = q.filter(Analyse.utilisateur_id == user_id)
    if since is not None:
        q = q.filter(Analyse.created_at >= since)
    found = dict(q.group_by(Analyse.sentiment).all())
    return {k: int(found.get(k, 0)) for k in ("positif", "negatif", "neutre")}


@router.get("", response_model=StatsOut)
def my_statistics(
    period: Literal["7d", "30d", "all"] = "all",
    user: Utilisateur = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    now = utcnow()
    # Même définition « jours calendaires UTC » pour les compteurs et le graphique.
    def _start_of_day(days_ago: int) -> datetime:
        return (now - timedelta(days=days_ago)).replace(hour=0, minute=0, second=0, microsecond=0)

    start = _start_of_day(6)  # 7 jours affichés : aujourd'hui + 6 jours précédents
    since = {"7d": start, "30d": _start_of_day(29), "all": None}[period]
    counts = counts_by_sentiment(db, user.id, since)
    total = sum(counts.values())
    pct = {k: (round(v * 100 / total, 1) if total else 0.0) for k, v in counts.items()}

    # Activité des 7 derniers jours (dates UTC), jours sans analyse inclus.
    dates = db.query(Analyse.created_at).filter(
        Analyse.utilisateur_id == user.id, Analyse.created_at >= start
    ).all()
    per_day: dict[str, int] = {}
    for (dt,) in dates:
        key = dt.date().isoformat()
        per_day[key] = per_day.get(key, 0) + 1
    daily = [
        DailyCount(date=(d := (start + timedelta(days=i)).date().isoformat()), count=per_day.get(d, 0))
        for i in range(7)
    ]
    return StatsOut(
        period=period, total=total, counts=Probabilities(**counts),
        percentages=Probabilities(**pct), daily=daily,
    )
