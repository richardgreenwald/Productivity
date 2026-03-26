"""Microsoft Graph API client for reading Outlook calendar events."""

import json
import os
from datetime import datetime, timedelta, timezone

import msal
import requests

GRAPH_BASE = "https://graph.microsoft.com/v1.0"


class OutlookCalendarReader:
    """Reads upcoming calendar events from Outlook via Microsoft Graph API."""

    def __init__(self, client_id: str, client_secret: str, tenant_id: str):
        self.client_id = client_id
        self.client_secret = client_secret
        self.tenant_id = tenant_id
        self._token = None
        self._token_cache_path = os.path.join(
            os.path.dirname(__file__), ".token_cache.json"
        )

    def _get_access_token(self) -> str:
        """Acquire a Graph API access token using client credentials flow."""
        if self._token:
            return self._token

        app = msal.ConfidentialClientApplication(
            self.client_id,
            authority=f"https://login.microsoftonline.com/{self.tenant_id}",
            client_credential=self.client_secret,
        )

        result = app.acquire_token_for_client(
            scopes=["https://graph.microsoft.com/.default"]
        )

        if "access_token" in result:
            self._token = result["access_token"]
            return self._token
        raise RuntimeError(
            f"Failed to acquire token: {result.get('error_description', result)}"
        )

    def _graph_get(self, url: str, params: dict | None = None) -> dict:
        """Make an authenticated GET request to Microsoft Graph."""
        token = self._get_access_token()
        headers = {
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "Prefer": 'outlook.timezone="UTC"',
        }
        resp = requests.get(url, headers=headers, params=params, timeout=30)
        resp.raise_for_status()
        return resp.json()

    def get_week_events(self, start_date: datetime | None = None) -> list[dict]:
        """Fetch calendar events for the coming week (Mon-Sun).

        Args:
            start_date: The Monday to start from. Defaults to the upcoming Monday.

        Returns:
            List of event dicts with key fields extracted.
        """
        if start_date is None:
            today = datetime.now(timezone.utc).date()
            days_until_monday = (7 - today.weekday()) % 7
            if days_until_monday == 0:
                days_until_monday = 7
            start_date = datetime.combine(
                today + timedelta(days=days_until_monday),
                datetime.min.time(),
                tzinfo=timezone.utc,
            )

        end_date = start_date + timedelta(days=7)

        url = f"{GRAPH_BASE}/me/calendarView"
        params = {
            "startDateTime": start_date.isoformat(),
            "endDateTime": end_date.isoformat(),
            "$orderby": "start/dateTime",
            "$top": 100,
            "$select": "subject,start,end,organizer,attendees,body,isAllDay,"
            "categories,importance,sensitivity,bodyPreview,location,"
            "showAs,responseStatus,isCancelled",
        }

        data = self._graph_get(url, params)
        events = []
        for ev in data.get("value", []):
            events.append(self._parse_event(ev))
        return events

    def _parse_event(self, ev: dict) -> dict:
        """Extract relevant fields from a Graph API event object."""
        attendees = []
        for att in ev.get("attendees", []):
            attendees.append(
                {
                    "name": att.get("emailAddress", {}).get("name", ""),
                    "email": att.get("emailAddress", {}).get("address", ""),
                    "type": att.get("type", ""),
                    "response": att.get("status", {}).get("response", ""),
                }
            )

        return {
            "subject": ev.get("subject", "(No subject)"),
            "start": ev.get("start", {}).get("dateTime", ""),
            "end": ev.get("end", {}).get("dateTime", ""),
            "is_all_day": ev.get("isAllDay", False),
            "location": ev.get("location", {}).get("displayName", ""),
            "organizer": ev.get("organizer", {}).get("emailAddress", {}).get(
                "name", ""
            ),
            "attendees": attendees,
            "body_preview": ev.get("bodyPreview", ""),
            "importance": ev.get("importance", "normal"),
            "categories": ev.get("categories", []),
            "show_as": ev.get("showAs", "busy"),
            "is_cancelled": ev.get("isCancelled", False),
        }
