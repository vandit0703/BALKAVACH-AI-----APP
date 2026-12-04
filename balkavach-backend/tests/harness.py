"""HTTP-level helpers for API tests running on the isolated test database.

Every test using ``ApiHarness`` runs inside the rolled-back transaction owned by
``isolated_test_session``, so no data survives a test.
"""

from __future__ import annotations

from datetime import date, datetime, timedelta, timezone
from uuid import uuid4

from fastapi.testclient import TestClient

from app.db.base import get_model

PASSWORD = "a-long-integration-password"


def default_child_birth_date(years: int = 8) -> str:
    """ISO birth date ``years`` old, birthday 60 days ago."""
    birthday = date.today() - timedelta(days=60)
    if (birthday.month, birthday.day) == (2, 29):
        birthday -= timedelta(days=1)
    return birthday.replace(year=birthday.year - years).isoformat()


class ApiHarness:
    def __init__(self, client: TestClient, session, verification_mailbox=None, login_code_mailbox=None) -> None:
        self.client = client
        self.session = session
        self.verification_mailbox = verification_mailbox if verification_mailbox is not None else []
        self.login_code_mailbox = login_code_mailbox if login_code_mailbox is not None else []

    # -- low level ---------------------------------------------------------
    @staticmethod
    def auth(token: str, **extra: str) -> dict[str, str]:
        return {"Authorization": f"Bearer {token}", **extra}

    def get(self, path: str, token: str | None = None, **kwargs):
        headers = self.auth(token) if token else None
        return self.client.get(f"/api/v1{path}", headers=headers, **kwargs)

    def post(self, path: str, token: str | None = None, json=None, headers=None, **kwargs):
        merged = dict(self.auth(token)) if token else {}
        merged.update(headers or {})
        return self.client.post(f"/api/v1{path}", headers=merged, json=json, **kwargs)

    def patch(self, path: str, token: str, json=None):
        return self.client.patch(f"/api/v1{path}", headers=self.auth(token), json=json)

    def delete(self, path: str, token: str):
        return self.client.delete(f"/api/v1{path}", headers=self.auth(token))

    # -- accounts ----------------------------------------------------------
    def register_parent(self, name: str = "Test Parent") -> dict:
        email = f"parent-{uuid4().hex}@example.com"
        response = self.post("/auth/register", json={"full_name": name, "email": email, "password": PASSWORD})
        assert response.status_code == 202, response.text
        delivery = next((item for item in reversed(self.verification_mailbox) if item[0] == email), None)
        assert delivery is not None, "registration verification email was not captured"
        verified = self.post("/auth/verify-email", json={"email": email, "otp": delivery[1]})
        assert verified.status_code == 200, verified.text  # verification now also starts a session
        login = self.post("/auth/login", json={"email": email, "password": PASSWORD})
        assert login.status_code == 200, login.text
        body = login.json()
        return {"email": email, "token": body["access_token"], "id": body["user"]["id"]}

    def create_family(self, parent_token: str, name: str = "Test Family") -> dict:
        response = self.post("/families", parent_token, {"family_name": name})
        assert response.status_code == 201, response.text
        return response.json()

    def accept_consent(self, parent_token: str, family_id: str, version: str | None = None):
        """Accept the server's current parent terms for this family (what the app does after onboarding)."""
        if version is None:
            version = self.get("/app-config").json()["consent_versions"]["parent_guardian_terms"]
        return self.post(
            f"/settings/families/{family_id}/consents",
            parent_token,
            {"consent_type": "parent_guardian_terms", "document_version": version, "accepted": True},
        )

    def create_child(
        self,
        parent_token: str,
        family_id: str,
        name: str = "Kid",
        consent: bool = True,
        date_of_birth: str | None = None,
    ) -> dict:
        """Create a child; by default first records the parent's current consent (now required by the server).

        Every child field is required, so the child gets a birth date (default: 8 years old, birthday
        60 days ago so a test never straddles it) and a preferred language."""
        if consent:
            accepted = self.accept_consent(parent_token, family_id)
            assert accepted.status_code in (200, 201), accepted.text
        username = f"kid-{uuid4().hex[:12]}"
        response = self.post(
            f"/families/{family_id}/children",
            parent_token,
            {
                "display_name": name,
                "username": username,
                "password": PASSWORD,
                "date_of_birth": date_of_birth or default_child_birth_date(),
                "preferred_language": "en",
            },
        )
        assert response.status_code == 201, response.text
        child = response.json()
        session = self.post(f"/auth/children/{child['id']}/session", parent_token)
        assert session.status_code == 200, session.text
        child["token"] = session.json()["access_token"]
        child["user_id"] = session.json()["user"]["id"]
        child["username"] = username
        child["password"] = PASSWORD
        return child

    def family_with_child(self, child_name: str = "Kid") -> dict:
        parent = self.register_parent()
        family = self.create_family(parent["token"])
        child = self.create_child(parent["token"], family["id"], child_name)
        return {"parent": parent, "family": family, "child": child}

    def create_task(self, parent_token: str, family_id: str, **overrides) -> dict:
        payload = {"family_id": family_id, "title": "Make the bed", "star_reward": 5, "xp_reward": 20}
        payload.update(overrides)
        response = self.post("/tasks", parent_token, payload)
        assert response.status_code == 201, response.text
        return response.json()

    def submit(self, child_token: str, task_id: str, note: str | None = "done"):
        body = {"proof_type": "note", "proof_note": note} if note else {"proof_type": "none"}
        return self.post(f"/tasks/{task_id}/submissions", child_token, body)

    def review(self, parent_token: str, submission_id: str, decision: str = "approved", note: str | None = None):
        return self.post(
            f"/reviews/submissions/{submission_id}", parent_token, {"decision": decision, "review_note": note}
        )

    def create_reward(self, parent_token: str, family_id: str, **overrides):
        payload = {"family_id": family_id, "name": "Extra story", "reward_type": "custom", "star_cost": 3}
        payload.update(overrides)
        return self.post("/rewards", parent_token, payload)

    def grant_stars(self, child_id: str, amount: int) -> None:
        """Direct ledger insert; the only way to give stars without a full approval round trip."""
        StarTransaction = get_model("StarTransaction")
        self.session.add(
            StarTransaction(
                child_id=child_id,
                amount=amount,
                transaction_type="admin_adjustment",
                idempotency_key=f"test-grant:{uuid4()}",
                description="test grant",
            )
        )
        self.session.commit()

    # -- admins ------------------------------------------------------------
    def make_admin(self, role_name: str = "super_admin") -> dict:
        from app.core.security import create_access_token, hash_password

        User = get_model("User")
        AdminRole = get_model("AdminRole")
        UserAdminRole = get_model("UserAdminRole")
        user = User(
            full_name="Test Admin",
            email=f"admin-{uuid4().hex}@example.com",
            password_hash=hash_password(PASSWORD),
            role="admin",
            preferred_language="en",
            is_active=True,
        )
        self.session.add(user)
        self.session.commit()
        role = self.session.query(AdminRole).filter(AdminRole.name == role_name).one()
        self.session.add(UserAdminRole(user_id=user.id, admin_role_id=role.id))
        self.session.commit()
        token, _ = create_access_token(str(user.id))
        return {"id": str(user.id), "token": token, "email": user.email}


