"""
Phase 7 — Community Contribution Layer
POST /stalls/{id}/corrections
GET  /stalls/{id}/corrections
POST /stalls/{id}/report_closed
GET  /keys/register
"""

import hashlib
import secrets
import sqlite3
from datetime import datetime, timezone
from fastapi import APIRouter, HTTPException, Header
from pydantic import BaseModel, field_validator
import sys, os
sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))
from db import get_conn

router = APIRouter(tags=["Contributions"])

VALID_FIELDS = {"opening_hours", "name", "cuisine_type", "is_closed"}
NOW = lambda: datetime.now(timezone.utc).astimezone().isoformat()

CONTRIB_DDL = """
CREATE TABLE IF NOT EXISTS pending_corrections (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    stall_id        INTEGER NOT NULL,
    field           TEXT NOT NULL,
    old_value       TEXT,
    new_value       TEXT NOT NULL,
    contributor_key TEXT NOT NULL,
    source_note     TEXT,
    status          TEXT DEFAULT 'pending',
    reviewed_by     TEXT,
    reviewer_note   TEXT,
    created_at      TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS audit_log (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    table_name  TEXT,
    record_id   INTEGER,
    action      TEXT,
    old_value   TEXT,
    new_value   TEXT,
    changed_by  TEXT,
    changed_at  TEXT
);

CREATE TABLE IF NOT EXISTS api_keys (
    key_hash        TEXT PRIMARY KEY,
    email           TEXT NOT NULL UNIQUE,
    tier            TEXT DEFAULT 'free',
    created_at      TEXT NOT NULL,
    last_used       TEXT,
    request_count   INTEGER DEFAULT 0
);

CREATE TABLE IF NOT EXISTS closed_reports (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    stall_id    INTEGER NOT NULL,
    reporter_key TEXT,
    reported_at TEXT NOT NULL
);
"""


def ensure_contrib_tables(conn: sqlite3.Connection):
    conn.executescript(CONTRIB_DDL)
    conn.commit()


def hash_key(raw: str) -> str:
    return hashlib.sha256(raw.encode()).hexdigest()


def verify_key(conn: sqlite3.Connection, raw_key: str) -> bool:
    h = hash_key(raw_key)
    row = conn.execute("SELECT key_hash FROM api_keys WHERE key_hash=?", (h,)).fetchone()
    if row:
        conn.execute(
            "UPDATE api_keys SET last_used=?, request_count=request_count+1 WHERE key_hash=?",
            (NOW(), h),
        )
        conn.commit()
    return row is not None


# ── API key registration ──────────────────────────────────────────────────

class RegisterRequest(BaseModel):
    email: str


@router.post("/keys/register", tags=["Keys"])
def register_key(body: RegisterRequest):
    """Register a free API key with just an email address."""
    conn = get_conn()
    ensure_contrib_tables(conn)

    # Check if email already has a key
    existing = conn.execute("SELECT key_hash FROM api_keys WHERE email=?", (body.email,)).fetchone()
    if existing:
        conn.close()
        raise HTTPException(status_code=409, detail="Email already registered. Check your email for the key.")

    raw_key = secrets.token_urlsafe(32)
    h = hash_key(raw_key)
    conn.execute(
        "INSERT INTO api_keys (key_hash, email, created_at) VALUES (?,?,?)",
        (h, body.email, NOW()),
    )
    conn.commit()
    conn.close()

    return {
        "data": {
            "api_key": raw_key,
            "email": body.email,
            "message": "Keep this key safe — it won't be shown again.",
        }
    }


# ── Corrections ───────────────────────────────────────────────────────────

class CorrectionRequest(BaseModel):
    field: str
    value: str
    source_note: str | None = None

    @field_validator("field")
    @classmethod
    def validate_field(cls, v):
        if v not in VALID_FIELDS:
            raise ValueError(f"field must be one of {sorted(VALID_FIELDS)}")
        return v


