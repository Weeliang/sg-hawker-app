"""
SG Hawker API — Phase 6 REST API Server
Run: uvicorn main:app --reload --port 8000
Docs: http://localhost:8000/docs
"""

import json
from contextlib import asynccontextmanager
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, HTMLResponse

from routers.centres import router as centres_router
from routers.stalls import router as stalls_router
from routers.contributions import router as contributions_router
from routers.admin import router as admin_router
from db import get_conn, get_last_updated

# Optional rate limiting
try:
    from slowapi import Limiter, _rate_limit_exceeded_handler
    from slowapi.util import get_remote_address
    from slowapi.errors import RateLimitExceeded
    limiter = Limiter(key_func=get_remote_address, default_limits=["100/minute"])
    HAS_LIMITER = True
except ImportError:
    HAS_LIMITER = False


@asynccontextmanager
async def lifespan(app: FastAPI):
    # Startup: verify DB connection
    conn = get_conn()
    total = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]
    stalls = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    conn.close()
    print(f"SG Hawker API started | {total} centres | {stalls} stalls")
    yield


app = FastAPI(
    title="SG Hawker API",
    description=(
        "Singapore's missing public API for hawker stall data. "
        "Aggregates NEA, SFA, and enrichment sources into a single queryable API. "
        "Data: NEA Hawker Centres + SFA SAFE grades. "
        "Licence: Singapore Open Data Licence v1.0."
    ),
    version="1.0.0",
    docs_url="/docs",
    redoc_url="/redoc",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["GET", "POST"],
    allow_headers=["*"],
)

if HAS_LIMITER:
    app.state.limiter = limiter
    app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)

app.include_router(centres_router, prefix="/api/v1")
app.include_router(stalls_router, prefix="/api/v1")
app.include_router(contributions_router, prefix="/api/v1")
app.include_router(admin_router, prefix="/api/v1")


@app.get("/api/v1/cuisines", tags=["Meta"])
def list_cuisines():
    """List all canonical cuisine types with stall count."""
    conn = get_conn()
    rows = conn.execute(
        """SELECT cuisine_type, COUNT(*) as count
           FROM stalls WHERE cuisine_type IS NOT NULL
           GROUP BY cuisine_type ORDER BY count DESC"""
    ).fetchall()
    conn.close()
    return {
        "data": [{"cuisine_type": r[0], "count": r[1]} for r in rows],
        "meta": {"total": len(rows)},
    }


@app.get("/api/v1/health", tags=["Meta"])
def health():
    """Returns DB record counts and last ingestion timestamp."""
    conn = get_conn()
    centres = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]
    fes     = conn.execute("SELECT COUNT(*) FROM food_establishments").fetchone()[0]
    stalls  = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    last_upd = get_last_updated()
    conn.close()
    return {
        "data": {
            "status": "ok",
            "hawker_centres": centres,
            "food_establishments": fes,
            "stalls": stalls,
            "last_ingested": last_upd,
        }
    }


@app.get("/api/v1/metrics", tags=["Meta"])
def metrics():
    """Prometheus-format metrics for monitoring."""
    conn = get_conn()
    centres = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]
    stalls  = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    fes     = conn.execute("SELECT COUNT(*) FROM food_establishments").fetchone()[0]
    with_cuisine = conn.execute("SELECT COUNT(*) FROM stalls WHERE cuisine_type IS NOT NULL").fetchone()[0]
    with_grade   = conn.execute(
        "SELECT COUNT(*) FROM stalls WHERE safe_grade NOT IN ('NA','Not Under SAFE','') AND safe_grade IS NOT NULL"
    ).fetchone()[0]
    corrections_pending = 0
    try:
        corrections_pending = conn.execute(
            "SELECT COUNT(*) FROM pending_corrections WHERE status='pending'"
        ).fetchone()[0]
    except Exception:
        pass
    conn.close()

    lines = [
        "# HELP sg_hawker_centres_total Total hawker centres in DB",
        "# TYPE sg_hawker_centres_total gauge",
        f"sg_hawker_centres_total {centres}",
        "# HELP sg_hawker_stalls_total Total stalls in DB after deduplication",
        "# TYPE sg_hawker_stalls_total gauge",
        f"sg_hawker_stalls_total {stalls}",
        "# HELP sg_hawker_food_establishments_total Total raw food establishment records from SFA",
        "# TYPE sg_hawker_food_establishments_total gauge",
        f"sg_hawker_food_establishments_total {fes}",
        "# HELP sg_hawker_stalls_with_cuisine Stalls with cuisine_type set",
        "# TYPE sg_hawker_stalls_with_cuisine gauge",
        f"sg_hawker_stalls_with_cuisine {with_cuisine}",
        "# HELP sg_hawker_stalls_with_safe_grade Stalls with a valid SAFE grade",
        "# TYPE sg_hawker_stalls_with_safe_grade gauge",
        f"sg_hawker_stalls_with_safe_grade {with_grade}",
        "# HELP sg_hawker_corrections_pending Community corrections awaiting review",
        "# TYPE sg_hawker_corrections_pending gauge",
        f"sg_hawker_corrections_pending {corrections_pending}",
    ]
    from fastapi.responses import PlainTextResponse
    return PlainTextResponse("\n".join(lines) + "\n", media_type="text/plain; version=0.0.4")


