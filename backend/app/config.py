from functools import lru_cache
from typing import List, Optional

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env", extra="ignore", protected_namespaces=("settings_",)
    )

    environment: str = "development"
    database_url: str = "postgresql+psycopg2://sentiment:sentiment@localhost:5432/sentiment"
    secret_key: str = "change-me-in-.env"
    access_token_minutes: int = 60 * 24

    # Règles de gestion : longueur maximale (interface ET API)
    max_text_length: int = 1000
    guest_max_text_length: int = 300

    # Modèle
    low_confidence_threshold: float = 0.60  # valeur de repli si metadata.json n'en contient pas
    artifacts_dir: str = "artifacts"
    model_version: str = "sentiment-fr-v1"

    cors_origins: str = "*"

    # Administrateur initial (facultatif)
    admin_email: Optional[str] = None
    admin_password: Optional[str] = None
    admin_name: str = "Administrateur"

    # Limitation des requêtes (en mémoire : remplacer par Redis en multi-processus)
    login_rate_limit: int = 10
    login_rate_window: int = 300
    guest_analyze_per_minute: int = 10
    user_analyze_per_minute: int = 60

    # SMTP (réinitialisation du mot de passe)
    smtp_host: Optional[str] = None
    smtp_port: int = 587
    smtp_user: Optional[str] = None
    smtp_password: Optional[str] = None
    smtp_from: str = "no-reply@exemple.com"

    @property
    def cors_origin_list(self) -> List[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
