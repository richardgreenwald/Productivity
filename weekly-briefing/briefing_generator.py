"""Generates the Monday briefing markdown from calendar events and Evernote notes."""

from datetime import datetime, timezone


def generate_briefing(
    events: list[dict],
    weekly_notes: list[dict],
    chaos_notes: list[dict],
    week_start_date: str,
) -> str:
    """Produce the full Monday briefing markdown.

    Args:
        events: Calendar events for the coming week.
        weekly_notes: Recently updated notes from "Weekly Notes" notebook.
        chaos_notes: All notes from "Chaos Folder" notebook.
        week_start_date: The Monday date string (YYYY-MM-DD).

    Returns:
        Complete briefing as a markdown string.
    """
    sections = [
        _header(week_start_date),
        _section_priorities(events, weekly_notes, chaos_notes),
        _section_meeting_prep(events, weekly_notes, chaos_notes),
        _section_open_items(weekly_notes, chaos_notes),
        _section_hidden_gem(weekly_notes, chaos_notes),
        _section_cancel_proposals(events),
    ]
    return "\n\n---\n\n".join(sections) + "\n"


def _header(week_start_date: str) -> str:
    generated = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    return (
        f"# Monday Briefing — Week of {week_start_date}\n\n"
        f"*Generated: {generated}*"
    )


def _section_priorities(
    events: list[dict], weekly_notes: list[dict], chaos_notes: list[dict]
) -> str:
    lines = ["## 1. Top Three Priorities This Week\n"]

    # Gather priority signals from all sources
    signals = []

    # From calendar: high-importance events, deadlines, all-day events
    for ev in events:
        weight = 0
        reasons = []
        if ev.get("importance") == "high":
            weight += 3
            reasons.append("marked high importance")
        if ev.get("is_all_day"):
            weight += 1
            reasons.append("all-day event / deadline")
        if any(
            kw in ev.get("subject", "").lower()
            for kw in ["deadline", "due", "launch", "review", "decision", "final"]
        ):
            weight += 2
            reasons.append("keyword suggests deadline or decision point")
        if ev.get("categories"):
            weight += 1
            reasons.append(f"categorized: {', '.join(ev['categories'])}")
        if weight > 0:
            signals.append(
                {
                    "item": ev["subject"],
                    "weight": weight,
                    "reasons": reasons,
                    "source": "calendar",
                    "date": ev.get("start", ""),
                }
            )

    # From weekly notes: items with task checkboxes, urgency keywords
    for note in weekly_notes:
        content = note.get("content", "").lower()
        weight = 0
        reasons = []
        if "[ ]" in content:
            weight += 2
            reasons.append("has open tasks")
        if any(
            kw in content
            for kw in ["urgent", "asap", "blocker", "critical", "priority"]
        ):
            weight += 3
            reasons.append("urgency keywords found")
        if any(kw in content for kw in ["deadline", "due by", "due date"]):
            weight += 2
            reasons.append("mentions deadline")
        if weight > 0:
            signals.append(
                {
                    "item": note["title"],
                    "weight": weight,
                    "reasons": reasons,
                    "source": "Weekly Notes",
                    "date": note.get("updated", ""),
                }
            )

    # From chaos folder: anything with urgency or actionable content
    for note in chaos_notes:
        content = note.get("content", "").lower()
        weight = 0
        reasons = []
        if any(
            kw in content
            for kw in ["urgent", "asap", "blocker", "critical", "must do"]
        ):
            weight += 3
            reasons.append("urgency keywords in unsorted notes")
        if "[ ]" in content:
            weight += 1
            reasons.append("unchecked tasks in chaos folder")
        if weight > 0:
            signals.append(
                {
                    "item": note["title"],
                    "weight": weight,
                    "reasons": reasons,
                    "source": "Chaos Folder",
                    "date": note.get("updated", ""),
                }
            )

    signals.sort(key=lambda s: s["weight"], reverse=True)
    top_3 = signals[:3]

    if not top_3:
        lines.append(
            "*No strong priority signals detected — review your calendar and "
            "notes manually.*"
        )
    else:
        for i, sig in enumerate(top_3, 1):
            reason_text = "; ".join(sig["reasons"])
            lines.append(f"**{i}. {sig['item']}**")
            lines.append(f"   - *Source:* {sig['source']}")
            if sig["date"]:
                lines.append(f"   - *When:* {sig['date'][:16]}")
            lines.append(f"   - *Why it's a priority:* {reason_text}")
            lines.append("")

    return "\n".join(lines)


