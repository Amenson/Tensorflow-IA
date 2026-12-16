"""Modèle logique de données (cahier des charges, section 9.3)."""
from datetime import datetime, timezone

from sqlalchemy import (
    Boolean, CheckConstraint, DateTime, Float, ForeignKey, Index, Integer, String, Text,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from .database import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class Utilisateur(Base):
    __tablename__ = "utilisateurs"
    __table_args__ = (CheckConstraint("role in ('user','admin')", name="ck_utilisateurs_role"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    nom: Mapped[str] = mapped_column(String(100))
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    role: Mapped[str] = mapped_column(String(20), default="user")
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)

    # Réinitialisation du mot de passe (code à 6 chiffres, stocké haché, expirant)
    reset_code_hash: Mapped[str | None] = mapped_column(String(64), nullable=True)
    reset_code_expires: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    reset_attempts: Mapped[int] = mapped_column(Integer, default=0)

    analyses: Mapped[list["Analyse"]] = relationship(
        back_populates="utilisateur", cascade="all, delete-orphan"
    )


class Modele(Base):
    __tablename__ = "modeles"

    id: Mapped[int] = mapped_column(primary_key=True)
    version: Mapped[str] = mapped_column(String(100), unique=True)
    chemin_artifact: Mapped[str] = mapped_column(String(500), default="")
    date_entrainement: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    accuracy: Mapped[float | None] = mapped_column(Float, nullable=True)
    precision_macro: Mapped[float | None] = mapped_column(Float, nullable=True)
    recall_macro: Mapped[float | None] = mapped_column(Float, nullable=True)
    f1_macro: Mapped[float | None] = mapped_column(Float, nullable=True)
    statut: Mapped[str] = mapped_column(String(20), default="actif")  # actif | archive


class Analyse(Base):
    __tablename__ = "analyses"
    __table_args__ = (Index("ix_analyses_user_date", "utilisateur_id", "created_at"),)

    id: Mapped[int] = mapped_column(primary_key=True)
    utilisateur_id: Mapped[int] = mapped_column(ForeignKey("utilisateurs.id", ondelete="CASCADE"))
    texte: Mapped[str] = mapped_column(Text)
    sentiment: Mapped[str] = mapped_column(String(10))  # positif | negatif | neutre
    score_positif: Mapped[float] = mapped_column(Float)
    score_negatif: Mapped[float] = mapped_column(Float)
    score_neutre: Mapped[float] = mapped_column(Float)
    modele_id: Mapped[int] = mapped_column(ForeignKey("modeles.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)

    utilisateur: Mapped[Utilisateur] = relationship(back_populates="analyses")
    modele: Mapped[Modele] = relationship()


class JournalActivite(Base):
    """Journal technique : jamais de texte analysé ni de secret ici."""

    __tablename__ = "journaux_activite"

    id: Mapped[int] = mapped_column(primary_key=True)
    utilisateur_id: Mapped[int | None] = mapped_column(
        ForeignKey("utilisateurs.id", ondelete="SET NULL"), nullable=True
    )
    action: Mapped[str] = mapped_column(String(50))
    details_limites: Mapped[str] = mapped_column(String(255), default="")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