@router.post("/stalls/{stall_id}/corrections", tags=["Contributions"])
def submit_correction(
    stall_id: int,
    body: CorrectionRequest,
    x_api_key: str | None = Header(None),
):
    """Submit a correction for a stall. Requires a free API key."""
    if not x_api_key:
        raise HTTPException(status_code=401, detail="X-API-Key header required. Register at /keys/register")

    conn = get_conn()
    ensure_contrib_tables(conn)

    if not verify_key(conn, x_api_key):
        conn.close()
        raise HTTPException(status_code=403, detail="Invalid API key")

    stall = conn.execute("SELECT id FROM stalls WHERE id=?", (stall_id,)).fetchone()
    if not stall:
        conn.close()
        raise HTTPException(status_code=404, detail="Stall not found")

    # Get current value
    old_value = conn.execute(f"SELECT {body.field} FROM stalls WHERE id=?", (stall_id,)).fetchone()
    old_val = old_value[0] if old_value else None

    conn.execute(
        """INSERT INTO pending_corrections
           (stall_id, field, old_value, new_value, contributor_key, source_note, created_at)
           VALUES (?,?,?,?,?,?,?)""",
        (stall_id, body.field, str(old_val) if old_val else None,
         body.value, hash_key(x_api_key), body.source_note, NOW()),
    )
    conn.commit()
    conn.close()

    return {"data": {"message": "Correction submitted for review. Thank you!"}}


@router.get("/stalls/{stall_id}/corrections", tags=["Contributions"])
def get_corrections(stall_id: int):
    """Get all approved corrections for a stall."""
    conn = get_conn()
    ensure_contrib_tables(conn)

    rows = conn.execute(
        """SELECT id, field, old_value, new_value, source_note, created_at
           FROM pending_corrections
           WHERE stall_id=? AND status='approved'
           ORDER BY created_at DESC""",
        (stall_id,),
    ).fetchall()
    conn.close()

    return {
        "data": [
            {
                "id": r[0], "field": r[1], "old_value": r[2],
                "new_value": r[3], "source_note": r[4], "created_at": r[5],
            }
            for r in rows
        ]
    }


# ── Report closed ─────────────────────────────────────────────────────────

@router.post("/stalls/{stall_id}/report_closed", tags=["Contributions"])
def report_closed(
    stall_id: int,
    x_api_key: str | None = Header(None),
):
    """Report a stall as potentially closed. Auto-deactivates after 3 reports in 30 days."""
    conn = get_conn()
    ensure_contrib_tables(conn)

    if x_api_key and not verify_key(conn, x_api_key):
        conn.close()
        raise HTTPException(status_code=403, detail="Invalid API key")

    stall = conn.execute("SELECT id FROM stalls WHERE id=?", (stall_id,)).fetchone()
    if not stall:
        conn.close()
        raise HTTPException(status_code=404, detail="Stall not found")

    conn.execute(
        "INSERT INTO closed_reports (stall_id, reporter_key, reported_at) VALUES (?,?,?)",
        (stall_id, hash_key(x_api_key) if x_api_key else "anonymous", NOW()),
    )

    # Check if 3+ reports in last 30 days
    count = conn.execute(
        """SELECT COUNT(*) FROM closed_reports
           WHERE stall_id=? AND reported_at > datetime('now', '-30 days')""",
        (stall_id,),
    ).fetchone()[0]

    message = "Report recorded. Thank you!"
    if count >= 3:
        # Flag stall for review (no hard delete)
        conn.execute(
            "UPDATE stalls SET safe_grade='REPORTED_CLOSED' WHERE id=?", (stall_id,)
        )
        conn.execute(
            """INSERT INTO audit_log (table_name, record_id, action, old_value, new_value, changed_by, changed_at)
               VALUES ('stalls',?,'auto_flag_closed','active','reported_closed','system',?)""",
            (stall_id, NOW()),
        )
        message = "This stall has been flagged for admin review due to multiple closure reports."

    conn.commit()
    conn.close()
    return {"data": {"message": message, "reports_in_30_days": count}}
