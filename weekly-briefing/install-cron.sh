#!/usr/bin/env bash
# Installs a cron job to run the weekly briefing every Sunday at 4:00 PM (16:00) local time.
# Usage: bash install-cron.sh

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PYTHON="$(command -v python3 || command -v python)"
CRON_CMD="0 16 * * 0 cd \"$SCRIPT_DIR\" && $PYTHON run_briefing.py >> \"$SCRIPT_DIR/briefing.log\" 2>&1"

# Check if cron job already exists
if crontab -l 2>/dev/null | grep -qF "run_briefing.py"; then
    echo "Cron job already installed. Current entry:"
    crontab -l | grep "run_briefing.py"
    echo ""
    echo "To remove it: crontab -e and delete the line, or run:"
    echo "  crontab -l | grep -v 'run_briefing.py' | crontab -"
    exit 0
fi

# Add cron job
(crontab -l 2>/dev/null; echo "$CRON_CMD") | crontab -

echo "Cron job installed successfully!"
echo "Schedule: Every Sunday at 4:00 PM local time"
echo "Command:  $CRON_CMD"
echo "Logs:     $SCRIPT_DIR/briefing.log"
echo ""
echo "To verify: crontab -l"
echo "To remove: crontab -l | grep -v 'run_briefing.py' | crontab -"
