"""
Post-normalisation fix:
1. Canonicalise raw OSM cuisine values
2. Run expanded keyword matching against stall names
3. Add FTS5 virtual table for full-text search
"""

import sys
import re
import sqlite3
import logging
from pathlib import Path

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
log = logging.getLogger(__name__)

DB_PATH = Path(__file__).parent / "hawker.db"

# ── OSM raw → canonical map ───────────────────────────────────────────────
OSM_CANONICAL = {
    "chinese": "CHINESE_MIXED",
    "chinese;local": "CHINESE_MIXED",
    "chinese;rice": "CHINESE_MIXED",
    "chinese;noodles": "CHINESE_MIXED",
    "chinese;soup": "CHINESE_MIXED",
    "chinese;rice_noodle": "CHINESE_MIXED",
    "chinese;fujian": "CHINESE_HOKKIEN",
    "asian": "CHINESE_MIXED",
    "asian;barbecue;local": "CHINESE_MIXED",
    "local": "CHINESE_MIXED",
    "malaysian": "MALAY",
    "indonesian": "MALAY",
    "muslim": "MALAY",
    "indian;Muslim": "INDIAN_MIXED",
    "dessert;indian": "INDIAN_MIXED",
    "japanese": "JAPANESE",
    "beef_bowl": "JAPANESE",
    "korean": "KOREAN",
    "burger": "WESTERN",
    "sandwich": "WESTERN",
    "salad": "WESTERN",
    "kebab;turkish": "WESTERN",
    "thai": "CHINESE_MIXED",
    "seafood": "SEAFOOD",
    "juice": "DRINKS_AND_DESSERTS",
    "donut": "DRINKS_AND_DESSERTS",
    "dessert;friture": "DRINKS_AND_DESSERTS",
}

