"""
GET /stalls — full-text search, proximity, open_now, dietary, and ratings.
"""

import json
import math
from datetime import datetime, timezone, timedelta
from fastapi import APIRouter, Query, HTTPException
from pydantic import BaseModel, Field
import sys, os
sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))
from db import get_conn, get_last_updated
from models import ListResponse, DetailResponse

router = APIRouter(prefix="/stalls", tags=["Stalls"])

_SG_TZ = timezone(timedelta(hours=8))
_DAY_MAP = {
    'mon': 0, 'tue': 1, 'wed': 2, 'thu': 3, 'fri': 4, 'sat': 5, 'sun': 6,
    'monday': 0, 'tuesday': 1, 'wednesday': 2, 'thursday': 3, 'friday': 4,
    'saturday': 5, 'sunday': 6,
}
_VALID_REACTIONS = {"queue_worth_it", "cheap_good", "clean_stall", "long_wait"}


def haversine_km(lat1, lng1, lat2, lng2) -> float:
    R = 6371
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi, dlng = math.radians(lat2 - lat1), math.radians(lng2 - lng1)
    a = math.sin(dphi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlng / 2) ** 2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def _parse_mins(s: str) -> int | None:
    try:
        h, m = map(int, s.strip().split(':'))
        return h * 60 + m
    except Exception:
        return None


def is_open_now(opening_hours) -> bool | None:
    """True = open, False = closed, None = hours unknown."""
    if not opening_hours:
        return None
    now = datetime.now(_SG_TZ)
    today_idx = now.weekday()   # Mon=0 … Sun=6
    cur = now.hour * 60 + now.minute

    if isinstance(opening_hours, str):
        oh = opening_hours.strip().lower()
        if 'closed' in oh:
            return False
        parts = oh.replace('–', '-').split('-')
        if len(parts) >= 2:
            o, c = _parse_mins(parts[0]), _parse_mins(parts[-1])
            if o is not None and c is not None:
                return o <= cur <= c if c > o else (cur >= o or cur <= c)
        return None

    if not isinstance(opening_hours, dict):
        return None

    for key, val in opening_hours.items():
        key_l = key.lower().strip()
        days: set[int] = set()

        if any(x in key_l for x in ('daily', 'everyday', 'mon-sun', 'all')):
            days = set(range(7))
        elif '-' in key_l:
            segs = [s.strip()[:3] for s in key_l.split('-')]
            if len(segs) == 2:
                s_d, e_d = _DAY_MAP.get(segs[0]), _DAY_MAP.get(segs[1])
                if s_d is not None and e_d is not None:
                    days = (set(range(s_d, e_d + 1)) if e_d >= s_d
                            else set(range(s_d, 7)) | set(range(0, e_d + 1)))
        else:
            d = _DAY_MAP.get(key_l[:3])
            if d is not None:
                days = {d}

        if today_idx not in days:
            continue

        if isinstance(val, str):
            val_l = val.lower()
            if 'closed' in val_l:
                return False
            parts = val.replace('–', '-').split('-')
            if len(parts) >= 2:
                o, c = _parse_mins(parts[0]), _parse_mins(parts[-1])
                if o is not None and c is not None:
                    return o <= cur <= c if c > o else (cur >= o or cur <= c)

    return False


def row_to_stall(row, centre_name=None, avg_rating=None, rating_count=0) -> dict:
    hours = row["opening_hours"]
    if hours:
        try:
            hours = json.loads(hours)
        except Exception:
            pass
    d = {
        "id": row["id"],
        "name": row["name"],
        "licensee_name": row["licensee_name"],
        "unit_no": row["unit_no"],
        "cuisine_type": row["cuisine_type"],
        "opening_hours": hours,
        "is_open_now": is_open_now(hours),
        "lat": row["lat"],
        "lng": row["lng"],
        "safe_grade": row["safe_grade"],
        "licence_no": row["licence_no"],
        "completeness_score": row["completeness_score"] or 0,
        "dietary_tags": row["dietary_tags"] or "",
        "avg_rating": avg_rating,
        "rating_count": rating_count or 0,
    }
    if centre_name is not None:
        d["centre_name"] = centre_name
        d["hawker_centre_id"] = row["hawker_centre_id"]
    return d


