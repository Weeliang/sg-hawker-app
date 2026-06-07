"""
GET /centres and /centres/{id} endpoints.
"""

import json
import math
from typing import Annotated
from fastapi import APIRouter, Query, HTTPException
import sys, os
sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))
from db import get_conn, get_last_updated
from models import CentreOut, CentreDetailOut, StallOut, ListResponse, DetailResponse, Meta

router = APIRouter(prefix="/centres", tags=["Centres"])


def haversine_km(lat1, lng1, lat2, lng2) -> float:
    R = 6371
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlng = math.radians(lng2 - lng1)
    a = math.sin(dphi/2)**2 + math.cos(phi1)*math.cos(phi2)*math.sin(dlng/2)**2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1-a))


def row_to_centre(row) -> dict:
    return {
        "id": row["id"], "name": row["name"],
        "address": row["address"], "postal_code": row["postal_code"],
        "lat": row["lat"], "lng": row["lng"],
        "type_of_centre": row["type_of_centre"],
        "total_stalls": row["total_stalls"],
        "status": row["status"],
        "photo_url": row["photo_url"],
        "renovation_status": row["renovation_status"],
        "renovation_expected_reopen": row["renovation_expected_reopen"],
    }


def row_to_stall(row) -> dict:
    hours = row["opening_hours"]
    if hours:
        try:
            hours = json.loads(hours)
        except Exception:
            pass
    return {
        "id": row["id"], "name": row["name"],
        "licensee_name": row["licensee_name"],
        "unit_no": row["unit_no"],
        "cuisine_type": row["cuisine_type"],
        "opening_hours": hours,
        "lat": row["lat"], "lng": row["lng"],
        "safe_grade": row["safe_grade"],
        "licence_no": row["licence_no"],
        "completeness_score": row["completeness_score"] or 0,
    }


@router.get("", response_model=ListResponse)
def list_centres(
    lat: float | None = Query(None, description="Filter by proximity — latitude"),
    lng: float | None = Query(None, description="Filter by proximity — longitude"),
    radius_km: float = Query(5.0, description="Search radius in km (default 5)"),
    type: str | None = Query(None, description="Centre type: HC, MHC, MK"),
    cuisine: str | None = Query(None, description="Only centres that have stalls of this cuisine type"),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=100),
):
    conn = get_conn()
    rows = conn.execute(
        """SELECT id, name, address, postal_code, lat, lng,
                  type_of_centre, total_stalls, status, photo_url,
                  renovation_status, renovation_expected_reopen
           FROM hawker_centres ORDER BY name"""
    ).fetchall()

    centres = [row_to_centre(r) for r in rows]

    # Proximity filter
    if lat is not None and lng is not None:
        centres = [
            c for c in centres
            if c["lat"] and c["lng"] and
               haversine_km(lat, lng, c["lat"], c["lng"]) <= radius_km
        ]
        centres.sort(
            key=lambda c: haversine_km(lat, lng, c["lat"], c["lng"])
        )

    # Type filter
    if type:
        centres = [c for c in centres if c["type_of_centre"] == type.upper()]

    # Cuisine filter — only centres with at least one stall of that cuisine
    if cuisine:
        ids = {r[0] for r in conn.execute(
            "SELECT DISTINCT hawker_centre_id FROM stalls WHERE cuisine_type=?",
            (cuisine.upper(),),
        ).fetchall()}
        centres = [c for c in centres if c["id"] in ids]

    total = len(centres)
    start = (page - 1) * limit
    data = centres[start:start + limit]

    conn.close()
    return {"data": data, "meta": {"total": total, "page": page, "limit": limit, "last_updated": get_last_updated()}}


@router.get("/{centre_id}", response_model=DetailResponse)
def get_centre(centre_id: int):
    conn = get_conn()
    row = conn.execute(
        """SELECT id, name, address, postal_code, lat, lng,
                  type_of_centre, total_stalls, status, photo_url,
                  renovation_status, renovation_expected_reopen
           FROM hawker_centres WHERE id=?""",
        (centre_id,),
    ).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Centre not found")

    centre = row_to_centre(row)

    stall_rows = conn.execute(
        """SELECT id, name, licensee_name, unit_no, cuisine_type,
                  opening_hours, lat, lng, safe_grade, licence_no, completeness_score
           FROM stalls WHERE hawker_centre_id=? ORDER BY unit_no""",
        (centre_id,),
    ).fetchall()

    centre["stalls"] = [row_to_stall(r) for r in stall_rows]
    conn.close()
    return {"data": centre}


@router.get("/{centre_id}/stalls", response_model=ListResponse)
def list_centre_stalls(
    centre_id: int,
    cuisine: str | None = Query(None),
    safe_grade: str | None = Query(None),
    page: int = Query(1, ge=1),
    limit: int = Query(50, ge=1, le=200),
):
    conn = get_conn()

    # Check centre exists
    if not conn.execute("SELECT id FROM hawker_centres WHERE id=?", (centre_id,)).fetchone():
        raise HTTPException(status_code=404, detail="Centre not found")

    where = ["hawker_centre_id=?"]
    params: list = [centre_id]
    if cuisine:
        where.append("cuisine_type=?")
        params.append(cuisine.upper())
    if safe_grade:
        where.append("safe_grade=?")
        params.append(safe_grade.upper())

    where_clause = " AND ".join(where)
    total = conn.execute(f"SELECT COUNT(*) FROM stalls WHERE {where_clause}", params).fetchone()[0]

    offset = (page - 1) * limit
    rows = conn.execute(
        f"""SELECT id, name, licensee_name, unit_no, cuisine_type,
                   opening_hours, lat, lng, safe_grade, licence_no, completeness_score
            FROM stalls WHERE {where_clause}
            ORDER BY unit_no LIMIT ? OFFSET ?""",
        params + [limit, offset],
    ).fetchall()

    conn.close()
    return {"data": [row_to_stall(r) for r in rows],
            "meta": {"total": total, "page": page, "limit": limit, "last_updated": get_last_updated()}}
