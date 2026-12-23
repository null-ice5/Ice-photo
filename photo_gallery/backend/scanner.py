"""Background folder scanner and live filesystem watcher with batched signals."""

from __future__ import annotations

import os
import threading
import time
from typing import Callable

from PySide6.QtCore import (
    QFileSystemWatcher,
    QObject,
    QRunnable,
    QThreadPool,
    QTimer,
    Signal,
    Slot,
)

from .database import GalleryDatabase, normalize_path

SUPPORTED_EXTENSIONS: frozenset[str] = frozenset(
    {
        ".jpg",
        ".jpeg",
        ".png",
        ".webp",
        ".bmp",
        ".gif",
    }
)

IGNORED_DIR_NAMES: frozenset[str] = frozenset(
    {
        "$recycle.bin",
        "system volume information",
        ".git",
        ".svn",
        ".hg",
        "@eadir",
        "__pycache__",
        "node_modules",
        ".thumbnails",
    }
)

MAX_WATCHED_SUBDIRS_PER_ROOT = 256
SCAN_BATCH_SIZE = 100
SCAN_BATCH_INTERVAL_SEC = 0.12


class _ScanSignals(QObject):
    """Bridge signals emitted by background scan workers onto the main Qt thread."""

    batchReady = Signal(str, list)
    removedReady = Signal(str, list)
    scanDone = Signal(str, list)


class _FolderScanRunnable(QRunnable):
    """Fast recursive os.scandir worker that diffs against the SQLite snapshot."""

    def __init__(
        self,
        root_folder: str,
        db: GalleryDatabase,
        signals: _ScanSignals,
        cancel_event: threading.Event,
    ) -> None:
        super().__init__()
        self.setAutoDelete(True)
        self._root_folder = normalize_path(root_folder)
        self._db = db
        self._signals = signals
        self._cancel = cancel_event

    def run(self) -> None:
        root = self._root_folder
        if self._cancel.is_set():
            return

        watched_dirs: list[str] = []
        try:
            snapshot = self._db.get_folder_snapshot(root)
            seen_paths: set[str] = set()
            batch: list[tuple[str, str, str, float, int]] = []
            last_flush = time.monotonic()

            def flush_batch() -> None:
                nonlocal batch, last_flush
                if not batch:
                    return
                self._db.upsert_photos(batch)
                if not self._cancel.is_set():
                    self._signals.batchReady.emit(root, batch)
                batch = []
                last_flush = time.monotonic()

            if os.path.isdir(root):
                stack = [root]
                while stack and not self._cancel.is_set():
                    current_dir = stack.pop()
                    if len(watched_dirs) < MAX_WATCHED_SUBDIRS_PER_ROOT:
                        watched_dirs.append(current_dir)

                    try:
                        with os.scandir(current_dir) as entries:
                            for entry in entries:
                                if self._cancel.is_set():
                                    break
                                name = entry.name
                                if name.startswith(".") and name.lower() in IGNORED_DIR_NAMES:
                                    continue

                                try:
                                    if entry.is_dir(follow_symlinks=False):
                                        if name.lower() not in IGNORED_DIR_NAMES:
                                            stack.append(entry.path)
                                        continue
                                    if not entry.is_file(follow_symlinks=False):
                                        continue
                                except OSError:
                                    continue

                                _, ext = os.path.splitext(name)
                                if ext.lower() not in SUPPORTED_EXTENSIONS:
                                    continue

                                file_path = normalize_path(entry.path)
                                seen_paths.add(file_path)

                                try:
                                    st = entry.stat(follow_symlinks=False)
                                except OSError:
                                    continue

                                mtime = float(st.st_mtime)
                                size = int(st.st_size)
                                existing = snapshot.get(file_path)
                                if existing is not None:
                                    old_mtime, old_size = existing
                                    if abs(old_mtime - mtime) < 1e-3 and old_size == size:
                                        continue

                                batch.append((file_path, root, name, mtime, size))
                                now = time.monotonic()
                                if (
                                    len(batch) >= SCAN_BATCH_SIZE
                                    or (now - last_flush) >= SCAN_BATCH_INTERVAL_SEC
                                ):
                                    flush_batch()
                    except OSError:
                        continue

            if self._cancel.is_set():
                return

            flush_batch()

            removed = [path for path in snapshot if path not in seen_paths]
            if removed:
                self._db.remove_photos(removed)
                if not self._cancel.is_set():
                    self._signals.removedReady.emit(root, removed)
        except Exception:
            # Never allow an unexpected I/O or DB error to strand isScanning=True
            pass
        finally:
            if not self._cancel.is_set():
                self._signals.scanDone.emit(root, watched_dirs)


