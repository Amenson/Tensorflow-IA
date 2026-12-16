import logging
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .config import get_settings
from .database import Base, SessionLocal, engine
from .deps import get_current_user_optional  # noqa: F401  (documentation OpenAPI)
from .ml.predictor import Predictor, get_predictor, predictor
from .models import Utilisateur
from .routers import admin, analyses, auth, statistics
from .security import hash_password
from .services.model_registry import sync_model_row

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
logger = logging.getLogger("sentiment")


def bootstrap_admin() -> None:
    s = get_settings()
    if not (s.admin_email and s.admin_password):
        return
    with SessionLocal() as db:
        email = s.admin_email.lower()
        if db.query(Utilisateur).filter(Utilisateur.email == email).first() is None:
            db.add(Utilisateur(nom=s.admin_name, email=email, password_hash=hash_password(s.admin_password), role="admin"))
            db.commit()
            logger.info("Compte administrateur créé : %s", email)


@asynccontextmanager
async def lifespan(app: FastAPI):
    s = get_settings()
    if s.environment == "production" and s.secret_key.startswith("change-me"):
        raise RuntimeError("SECRET_KEY par défaut interdite en production.")
    Base.metadata.create_all(bind=engine)  # en production : préférer Alembic
    bootstrap_admin()
    if predictor.load():
        with SessionLocal() as db:
            sync_model_row(db, predictor)
    yield


app = FastAPI(
    title="Sentiment FR — API d'analyse des sentiments",
    description="Classification positif / négatif / neutre de textes français (TensorFlow/Keras).",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=get_settings().cors_origin_list,
    allow_credentials=False,  # jeton dans l'en-tête Authorization, pas de cookie
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(RequestValidationError)
async def validation_handler(request: Request, exc: RequestValidationError):
    """Entrée invalide -> 400 avec un message lisible (cahier des charges 10.4)."""
    err = exc.errors()[0] if exc.errors() else {}
    msg = str(err.get("msg", "Requête invalide.")).replace("Value error, ", "")
    if err.get("type") in ("missing", "string_too_long", "string_too_short") or "loc" in err and not err.get("ctx"):
        field = ".".join(str(p) for p in err.get("loc", [])[1:]) or "requête"
        if err.get("type") == "missing":
            msg = f"Champ obligatoire manquant : {field}."
        elif err.get("type") == "string_too_long":
            msg = f"Le champ « {field} » est trop long."
        elif err.get("type") == "string_too_short":
            msg = f"Le champ « {field} » est trop court."
    return JSONResponse(status_code=400, content={"detail": msg})


@app.exception_handler(Exception)
async def unhandled_handler(request: Request, exc: Exception):
    logger.exception("Erreur non gérée")
    return JSONResponse(status_code=500, content={"detail": "Une erreur interne est survenue."})


app.include_router(auth.router)
app.include_router(analyses.router)
app.include_router(statistics.router)
app.include_router(admin.router)


@app.get("/api/health", tags=["système"])
def health():
    return {"status": "ok"}


@app.get("/api/config", tags=["système"])
def public_config(p: Predictor = Depends(get_predictor)):
    s = get_settings()
    return {
        "max_text_length": s.max_text_length,
        "guest_max_text_length": s.guest_max_text_length,
        "service_available": p.available,
        "model_version": p.version,
    }
