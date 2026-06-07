"""
Feature migration 2 — run once to add tables for:
  Item 6: stall_photos (community photo URL submissions)
  Item 8: stall_dishes (community price tagging)

Usage: python migrate_features2.py
"""

import sqlite3
from pathlib import Path

DB_PATH = Path(__file__).parent / "hawker.db"


def migrate():
    conn = sqlite3.connect(DB_PATH)

    # Item 6 — community photo submissions (URL-based)
    conn.execute("""
        CREATE TABLE IF NOT EXISTS stall_photos (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            stall_id    INTEGER NOT NULL REFERENCES stalls(id) ON DELETE CASCADE,
            photo_url   TEXT    NOT NULL,
            caption     TEXT    DEFAULT NULL,
            device_id   TEXT    NOT NULL,
            approved    INTEGER DEFAULT 0,
            created_at  TEXT    DEFAULT (datetime('now'))
        )
    """)
    conn.execute("CREATE INDEX IF NOT EXISTS idx_photos_stall ON stall_photos(stall_id)")
    print("[OK] stall_photos table ready")

    # Item 8 — community dish price tagging
    conn.execute("""
        CREATE TABLE IF NOT EXISTS stall_dishes (
            id          INTEGER PRIMARY KEY AUTOINCREMENT,
            stall_id    INTEGER NOT NULL REFERENCES stalls(id) ON DELETE CASCADE,
            dish_name   TEXT    NOT NULL,
            price_sgd   REAL    NOT NULL,
            device_id   TEXT    NOT NULL,
            upvotes     INTEGER DEFAULT 0,
            created_at  TEXT    DEFAULT (datetime('now'))
        )
    """)
    conn.execute("CREATE INDEX IF NOT EXISTS idx_dishes_stall ON stall_dishes(stall_id)")
    print("[OK] stall_dishes table ready")

    conn.commit()
    conn.close()
    print("\nMigration 2 complete.")


if __name__ == "__main__":
    migrate()
