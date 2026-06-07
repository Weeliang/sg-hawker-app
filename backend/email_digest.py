"""
Phase 7 — Weekly Admin Digest Email
Sends a Monday 8am SGT summary via SendGrid.
Run standalone: python email_digest.py
Scheduled via APScheduler in scheduler.py.
"""

import os
import sys
import sqlite3
import logging
from datetime import datetime, timezone
from pathlib import Path

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
log = logging.getLogger(__name__)

DB_PATH = Path(__file__).parent / "hawker.db"
SENDGRID_API_KEY = os.getenv("SENDGRID_API_KEY", "")
ADMIN_EMAIL = os.getenv("ADMIN_EMAIL", "admin@example.com")
FROM_EMAIL = "noreply@sg-hawker-api.com"


def build_digest() -> dict:
    conn = sqlite3.connect(DB_PATH)

    total_stalls = conn.execute("SELECT COUNT(*) FROM stalls").fetchone()[0]
    total_centres = conn.execute("SELECT COUNT(*) FROM hawker_centres").fetchone()[0]

    pending_corrections = 0
    top_closed = []
    try:
        pending_corrections = conn.execute(
            "SELECT COUNT(*) FROM pending_corrections WHERE status='pending'"
        ).fetchone()[0]

        # Top stalls with most closure reports in last 30 days
        top_closed = conn.execute("""
            SELECT s.name, s.unit_no, hc.name as centre, COUNT(cr.id) as reports
            FROM closed_reports cr
            JOIN stalls s ON cr.stall_id = s.id
            LEFT JOIN hawker_centres hc ON s.hawker_centre_id = hc.id
            WHERE cr.reported_at > datetime('now', '-30 days')
            GROUP BY cr.stall_id
            ORDER BY reports DESC
            LIMIT 5
        """).fetchall()
    except Exception:
        pass  # Tables may not exist if no contributions yet

    grade_dist = dict(conn.execute(
        "SELECT safe_grade, COUNT(*) FROM stalls WHERE safe_grade IS NOT NULL GROUP BY safe_grade ORDER BY COUNT(*) DESC"
    ).fetchall())

    conn.close()
    return {
        "total_stalls": total_stalls,
        "total_centres": total_centres,
        "pending_corrections": pending_corrections,
        "top_closed": top_closed,
        "grade_dist": grade_dist,
        "generated_at": datetime.now(timezone.utc).astimezone().strftime("%Y-%m-%d %H:%M SGT"),
    }


def format_html(digest: dict) -> str:
    grade_rows = "".join(
        f"<tr><td>{g}</td><td>{c}</td></tr>"
        for g, c in digest["grade_dist"].items()
    )
    closed_rows = ""
    for row in digest["top_closed"]:
        closed_rows += f"<tr><td>{row[0]}</td><td>{row[1] or '-'}</td><td>{row[2]}</td><td>{row[3]}</td></tr>"
    if not closed_rows:
        closed_rows = "<tr><td colspan='4'>No closure reports in the last 30 days</td></tr>"

    return f"""
    <html><body style="font-family:sans-serif;max-width:600px">
    <h2>SG Hawker API — Weekly Digest</h2>
    <p style="color:#666">{digest['generated_at']}</p>

    <h3>Overview</h3>
    <ul>
      <li>Hawker centres: <strong>{digest['total_centres']}</strong></li>
      <li>Total stalls: <strong>{digest['total_stalls']}</strong></li>
      <li>Pending corrections: <strong>{digest['pending_corrections']}</strong>
          {"⚠️ Action needed" if digest['pending_corrections'] > 0 else ""}</li>
    </ul>

    <h3>SAFE Grade Distribution</h3>
    <table border="1" cellpadding="6" style="border-collapse:collapse">
      <tr><th>Grade</th><th>Count</th></tr>
      {grade_rows}
    </table>

    <h3>Top Reported-Closed Stalls (Last 30 Days)</h3>
    <table border="1" cellpadding="6" style="border-collapse:collapse">
      <tr><th>Stall</th><th>Unit</th><th>Centre</th><th>Reports</th></tr>
      {closed_rows}
    </table>

    <p><a href="http://localhost:8000/docs">Open API Docs</a> |
       <a href="http://localhost:8000/api/v1/health">Health Check</a></p>
    </body></html>
    """


def send_digest():
    digest = build_digest()
    html = format_html(digest)

    log.info("Digest summary:")
    log.info("  Centres: %d | Stalls: %d | Pending corrections: %d",
             digest["total_centres"], digest["total_stalls"], digest["pending_corrections"])

    if not SENDGRID_API_KEY:
        log.warning("SENDGRID_API_KEY not set — digest not sent. HTML preview:")
        print(html[:500])
        return

    try:
        import urllib.request
        import json
        payload = {
            "personalizations": [{"to": [{"email": ADMIN_EMAIL}]}],
            "from": {"email": FROM_EMAIL},
            "subject": f"SG Hawker API Weekly Digest — {digest['generated_at']}",
            "content": [{"type": "text/html", "value": html}],
        }
        req = urllib.request.Request(
            "https://api.sendgrid.com/v3/mail/send",
            data=json.dumps(payload).encode(),
            headers={
                "Authorization": f"Bearer {SENDGRID_API_KEY}",
                "Content-Type": "application/json",
            },
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=15) as resp:
            log.info("Digest sent to %s (HTTP %d)", ADMIN_EMAIL, resp.status)
    except Exception as e:
        log.error("Failed to send digest: %s", e)


if __name__ == "__main__":
    send_digest()
