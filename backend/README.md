# SG Hawker API

Singapore's missing public API for hawker stall data — aggregating NEA, SFA, Google Places, and OpenStreetMap into a single queryable REST API.

## Problem

There is no official public API for individual hawker stall data in Singapore. NEA provides centre-level data (location, total stalls) but no stall names, cuisines, or opening hours. SFA publishes SAFE hygiene grades on their website but with no API. This project builds the missing layer.

## Data Sources

| Source | Data | Licence |
|---|---|---|
| NEA Hawker Centres (`d_bda4baa634dd1cc7a6c7cad5f19e2d68`) | 123 centres — name, lat/lng, address, stall counts, status | Singapore Open Data Licence v1.0 |
| NEA Markets & Centres list (`d_68a42f09f350881996d83f9cd73ab02f`) | 107 centres — type (HC/MHC/MK), owner, stall counts | Singapore Open Data Licence v1.0 |
| SFA SAFE Grades (sfa.gov.sg scrape) | Hygiene grades A/B/C/NEW for 39,000+ food establishments | Singapore Open Data Licence v1.0 |
| Google Places API | Stall names, cuisine types, opening hours, ratings | Google Maps Platform ToS |
| OpenStreetMap Overpass | Stall names, cuisine, opening hours (community) | ODbL |

Attribution: *Contains information from National Environment Agency and Singapore Food Agency datasets accessed via data.gov.sg under the Singapore Open Data Licence v1.0.*

## Project Phases

| Phase | Description | Status |
|---|---|---|
| 1 | Data Audit & Source Mapping | Done |
| 2 | Data Ingestion Pipeline | Done |
| 3 | SFA Hygiene Grade Scraper | Pending |
| 4 | Data Enrichment (Google Places + OSM) | Pending |
| 5 | Data Normalisation & Schema | Pending |
| 6 | REST API Server (FastAPI) | Pending |
| 7 | Community Contribution Layer | Pending |
| 8 | Deployment & Monitoring | Pending |

## Quick Start

```bash
# Install dependencies
pip install -r requirements.txt

# Run initial ingestion (creates hawker.db)
python ingest_govdata.py

# Run daily scheduler (24-hour interval)
python scheduler.py

# Start API server (Phase 6)
uvicorn main:app --reload
```

## Environment Variables

Copy `.env.example` to `.env` and fill in your keys:

```
GOOGLE_PLACES_API_KEY=   # Required for Phase 4
FOURSQUARE_API_KEY=      # Optional Phase 4 enrichment
DISCORD_WEBHOOK_URL=     # Ingestion success/failure alerts
ADMIN_BEARER_TOKEN=      # Phase 7 admin endpoints
SENDGRID_API_KEY=        # Phase 7 weekly digest emails
```

## Key Findings (Phase 1 Gap Analysis)

- **126 hawker centres** ingested from government sources with lat/lng
- **SFA SAFE grades** not available via data.gov.sg API — requires scraping from sfa.gov.sg
- **Stall names, cuisine, opening hours** not in any government dataset — must be enriched via Google Places + OSM
- Join key: 6-digit postal code extracted from address strings

## Roadmap

- Private kopitiams and food courts
- Real-time crowd data
- Nutrition information
- Mobile app