def _og_html(title: str, description: str, url: str, image: str = "") -> HTMLResponse:
    """Return a minimal HTML page with Open Graph meta tags for WhatsApp/Telegram link previews."""
    img_tag = f'<meta property="og:image" content="{image}" />' if image else ""
    html = f"""<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8" />
  <title>{title}</title>
  <meta property="og:title" content="{title}" />
  <meta property="og:description" content="{description}" />
  <meta property="og:url" content="{url}" />
  <meta property="og:type" content="website" />
  <meta property="og:site_name" content="SG Hawker" />
  {img_tag}
  <meta name="twitter:card" content="summary" />
  <meta name="twitter:title" content="{title}" />
  <meta name="twitter:description" content="{description}" />
  <script>window.location.replace("{url}");</script>
</head>
<body><p>Redirecting… <a href="{url}">Click here</a></p></body>
</html>"""
    return HTMLResponse(content=html)


@app.get("/s/stall/{stall_id}", include_in_schema=False)
def share_stall(stall_id: int, request: Request):
    """Share link with OG tags for WhatsApp / Telegram previews."""
    conn = get_conn()
    row = conn.execute(
        """SELECT s.name, s.cuisine_type, s.safe_grade,
                  h.name as centre_name, h.address
           FROM stalls s LEFT JOIN hawker_centres h ON s.hawker_centre_id = h.id
           WHERE s.id=?""",
        (stall_id,),
    ).fetchone()
    conn.close()
    if not row:
        return HTMLResponse("<h1>Stall not found</h1>", status_code=404)
    parts = [row["name"]]
    if row["centre_name"]:
        parts.append(f"at {row['centre_name']}")
    if row["address"]:
        parts.append(row["address"])
    if row["safe_grade"] and row["safe_grade"] not in ("NA", "Not Under SAFE"):
        parts.append(f"SFA SAFE Grade {row['safe_grade']}")
    description = " · ".join(parts)
    app_url = f"https://sghawker.app/s/stall/{stall_id}"
    return _og_html(title=row["name"], description=description, url=app_url)


@app.get("/s/centre/{centre_id}", include_in_schema=False)
def share_centre(centre_id: int, request: Request):
    """Share link with OG tags for WhatsApp / Telegram previews."""
    conn = get_conn()
    row = conn.execute(
        "SELECT name, address, postal_code, total_stalls FROM hawker_centres WHERE id=?",
        (centre_id,),
    ).fetchone()
    conn.close()
    if not row:
        return HTMLResponse("<h1>Centre not found</h1>", status_code=404)
    addr = row["address"] or ""
    if row["postal_code"]:
        addr += f" S{row['postal_code']}"
    stalls_label = f"{row['total_stalls']} stalls" if row["total_stalls"] else ""
    description = " · ".join(filter(None, [addr, stalls_label]))
    app_url = f"https://sghawker.app/s/centre/{centre_id}"
    return _og_html(title=row["name"], description=description, url=app_url)


@app.get("/", include_in_schema=False)
def root():
    return {
        "name": "SG Hawker API",
        "version": "1.0.0",
        "docs": "/docs",
        "endpoints": [
            "/api/v1/centres",
            "/api/v1/centres/{id}",
            "/api/v1/centres/{id}/stalls",
            "/api/v1/stalls",
            "/api/v1/stalls/{id}",
            "/api/v1/cuisines",
            "/api/v1/health",
        ],
    }
