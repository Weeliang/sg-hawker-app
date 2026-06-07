"""Shared DB connection helper."""

import sqlite3
from pathlib import Path
from functools import lru_cache

DB_PATH = Path(__file__).parent / "hawker.db"


def get_conn() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH, check_same_thread=False)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA foreign_keys=ON")
    return conn


@lru_cache(maxsize=1)
def get_last_updated() -> str | None:
    conn = get_conn()
    row = conn.execute(
        "SELECT MAX(last_updated) FROM hawker_centres"
    ).fetchone()
    conn.close()
    return row[0] if row else None
