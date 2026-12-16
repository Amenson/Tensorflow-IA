from tests.conftest import admin_headers, fake, register


# ---------- Tests fonctionnels du cahier des charges (TF-01 à TF-08) ----------
def test_tf01_analyse_visiteur(client):
    r = client.post("/api/analyze", json={"text": "Le service est excellent et le personnel très accueillant."})
    assert r.status_code == 200
    res = r.json()["result"]
    assert res["sentiment"] == "positif" and res["saved"] is False
    assert abs(sum(res["probabilities"].values()) - 1) < 0.01
    assert res["model_version"] == "sentiment-fr-test"


def test_tf02_texte_vide(client):
    for t in ("", "    "):
        r = client.post("/api/analyze", json={"text": t})
        assert r.status_code == 400
        assert "vide" in r.json()["detail"]


def test_tf03_texte_trop_long(client):
    assert client.post("/api/analyze", json={"text": "a" * 301}).status_code == 400  # visiteur : 300
    h = register(client)
    assert client.post("/api/analyze", json={"text": "a" * 1000}, headers=h).status_code == 200
    assert client.post("/api/analyze", json={"text": "a" * 1001}, headers=h).status_code == 400


def test_tf04_historique_sans_connexion(client):
    assert client.get("/api/analyses").status_code == 401
    assert client.get("/api/statistics").status_code == 401


def test_tf05_acces_analyse_autre_utilisateur(client):
    a, b = register(client, "a@test.com"), register(client, "b@test.com", "Bob")
    aid = client.post("/api/analyze", json={"text": "C'est excellent", "save": True}, headers=a).json()["result"]["analysis_id"]
    assert client.get(f"/api/analyses/{aid}", headers=a).status_code == 200
    assert client.get(f"/api/analyses/{aid}", headers=b).status_code == 403
    assert client.delete(f"/api/analyses/{aid}", headers=b).status_code == 403
    assert client.get("/api/analyses", headers=b).json()["total"] == 0
    assert client.get("/api/analyses/9999", headers=a).status_code == 404


def test_tf08_modele_indisponible(client):
    fake.available = False
    r = client.post("/api/analyze", json={"text": "Bonjour"})
    assert r.status_code == 503
    assert "indisponible" in r.json()["detail"]
    assert "Traceback" not in r.text


# ---------- Authentification ----------
def test_inscription_connexion(client):
    register(client, "x@test.com")
    assert client.post("/api/auth/register", json={"nom": "X", "email": "X@test.com", "password": "Motdepasse1"}).status_code == 409
    ok = client.post("/api/auth/login", json={"email": "x@test.com", "password": "Motdepasse1"})
    assert ok.status_code == 200 and ok.json()["user"]["role"] == "user"
    bad = client.post("/api/auth/login", json={"email": "x@test.com", "password": "faux"})
    assert bad.status_code == 401 and bad.json()["detail"] == "Adresse e-mail ou mot de passe incorrect."


def test_mot_de_passe_faible_et_email_invalide(client):
    r = client.post("/api/auth/register", json={"nom": "X", "email": "x@test.com", "password": "court1"})
    assert r.status_code == 400
    r = client.post("/api/auth/register", json={"nom": "X", "email": "pas-un-email", "password": "Motdepasse1"})
    assert r.status_code == 400


def test_jeton_invalide(client):
    r = client.get("/api/auth/me", headers={"Authorization": "Bearer nimportequoi"})
    assert r.status_code == 401


def test_reinitialisation_mot_de_passe(client, caplog):
    import logging, re
    register(client, "r@test.com")
    with caplog.at_level(logging.WARNING, logger="sentiment.email"):
        assert client.post("/api/auth/forgot-password", json={"email": "r@test.com"}).status_code == 200
    code = re.search(r"code de réinitialisation : (\d{6})", caplog.text).group(1)
    assert client.post("/api/auth/reset-password", json={"email": "r@test.com", "code": "000000", "new_password": "Nouveau123"}).status_code == 400
    assert client.post("/api/auth/reset-password", json={"email": "r@test.com", "code": code, "new_password": "Nouveau123"}).status_code == 200
    assert client.post("/api/auth/login", json={"email": "r@test.com", "password": "Nouveau123"}).status_code == 200
    # le code est à usage unique
    assert client.post("/api/auth/reset-password", json={"email": "r@test.com", "code": code, "new_password": "Autre1234"}).status_code == 400


def test_forgot_ne_revele_pas_le_compte(client):
    a = client.post("/api/auth/forgot-password", json={"email": "inconnu@test.com"})
    assert a.status_code == 200


