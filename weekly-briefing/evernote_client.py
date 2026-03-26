"""Evernote API client for reading notebooks and notes."""

import os
from datetime import datetime, timedelta, timezone

from evernote.api.client import EvernoteClient
from evernote.edam.notestore.ttypes import NoteFilter, NotesMetadataResultSpec
from evernote.edam.type.ttypes import NoteSortOrder


class EvernoteReader:
    """Reads notes and content from Evernote notebooks."""

    def __init__(self, dev_token: str, sandbox: bool = False):
        self.client = EvernoteClient(token=dev_token, sandbox=sandbox)
        self.note_store = self.client.get_note_store()

    def _find_notebook_by_name(self, name: str):
        """Find a notebook by its display name."""
        notebooks = self.note_store.listNotebooks()
        for nb in notebooks:
            if nb.name.lower() == name.lower():
                return nb
        raise ValueError(
            f"Notebook '{name}' not found. "
            f"Available: {[nb.name for nb in notebooks]}"
        )

    def get_recent_notes(self, notebook_name: str, since_days: int = 7) -> list[dict]:
        """Fetch notes updated within the last `since_days` from a notebook."""
        notebook = self._find_notebook_by_name(notebook_name)
        since_ts = int(
            (datetime.now(timezone.utc) - timedelta(days=since_days)).timestamp()
            * 1000
        )

        note_filter = NoteFilter()
        note_filter.notebookGuid = notebook.guid
        note_filter.order = NoteSortOrder.UPDATED
        note_filter.ascending = False

        result_spec = NotesMetadataResultSpec()
        result_spec.includeTitle = True
        result_spec.includeUpdated = True
        result_spec.includeAttributes = True

        metadata_list = self.note_store.findNotesMetadata(
            note_filter, 0, 250, result_spec
        )

        notes = []
        for meta in metadata_list.notes:
            if meta.updated < since_ts:
                continue
            note = self.note_store.getNote(meta.guid, True, False, False, False)
            notes.append(
                {
                    "title": note.title,
                    "content": self._strip_enml(note.content),
                    "updated": datetime.fromtimestamp(
                        note.updated / 1000, tz=timezone.utc
                    ).isoformat(),
                    "tags": self._get_note_tags(note),
                }
            )
        return notes

    def get_all_notes(self, notebook_name: str) -> list[dict]:
        """Fetch all notes from a notebook (for Chaos Folder full scan)."""
        notebook = self._find_notebook_by_name(notebook_name)

        note_filter = NoteFilter()
        note_filter.notebookGuid = notebook.guid
        note_filter.order = NoteSortOrder.UPDATED
        note_filter.ascending = False

        result_spec = NotesMetadataResultSpec()
        result_spec.includeTitle = True
        result_spec.includeUpdated = True

        metadata_list = self.note_store.findNotesMetadata(
            note_filter, 0, 250, result_spec
        )

        notes = []
        for meta in metadata_list.notes:
            note = self.note_store.getNote(meta.guid, True, False, False, False)
            notes.append(
                {
                    "title": note.title,
                    "content": self._strip_enml(note.content),
                    "updated": datetime.fromtimestamp(
                        note.updated / 1000, tz=timezone.utc
                    ).isoformat(),
                }
            )
        return notes

    def _strip_enml(self, enml_content: str) -> str:
        """Strip ENML/XML tags to produce readable plain text."""
        if not enml_content:
            return ""
        import re

        text = re.sub(r"<br\s*/?>", "\n", enml_content)
        text = re.sub(r"<div[^>]*>", "\n", text)
        text = re.sub(r"</div>", "", text)
        text = re.sub(r"<en-todo\s+checked=\"true\"\s*/>", "[x] ", text)
        text = re.sub(r"<en-todo[^/]*/?>", "[ ] ", text)
        text = re.sub(r"<[^>]+>", "", text)
        text = re.sub(r"&nbsp;", " ", text)
        text = re.sub(r"&amp;", "&", text)
        text = re.sub(r"&lt;", "<", text)
        text = re.sub(r"&gt;", ">", text)
        text = re.sub(r"\n{3,}", "\n\n", text)
        return text.strip()

    def _get_note_tags(self, note) -> list[str]:
        """Get tag names for a note."""
        if not note.tagGuids:
            return []
        tags = []
        for guid in note.tagGuids:
            tag = self.note_store.getTag(guid)
            tags.append(tag.name)
        return tags