def _section_meeting_prep(
    events: list[dict], weekly_notes: list[dict], chaos_notes: list[dict]
) -> str:
    lines = ["## 2. Meetings Requiring Preparation\n"]

    all_note_content = "\n".join(
        n.get("content", "") for n in weekly_notes + chaos_notes
    )

    prep_meetings = []
    for ev in events:
        if ev.get("is_cancelled"):
            continue
        if _is_informational_only(ev):
            continue

        prep_items = []
        subject_lower = ev.get("subject", "").lower()

        # Meetings with multiple attendees likely need prep
        if len(ev.get("attendees", [])) > 2:
            prep_items.append("Multi-person meeting — review agenda beforehand")

        # Check if any notes reference this meeting
        for note in weekly_notes + chaos_notes:
            if _fuzzy_match(ev["subject"], note["title"]) or _fuzzy_match(
                ev["subject"], note.get("content", "")
            ):
                prep_items.append(
                    f"Review related note: \"{note['title']}\" "
                    f"(updated {note.get('updated', 'unknown')[:10]})"
                )

        # Keyword-based prep suggestions
        if any(kw in subject_lower for kw in ["review", "feedback"]):
            prep_items.append("Prepare your review or feedback in advance")
        if any(kw in subject_lower for kw in ["1:1", "one-on-one", "1-on-1"]):
            prep_items.append("Prepare talking points and any blockers to discuss")
        if any(kw in subject_lower for kw in ["planning", "sprint", "standup"]):
            prep_items.append("Update your task status before the meeting")
        if any(
            kw in subject_lower
            for kw in ["presentation", "demo", "pitch", "proposal"]
        ):
            prep_items.append("Finalize and test your presentation materials")
        if any(kw in subject_lower for kw in ["interview", "candidate"]):
            prep_items.append("Review candidate materials and prepare questions")
        if ev.get("importance") == "high":
            prep_items.append("High-importance meeting — block prep time")

        if prep_items:
            prep_meetings.append({"event": ev, "prep": prep_items})

    if not prep_meetings:
        lines.append("*No meetings flagged as requiring special preparation.*")
    else:
        for pm in prep_meetings:
            ev = pm["event"]
            start = ev.get("start", "")[:16].replace("T", " ")
            lines.append(f"### {ev['subject']}")
            lines.append(f"*{start}*\n")
            for item in pm["prep"]:
                lines.append(f"- {item}")
            lines.append("")

    return "\n".join(lines)


def _section_open_items(weekly_notes: list[dict], chaos_notes: list[dict]) -> str:
    lines = ["## 3. Open Items Carried Forward\n"]

    open_items = []
    for note in weekly_notes:
        content = note.get("content", "")
        # Find unchecked tasks
        for line in content.split("\n"):
            stripped = line.strip()
            if stripped.startswith("[ ]"):
                task_text = stripped[3:].strip()
                if task_text:
                    open_items.append(
                        {"task": task_text, "source_note": note["title"]}
                    )

    # Also scan chaos folder for actionable items
    for note in chaos_notes:
        content = note.get("content", "")
        for line in content.split("\n"):
            stripped = line.strip()
            if stripped.startswith("[ ]"):
                task_text = stripped[3:].strip()
                if task_text:
                    open_items.append(
                        {"task": task_text, "source_note": f"{note['title']} (Chaos)"}
                    )

    if not open_items:
        lines.append("*No unchecked tasks found in recent notes.*")
    else:
        for item in open_items:
            lines.append(f"- [ ] **{item['task']}**")
            lines.append(f"  - *From:* {item['source_note']}")
        lines.append(
            f"\n*{len(open_items)} open item(s) detected across your notes.*"
        )

    return "\n".join(lines)


def _section_hidden_gem(weekly_notes: list[dict], chaos_notes: list[dict]) -> str:
    lines = ["## 4. One Thing You Should Probably Do This Week\n"]

    # Look for patterns: repeated mentions, items that appear in multiple notes,
    # stale items, or things mentioned but never checked off
    all_notes = weekly_notes + chaos_notes
    word_freq: dict[str, list[str]] = {}

    # Track meaningful phrases across notes
    interesting_keywords = [
        "follow up",
        "reach out",
        "schedule",
        "book",
        "send",
        "reply",
        "respond",
        "update",
        "check on",
        "look into",
        "research",
        "read",
        "call",
        "email",
        "draft",
        "write",
        "prepare",
        "plan",
        "organize",
        "clean up",
        "finish",
        "complete",
        "revisit",
        "reconsider",
    ]

    mentions: list[dict] = []
    for note in all_notes:
        content_lower = note.get("content", "").lower()
        for kw in interesting_keywords:
            if kw in content_lower:
                # Extract the surrounding context
                idx = content_lower.index(kw)
                start = max(0, idx - 20)
                end = min(len(content_lower), idx + len(kw) + 60)
                snippet = note.get("content", "")[start:end].strip()
                # Clean up snippet to one line
                snippet = snippet.replace("\n", " ").strip()
                mentions.append(
                    {"keyword": kw, "snippet": snippet, "note_title": note["title"]}
                )

    # Find keywords that appear across multiple notes (pattern = recurring theme)
    keyword_notes: dict[str, set[str]] = {}
    for m in mentions:
        keyword_notes.setdefault(m["keyword"], set()).add(m["note_title"])

    cross_note_themes = [
        (kw, titles)
        for kw, titles in keyword_notes.items()
        if len(titles) >= 2
    ]

    if cross_note_themes:
        # Pick the most cross-referenced theme
        cross_note_themes.sort(key=lambda x: len(x[1]), reverse=True)
        best_kw, note_titles = cross_note_themes[0]
        relevant = [m for m in mentions if m["keyword"] == best_kw]
        snippet = relevant[0]["snippet"] if relevant else ""

        lines.append(
            f"> **Consider: \"{best_kw}\"** — this action appears across "
            f"{len(note_titles)} different notes "
            f"({', '.join(list(note_titles)[:3])}), suggesting it's been "
            f"on your mind but hasn't made it onto a formal list yet."
        )
        if snippet:
            lines.append(f">\n> Context: *\"{snippet}\"*")
    elif mentions:
        # Fall back to most recent actionable mention
        pick = mentions[0]
        lines.append(
            f"> **Consider: \"{pick['snippet']}\"** "
            f"(from *{pick['note_title']}*). This action keyword "
            f"(\"{pick['keyword']}\") appeared in your notes but isn't "
            f"on any checklist yet."
        )
    else:
        lines.append(
            "> *No hidden action items detected from note patterns this week. "
            "Take a moment to reflect on what might be slipping through the cracks.*"
        )

    return "\n".join(lines)


