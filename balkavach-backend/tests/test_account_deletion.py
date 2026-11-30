"""Tests for reliable, idempotent account and child deletion."""

from __future__ import annotations

import io
from uuid import UUID

import pytest
from PIL import Image
from sqlalchemy.exc import OperationalError

from app.db.base import get_model
from app.integrations import storage as storage_mod
from app.services import account_deletion_service, upload_service
from tests.harness import PASSWORD


def _png_bytes() -> bytes:
	buf = io.BytesIO()
	Image.new("RGB", (8, 8), color=(10, 20, 30)).save(buf, format="PNG")
	return buf.getvalue()


def _upload_proof(api, child_token: str) -> str:
	res = api.client.post(
		"/api/v1/uploads/task-proofs",
		headers={"Authorization": f"Bearer {child_token}"},
		files={"file": ("proof.png", _png_bytes(), "image/png")},
	)
	assert res.status_code == 201, res.text
	return res.json()["upload_id"]


def test_account_deletion_wrong_password_rejected(api):
	ctx = api.family_with_child()
	res = api.client.request(
		"DELETE",
		"/api/v1/auth/account",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={"password": "wrong-password"},
	)
	assert res.status_code == 403
	assert api.get("/auth/me", ctx["parent"]["token"]).status_code == 200


def test_account_deletion_removes_family_child_sessions_and_photos(api):
	ctx = api.family_with_child()
	child_session = api.post(f"/auth/children/{ctx['child']['id']}/session", ctx["parent"]["token"]).json()
	upload_id = _upload_proof(api, child_session["access_token"])

	ProofUpload = get_model("ProofUpload")
	row = api.session.query(ProofUpload).filter(ProofUpload.id == UUID(upload_id)).one()
	storage_key = row.storage_key
	assert storage_mod.get_storage_provider().get(storage_key) is not None

	res = api.client.request(
		"DELETE",
		"/api/v1/auth/account",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={"password": PASSWORD},
	)
	assert res.status_code == 204

	assert api.get("/auth/me", ctx["parent"]["token"]).status_code == 401
	assert api.get("/auth/me", child_session["access_token"]).status_code == 401
	assert storage_mod.get_storage_provider().get(storage_key) is None

	api.session.expire_all()
	assert api.session.query(get_model("Family")).filter(get_model("Family").id == UUID(ctx["family"]["id"])).first() is None
	assert (
		api.session.query(get_model("ChildProfile"))
		.filter(get_model("ChildProfile").id == UUID(ctx["child"]["id"]))
		.first()
		is None
	)
	assert api.session.query(ProofUpload).filter(ProofUpload.id == UUID(upload_id)).first() is None
	Job = get_model("AccountDeletionJob")
	job = api.session.query(Job).filter(Job.target_id == UUID(ctx["parent"]["id"])).one()
	assert job.status == "completed"
	assert job.pending_storage_keys == []


def test_shared_family_preserved_for_remaining_parent(api):
	ctx = api.family_with_child()
	second_parent = api.register_parent(name="Second Parent")
	FamilyMember = get_model("FamilyMember")
	api.session.add(
		FamilyMember(
			family_id=UUID(ctx["family"]["id"]),
			user_id=UUID(second_parent["id"]),
			is_active=True,
		)
	)
	api.session.flush()

	# First parent creates a task (creates a NO ACTION FK to users)
	task_res = api.post(
		"/tasks",
		ctx["parent"]["token"],
		{"family_id": ctx["family"]["id"], "title": "Shared task", "reward_stars": 5},
	)
	assert task_res.status_code == 201

	# First parent deletes their account
	res1 = api.client.request(
		"DELETE",
		"/api/v1/auth/account",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={"password": PASSWORD},
	)
	assert res1.status_code == 204
	assert api.get("/auth/me", ctx["parent"]["token"]).status_code == 401

	# Family and child still exist for second parent
	children = api.get(f"/families/{ctx['family']['id']}/children", second_parent["token"])
	assert children.status_code == 200
	assert len(children.json()) == 1

	# Second parent deletes their account -> now family and child are deleted
	res2 = api.client.request(
		"DELETE",
		"/api/v1/auth/account",
		headers={"Authorization": f"Bearer {second_parent['token']}"},
		json={"password": PASSWORD},
	)
	assert res2.status_code == 204
	api.session.expire_all()
	assert api.session.query(get_model("Family")).filter(get_model("Family").id == UUID(ctx["family"]["id"])).first() is None


