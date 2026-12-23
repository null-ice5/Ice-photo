"""Lightweight SQLite index for fast local photo browsing."""

from __future__ import annotations

import os
import sqlite3
import threading
import time
from pathlib import Path
from typing import Iterable

from PySide6.QtCore import QStandardPaths


def normalize_path(path: str | Path) -> str:
    """Return a canonical normalized filesystem path for consistent SQLite keys."""
    return os.path.normpath(os.path.abspath(os.fspath(path)))


def default_app_data_dir() -> Path:
    """Resolve %LOCALAPPDATA%/Ice-Photo on Windows (with Qt standard fallback)."""
    local_app_data = os.environ.get("LOCALAPPDATA")
    if local_app_data:
        base = Path(local_app_data) / "Ice-Photo"
    else:
        loc = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppLocalDataLocation)
        base = Path(loc) if loc else Path.home() / ".ice-photo"
    base.mkdir(parents=True, exist_ok=True)
    return base


class GalleryDatabase:
    """Thread-safe SQLite index storing folders, photo metadata, and UI settings."""

    def __init__(self, db_path: str | Path | None = None) -> None:
        if db_path is None:
            self.db_path = default_app_data_dir() / "library.db"
        else:
            self.db_path = Path(db_path)
            self.db_path.parent.mkdir(parents=True, exist_ok=True)

        self._lock = threading.RLock()
        self._conn = sqlite3.connect(
            str(self.db_path),
            check_same_thread=False,
            timeout=15.0,
        )
        self._conn.row_factory = sqlite3.Row
        self._init_schema()

    def _init_schema(self) -> None:
        with self._lock:
            cur = self._conn.cursor()
            cur.execute("PRAGMA busy_timeout=15000;")
            cur.execute("PRAGMA journal_mode=WAL;")
            cur.execute("PRAGMA synchronous=NORMAL;")
            cur.execute("PRAGMA temp_store=MEMORY;")
            cur.execute("PRAGMA foreign_keys=ON;")

            cur.executescript(
                """
                CREATE TABLE IF NOT EXISTS folders (
                    path TEXT PRIMARY KEY,
                    added_at REAL NOT NULL,
                    icon TEXT NOT NULL DEFAULT 'folder',
                    color TEXT NOT NULL DEFAULT ''
                );

                CREATE TABLE IF NOT EXISTS photos (
                    path TEXT PRIMARY KEY,
                    folder TEXT NOT NULL,
                    filename TEXT NOT NULL,
                    mtime REAL NOT NULL,
                    size INTEGER NOT NULL,
                    FOREIGN KEY (folder) REFERENCES folders(path) ON DELETE CASCADE
                );

                CREATE INDEX IF NOT EXISTS idx_photos_mtime
                    ON photos (mtime DESC, filename ASC);

                CREATE INDEX IF NOT EXISTS idx_photos_folder_mtime
                    ON photos (folder, mtime DESC, filename ASC);

                CREATE INDEX IF NOT EXISTS idx_photos_filename
                    ON photos (filename COLLATE NOCASE);

                CREATE TABLE IF NOT EXISTS settings (
                    key TEXT PRIMARY KEY,
                    value TEXT NOT NULL
                );
                """
            )
            # Safe schema migration for pre-existing databases missing icon/color columns
            existing_cols = {
                row["name"]
                for row in cur.execute("PRAGMA table_info(folders)").fetchall()
            }
            if "icon" not in existing_cols:
                cur.execute(
                    "ALTER TABLE folders ADD COLUMN icon TEXT NOT NULL DEFAULT 'folder'"
                )
            if "color" not in existing_cols:
                cur.execute(
                    "ALTER TABLE folders ADD COLUMN color TEXT NOT NULL DEFAULT ''"
                )
            self._conn.commit()

    def close(self) -> None:
        with self._lock:
            if self._conn is not None:
                self._conn.close()
                self._conn = None  # type: ignore[assignment]

    # ------------------------------------------------------------------
    # Folders
    # ------------------------------------------------------------------
    def add_folder(self, folder_path: str | Path) -> str:
        norm = normalize_path(folder_path)
        with self._lock:
            self._conn.execute(
                "INSERT OR IGNORE INTO folders (path, added_at) VALUES (?, ?)",
                (norm, time.time()),
            )
            self._conn.commit()
        return norm

    def remove_folder(self, folder_path: str | Path) -> None:
        norm = normalize_path(folder_path)
        with self._lock:
            self._conn.execute("DELETE FROM photos WHERE folder = ?", (norm,))
            self._conn.execute("DELETE FROM folders WHERE path = ?", (norm,))
            self._conn.commit()

    def set_folder_appearance(self, folder_path: str | Path, icon: str, color: str) -> bool:
        norm = normalize_path(folder_path)
        with self._lock:
            cur = self._conn.execute(
                "UPDATE folders SET icon = ?, color = ? WHERE path = ?",
                (icon, color, norm),
            )
            self._conn.commit()
            return cur.rowcount > 0

    def get_folders(self) -> list[dict]:
        with self._lock:
            rows = self._conn.execute(
                """
                SELECT f.path, f.icon, f.color, COUNT(p.path) AS count
                FROM folders f
                LEFT JOIN photos p ON p.folder = f.path
                GROUP BY f.path
                ORDER BY f.added_at ASC
                """
            ).fetchall()

        result: list[dict] = []
        for row in rows:
            path = row["path"]
            name = os.path.basename(path) or path
            result.append(
                {
                    "path": path,
                    "name": name,
                    "count": int(row["count"]),
                    "icon": row["icon"] or "folder",
                    "color": row["color"] or "",
                }
            )
        return result

    def get_total_count(self) -> int:
        with self._lock:
            row = self._conn.execute("SELECT COUNT(*) AS cnt FROM photos").fetchone()
            return int(row["cnt"]) if row else 0

    # ------------------------------------------------------------------
    # Photos
    # ------------------------------------------------------------------
    def get_folder_snapshot(self, folder_path: str | Path) -> dict[str, tuple[float, int]]:
        """Return {photo_path: (mtime, size)} for fast incremental rescanning."""
        norm = normalize_path(folder_path)
        with self._lock:
            if self._conn is None:
                return {}
            rows = self._conn.execute(
                "SELECT path, mtime, size FROM photos WHERE folder = ?",
                (norm,),
            ).fetchall()
        return {row["path"]: (float(row["mtime"]), int(row["size"])) for row in rows}

    def upsert_photos(self, records: Iterable[tuple[str, str, str, float, int]]) -> int:
        """Insert or update a batch of (path, folder, filename, mtime, size) tuples."""
        batch = list(records)
        if not batch:
            return 0
        with self._lock:
            if self._conn is None:
                return 0
            self._conn.executemany(
                """
                INSERT INTO photos (path, folder, filename, mtime, size)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT(path) DO UPDATE SET
                    folder = excluded.folder,
                    filename = excluded.filename,
                    mtime = excluded.mtime,
                    size = excluded.size
                """,
                batch,
            )
            self._conn.commit()
        return len(batch)

    def remove_photos(self, paths: Iterable[str]) -> int:
        batch = [(p,) for p in paths]
        if not batch:
            return 0
        with self._lock:
            if self._conn is None:
                return 0
            self._conn.executemany("DELETE FROM photos WHERE path = ?", batch)
            self._conn.commit()
        return len(batch)

    def get_photos(
        self,
        folder_path: str = "",
        sort_order: str = "date_desc",
        search_query: str = "",
    ) -> list[tuple[str, str, str, float, int]]:
        """Query indexed photos with optional folder filter, search, and sort order."""
        order_clauses = {
            "date_desc": "mtime DESC, filename COLLATE NOCASE ASC",
            "date_asc": "mtime ASC, filename COLLATE NOCASE ASC",
            "name_asc": "filename COLLATE NOCASE ASC, mtime DESC",
            "name_desc": "filename COLLATE NOCASE DESC, mtime DESC",
            "size_desc": "size DESC, mtime DESC",
        }
        order_by = order_clauses.get(sort_order, order_clauses["date_desc"])

        clauses: list[str] = []
        params: list[object] = []

        if folder_path:
            clauses.append("folder = ?")
            params.append(normalize_path(folder_path))

        cleaned_query = search_query.strip()
        if cleaned_query:
            clauses.append("filename LIKE ? ESCAPE '\\'")
            escaped = (
                cleaned_query.replace("\\", "\\\\")
                .replace("%", "\\%")
                .replace("_", "\\_")
            )
            params.append(f"%{escaped}%")

        where_sql = f"WHERE {' AND '.join(clauses)}" if clauses else ""
        sql = f"SELECT path, folder, filename, mtime, size FROM photos {where_sql} ORDER BY {order_by}"

        with self._lock:
            rows = self._conn.execute(sql, params).fetchall()

        return [
            (row["path"], row["folder"], row["filename"], float(row["mtime"]), int(row["size"]))
            for row in rows
        ]

    # ------------------------------------------------------------------
    # Settings
    # ------------------------------------------------------------------
    def get_setting(self, key: str, default: str = "") -> str:
        with self._lock:
            row = self._conn.execute(
                "SELECT value FROM settings WHERE key = ?",
                (key,),
            ).fetchone()
        return str(row["value"]) if row else default

    def set_setting(self, key: str, value: str) -> None:
        with self._lock:
            self._conn.execute(
                """
                INSERT INTO settings (key, value) VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value
                """,
                (key, str(value)),
            )
            self._conn.commit()