@router.get("", response_model=ListResponse)
def search_stalls(
    q: str | None = Query(None),
    cuisine: str | None = Query(None),
    safe_grade: str | None = Query(None),
    dietary: str | None = Query(None, description="halal | vegetarian | vegan | no_pork"),
    open_now: bool | None = Query(None, description="Filter to currently open stalls"),
    lat: float | None = Query(None),
    lng: float | None = Query(None),
    radius_km: float = Query(2.0),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=100),
):
    conn = get_conn()
    where, params = ["1=1"], []

    if q:
        if " " in q.strip():
            where.append("s.id IN (SELECT rowid FROM stalls_fts WHERE stalls_fts MATCH ?)")
            params.append(q.strip() + "*")
        else:
            where.append("s.name LIKE ?")
            params.append(f"%{q}%")
    if cuisine:
        where.append("s.cuisine_type=?")
        params.append(cuisine.upper())
    if safe_grade:
        where.append("s.safe_grade=?")
        params.append(safe_grade)
    if dietary:
        where.append("(',' || COALESCE(s.dietary_tags,'') || ',') LIKE ?")
        params.append(f"%,{dietary.lower()},%")

    where_clause = " AND ".join(where)
    rows = conn.execute(
        f"""SELECT s.id, s.name, s.licensee_name, s.unit_no, s.cuisine_type,
                   s.opening_hours, s.lat, s.lng, s.safe_grade, s.licence_no,
                   s.completeness_score, s.hawker_centre_id, s.dietary_tags,
                   hc.name as centre_name,
                   AVG(sr.rating) as avg_rating,
                   COUNT(sr.id) as rating_count
            FROM stalls s
            LEFT JOIN hawker_centres hc ON s.hawker_centre_id = hc.id
            LEFT JOIN stall_ratings sr ON s.id = sr.stall_id
            WHERE {where_clause}
            GROUP BY s.id
            ORDER BY s.completeness_score DESC, s.name""",
        params,
    ).fetchall()

    stalls = [
        row_to_stall(r, r["centre_name"],
                     avg_rating=round(r["avg_rating"], 1) if r["avg_rating"] else None,
                     rating_count=r["rating_count"])
        for r in rows
    ]

    if lat is not None and lng is not None:
        stalls = [
            s for s in stalls
            if s["lat"] and s["lng"] and haversine_km(lat, lng, s["lat"], s["lng"]) <= radius_km
        ]
        stalls.sort(key=lambda s: haversine_km(lat, lng, s["lat"], s["lng"]))

    if open_now is True:
        stalls = [s for s in stalls if s["is_open_now"] is True]
    elif open_now is False:
        stalls = [s for s in stalls if s["is_open_now"] is False]

    total = len(stalls)
    data = stalls[(page - 1) * limit: page * limit]
    conn.close()
    return {"data": data, "meta": {"total": total, "page": page, "limit": limit,
                                    "last_updated": get_last_updated()}}


@router.get("/{stall_id}", response_model=DetailResponse)
def get_stall(stall_id: int):
    conn = get_conn()
    row = conn.execute(
        """SELECT s.id, s.name, s.licensee_name, s.unit_no, s.cuisine_type,
                  s.opening_hours, s.lat, s.lng, s.safe_grade, s.licence_no,
                  s.completeness_score, s.hawker_centre_id, s.dietary_tags,
                  hc.name as centre_name, hc.address as centre_address, hc.postal_code,
                  AVG(sr.rating) as avg_rating, COUNT(sr.id) as rating_count
           FROM stalls s
           LEFT JOIN hawker_centres hc ON s.hawker_centre_id = hc.id
           LEFT JOIN stall_ratings sr ON s.id = sr.stall_id
           WHERE s.id=?
           GROUP BY s.id""",
        (stall_id,),
    ).fetchone()
    if not row:
        conn.close()
        raise HTTPException(status_code=404, detail="Stall not found")

    reaction_rows = conn.execute(
        "SELECT reactions FROM stall_ratings WHERE stall_id=? AND reactions IS NOT NULL",
        (stall_id,),
    ).fetchall()
    reaction_counts: dict[str, int] = {}
    for r in reaction_rows:
        try:
            for rx in (json.loads(r["reactions"]) or []):
                reaction_counts[rx] = reaction_counts.get(rx, 0) + 1
        except Exception:
            pass

    data = row_to_stall(row, row["centre_name"],
                        avg_rating=round(row["avg_rating"], 1) if row["avg_rating"] else None,
                        rating_count=row["rating_count"])
    data["centre_address"] = row["centre_address"]
    data["postal_code"] = row["postal_code"]
    data["reactions"] = reaction_counts
    conn.close()
    return {"data": data}


# ── Ratings ────────────────────────────────────────────────────────────────────

class RatingSubmit(BaseModel):
    device_id: str = Field(..., min_length=8, max_length=64)
    rating: int = Field(..., ge=1, le=5)
    reactions: list[str] = Field(default_factory=list)


@router.get("/{stall_id}/ratings")
def get_ratings(stall_id: int):
    conn = get_conn()
    agg = conn.execute(
        "SELECT AVG(rating) as avg, COUNT(*) as cnt FROM stall_ratings WHERE stall_id=?",
        (stall_id,),
    ).fetchone()
    reaction_rows = conn.execute(
        "SELECT reactions FROM stall_ratings WHERE stall_id=?", (stall_id,)
    ).fetchall()
    reaction_counts: dict[str, int] = {}
    for r in reaction_rows:
        try:
            for rx in (json.loads(r["reactions"] or "[]") or []):
                reaction_counts[rx] = reaction_counts.get(rx, 0) + 1
        except Exception:
            pass
    conn.close()
    return {"data": {
        "stall_id": stall_id,
        "avg_rating": round(agg["avg"] or 0, 1),
        "count": agg["cnt"] or 0,
        "reactions": reaction_counts,
    }}


