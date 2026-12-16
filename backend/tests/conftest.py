import os

# Base SQLite jetable et aucune dépendance à TensorFlow pour les tests de l'API.
os.environ["DATABASE_URL"] = "sqlite:///./test_api.db"
os.environ["SECRET_KEY"] = "test-secret-key-for-pytest-only-0123456789"
os.environ["ADMIN_EMAIL"] = "admin@test.com"
os.environ["ADMIN_PASSWORD"] = "AdminPass123"

import pytest
from fastapi.testclient import TestClient

from app.database import Base, engine
from app.main import app
from app.ml.predictor import Prediction, get_predictor
from app.routers import analyses, auth


class FakePredictor:
    version = "sentiment-fr-test"
    available = True
    threshold = 0.6
    meta = {"accuracy": 0.9, "f1_macro": 0.88, "trained_at": "2026-11-20T10:00:00+00:00"}
    path = "artifacts/test"
    labels = ["positif", "negatif", "neutre"]

    def predict(self, text: str) -> Prediction:
        t = text.lower()
        if "excellent" in t:
            p = {"positif": 0.91, "negatif": 0.03, "neutre": 0.06}
        elif "nul" in t or "déçu" in t:
            p = {"positif": 0.05, "negatif": 0.85, "neutre": 0.10}
        elif "peut-être" in t:
            p = {"positif": 0.40, "negatif": 0.30, "neutre": 0.30}
        else:
            p = {"positif": 0.10, "negatif": 0.10, "neutre": 0.80}
        best = max(p, key=p.get)
        return Prediction(best, p[best], p, p[best] < self.threshold)


fake = FakePredictor()


@pytest.fixture()
def client():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    app.dependency_overrides[get_predictor] = lambda: fake
    fake.available = True
    for lim in (analyses.guest_limiter, analyses.user_limiter, auth.login_limiter,
                auth.forgot_limiter, auth.forgot_email_limiter):
        lim.reset()
    from app.main import bootstrap_admin
    bootstrap_admin()
    with TestClient(app) as c:
        yield c
    app.dependency_overrides.clear()


def register(client, email="alice@test.com", nom="Alice", password="Motdepasse1"):
    r = client.post("/api/auth/register", json={"nom": nom, "email": email, "password": password})
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def admin_headers(client):
    r = client.post("/api/auth/login", json={"email": "admin@test.com", "password": "AdminPass123"})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}