def _section_cancel_proposals(events: list[dict]) -> str:
    lines = ["## 5. Informational Meetings — Cancel & Go Async?\n"]

    info_meetings = [
        ev for ev in events if not ev.get("is_cancelled") and _is_informational_only(ev)
    ]

    if not info_meetings:
        lines.append("*No purely informational meetings detected this week.*")
    else:
        lines.append(
            f"The following {len(info_meetings)} meeting(s) appear to be "
            f"informational. Draft cancellation emails are provided below.\n"
        )
        for ev in info_meetings:
            organizer = ev.get("organizer", "the organizer")
            start = ev.get("start", "")[:16].replace("T", " ")
            subject = ev["subject"]
            attendee_count = len(ev.get("attendees", []))

            lines.append(f"### {subject}")
            lines.append(f"*{start} — Organized by {organizer}*\n")
            lines.append("**Draft email:**\n")
            lines.append("```")
            lines.append(f"Subject: Proposal to make \"{subject}\" async\n")
            lines.append(f"Hi {organizer},\n")
            lines.append(
                f"I noticed that \"{subject}\" on {start} appears to be "
                f"primarily an information-sharing session."
            )
            lines.append(
                f"Would it work to share this information asynchronously "
                f"instead? This would free up {_format_duration(ev)} for "
                f"everyone ({attendee_count} attendees)."
            )
            lines.append(
                "\nI'm happy to review a written summary, shared doc, "
                "or short Loom/recording at a time that works best for me. "
                "If there are discussion items that truly need a live "
                "meeting, I'm glad to keep it — just wanted to suggest "
                "the option.\n"
            )
            lines.append("Thanks!")
            lines.append("```\n")

    return "\n".join(lines)


def _is_informational_only(event: dict) -> bool:
    """Heuristic: is this meeting purely informational (no active participation)?"""
    subject_lower = event.get("subject", "").lower()
    body_lower = event.get("body_preview", "").lower()
    combined = subject_lower + " " + body_lower

    info_keywords = [
        "fyi",
        "info",
        "update",
        "status update",
        "newsletter",
        "announcement",
        "read-out",
        "readout",
        "broadcast",
        "town hall",
        "all-hands",
        "all hands",
        "brown bag",
        "lunch and learn",
        "knowledge share",
        "knowledge sharing",
        "informational",
    ]

    # Meetings where you're likely a passive attendee
    if any(kw in combined for kw in info_keywords):
        return True

    # Large meetings with many attendees are often informational
    if len(event.get("attendees", [])) > 10:
        return True

    # If show_as is "free", it's likely optional/informational
    if event.get("show_as") == "free":
        return True

    return False


def _fuzzy_match(needle: str, haystack: str) -> bool:
    """Simple keyword overlap check between two strings."""
    needle_words = set(needle.lower().split()) - {
        "the", "a", "an", "and", "or", "to", "in", "for", "of", "on", "at", "with",
    }
    haystack_lower = haystack.lower()
    matches = sum(1 for w in needle_words if w in haystack_lower)
    return len(needle_words) > 0 and matches >= max(1, len(needle_words) // 2)


def _format_duration(event: dict) -> str:
    """Estimate meeting duration from start/end times."""
    try:
        start = datetime.fromisoformat(event["start"].rstrip("Z"))
        end = datetime.fromisoformat(event["end"].rstrip("Z"))
        minutes = int((end - start).total_seconds() / 60)
        if minutes >= 60:
            hours = minutes // 60
            remaining = minutes % 60
            if remaining:
                return f"{hours}h {remaining}m"
            return f"{hours} hour{'s' if hours > 1 else ''}"
        return f"{minutes} minutes"
    except (ValueError, KeyError):
        return "the scheduled time"
