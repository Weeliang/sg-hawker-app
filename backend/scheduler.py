"""
Phase 2 — Scheduler
Runs ingest_govdata.py every 24 hours and sends a Discord/Slack webhook notification.
Run once: python scheduler.py
"""

import os
import sys
import logging
import requests
from datetime import datetime
from apscheduler.schedulers.blocking import BlockingScheduler
from apscheduler.triggers.interval import IntervalTrigger

import ingest_govdata
import email_digest

if sys.platform == "win32":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
log = logging.getLogger(__name__)

DISCORD_WEBHOOK = os.getenv("DISCORD_WEBHOOK_URL", "")


def notify(message: str, success: bool = True):
    if not DISCORD_WEBHOOK:
        return
    colour = 0x00CC44 if success else 0xFF3333
    payload = {
        "embeds": [{
            "title": "SG Hawker API — Ingestion " + ("SUCCESS" if success else "FAILED"),
            "description": message,
            "color": colour,
            "footer": {"text": f"SG Hawker API | {datetime.now().strftime('%Y-%m-%d %H:%M SGT')}"},
        }]
    }
    try:
        requests.post(DISCORD_WEBHOOK, json=payload, timeout=10)
    except Exception as e:
        log.warning("Webhook notification failed: %s", e)


def run_ingestion():
    log.info("Scheduled ingestion starting...")
    try:
        stats = ingest_govdata.run()
        msg = (
            f"Ingestion complete.\n"
            f"Source D: {stats['source_d']}\n"
            f"Source B: {stats['source_b']}\n"
            f"Total centres: {stats['total_centres']}"
        )
        log.info(msg)
        notify(msg, success=True)
    except Exception as e:
        log.error("Ingestion failed: %s", e, exc_info=True)
        notify(f"Error: {e}", success=False)


if __name__ == "__main__":
    log.info("Scheduler starting — ingestion runs every 24 hours")
    log.info("Running initial ingestion now...")
    run_ingestion()

    scheduler = BlockingScheduler(timezone="Asia/Singapore")
    scheduler.add_job(
        run_ingestion,
        trigger=IntervalTrigger(hours=24),
        id="daily_ingestion",
        name="Daily NEA data ingestion",
        replace_existing=True,
    )
    # Weekly digest — Monday 8am SGT
    scheduler.add_job(
        email_digest.send_digest,
        trigger="cron",
        day_of_week="mon",
        hour=8,
        minute=0,
        timezone="Asia/Singapore",
        id="weekly_digest",
        name="Weekly admin digest email",
        replace_existing=True,
    )
    log.info("Next ingestion in 24 hours. Digest every Monday 8am SGT. Press Ctrl+C to stop.")
    try:
        scheduler.start()
    except KeyboardInterrupt:
        log.info("Scheduler stopped.")
