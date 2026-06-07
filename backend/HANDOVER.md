# SG Hawker — Project Handover

**Date:** 2026-06-07  
**Status:** Feature-complete (10 items). One pending data task: Google Places opening-hours enrichment.

---

## Project Layout

| Path | Description |
|------|-------------|
| `C:\Users\weeli\OneDrive\Desktop\sg-hawker-api\` | FastAPI backend + SQLite database |
| `C:\Users\weeli\OneDrive\Desktop\sg_hawker_app\` | Flutter 3.44.1 web frontend |

---

## How to Run

### Backend
```powershell
cd C:\Users\weeli\OneDrive\Desktop\sg-hawker-api
uvicorn main:app --reload --port 8000
```
API base: `http://localhost:8000`  
Docs: `http://localhost:8000/docs`

### Frontend
```powershell
cd C:\Users\weeli\OneDrive\Desktop\sg_hawker_app
C:\dev\flutter\bin\flutter.bat run -d chrome --web-port 3000
```
App URL: `http://localhost:3000`

---

## Architecture

```
Flutter Web (Chrome :3000)
        │  HTTP (ApiService)
        ▼
FastAPI (:8000)
  ├── routers/centres.py   — hawker centre list, detail, cuisine filter
  ├── routers/stalls.py    — stall search, ratings, photos, dishes
  ├── routers/admin.py     — admin panel
  └── routers/contributions.py
        │
        ▼
SQLite  hawker.db  (WAL mode)
```

**Flutter services:**
- `ApiService` — all HTTP calls, exposes typed methods
- `SyncService` — offline-first; caches 126 centres locally, 4-hour TTL, haversine filter
- `FavouritesService` — SharedPrefs bookmark store
- `VisitLogService` — SharedPrefs visit history (max 100 entries)
- `CacheService` — SharedPrefs key constants + helpers
- `LocationService` — device GPS

---

## Database — `hawker.db`

| Table | Rows | Notes |
|-------|------|-------|
| `hawker_centres` | 126 | `address`, `lat`, `lng`, `postal_code`, `renovation_status` |
| `stalls` | 9,034 | `opening_hours` TEXT (JSON), `google_place_id`, `dietary_tags`, `completeness_score` |
| `food_establishments` | ~9,034 | Source data from NEA |
| `stall_ratings` | 1 | UNIQUE(stall_id, device_id); `rating` float, `reactions` JSON |
| `stall_photos` | 0 | `approved INTEGER DEFAULT 0`; GET returns only approved=1 |
| `stall_dishes` | 0 | `name`, `price_sgd`, `upvotes` |

**Key stall columns added this session:**
- `dietary_tags TEXT` — JSON array e.g. `["halal","vegetarian"]`
- `google_place_id TEXT` — filled by `enrich_google_places.py`
- `places_failed INTEGER` — set to 1 when Google Places returns ZERO_RESULTS

---

## Features Built (all 10 items)

| # | Feature | Backend | Flutter |
|---|---------|---------|---------|
| 1 | Opening Hours + Open Now filter | `is_open_now()` in `stalls.py` | `SearchScreen` `_openNow` chip |
| 2 | Offline-first sync | `GET /centres` returns all 126 | `SyncService` + haversine |
| 3 | Community ratings + reactions | `GET/POST /stalls/{id}/ratings` | `StallDetailScreen` star rating |
| 4 | Dietary & Halal filter | `?dietary=` param in `/stalls` | `SearchScreen` dropdown chip |
| 5 | Renovation alerts | `renovation_status` on centre | `HomeScreen` orange banner |
| 6 | Stall photos | `GET/POST /stalls/{id}/photos` | `StallDetailScreen` photo scroll |
| 7 | Visit log / check-in | `VisitLogService` (client-side) | `StallDetailScreen` + `SavedScreen` visits tab |
| 8 | Price tagging | `GET/POST /stalls/{id}/dishes` | `StallDetailScreen` dishes card |
| 9 | Map cuisine filter | `?cuisine=` param in `/centres` | `MapScreen` cuisine chips |
| 10 | Stall comparison | — (client-side) | `SearchScreen` long-press → `CompareSheet` |

**Dark mode fix:** `_buildTheme()` in `main.dart` now passes `brightness` to `cardTheme.color` and `chipTheme` — was hardcoded to white, making text invisible.

