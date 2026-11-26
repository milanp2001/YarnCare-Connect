"""YarnCare Connect prototype backend.

Roles: patient (or family), interpreter, staff.
The service stores the patient's own audio and details, lets an interpreter write
an English record, and lets staff read the interpreter-written record.
It does no speech recognition, translation or diagnosis.
"""
import hashlib
import hmac
import os
import secrets
import sqlite3
import uuid
from contextlib import asynccontextmanager, contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional

from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse
from pydantic import BaseModel

ROLES = {"patient", "interpreter", "staff"}
MAX_AUDIO_BYTES = 10 * 1024 * 1024  # 10 MB


def db_path() -> str:
    return os.environ.get("YARNCARE_DB", "yarncare.db")


def upload_dir() -> Path:
    path = Path(os.environ.get("YARNCARE_UPLOADS", "uploads"))
    path.mkdir(parents=True, exist_ok=True)
    return path


def invite_code() -> str:
    # Prototype only. A real system would use proper staff onboarding.
    return os.environ.get("YARNCARE_INVITE_CODE", "demo-invite")


@contextmanager
def conn():
    connection = sqlite3.connect(db_path())
    connection.row_factory = sqlite3.Row
    try:
        yield connection
        connection.commit()
    finally:
        connection.close()


def now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def init_db() -> None:
    with conn() as c:
        c.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                username TEXT UNIQUE NOT NULL,
                password_hash TEXT NOT NULL,
                role TEXT NOT NULL,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS sessions (
                token TEXT PRIMARY KEY,
                user_id INTEGER NOT NULL,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS requests (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                patient_id INTEGER NOT NULL,
                patient_name TEXT NOT NULL,
                details TEXT NOT NULL,
                language_note TEXT,
                consent INTEGER NOT NULL,
                status TEXT NOT NULL,
                audio_file TEXT,
                english_record TEXT,
                interpreter_id INTEGER,
                interpreter_name_role TEXT,
                created_at TEXT NOT NULL,
                recorded_at TEXT
            );
            CREATE TABLE IF NOT EXISTS audit (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                at TEXT NOT NULL,
                user_id INTEGER,
                action TEXT NOT NULL,
                request_id INTEGER
            );
            """
        )
        # Older databases do not have the audio type column yet.
        columns = [row["name"] for row in c.execute("PRAGMA table_info(requests)")]
        if "audio_type" not in columns:
            c.execute("ALTER TABLE requests ADD COLUMN audio_type TEXT")


@asynccontextmanager
async def lifespan(_app: FastAPI):
    init_db()
    yield


app = FastAPI(title="YarnCare Connect API", lifespan=lifespan)

# Prototype only: lets the Flutter web app in a browser call this service.
# A real deployment would list the exact allowed origins.
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])


# ---------- passwords and sessions ----------
def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, 200_000)
    return salt.hex() + "$" + digest.hex()


def verify_password(password: str, stored: str) -> bool:
    salt_hex, digest_hex = stored.split("$")
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt_hex), 200_000)
    return hmac.compare_digest(digest.hex(), digest_hex)


def audit(c: sqlite3.Connection, user_id: Optional[int], action: str, request_id: Optional[int] = None) -> None:
    c.execute(
        "INSERT INTO audit (at, user_id, action, request_id) VALUES (?, ?, ?, ?)",
        (now(), user_id, action, request_id),
    )


def current_user(authorization: Optional[str] = Header(None)) -> dict:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Sign in first")
    token = authorization.removeprefix("Bearer ").strip()
    with conn() as c:
        row = c.execute(
            "SELECT users.id, users.username, users.role FROM sessions "
            "JOIN users ON users.id = sessions.user_id WHERE sessions.token = ?",
            (token,),
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=401, detail="Sign in first")
    return dict(row)


def require_role(user: dict, *roles: str) -> None:
    if user["role"] not in roles:
        raise HTTPException(status_code=403, detail="Your role cannot do this")


# ---------- models ----------
class RegisterIn(BaseModel):
    username: str
    password: str
    role: str
    invite_code: Optional[str] = None


class LoginIn(BaseModel):
    username: str
    password: str


class RecordIn(BaseModel):
    english_record: str
    interpreter_name_role: str
    confirmed: bool


# ---------- helpers ----------
def view(row: sqlite3.Row) -> dict:
    """Shape a request row for the API, with the labels the design requires."""
    data = {
        "id": row["id"],
        "patient_name": row["patient_name"],
        "details": row["details"],
        "language_note": row["language_note"],
        "status": row["status"],
        "has_audio": row["audio_file"] is not None,
        "audio_label": "Patient's own words. Not translated.",
        "created_at": row["created_at"],
    }
    if row["status"] == "recorded":
        data["english_record"] = row["english_record"]
        data["record_label"] = "Interpreter-written. Confirmed by " + row["interpreter_name_role"]
        data["recorded_at"] = row["recorded_at"]
    return data


def can_see(user: dict, row: sqlite3.Row) -> bool:
    if user["role"] == "patient":
        return row["patient_id"] == user["id"]
    if user["role"] == "interpreter":
        return row["status"] == "waiting" or row["interpreter_id"] == user["id"]
    return row["status"] == "recorded"  # staff


def get_row_or_error(c: sqlite3.Connection, user: dict, request_id: int) -> sqlite3.Row:
    row = c.execute("SELECT * FROM requests WHERE id = ?", (request_id,)).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="Request not found")
    if not can_see(user, row):
        raise HTTPException(status_code=403, detail="Your role cannot see this request")
    return row


# ---------- routes ----------
@app.get("/health")
def health() -> dict:
    return {"status": "ok"}


@app.post("/register", status_code=201)
def register(body: RegisterIn) -> dict:
    if body.role not in ROLES:
        raise HTTPException(status_code=400, detail="Unknown role")
    if len(body.password) < 8:
        raise HTTPException(status_code=400, detail="Password must be at least 8 characters")
    if body.role != "patient" and body.invite_code != invite_code():
        raise HTTPException(status_code=403, detail="Interpreter and staff accounts need an invite code")
    with conn() as c:
        try:
            cur = c.execute(
                "INSERT INTO users (username, password_hash, role, created_at) VALUES (?, ?, ?, ?)",
                (body.username.strip(), hash_password(body.password), body.role, now()),
            )
        except sqlite3.IntegrityError:
            raise HTTPException(status_code=409, detail="That username is taken")
        audit(c, cur.lastrowid, "register")
    return {"username": body.username.strip(), "role": body.role}


@app.post("/login")
def login(body: LoginIn) -> dict:
    with conn() as c:
        row = c.execute("SELECT * FROM users WHERE username = ?", (body.username.strip(),)).fetchone()
        if row is None or not verify_password(body.password, row["password_hash"]):
            raise HTTPException(status_code=401, detail="Wrong username or password")
        token = secrets.token_urlsafe(32)
        c.execute(
            "INSERT INTO sessions (token, user_id, created_at) VALUES (?, ?, ?)",
            (token, row["id"], now()),
        )
        audit(c, row["id"], "login")
    return {"token": token, "role": row["role"]}


@app.post("/requests", status_code=201)
async def create_request(
    patient_name: str = Form(...),
    details: str = Form(...),
    consent: bool = Form(...),
    language_note: Optional[str] = Form(None),
    audio_type: Optional[str] = Form(None),
    audio: Optional[UploadFile] = File(None),
    user: dict = Depends(current_user),
) -> dict:
    require_role(user, "patient")
    if not consent:
        raise HTTPException(status_code=400, detail="Consent is needed to save the recording and details")
    audio_name = None
    if audio is not None and audio.filename:
        data = await audio.read()
        if len(data) > MAX_AUDIO_BYTES:
            raise HTTPException(status_code=413, detail="Audio is too large")
        audio_name = uuid.uuid4().hex + ".bin"
        (upload_dir() / audio_name).write_bytes(data)
    stored_type = (audio_type or audio.content_type or "application/octet-stream") if audio_name else None
    with conn() as c:
        cur = c.execute(
            "INSERT INTO requests (patient_id, patient_name, details, language_note, consent, status, "
            "audio_file, audio_type, created_at) VALUES (?, ?, ?, ?, 1, 'waiting', ?, ?, ?)",
            (user["id"], patient_name.strip(), details.strip(), language_note, audio_name, stored_type, now()),
        )
        audit(c, user["id"], "create_request", cur.lastrowid)
    return {"id": cur.lastrowid, "status": "waiting"}


@app.get("/requests")
def list_requests(user: dict = Depends(current_user)) -> list:
    with conn() as c:
        if user["role"] == "patient":
            rows = c.execute("SELECT * FROM requests WHERE patient_id = ? ORDER BY id", (user["id"],)).fetchall()
        elif user["role"] == "interpreter":
            rows = c.execute(
                "SELECT * FROM requests WHERE status = 'waiting' OR interpreter_id = ? ORDER BY id",
                (user["id"],),
            ).fetchall()
        else:
            rows = c.execute("SELECT * FROM requests WHERE status = 'recorded' ORDER BY id").fetchall()
    return [view(r) for r in rows]


@app.get("/requests/{request_id}")
def get_request(request_id: int, user: dict = Depends(current_user)) -> dict:
    with conn() as c:
        row = get_row_or_error(c, user, request_id)
        audit(c, user["id"], "view_request", request_id)
    return view(row)


@app.get("/requests/{request_id}/audio")
def get_audio(request_id: int, user: dict = Depends(current_user)):
    with conn() as c:
        row = get_row_or_error(c, user, request_id)
        audit(c, user["id"], "play_audio", request_id)
    if row["audio_file"] is None:
        raise HTTPException(status_code=404, detail="No audio for this request")
    return FileResponse(upload_dir() / row["audio_file"], media_type=row["audio_type"] or "application/octet-stream")


@app.post("/requests/{request_id}/record")
def write_record(request_id: int, body: RecordIn, user: dict = Depends(current_user)) -> dict:
    require_role(user, "interpreter")
    if not body.confirmed:
        raise HTTPException(status_code=400, detail="Confirm that the record matches what the patient said")
    if not body.english_record.strip() or not body.interpreter_name_role.strip():
        raise HTTPException(status_code=400, detail="Write the record and add your name and role")
    with conn() as c:
        row = get_row_or_error(c, user, request_id)
        if row["status"] != "waiting":
            raise HTTPException(status_code=409, detail="This request already has a record")
        c.execute(
            "UPDATE requests SET status = 'recorded', english_record = ?, interpreter_id = ?, "
            "interpreter_name_role = ?, recorded_at = ? WHERE id = ?",
            (body.english_record.strip(), user["id"], body.interpreter_name_role.strip(), now(), request_id),
        )
        audit(c, user["id"], "write_record", request_id)
    return {"id": request_id, "status": "recorded"}


@app.delete("/requests/{request_id}")
def delete_request(request_id: int, user: dict = Depends(current_user)) -> dict:
    require_role(user, "patient")
    with conn() as c:
        row = get_row_or_error(c, user, request_id)
        if row["audio_file"]:
            (upload_dir() / row["audio_file"]).unlink(missing_ok=True)
        c.execute("DELETE FROM requests WHERE id = ?", (request_id,))
        audit(c, user["id"], "delete_request", request_id)
    return {"deleted": request_id}
