"""
Phase 7 — Admin Review Endpoints
GET   /admin/corrections?status=pending
PATCH /admin/corrections/{id}
Protected by bearer token from ADMIN_BEARER_TOKEN env var.
"""

import os
from datetime import datetime, timezone
from fastapi import APIRouter, HTTPException, Depends
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel
import sys
sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))
from db import get_conn
from routers.contributions import ensure_contrib_tables

router = APIRouter(prefix="/admin", tags=["Admin"])
security = HTTPBearer()

NOW = lambda: datetime.now(timezone.utc).astimezone().isoformat()


def verify_admin(creds: HTTPAuthorizationCredentials = Depends(security)):
    token = os.getenv("ADMIN_BEARER_TOKEN", "changeme")
    if creds.credentials != token:
        raise HTTPException(status_code=403, detail="Invalid admin token")
    return creds.credentials


class ReviewRequest(BaseModel):
    status: str        # "approved" or "rejected"
    reviewer_note: str | None = None


@router.get("/corrections", dependencies=[Depends(verify_admin)])
def list_corrections(status: str = "pending"):
    conn = get_conn()
    ensure_contrib_tables(conn)
    rows = conn.execute(
        """SELECT pc.id, pc.stall_id, s.name as stall_name, pc.field,
                  pc.old_value, pc.new_value, pc.source_note,
                  pc.status, pc.created_at
           FROM pending_corrections pc
           LEFT JOIN stalls s ON pc.stall_id = s.id
           WHERE pc.status=? ORDER BY pc.created_at DESC""",
        (status,),
    ).fetchall()
    conn.close()
    return {
        "data": [
            {
                "id": r[0], "stall_id": r[1], "stall_name": r[2],
                "field": r[3], "old_value": r[4], "new_value": r[5],
                "source_note": r[6], "status": r[7], "created_at": r[8],
            }
            for r in rows
        ]
    }


@router.patch("/corrections/{correction_id}", dependencies=[Depends(verify_admin)])
def review_correction(correction_id: int, body: ReviewRequest, token: str = Depends(verify_admin)):
    if body.status not in ("approved", "rejected"):
        raise HTTPException(status_code=400, detail="status must be 'approved' or 'rejected'")

    conn = get_conn()
    ensure_contrib_tables(conn)

    correction = conn.execute(
        "SELECT * FROM pending_corrections WHERE id=?", (correction_id,)
    ).fetchone()
    if not correction:
        conn.close()
        raise HTTPException(status_code=404, detail="Correction not found")

    if correction["status"] != "pending":
        conn.close()
        raise HTTPException(status_code=409, detail=f"Correction already {correction['status']}")

    # Update correction status
    conn.execute(
        """UPDATE pending_corrections
           SET status=?, reviewed_by='admin', reviewer_note=?
           WHERE id=?""",
        (body.status, body.reviewer_note, correction_id),
    )

    if body.status == "approved":
        # Apply the correction to the stalls table
        stall_id = correction["stall_id"]
        field = correction["field"]
        new_value = correction["new_value"]

        old_val = conn.execute(
            f"SELECT {field} FROM stalls WHERE id=?", (stall_id,)
        ).fetchone()
        old_value = old_val[0] if old_val else None

        conn.execute(
            f"UPDATE stalls SET {field}=? WHERE id=?", (new_value, stall_id)
        )

        # Audit log
        conn.execute(
            """INSERT INTO audit_log
               (table_name, record_id, action, old_value, new_value, changed_by, changed_at)
               VALUES ('stalls',?,?,?,?,'admin',?)""",
            (stall_id, f"correction_{field}", str(old_value), new_value, NOW()),
        )

    conn.commit()
    conn.close()
    return {"data": {"message": f"Correction {body.status}", "id": correction_id}}