def test_limitation_connexion(client):
    for _ in range(10):
        client.post("/api/auth/login", json={"email": "z@test.com", "password": "x"})
    assert client.post("/api/auth/login", json={"email": "z@test.com", "password": "x"}).status_code == 429


# ---------- Historique, statistiques ----------
def test_historique_filtres_suppression(client):
    h = register(client)
    for text in ("Service excellent", "Vraiment nul et décevant", "Le magasin ouvre à huit heures."):
        assert client.post("/api/analyze", json={"text": text, "save": True}, headers=h).json()["result"]["saved"]
    page = client.get("/api/analyses", headers=h).json()
    assert page["total"] == 3 and page["items"][0]["texte"].startswith("Le magasin")
    assert client.get("/api/analyses?sentiment=negatif", headers=h).json()["total"] == 1
    assert client.get("/api/analyses?q=EXCELLENT", headers=h).json()["total"] == 1
    assert client.get("/api/analyses?q=%25", headers=h).json()["total"] == 0  # '%' est échappé
    first = page["items"][0]["id"]
    assert client.delete(f"/api/analyses/{first}", headers=h).status_code == 204
    assert client.delete("/api/analyses", headers=h).status_code == 204
    assert client.get("/api/analyses", headers=h).json()["total"] == 0


def test_enregistrement_est_optionnel(client):
    h = register(client)
    client.post("/api/analyze", json={"text": "excellent", "save": False}, headers=h)
    assert client.get("/api/analyses", headers=h).json()["total"] == 0


def test_statistiques(client):
    h = register(client)
    for text in ("excellent", "excellent", "nul", "banal"):
        client.post("/api/analyze", json={"text": text, "save": True}, headers=h)
    s = client.get("/api/statistics?period=7d", headers=h).json()
    assert s["total"] == 4
    assert s["counts"] == {"positif": 2, "negatif": 1, "neutre": 1}
    assert s["percentages"]["positif"] == 50.0
    assert len(s["daily"]) == 7 and s["daily"][-1]["count"] == 4
    assert client.get("/api/statistics?period=bidon", headers=h).status_code == 400


def test_resultat_incertain(client):
    r = client.post("/api/analyze", json={"text": "peut-être"}).json()["result"]
    assert r["low_confidence"] is True and "incertain" in r["warning"]


# ---------- Administration (contrôle côté serveur) ----------
def test_admin_refuse_aux_utilisateurs_simples(client):
    h = register(client)
    for path in ("/api/admin/overview", "/api/admin/users", "/api/admin/model", "/api/admin/logs"):
        assert client.get(path, headers=h).status_code == 403
        assert client.get(path).status_code == 401


def test_admin_gestion_comptes(client):
    admin = admin_headers(client)
    user_h = register(client, "u@test.com")
    users = client.get("/api/admin/users?q=u@test", headers=admin).json()
    assert users["total"] == 1
    uid = users["items"][0]["id"]
    assert client.patch(f"/api/admin/users/{uid}", json={"is_active": False}, headers=admin).status_code == 200
    # un compte désactivé perd immédiatement l'accès, même avec un jeton valide
    assert client.get("/api/auth/me", headers=user_h).status_code == 401
    assert client.post("/api/auth/login", json={"email": "u@test.com", "password": "Motdepasse1"}).status_code == 403
    me = client.get("/api/auth/me", headers=admin).json()
    assert client.patch(f"/api/admin/users/{me['id']}", json={"is_active": False}, headers=admin).status_code == 400
    assert client.delete(f"/api/admin/users/{me['id']}", headers=admin).status_code == 400
    assert client.delete(f"/api/admin/users/{uid}", headers=admin).status_code == 204


def test_admin_vue_modele_et_journaux(client):
    admin = admin_headers(client)
    register(client, "j@test.com")
    client.post("/api/analyze", json={"text": "excellent"}, headers=admin)
    ov = client.get("/api/admin/overview", headers=admin).json()
    assert ov["users_total"] == 2 and ov["service_available"] is True
    model = client.get("/api/admin/model", headers=admin).json()
    assert model["version"] == "sentiment-fr-test"
    logs = client.get("/api/admin/logs", headers=admin).json()
    assert logs["total"] >= 2
    assert "excellent" not in str(logs)  # aucun texte analysé dans les journaux


def test_suppression_du_compte(client):
    h = register(client, "d@test.com")
    client.post("/api/analyze", json={"text": "excellent", "save": True}, headers=h)
    assert client.delete("/api/auth/me", headers=h).status_code == 204
    assert client.post("/api/auth/login", json={"email": "d@test.com", "password": "Motdepasse1"}).status_code == 401


def test_config_publique(client):
    c = client.get("/api/config").json()
    assert c["max_text_length"] == 1000 and c["guest_max_text_length"] == 300