@router.post("/{stall_id}/ratings")
def submit_rating(stall_id: int, body: RatingSubmit):
    conn = get_conn()
    if not conn.execute("SELECT 1 FROM stalls WHERE id=?", (stall_id,)).fetchone():
        conn.close()
        raise HTTPException(status_code=404, detail="Stall not found")
    valid_reactions = [r for r in body.reactions if r in _VALID_REACTIONS]
    conn.execute(
        """INSERT INTO stall_ratings (stall_id, device_id, rating, reactions)
           VALUES (?, ?, ?, ?)
           ON CONFLICT(stall_id, device_id) DO UPDATE
           SET rating=excluded.rating, reactions=excluded.reactions,
               created_at=datetime('now')""",
        (stall_id, body.device_id, body.rating, json.dumps(valid_reactions)),
    )
    conn.commit()
    agg = conn.execute(
        "SELECT AVG(rating) as avg, COUNT(*) as cnt FROM stall_ratings WHERE stall_id=?",
        (stall_id,),
    ).fetchone()
    conn.close()
    return {"data": {
        "stall_id": stall_id,
        "avg_rating": round(agg["avg"] or 0, 1),
        "count": agg["cnt"] or 0,
    }}


# ── Photos ─────────────────────────────────────────────────────────────────────

class PhotoSubmit(BaseModel):
    device_id: str = Field(..., min_length=8, max_length=64)
    photo_url: str = Field(..., min_length=10, max_length=512)
    caption: str | None = Field(None, max_length=120)


@router.get("/{stall_id}/photos")
def get_photos(stall_id: int):
    conn = get_conn()
    rows = conn.execute(
        """SELECT id, photo_url, caption, created_at
           FROM stall_photos WHERE stall_id=? AND approved=1
           ORDER BY created_at DESC LIMIT 20""",
        (stall_id,),
    ).fetchall()
    conn.close()
    return {"data": [dict(r) for r in rows]}


@router.post("/{stall_id}/photos")
def submit_photo(stall_id: int, body: PhotoSubmit):
    if not body.photo_url.startswith(("http://", "https://")):
        raise HTTPException(status_code=422, detail="photo_url must be a valid http/https URL")
    conn = get_conn()
    if not conn.execute("SELECT 1 FROM stalls WHERE id=?", (stall_id,)).fetchone():
        conn.close()
        raise HTTPException(status_code=404, detail="Stall not found")
    conn.execute(
        "INSERT INTO stall_photos (stall_id, photo_url, caption, device_id) VALUES (?, ?, ?, ?)",
        (stall_id, body.photo_url, body.caption, body.device_id),
    )
    conn.commit()
    conn.close()
    return {"data": {"message": "Photo submitted for review. It will appear once approved."}}


# ── Dishes / price tagging ─────────────────────────────────────────────────────

class DishSubmit(BaseModel):
    device_id: str = Field(..., min_length=8, max_length=64)
    dish_name: str = Field(..., min_length=2, max_length=80)
    price_sgd: float = Field(..., ge=0.5, le=100.0)


@router.get("/{stall_id}/dishes")
def get_dishes(stall_id: int):
    conn = get_conn()
    rows = conn.execute(
        """SELECT id, dish_name, price_sgd, upvotes, created_at
           FROM stall_dishes WHERE stall_id=?
           ORDER BY upvotes DESC, created_at DESC""",
        (stall_id,),
    ).fetchall()
    conn.close()
    return {"data": [dict(r) for r in rows]}


@router.post("/{stall_id}/dishes")
def submit_dish(stall_id: int, body: DishSubmit):
    conn = get_conn()
    if not conn.execute("SELECT 1 FROM stalls WHERE id=?", (stall_id,)).fetchone():
        conn.close()
        raise HTTPException(status_code=404, detail="Stall not found")
    conn.execute(
        "INSERT INTO stall_dishes (stall_id, dish_name, price_sgd, device_id) VALUES (?, ?, ?, ?)",
        (stall_id, body.dish_name.strip(), round(body.price_sgd, 2), body.device_id),
    )
    conn.commit()
    conn.close()
    return {"data": {"message": "Dish price added. Thanks for contributing!"}}


@router.post("/{stall_id}/dishes/{dish_id}/upvote")
def upvote_dish(stall_id: int, dish_id: int):
    conn = get_conn()
    updated = conn.execute(
        "UPDATE stall_dishes SET upvotes=upvotes+1 WHERE id=? AND stall_id=?",
        (dish_id, stall_id),
    ).rowcount
    conn.commit()
    conn.close()
    if not updated:
        raise HTTPException(status_code=404, detail="Dish not found")
    return {"data": {"message": "Upvoted"}}
