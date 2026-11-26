import os
import tempfile
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

INVITE = "demo-invite"


@pytest.fixture()
def client(monkeypatch):
    with tempfile.TemporaryDirectory() as tmp:
        monkeypatch.setenv("YARNCARE_DB", os.path.join(tmp, "test.db"))
        monkeypatch.setenv("YARNCARE_UPLOADS", os.path.join(tmp, "uploads"))
        monkeypatch.setenv("YARNCARE_INVITE_CODE", INVITE)
        from main import app

        with TestClient(app) as test_client:
            test_client.tmp = tmp
            yield test_client


def make_user(client, name, role):
    body = {"username": name, "password": "password123", "role": role}
    if role != "patient":
        body["invite_code"] = INVITE
    assert client.post("/register", json=body).status_code == 201
    token = client.post("/login", json={"username": name, "password": "password123"}).json()["token"]
    return {"Authorization": f"Bearer {token}"}


def submit(client, headers, with_audio=True):
    files = {"audio": ("note.m4a", b"fake audio bytes", "audio/mp4")} if with_audio else None
    data = {"patient_name": "Test Patient", "details": "Arrived with a sore arm", "consent": "true"}
    return client.post("/requests", data=data, files=files, headers=headers)


# Role and access tests (1 to 10)
def test_01_wrong_password_is_rejected(client):
    make_user(client, "p1", "patient")
    resp = client.post("/login", json={"username": "p1", "password": "not-the-password"})
    assert resp.status_code == 401


def test_02_interpreter_account_needs_invite_code(client):
    body = {"username": "i1", "password": "password123", "role": "interpreter"}
    assert client.post("/register", json=body).status_code == 403


def test_03_request_needs_sign_in(client):
    resp = client.post("/requests", data={"patient_name": "x", "details": "y", "consent": "true"})
    assert resp.status_code == 401


def test_04_request_needs_consent(client):
    patient = make_user(client, "p1", "patient")
    data = {"patient_name": "Test", "details": "Sore arm", "consent": "false"}
    assert client.post("/requests", data=data, headers=patient).status_code == 400


def test_05_patient_cannot_see_another_patients_request(client):
    p1 = make_user(client, "p1", "patient")
    p2 = make_user(client, "p2", "patient")
    request_id = submit(client, p1).json()["id"]
    assert client.get(f"/requests/{request_id}", headers=p2).status_code == 403
    assert client.get("/requests", headers=p2).json() == []


def test_06_patient_cannot_write_an_interpreter_record(client):
    p1 = make_user(client, "p1", "patient")
    request_id = submit(client, p1).json()["id"]
    body = {"english_record": "x", "interpreter_name_role": "y", "confirmed": True}
    assert client.post(f"/requests/{request_id}/record", json=body, headers=p1).status_code == 403


def test_07_staff_cannot_see_waiting_requests(client):
    p1 = make_user(client, "p1", "patient")
    staff = make_user(client, "s1", "staff")
    request_id = submit(client, p1).json()["id"]
    assert client.get(f"/requests/{request_id}", headers=staff).status_code == 403
    assert client.get("/requests", headers=staff).json() == []


def test_08_interpreter_record_needs_confirmation(client):
    p1 = make_user(client, "p1", "patient")
    interp = make_user(client, "i1", "interpreter")
    request_id = submit(client, p1).json()["id"]
    body = {"english_record": "Sore arm for two days", "interpreter_name_role": "A. Smith, interpreter", "confirmed": False}
    assert client.post(f"/requests/{request_id}/record", json=body, headers=interp).status_code == 400


def test_09_full_journey_and_labels(client):
    p1 = make_user(client, "p1", "patient")
    interp = make_user(client, "i1", "interpreter")
    staff = make_user(client, "s1", "staff")
    request_id = submit(client, p1).json()["id"]

    queue = client.get("/requests", headers=interp).json()
    assert [r["id"] for r in queue] == [request_id]
    assert queue[0]["audio_label"].endswith("Not translated.")
    assert client.get(f"/requests/{request_id}/audio", headers=interp).status_code == 200

    body = {"english_record": "Sore arm for two days", "interpreter_name_role": "A. Smith, interpreter", "confirmed": True}
    assert client.post(f"/requests/{request_id}/record", json=body, headers=interp).status_code == 200

    seen = client.get(f"/requests/{request_id}", headers=staff).json()
    assert seen["english_record"] == "Sore arm for two days"
    assert seen["record_label"].startswith("Interpreter-written")


def test_10_patient_delete_removes_request_and_audio(client):
    p1 = make_user(client, "p1", "patient")
    request_id = submit(client, p1).json()["id"]
    uploads = Path(client.tmp) / "uploads"
    assert len(list(uploads.iterdir())) == 1

    assert client.delete(f"/requests/{request_id}", headers=p1).status_code == 200
    assert client.get(f"/requests/{request_id}", headers=p1).status_code == 404
    assert list(uploads.iterdir()) == []


def test_11_audio_keeps_its_type_for_playback(client):
    p1 = make_user(client, "p1", "patient")
    interp = make_user(client, "i1", "interpreter")
    data = {"patient_name": "Test Patient", "details": "Sore arm", "consent": "true", "audio_type": "audio/webm"}
    files = {"audio": ("note.webm", b"fake audio bytes", "application/octet-stream")}
    request_id = client.post("/requests", data=data, files=files, headers=p1).json()["id"]
    resp = client.get(f"/requests/{request_id}/audio", headers=interp)
    assert resp.status_code == 200
    assert resp.headers["content-type"].startswith("audio/webm")
    assert resp.content == b"fake audio bytes"