# ── Extended name → cuisine keyword map ──────────────────────────────────
EXTENDED_KEYWORDS = [
    # Drinks / desserts first (high precision)
    ("kopi", "DRINKS_AND_DESSERTS"),
    ("coffee", "DRINKS_AND_DESSERTS"),
    ("teh", "DRINKS_AND_DESSERTS"),
    ("juice", "DRINKS_AND_DESSERTS"),
    ("drink", "DRINKS_AND_DESSERTS"),
    ("bubble tea", "DRINKS_AND_DESSERTS"),
    ("cendol", "DRINKS_AND_DESSERTS"),
    ("ice cream", "DRINKS_AND_DESSERTS"),
    ("dessert", "DRINKS_AND_DESSERTS"),
    ("tau huay", "DRINKS_AND_DESSERTS"),
    ("tofu", "DRINKS_AND_DESSERTS"),
    ("soya bean", "DRINKS_AND_DESSERTS"),
    ("soy bean", "DRINKS_AND_DESSERTS"),
    ("sugarcane", "DRINKS_AND_DESSERTS"),
    ("iced", "DRINKS_AND_DESSERTS"),
    ("tang yuan", "DRINKS_AND_DESSERTS"),
    ("chendol", "DRINKS_AND_DESSERTS"),
    ("grass jelly", "DRINKS_AND_DESSERTS"),
    ("cincau", "DRINKS_AND_DESSERTS"),
    # Seafood
    ("seafood", "SEAFOOD"),
    ("fish", "SEAFOOD"),
    ("prawn", "SEAFOOD"),
    ("crab", "SEAFOOD"),
    ("oyster", "SEAFOOD"),
    ("sotong", "SEAFOOD"),
    ("squid", "SEAFOOD"),
    ("cockle", "SEAFOOD"),
    ("sambal stingray", "SEAFOOD"),
    ("bbq seafood", "SEAFOOD"),
    # Hainanese
    ("chicken rice", "CHINESE_HAINANESE"),
    ("hainanese", "CHINESE_HAINANESE"),
    ("hainan", "CHINESE_HAINANESE"),
    ("pork chop", "CHINESE_HAINANESE"),
    # Hokkien
    ("hokkien", "CHINESE_HOKKIEN"),
    ("char kway teow", "CHINESE_HOKKIEN"),
    ("fried kway teow", "CHINESE_HOKKIEN"),
    ("bak kut teh", "CHINESE_HOKKIEN"),
    ("kway chap", "CHINESE_HOKKIEN"),
    ("oyster omelette", "CHINESE_HOKKIEN"),
    ("orh luak", "CHINESE_HOKKIEN"),
    ("carrot cake", "CHINESE_HOKKIEN"),
    ("chai tow kway", "CHINESE_HOKKIEN"),
    # Cantonese
    ("cantonese", "CHINESE_CANTONESE"),
    ("dim sum", "CHINESE_CANTONESE"),
    ("roasted", "CHINESE_CANTONESE"),
    ("roast duck", "CHINESE_CANTONESE"),
    ("roast pork", "CHINESE_CANTONESE"),
    ("char siu", "CHINESE_CANTONESE"),
    ("siu mei", "CHINESE_CANTONESE"),
    ("congee", "CHINESE_CANTONESE"),
    # Teochew
    ("teochew", "CHINESE_TEOCHEW"),
    ("porridge", "CHINESE_TEOCHEW"),
    ("yong tau foo", "CHINESE_TEOCHEW"),
    ("popiah", "CHINESE_TEOCHEW"),
    ("kueh", "CHINESE_TEOCHEW"),
    # Generic Chinese
    ("wonton", "CHINESE_MIXED"),
    ("dumpling", "CHINESE_MIXED"),
    ("noodle", "CHINESE_MIXED"),
    ("mee", "CHINESE_MIXED"),
    ("kway", "CHINESE_MIXED"),
    ("laksa", "CHINESE_MIXED"),
    ("ban mian", "CHINESE_MIXED"),
    ("lor mee", "CHINESE_MIXED"),
    ("economical", "CHINESE_MIXED"),
    ("economy rice", "CHINESE_MIXED"),
    ("fried rice", "CHINESE_MIXED"),
    ("tze char", "CHINESE_MIXED"),
    ("zhi char", "CHINESE_MIXED"),
    ("zi char", "CHINESE_MIXED"),
    ("soup", "CHINESE_MIXED"),
    ("tang", "CHINESE_MIXED"),
    ("pork rib", "CHINESE_MIXED"),
    ("spare rib", "CHINESE_MIXED"),
    ("claypot", "CHINESE_MIXED"),
    ("hor fun", "CHINESE_MIXED"),
    ("bee hoon", "CHINESE_MIXED"),
    ("bee tai bak", "CHINESE_MIXED"),
    # Malay / Indonesian
    ("malay", "MALAY"),
    ("nasi lemak", "MALAY"),
    ("nasi padang", "MALAY"),
    ("mee rebus", "MALAY"),
    ("mee siam", "MALAY"),
    ("mee goreng", "MALAY"),
    ("satay", "MALAY"),
    ("rendang", "MALAY"),
    ("ayam", "MALAY"),
    ("soto", "MALAY"),
    ("lontong", "MALAY"),
    ("gado gado", "MALAY"),
    ("indo", "MALAY"),
    ("muslim", "MALAY"),
    # Indian
    ("indian", "INDIAN_MIXED"),
    ("roti prata", "INDIAN_SOUTH"),
    ("prata", "INDIAN_SOUTH"),
    ("dosai", "INDIAN_SOUTH"),
    ("dosa", "INDIAN_SOUTH"),
    ("briyani", "INDIAN_SOUTH"),
    ("biryani", "INDIAN_SOUTH"),
    ("curry", "INDIAN_MIXED"),
    ("tandoori", "INDIAN_NORTH"),
    ("chapati", "INDIAN_NORTH"),
    ("naan", "INDIAN_NORTH"),
    ("tikka", "INDIAN_NORTH"),
    ("dal", "INDIAN_MIXED"),
    ("thosai", "INDIAN_SOUTH"),
    # Western
    ("western", "WESTERN"),
    ("chicken chop", "WESTERN"),
    ("fish and chips", "WESTERN"),
    ("burger", "WESTERN"),
    ("pasta", "WESTERN"),
    ("pizza", "WESTERN"),
    ("sandwich", "WESTERN"),
    ("steak", "WESTERN"),
    ("spaghetti", "WESTERN"),
    # Japanese
    ("japanese", "JAPANESE"),
    ("sushi", "JAPANESE"),
    ("ramen", "JAPANESE"),
    ("bento", "JAPANESE"),
    ("udon", "JAPANESE"),
    ("sashimi", "JAPANESE"),
    ("tempura", "JAPANESE"),
    ("donburi", "JAPANESE"),
    # Korean
    ("korean", "KOREAN"),
    ("kimchi", "KOREAN"),
    ("bulgogi", "KOREAN"),
    ("tteok", "KOREAN"),
    # Vegetarian
    ("vegetarian", "VEGETARIAN"),
    ("vegan", "VEGETARIAN"),
    ("veggie", "VEGETARIAN"),
]