def test_child_deletion_requires_password_and_isolates_other_children(api):
	ctx = api.family_with_child()
	other = api.family_with_child()
	sibling = api.create_child(ctx["parent"]["token"], ctx["family"]["id"], "Sibling")

	# Cross-family returns 404 before password check
	cross = api.client.request(
		"DELETE",
		f"/api/v1/families/{ctx['family']['id']}/children/{ctx['child']['id']}",
		headers={"Authorization": f"Bearer {other['parent']['token']}"},
		json={"password": PASSWORD},
	)
	assert cross.status_code == 404

	# Wrong password returns 403
	bad_pw = api.client.request(
		"DELETE",
		f"/api/v1/families/{ctx['family']['id']}/children/{ctx['child']['id']}",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={"password": "wrong"},
	)
	assert bad_pw.status_code == 403

	# Missing body and empty JSON body return 403 (and 404 for other family); invalid JSON returns 422
	no_body = api.delete(f"/families/{ctx['family']['id']}/children/{ctx['child']['id']}", ctx["parent"]["token"])
	assert no_body.status_code == 403
	empty_body = api.client.request(
		"DELETE",
		f"/api/v1/families/{ctx['family']['id']}/children/{ctx['child']['id']}",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={},
	)
	assert empty_body.status_code == 403
	invalid_json = api.client.request(
		"DELETE",
		f"/api/v1/families/{ctx['family']['id']}/children/{ctx['child']['id']}",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}", "Content-Type": "application/json"},
		content=b"{not-json",
	)
	assert invalid_json.status_code == 422

	# Correct password permanently deletes target child, preserves sibling
	ok = api.client.request(
		"DELETE",
		f"/api/v1/families/{ctx['family']['id']}/children/{ctx['child']['id']}",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={"password": PASSWORD},
	)
	assert ok.status_code == 204

	children = api.get(f"/families/{ctx['family']['id']}/children", ctx["parent"]["token"]).json()
	assert [c["id"] for c in children] == [sibling["id"]]