def bypass_consent_gates(monkeypatch) -> None:
    """For in-memory/fake-session worlds that do not model consent tables (approval, push, contract tests).

    Those tests target other logic; the consent gates themselves are covered on PostgreSQL by
    tests/test_consent_enforcement.py. Never use this in a test about consent.
    """
    from app.services import consent_service

    monkeypatch.setattr(consent_service, "family_has_consent", lambda session, family_id: True)
    monkeypatch.setattr(consent_service, "parent_has_consent", lambda session, family_id, parent_id: True)
    monkeypatch.setattr(consent_service, "child_user_allowed", lambda session, user_id: True)


def seed_consent(session, family_id, parent_id) -> None:
    """Directly record the parent's acceptance of the server's current terms (for tests that seed rows by hand)."""
    from datetime import datetime, timezone

    from app.services.consent_service import ENFORCED_TYPE, required_version

    now = datetime.now(timezone.utc).replace(tzinfo=None)
    session.add(
        get_model("ConsentRecord")(
            family_id=family_id,
            child_id=None,
            parent_user_id=parent_id,
            consent_type=ENFORCED_TYPE,
            document_version=required_version(session),
            accepted=True,
            accepted_at=now,
            revoked_at=None,
            created_at=now,
        )
    )
    session.flush()


def in_days(days: int) -> str:
    return (datetime.now(timezone.utc) + timedelta(days=days)).isoformat()