def canonicalize_cuisine(raw: str) -> str | None:
    """Map a raw/non-canonical cuisine string to canonical form."""
    if not raw:
        return None
    # Already canonical?
    canonical_set = {
        "CHINESE_HOKKIEN", "CHINESE_CANTONESE", "CHINESE_TEOCHEW",
        "CHINESE_HAINANESE", "CHINESE_MIXED", "MALAY",
        "INDIAN_NORTH", "INDIAN_SOUTH", "INDIAN_MIXED",
        "WESTERN", "JAPANESE", "KOREAN",
        "SEAFOOD", "VEGETARIAN", "DRINKS_AND_DESSERTS", "MIXED",
    }
    if raw in canonical_set:
        return raw
    # Try OSM map
    if raw in OSM_CANONICAL:
        return OSM_CANONICAL[raw]
    # Try lowercase keyword match
    low = raw.lower()
    for keyword, canon in EXTENDED_KEYWORDS:
        if keyword in low:
            return canon
    return None


def infer_from_name(name: str) -> str | None:
    if not name:
        return None
    low = name.lower()
    for keyword, canon in EXTENDED_KEYWORDS:
        if keyword in low:
            return canon
    return None


def run():
    conn = sqlite3.connect(DB_PATH)

    # 1. Canonicalize existing non-canonical OSM values
    rows = conn.execute(
        "SELECT id, cuisine_type FROM stalls WHERE cuisine_type IS NOT NULL"
    ).fetchall()
    fixed = 0
    for sid, raw in rows:
        canon = canonicalize_cuisine(raw)
        if canon and canon != raw:
            conn.execute("UPDATE stalls SET cuisine_type=? WHERE id=?", (canon, sid))
            fixed += 1
    conn.commit()
    log.info("Canonicalized %d existing cuisine values", fixed)

    # 2. Infer cuisine from stall names for NULL cuisine_type
    stalls = conn.execute(
        "SELECT id, name FROM stalls WHERE cuisine_type IS NULL"
    ).fetchall()
    inferred = 0
    for sid, name in stalls:
        cuisine = infer_from_name(name)
        if cuisine:
            conn.execute("UPDATE stalls SET cuisine_type=? WHERE id=?", (cuisine, sid))
            inferred += 1
    conn.commit()
    log.info("Inferred cuisine for %d additional stalls", inferred)

    # 3. Create FTS5 virtual table for fast full-text search
    conn.execute("DROP TABLE IF EXISTS stalls_fts")
    conn.execute("""
        CREATE VIRTUAL TABLE stalls_fts USING fts5(
            name, licensee_name, unit_no,
            content='stalls', content_rowid='id'
        )
    """)
    conn.execute("""
        INSERT INTO stalls_fts(rowid, name, licensee_name, unit_no)
        SELECT id, name, licensee_name, unit_no FROM stalls
    """)
    conn.commit()
    log.info("FTS5 virtual table created")

    # Summary
    total = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    with_c = conn.execute("SELECT COUNT(*) FROM stalls WHERE cuisine_type IS NOT NULL").fetchone()[0]
    log.info("Final: %d/%d stalls with cuisine (%.1f%%)", with_c, total, with_c/total*100)

    print("\nCuisine distribution after fix:")
    rows = conn.execute(
        "SELECT cuisine_type, COUNT(*) FROM stalls GROUP BY cuisine_type ORDER BY COUNT(*) DESC LIMIT 20"
    ).fetchall()
    for r in rows:
        print(f"  {str(r[0]):30} {r[1]}")

    conn.close()


if __name__ == "__main__":
    run()
