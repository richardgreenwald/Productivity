#!/usr/bin/env python3
"""Weekly briefing automation — entry point.

Reads Evernote notebooks and Outlook calendar, then produces a Monday
briefing markdown file.

Usage:
    python run_briefing.py                  # uses .env for config
    python run_briefing.py --dry-run        # print to stdout, don't save
    python run_briefing.py --output-dir /x  # override output directory
"""

import argparse
import os
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

from dotenv import load_dotenv

from briefing_generator import generate_briefing
from calendar_client import OutlookCalendarReader
from evernote_client import EvernoteReader


def main():
    parser = argparse.ArgumentParser(description="Generate weekly Monday briefing")
    parser.add_argument(
        "--dry-run", action="store_true", help="Print briefing to stdout only"
    )
    parser.add_argument(
        "--output-dir", type=str, help="Override briefing output directory"
    )
    args = parser.parse_args()

    # Load environment
    env_path = Path(__file__).parent / ".env"
    load_dotenv(env_path)

    # Validate required config
    missing = []
    for var in [
        "EVERNOTE_DEV_TOKEN",
        "MS_CLIENT_ID",
        "MS_CLIENT_SECRET",
        "MS_TENANT_ID",
    ]:
        if not os.getenv(var):
            missing.append(var)
    if missing:
        print(f"ERROR: Missing required environment variables: {', '.join(missing)}")
        print(f"Copy .env.example to .env and fill in your credentials.")
        sys.exit(1)

    output_dir = args.output_dir or os.getenv("BRIEFING_OUTPUT_DIR")
    if not output_dir and not args.dry_run:
        print("ERROR: No output directory specified.")
        print("Set BRIEFING_OUTPUT_DIR in .env or use --output-dir")
        sys.exit(1)

    # Determine the upcoming Monday
    today = datetime.now(timezone.utc).date()
    days_until_monday = (7 - today.weekday()) % 7
    if days_until_monday == 0:
        days_until_monday = 7
    monday = today + timedelta(days=days_until_monday)
    monday_str = monday.isoformat()

    print(f"Generating briefing for week of {monday_str}...")

    # --- Read Evernote ---
    evernote_notebook_weekly = os.getenv(
        "EVERNOTE_WEEKLY_NOTES_NOTEBOOK", "Weekly Notes"
    )
    evernote_notebook_chaos = os.getenv("EVERNOTE_CHAOS_FOLDER_NOTEBOOK", "Chaos Folder")
    sandbox = os.getenv("EVERNOTE_SANDBOX", "false").lower() == "true"

    print(f"  Connecting to Evernote...")
    evernote = EvernoteReader(
        dev_token=os.getenv("EVERNOTE_DEV_TOKEN"), sandbox=sandbox
    )

    print(f"  Reading '{evernote_notebook_weekly}' (last 7 days)...")
    weekly_notes = evernote.get_recent_notes(evernote_notebook_weekly, since_days=7)
    print(f"    Found {len(weekly_notes)} recently updated notes")

    print(f"  Reading '{evernote_notebook_chaos}' (all notes)...")
    chaos_notes = evernote.get_all_notes(evernote_notebook_chaos)
    print(f"    Found {len(chaos_notes)} notes")

    # --- Read Outlook Calendar ---
    print(f"  Connecting to Outlook Calendar...")
    calendar = OutlookCalendarReader(
        client_id=os.getenv("MS_CLIENT_ID"),
        client_secret=os.getenv("MS_CLIENT_SECRET"),
        tenant_id=os.getenv("MS_TENANT_ID"),
    )

    monday_dt = datetime.combine(monday, datetime.min.time(), tzinfo=timezone.utc)
    print(f"  Fetching events for {monday_str} through {(monday + timedelta(days=6)).isoformat()}...")
    events = calendar.get_week_events(start_date=monday_dt)
    print(f"    Found {len(events)} events")

    # --- Generate Briefing ---
    print(f"  Generating briefing...")
    briefing = generate_briefing(events, weekly_notes, chaos_notes, monday_str)

    if args.dry_run:
        print("\n" + "=" * 60)
        print(briefing)
        print("=" * 60)
        print("\n(Dry run — not saved to file)")
    else:
        output_path = Path(output_dir)
        output_path.mkdir(parents=True, exist_ok=True)
        filename = f"briefing-{monday_str}.md"
        filepath = output_path / filename
        filepath.write_text(briefing, encoding="utf-8")
        print(f"\n  Briefing saved to: {filepath}")

    print("Done!")


if __name__ == "__main__":
    main()