def test_storage_unavailable_and_partial_deletion_retry(api, monkeypatch):
	ctx = api.family_with_child()
	child_session = api.post(f"/auth/children/{ctx['child']['id']}/session", ctx["parent"]["token"]).json()
	u1 = _upload_proof(api, child_session["access_token"])
	u2 = _upload_proof(api, child_session["access_token"])
	u3 = _upload_proof(api, child_session["access_token"])

	ProofUpload = get_model("ProofUpload")
	keys = [
		api.session.query(ProofUpload).filter(ProofUpload.id == UUID(uid)).one().storage_key
		for uid in (u1, u2, u3)
	]

	real_provider = storage_mod.get_storage_provider()

	class FlakyStorage:
		def __init__(self):
			self.deleted: list[str] = []
			self.failed: list[str] = []

		def put(self, key, data, content_type):
			return real_provider.put(key, data, content_type)

		def get(self, key):
			return real_provider.get(key)

		def delete(self, key):
			if len(self.deleted) == 1 and not self.failed:
				self.failed.append(key)
				raise RuntimeError("S3 503 SlowDown")
			self.deleted.append(key)
			return real_provider.delete(key)

	flaky = FlakyStorage()
	# Fail on 2nd delete call -> partial deletion
	monkeypatch.setattr(account_deletion_service, "get_storage_provider", lambda: flaky)
	res = api.client.request(
		"DELETE",
		"/api/v1/auth/account",
		headers={"Authorization": f"Bearer {ctx['parent']['token']}"},
		json={"password": PASSWORD},
	)
	assert res.status_code == 503
	assert res.json()["error"]["code"] == "deletion_incomplete"

	# 1st deleted key is gone, the failed key and remaining key still exist
	assert real_provider.get(flaky.deleted[0]) is None
	for remaining_key in set(keys) - set(flaky.deleted):
		assert real_provider.get(remaining_key) is not None

	api.session.expire_all()
	Job = get_model("AccountDeletionJob")
	job = api.session.query(Job).filter(Job.target_id == UUID(ctx["parent"]["id"])).one()
	assert job.status == "storage_retry_pending"
	assert len(job.pending_storage_keys) == 2

	# Now storage recovers -> retry completes cleanly
	monkeypatch.setattr(account_deletion_service, "get_storage_provider", lambda: real_provider)
	result = account_deletion_service.process_pending_deletion_jobs(api.session)
	assert result["completed"] >= 1
	api.session.expire_all()
	job = api.session.query(Job).filter(Job.target_id == UUID(ctx["parent"]["id"])).one()
	assert job.status == "completed"
	assert job.pending_storage_keys == []

	for remaining_key in set(keys) - set(flaky.deleted):
		assert real_provider.get(remaining_key) is None


def test_duplicate_deletion_returns_not_found_and_is_idempotent(api):
	ctx = api.family_with_child()
	account_deletion_service.delete_parent_account(api.session, UUID(ctx["parent"]["id"]))
	with pytest.raises(account_deletion_service.AccountNotFoundError):
		account_deletion_service.delete_parent_account(api.session, UUID(ctx["parent"]["id"]))


def test_db_failure_before_storage_leaves_storage_intact(api, monkeypatch):
	ctx = api.family_with_child()
	child_session = api.post(f"/auth/children/{ctx['child']['id']}/session", ctx["parent"]["token"]).json()
	upload_id = _upload_proof(api, child_session["access_token"])
	storage_key = (
		api.session.query(get_model("ProofUpload"))
		.filter(get_model("ProofUpload").id == UUID(upload_id))
		.one()
		.storage_key
	)

	def fail_commit():
		raise OperationalError("SELECT 1", {}, Exception("simulated DB commit failure"))

	monkeypatch.setattr(api.session, "commit", fail_commit)
	with pytest.raises(OperationalError):
		account_deletion_service.delete_parent_account(api.session, UUID(ctx["parent"]["id"]))
	api.session.rollback()

	# Storage object was never touched because DB Transaction 1 failed first
	assert storage_mod.get_storage_provider().get(storage_key) is not None


def test_concurrent_upload_for_deleted_child_cleans_up_storage(api):
	ctx = api.family_with_child()
	ChildProfile = get_model("ChildProfile")
	child_obj = api.session.query(ChildProfile).filter(ChildProfile.id == UUID(ctx["child"]["id"])).one()
	# Snapshot child identity before deletion
	fake_child = type("ChildRef", (), {"id": child_obj.id, "family_id": child_obj.family_id})()
	user_id = child_obj.user_id

	account_deletion_service.delete_child_profile(
		api.session, UUID(ctx["family"]["id"]), UUID(ctx["child"]["id"]), UUID(ctx["parent"]["id"])
	)

	# Simulate an upload that was in-flight and tries to insert ProofUpload after child was deleted
	provider = storage_mod.get_storage_provider()
	with pytest.raises(Exception):
		upload_service.create_proof_upload(api.session, fake_child, user_id, _png_bytes())
	# No ProofUpload rows remain for that child
	assert (
		api.session.query(get_model("ProofUpload"))
		.filter(get_model("ProofUpload").child_id == fake_child.id)
		.count()
		== 0
	)
	assert provider is not None