class FolderScanner(QObject):
    """Coordinates background directory scans and debounced QFileSystemWatcher updates."""

    scanStarted = Signal(str)
    photosBatchDiscovered = Signal(str, list)
    photosRemoved = Signal(str, list)
    scanFinished = Signal(str)
    scanningChanged = Signal(bool)

    def __init__(self, db: GalleryDatabase, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._db = db
        self._pool = QThreadPool(self)
        self._pool.setMaxThreadCount(max(2, min(4, os.cpu_count() or 2)))

        self._cancel_event = threading.Event()
        self._signals = _ScanSignals(self)
        self._signals.batchReady.connect(self._on_batch_ready)
        self._signals.removedReady.connect(self._on_removed_ready)
        self._signals.scanDone.connect(self._on_scan_done)

        self._watcher = QFileSystemWatcher(self)
        self._watcher.directoryChanged.connect(self._on_directory_changed)

        self._root_to_watched: dict[str, set[str]] = {}
        self._dir_to_root: dict[str, str] = {}
        self._active_scans: set[str] = set()
        self._pending_rescan: set[str] = set()
        self._debounce_timers: dict[str, QTimer] = {}

    @property
    def is_scanning(self) -> bool:
        return bool(self._active_scans)

    def scan_folder(self, folder_path: str) -> None:
        root = normalize_path(folder_path)
        if self._cancel_event.is_set():
            return
        if root in self._active_scans:
            self._pending_rescan.add(root)
            return

        was_scanning = bool(self._active_scans)
        self._active_scans.add(root)
        self.scanStarted.emit(root)
        if not was_scanning:
            self.scanningChanged.emit(True)

        worker = _FolderScanRunnable(root, self._db, self._signals, self._cancel_event)
        self._pool.start(worker)

    def scan_all(self, folders: list[str]) -> None:
        for folder in folders:
            self.scan_folder(folder)

    def unwatch_folder(self, folder_path: str) -> None:
        root = normalize_path(folder_path)
        timer = self._debounce_timers.pop(root, None)
        if timer is not None:
            timer.stop()
            timer.deleteLater()

        self._pending_rescan.discard(root)
        watched = self._root_to_watched.pop(root, set())
        if watched:
            for d in watched:
                self._dir_to_root.pop(d, None)
            existing = [d for d in watched if d in self._watcher.directories()]
            if existing:
                self._watcher.removePaths(existing)

    def stop(self) -> None:
        self._cancel_event.set()
        for timer in list(self._debounce_timers.values()):
            timer.stop()
        self._debounce_timers.clear()
        dirs = self._watcher.directories()
        if dirs:
            self._watcher.removePaths(dirs)
        self._pool.clear()
        self._pool.waitForDone(1500)

    def _update_watched_dirs(self, root: str, dirs: list[str]) -> None:
        old_dirs = self._root_to_watched.get(root, set())
        new_dirs = {normalize_path(d) for d in dirs if os.path.isdir(d)}

        to_remove = old_dirs - new_dirs
        to_add = new_dirs - old_dirs

        if to_remove:
            for d in to_remove:
                self._dir_to_root.pop(d, None)
            currently_watched = set(self._watcher.directories())
            removable = [d for d in to_remove if d in currently_watched]
            if removable:
                self._watcher.removePaths(removable)

        if to_add:
            for d in to_add:
                self._dir_to_root[d] = root
            self._watcher.addPaths(list(to_add))

        self._root_to_watched[root] = new_dirs

    @Slot(str)
    def _on_directory_changed(self, changed_dir: str) -> None:
        norm = normalize_path(changed_dir)
        root = self._dir_to_root.get(norm)
        if not root:
            return

        timer = self._debounce_timers.get(root)
        if timer is None:
            timer = QTimer(self)
            timer.setSingleShot(True)
            timer.setInterval(450)
            timer.timeout.connect(self._make_rescan_callback(root))
            self._debounce_timers[root] = timer
        timer.start()

    def _make_rescan_callback(self, root: str) -> Callable[[], None]:
        def _trigger() -> None:
            if not self._cancel_event.is_set() and root in self._root_to_watched:
                self.scan_folder(root)

        return _trigger

    @Slot(str, list)
    def _on_batch_ready(self, folder: str, records: list) -> None:
        if not self._cancel_event.is_set():
            self.photosBatchDiscovered.emit(folder, records)

    @Slot(str, list)
    def _on_removed_ready(self, folder: str, paths: list) -> None:
        if not self._cancel_event.is_set():
            self.photosRemoved.emit(folder, paths)

    @Slot(str, list)
    def _on_scan_done(self, folder: str, watched_dirs: list) -> None:
        if self._cancel_event.is_set():
            return
        self._update_watched_dirs(folder, watched_dirs)
        self._active_scans.discard(folder)
        self.scanFinished.emit(folder)

        if folder in self._pending_rescan:
            self._pending_rescan.discard(folder)
            self.scan_folder(folder)
            return

        if not self._active_scans:
            self.scanningChanged.emit(False)
