"""
Feature migration — run once to add tables/columns for:
  Item 1: opening hours open_now (no schema change — computed at query time)
  Item 3: stall_ratings table
  Item 4: dietary_tags column on stalls

Usage: python migrate_features.py
"""

import sqlite3
from pathlib import Path

DB_PATH = Path(__file__).parent / "hawker.db"


def migrate():
    conn = sqlite3.connect(DB_PATH)

    # Item 4 — dietary tags (comma-separated: halal, vegetarian, vegan, no_pork)
    try:
        conn.execute("ALTER TABLE stalls ADD COLUMN dietary_tags TEXT DEFAULT NULL")
        print("[OK] Added stalls.dietary_tags")
    except Exception:
        print("[SKIP] stalls.dietary_tags already exists")

    # Item 3 — community ratings
    conn.execute("""
        CREATE TABLE IF NOT EXISTS stall_ratings (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            stall_id    INTEGER NOT NULL REFERENCES stalls(id) ON DELETE CASCADE,
            device_id   TEXT    NOT NULL,
            rating      INTEGER NOT NULL CHECK(rating BETWEEN 1 AND 5),
            reactions   TEXT    DEFAULT '[]',
            created_at  TEXT    DEFAULT (datetime('now')),
            UNIQUE(stall_id, device_id)
        )
    """)
    conn.execute("CREATE INDEX IF NOT EXISTS idx_ratings_stall ON stall_ratings(stall_id)")
    print("[OK] stall_ratings table ready")

    conn.commit()
    conn.close()
    print("\nMigration complete.")
    print("NOTE: dietary_tags must be sourced from MUIS (halal) / SFA data.")
    print("      Do NOT seed from cuisine_type — halal status requires certification.")


if __name__ == "__main__":
    migrate()
