from datetime import timedelta

from fastapi import APIRouter, Depends, HTTPException, Request, Response
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from ..config import get_settings
from ..database import get_db
from ..deps import get_current_user
from ..models import JournalActivite, Utilisateur, utcnow
from ..rate_limit import RateLimiter, client_ip
from ..schemas import (
    ChangePasswordIn, ForgotPasswordIn, LoginIn, MessageOut, ProfileUpdate,
    RegisterIn, ResetPasswordIn, TokenOut, UserOut,
)
from ..security import (
    DUMMY_HASH, create_access_token, hash_password, hash_reset_code, new_reset_code,
    safe_equal, verify_password,
)
from ..services.audit import log_action
from ..services.email import send_email

router = APIRouter(prefix="/api/auth", tags=["auth"])
_s = get_settings()
login_limiter = RateLimiter(_s.login_rate_limit, _s.login_rate_window)
forgot_limiter = RateLimiter(5, 900)          # par adresse IP
forgot_email_limiter = RateLimiter(3, 900)    # par adresse e-mail (anti-relais d'envois)

BAD_CREDENTIALS = "Adresse e-mail ou mot de passe incorrect."


def _token_out(user: Utilisateur) -> TokenOut:
    return TokenOut(access_token=create_access_token(user.id), user=UserOut.model_validate(user))


@router.post("/register", response_model=TokenOut, status_code=201)
def register(data: RegisterIn, request: Request, db: Session = Depends(get_db)):
    login_limiter.check(f"register:{client_ip(request)}")
    email = data.email.lower()
    if db.query(Utilisateur).filter(Utilisateur.email == email).first():
        raise HTTPException(409, "Cette adresse e-mail est déjà utilisée.")
    user = Utilisateur(nom=data.nom, email=email, password_hash=hash_password(data.password))
    db.add(user)
    try:
        db.commit()
    except IntegrityError:
        # Course possible : deux inscriptions simultanées sur la même adresse.
        db.rollback()
        raise HTTPException(409, "Cette adresse e-mail est déjà utilisée.")
    log_action(db, user.id, "register")
    return _token_out(user)


@router.post("/login", response_model=TokenOut)
def login(data: LoginIn, request: Request, db: Session = Depends(get_db)):
    login_limiter.check(f"login:{client_ip(request)}")
    user = db.query(Utilisateur).filter(Utilisateur.email == data.email.lower()).first()
    # Temps constant : on vérifie toujours un hachage, même si le compte n'existe pas.
    ok = verify_password(data.password, user.password_hash if user else DUMMY_HASH)
    if user is None or not ok:
        log_action(db, user.id if user else None, "login_failed")
        raise HTTPException(401, BAD_CREDENTIALS)
    if not user.is_active:
        raise HTTPException(403, "Ce compte est désactivé.")
    log_action(db, user.id, "login")
    return _token_out(user)


@router.get("/me", response_model=UserOut)
def me(user: Utilisateur = Depends(get_current_user)):
    return user


@router.patch("/me", response_model=UserOut)
def update_me(data: ProfileUpdate, user: Utilisateur = Depends(get_current_user), db: Session = Depends(get_db)):
    user.nom = data.nom
    db.commit()
    return user


@router.post("/change-password", response_model=MessageOut)
def change_password(
    data: ChangePasswordIn, user: Utilisateur = Depends(get_current_user), db: Session = Depends(get_db)
):
    if not verify_password(data.current_password, user.password_hash):
        raise HTTPException(400, "Le mot de passe actuel est incorrect.")
    user.password_hash = hash_password(data.new_password)
    db.commit()
    log_action(db, user.id, "password_changed")
    return MessageOut(message="Mot de passe modifié.")


@router.delete("/me", status_code=204)
def delete_me(user: Utilisateur = Depends(get_current_user), db: Session = Depends(get_db)):
    """Suppression du compte et de toutes ses analyses (droit à l'effacement)."""
    uid = user.id
    db.query(JournalActivite).filter(JournalActivite.utilisateur_id == uid).update(
        {"utilisateur_id": None}
    )
    db.delete(user)
    db.commit()
    log_action(db, None, "account_deleted", f"user_id={uid}")
    return Response(status_code=204)


@router.post("/forgot-password", response_model=MessageOut)
def forgot_password(data: ForgotPasswordIn, request: Request, db: Session = Depends(get_db)):
    forgot_limiter.check(f"forgot:{client_ip(request)}")
    email = data.email.lower()
    forgot_email_limiter.check(f"forgot-email:{email}")
    user = db.query(Utilisateur).filter(Utilisateur.email == email).first()
    if user and user.is_active:
        code = new_reset_code()
        user.reset_code_hash = hash_reset_code(email, code)
        user.reset_code_expires = utcnow() + timedelta(minutes=15)
        user.reset_attempts = 0
        db.commit()
        send_email(
            email,
            "Réinitialisation de votre mot de passe",
            f"Votre code de réinitialisation : {code}\nIl expire dans 15 minutes. "
            "Si vous n'êtes pas à l'origine de cette demande, ignorez ce message.",
        )
    # Même réponse dans tous les cas : on ne révèle pas si le compte existe.
    return MessageOut(message="Si un compte existe pour cette adresse, un code vous a été envoyé.")


@router.post("/reset-password", response_model=MessageOut)
def reset_password(data: ResetPasswordIn, request: Request, db: Session = Depends(get_db)):
    login_limiter.check(f"reset:{client_ip(request)}")
    email = data.email.lower()
    user = db.query(Utilisateur).filter(Utilisateur.email == email).first()
    invalid = HTTPException(400, "Code invalide ou expiré.")
    if not user or not user.reset_code_hash or not user.reset_code_expires:
        raise invalid
    expires = user.reset_code_expires
    if expires.tzinfo is None:
        expires = expires.replace(tzinfo=utcnow().tzinfo)
    if expires < utcnow() or user.reset_attempts >= 5:
        raise invalid
    if not safe_equal(user.reset_code_hash, hash_reset_code(email, data.code)):
        user.reset_attempts += 1
        db.commit()
        raise invalid
    user.password_hash = hash_password(data.new_password)
    user.reset_code_hash = None
    user.reset_code_expires = None
    user.reset_attempts = 0
    db.commit()
    log_action(db, user.id, "password_reset")
    return MessageOut(message="Mot de passe réinitialisé. Vous pouvez vous connecter.")