---

## Key Files

### Backend
```
main.py                       — FastAPI app, CORS (GET+POST), router mounts
routers/stalls.py             — search, ratings, photos, dishes; is_open_now()
routers/centres.py            — list with ?cuisine= filter
hawker.db                     — SQLite database (WAL mode)
migrate_features.py           — adds dietary_tags, stall_ratings table
migrate_features2.py          — adds stall_photos, stall_dishes tables
enrich_stalls.py              — OSM/OneMap enrichment (run once)
enrich_google_places.py       — Google Places enrichment for opening_hours ← PENDING
.env.example                  — template; copy to .env and fill keys
.env                          — NOT committed; create manually (see below)
```

### Flutter
```
lib/main.dart                 — app root, _buildTheme() light+dark
lib/config.dart               — API base URL, cuisine labels
lib/theme/app_colors.dart     — color tokens incl. dark palette
lib/models/stall.dart         — Stall model with isOpenNow, dietaryTags, avgRating
lib/models/centre.dart        — Centre model with toJson()
lib/services/api_service.dart — all HTTP calls
lib/services/sync_service.dart— offline cache + haversine
lib/services/visit_log_service.dart — check-in history
lib/screens/home_screen.dart  — nearby centres + renovation alert banner
lib/screens/search_screen.dart— stall search + compare mode
lib/screens/map_screen.dart   — google maps + cuisine filter
lib/screens/stall_detail_screen.dart — ratings, photos, dishes, hours
lib/screens/saved_screen.dart — bookmarks tab + visits tab
lib/widgets/compare_sheet.dart— side-by-side stall comparison table
lib/widgets/stall_card.dart   — open/closed pill, halal badge, star badge
```

---

## Pending: Google Places Enrichment

**Problem:** 9,018 of 9,034 stalls have `opening_hours = NULL`.  
**Solution:** `enrich_google_places.py` — two-phase, resume-safe.

### Setup
1. Create `.env` in `sg-hawker-api/`:
   ```
   GOOGLE_PLACES_API_KEY=AIzaSy...your-key-here
   ```
   Enable **Places API** in Google Cloud Console for the key.

2. Test with 10 stalls (costs ~$0.22):
   ```powershell
   python enrich_google_places.py --limit 10
   ```

3. Full run (can be interrupted; re-run resumes from where it left off):
   ```powershell
   python enrich_google_places.py
   ```

### Cost estimate
| Phase | Calls | Unit cost | Total |
|-------|-------|-----------|-------|
| Phase 1 — Find Place from Text | 9,018 | $0.005 | ~$45 |
| Phase 2 — Place Details (hours) | ~2,700 (30% est. match) | $0.017 | ~$46 |
| **Total** | | | **~$90** |

### Flags
```
--dry-run        Show what would run; no API calls
--limit N        Process only N stalls per phase (test cheaply)
--skip-find      Skip Phase 1; only fetch details for existing place_ids
--skip-detail    Skip Phase 2; only collect place_ids
--reset-failed   Retry stalls previously marked as not-found
```

---

## Environment Variables (`.env`)

| Key | Used by | Notes |
|-----|---------|-------|
| `GOOGLE_PLACES_API_KEY` | `enrich_google_places.py` | Places API must be enabled |
| `ADMIN_BEARER_TOKEN` | `routers/admin.py` | Change from default `changeme-...` |
| `SENDGRID_API_KEY` | digest emails (not yet wired) | Optional |
| `FOURSQUARE_API_KEY` | `enrich_stalls.py` stub | Optional |

---

## Known Issues / Notes

- `is_open_now()` in `stalls.py` parses opening_hours JSON from Google Places format (`weekday_text` / `periods`). The 16 stalls that already have hours use OSM raw format `{"raw": "...", "source": "osm"}` — the parser handles both.
- `alertService` on TradingView is offline (unrelated to this project).
- `stall_ratings` `device_id` is generated client-side via `dart:math Random.secure()` — not tied to any account, so a user clearing app data gets a new ID.
- Photos submitted via `POST /stalls/{id}/photos` are stored with `approved=0` and not shown until manually approved. No admin UI for this yet.
- Map cuisine filter hits the server (`getCentresByCuisine`) rather than filtering client-side, since the centre model doesn't carry cuisine info.
