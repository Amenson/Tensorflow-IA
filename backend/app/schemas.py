from datetime import datetime, timezone
from typing import Annotated, Literal, Optional

from pydantic import BaseModel, BeforeValidator, ConfigDict, EmailStr, Field, field_validator


def _as_utc(v):
    if isinstance(v, datetime) and v.tzinfo is None:
        return v.replace(tzinfo=timezone.utc)
    return v


UtcDatetime = Annotated[datetime, BeforeValidator(_as_utc)]
Sentiment = Literal["positif", "negatif", "neutre"]


class ApiModel(BaseModel):
    model_config = ConfigDict(from_attributes=True, protected_namespaces=())


def validate_password(v: str) -> str:
    if len(v) < 8:
        raise ValueError("Le mot de passe doit contenir au moins 8 caractères.")
    if len(v.encode("utf-8")) > 72:
        raise ValueError("Le mot de passe est trop long (72 octets maximum).")
    if not any(c.isalpha() for c in v) or not any(c.isdigit() for c in v):
        raise ValueError("Le mot de passe doit contenir au moins une lettre et un chiffre.")
    return v


# ---------- Authentification ----------
class RegisterIn(ApiModel):
    nom: str = Field(min_length=1, max_length=100)
    email: EmailStr
    password: str

    @field_validator("nom")
    @classmethod
    def _nom(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Le nom est obligatoire.")
        return v

    @field_validator("password")
    @classmethod
    def _pwd(cls, v: str) -> str:
        return validate_password(v)


class LoginIn(ApiModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=200)


class UserOut(ApiModel):
    id: int
    nom: str
    email: str
    role: str
    is_active: bool
    created_at: UtcDatetime


class TokenOut(ApiModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut


class ProfileUpdate(ApiModel):
    nom: str = Field(min_length=1, max_length=100)

    @field_validator("nom")
    @classmethod
    def _nom(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Le nom est obligatoire.")
        return v


class ChangePasswordIn(ApiModel):
    current_password: str
    new_password: str

    @field_validator("new_password")
    @classmethod
    def _pwd(cls, v: str) -> str:
        return validate_password(v)


class ForgotPasswordIn(ApiModel):
    email: EmailStr


class ResetPasswordIn(ApiModel):
    email: EmailStr
    code: str = Field(min_length=6, max_length=6)
    new_password: str

    @field_validator("new_password")
    @classmethod
    def _pwd(cls, v: str) -> str:
        return validate_password(v)


class MessageOut(ApiModel):
    message: str


# ---------- Analyse ----------
class AnalyzeIn(ApiModel):
    text: str = Field(max_length=10_000)
    save: bool = False

    @field_validator("text")
    @classmethod
    def _text(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Le texte à analyser est vide.")
        return v


class Probabilities(ApiModel):
    positif: float
    negatif: float
    neutre: float


class AnalyzeResult(ApiModel):
    sentiment: Sentiment
    confidence: float
    probabilities: Probabilities
    model_version: str
    low_confidence: bool
    saved: bool = False
    analysis_id: Optional[int] = None
    warning: Optional[str] = None


class AnalyzeOut(ApiModel):
    success: bool = True
    result: AnalyzeResult


class AnalyseOut(ApiModel):
    id: int
    texte: str
    sentiment: Sentiment
    confidence: float
    probabilities: Probabilities
    model_version: str
    low_confidence: bool
    created_at: UtcDatetime


class AnalysePage(ApiModel):
    items: list[AnalyseOut]
    total: int
    page: int
    page_size: int


# ---------- Statistiques ----------
class DailyCount(ApiModel):
    date: str
    count: int


class StatsOut(ApiModel):
    period: str
    total: int
    counts: Probabilities  # même structure, mais en entiers convertis en float
    percentages: Probabilities
    daily: list[DailyCount]


# ---------- Administration ----------
class ModelOut(ApiModel):
    version: str
    statut: str
    date_entrainement: Optional[UtcDatetime] = None
    accuracy: Optional[float] = None
    precision_macro: Optional[float] = None
    recall_macro: Optional[float] = None
    f1_macro: Optional[float] = None
    service_available: bool


class AdminUserOut(UserOut):
    analyses_count: int = 0


class AdminUserPage(ApiModel):
    items: list[AdminUserOut]
    total: int
    page: int
    page_size: int


class AdminUserUpdate(ApiModel):
    is_active: Optional[bool] = None
    role: Optional[Literal["user", "admin"]] = None


class OverviewOut(ApiModel):
    users_total: int
    users_active: int
    analyses_total: int
    counts: Probabilities
    model: Optional[ModelOut] = None
    service_available: bool


class LogOut(ApiModel):
    id: int
    utilisateur_email: Optional[str] = None
    action: str
    details_limites: str
    created_at: UtcDatetime


class LogPage(ApiModel):
    items: list[LogOut]
    total: int
    page: int
    page_size: int
