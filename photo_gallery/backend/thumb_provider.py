"""Asynchronous scaled thumbnail provider with L1 RAM LRU cache and L2 disk cache."""

from __future__ import annotations

import base64
import hashlib
import os
import threading
from collections import OrderedDict
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlsplit

import shiboken6
from PySide6.QtCore import (
    QMetaObject,
    QRunnable,
    QSize,
    QStandardPaths,
    QThreadPool,
    Qt,
    Slot,
)
from PySide6.QtGui import QImage, QImageReader
from PySide6.QtQuick import QQuickAsyncImageProvider, QQuickImageResponse, QQuickTextureFactory

from .database import normalize_path

THUMB_BUCKETS = (384, 768, 1280)
CACHE_VERSION = "v2_"
WEBP_CACHE_QUALITY = 90
MAX_ASPECT_MULTIPLIER = 3


def _select_bucket(requested_size: QSize) -> int:
    dim = max(requested_size.width(), requested_size.height())
    if dim <= 0:
        return 768
    for bucket in THUMB_BUCKETS:
        if dim <= bucket:
            return bucket
    return THUMB_BUCKETS[-1]


def _default_cache_dir() -> Path:
    local_app_data = os.environ.get("LOCALAPPDATA")
    if local_app_data:
        thumb_dir = Path(local_app_data) / "Ice-Photo" / "thumb_cache"
    else:
        loc = QStandardPaths.writableLocation(QStandardPaths.StandardLocation.CacheLocation)
        base = Path(loc) if loc else Path.home() / ".ice-photo"
        thumb_dir = base / "thumb_cache"
    thumb_dir.mkdir(parents=True, exist_ok=True)
    return thumb_dir


def _compute_scaled_size(orig_w: int, orig_h: int, bucket: int) -> QSize:
    """Compute a fast DCT-friendly target size covering the tile bucket without upscaling."""
    if orig_w <= 0 or orig_h <= 0:
        return QSize(bucket, bucket)

    short_edge = min(orig_w, orig_h)
    long_edge = max(orig_w, orig_h)

    if short_edge <= bucket and long_edge <= bucket * MAX_ASPECT_MULTIPLIER:
        return QSize(orig_w, orig_h)

    scale = bucket / float(short_edge)
    if long_edge * scale > bucket * MAX_ASPECT_MULTIPLIER:
        scale = (bucket * MAX_ASPECT_MULTIPLIER) / float(long_edge)
    scale = min(1.0, scale)

    target_w = max(1, int(round(orig_w * scale)))
    target_h = max(1, int(round(orig_h * scale)))
    return QSize(target_w, target_h)


class _RamImageCache:
    """Thread-safe MB-bounded LRU cache so long HiDPI sessions stay strictly memory-capped."""

    def __init__(self, max_mb: int = 160, max_items: int = 600) -> None:
        self._max_bytes = max(32, int(max_mb)) * 1024 * 1024
        self._max_items = max(32, int(max_items))
        self._current_bytes = 0
        self._entries: OrderedDict[tuple[str, str, int], tuple[QImage, int]] = OrderedDict()
        self._lock = threading.Lock()

    @property
    def current_bytes(self) -> int:
        with self._lock:
            return self._current_bytes

    @property
    def max_bytes(self) -> int:
        return self._max_bytes

    def get(self, key: tuple[str, str, int]) -> QImage | None:
        with self._lock:
            entry = self._entries.get(key)
            if entry is None:
                return None
            self._entries.move_to_end(key)
            return entry[0]

    def put(self, key: tuple[str, str, int], image: QImage) -> None:
        if image.isNull():
            return
        size_bytes = int(image.sizeInBytes())
        if size_bytes <= 0 or size_bytes > self._max_bytes:
            return
        with self._lock:
            old = self._entries.pop(key, None)
            if old is not None:
                self._current_bytes -= old[1]
            self._entries[key] = (image, size_bytes)
            self._current_bytes += size_bytes

            while (
                self._current_bytes > self._max_bytes
                or len(self._entries) > self._max_items
            ) and self._entries:
                _, (_, evicted_bytes) = self._entries.popitem(last=False)
                self._current_bytes -= evicted_bytes

    def clear(self) -> None:
        with self._lock:
            self._entries.clear()
            self._current_bytes = 0


class _ThumbResponse(QQuickImageResponse):
    """Async image response with safe cancellation and lifetime tracking."""

    def __init__(self, on_complete_cleanup) -> None:
        super().__init__()
        self._image = QImage()
        self._error = ""
        self._cancelled = False
        self._finished_emitted = False
        self._lock = threading.Lock()
        self._cleanup = on_complete_cleanup

    @property
    def is_cancelled(self) -> bool:
        with self._lock:
            return self._cancelled

    def cancel(self) -> None:
        should_emit = False
        with self._lock:
            if not self._cancelled:
                self._cancelled = True
                if not self._finished_emitted:
                    self._finished_emitted = True
                    should_emit = True
        if should_emit:
            self._emit_finished_queued()

    def complete(self, image: QImage, error: str = "") -> None:
        should_emit = False
        with self._lock:
            if self._cancelled or self._finished_emitted:
                return
            self._image = image
            self._error = error
            self._finished_emitted = True
            should_emit = True
        if should_emit:
            self._emit_finished_queued()

    def _emit_finished_queued(self) -> None:
        if shiboken6.isValid(self):
            QMetaObject.invokeMethod(
                self,
                "_deliverFinished",
                Qt.ConnectionType.QueuedConnection,
            )

    @Slot()
    def _deliverFinished(self) -> None:
        try:
            if shiboken6.isValid(self):
                self.finished.emit()
        finally:
            if self._cleanup is not None:
                self._cleanup(self)
                self._cleanup = None

    def textureFactory(self):
        if self._image.isNull():
            return None
        return QQuickTextureFactory.textureFactoryForImage(self._image)

    def errorString(self) -> str:
        return self._error


class _ThumbDecodeRunnable(QRunnable):
    """Worker runnable: checks L2 disk cache, else decodes scaled thumbnail with QImageReader."""

    def __init__(
        self,
        file_path: str,
        mtime_token: str,
        bucket: int,
        cache_dir: Path,
        ram_cache: _RamImageCache,
        response: _ThumbResponse,
        shutdown_event: threading.Event,
    ) -> None:
        super().__init__()
        self.setAutoDelete(True)
        self._file_path = file_path
        self._mtime_token = mtime_token
        self._bucket = bucket
        self._cache_dir = cache_dir
        self._ram_cache = ram_cache
        self._response = response
        self._shutdown = shutdown_event

    def _disk_cache_path(self) -> Path:
        raw_key = f"{CACHE_VERSION}{self._file_path}|{self._mtime_token}|{self._bucket}".encode(
            "utf-8", "replace"
        )
        digest = hashlib.blake2b(raw_key, digest_size=16).hexdigest()
        subdir = self._cache_dir / digest[:2]
        return subdir / f"{CACHE_VERSION}{digest}.webp"

    def run(self) -> None:
        if self._shutdown.is_set() or self._response.is_cancelled:
            return

        try:
            cache_key = (self._file_path, self._mtime_token, self._bucket)

            # Re-check L1 RAM cache in case another identical request just populated it
            cached = self._ram_cache.get(cache_key)
            if cached is not None:
                self._response.complete(cached)
                return

            # Check L2 disk cache
            disk_path = self._disk_cache_path()
            if disk_path.is_file():
                img = QImage(str(disk_path))
                if not img.isNull():
                    self._ram_cache.put(cache_key, img)
                    self._response.complete(img)
                    return

            if self._shutdown.is_set() or self._response.is_cancelled:
                return

            # Fast-fail missing, unreadable, or 0-byte files cleanly
            try:
                if not os.path.isfile(self._file_path) or os.path.getsize(self._file_path) <= 0:
                    self._response.complete(QImage(), "File missing or empty")
                    return
            except OSError:
                self._response.complete(QImage(), "File unreadable")
                return

            # Stage 1: Fast DCT intermediate decode (up to 2x target size to preserve fine detail)
            reader = QImageReader(self._file_path)
            reader.setAutoTransform(True)
            orig_size = reader.size()
            if orig_size.isValid():
                pre_target = _compute_scaled_size(orig_size.width(), orig_size.height(), self._bucket)
                inter_w = min(orig_size.width(), pre_target.width() * 2)
                inter_h = min(orig_size.height(), pre_target.height() * 2)
                if inter_w < orig_size.width() or inter_h < orig_size.height():
                    reader.setScaledSize(QSize(max(1, inter_w), max(1, inter_h)))

            image = reader.read()
            err_msg = reader.errorString() if image.isNull() else ""
            del reader
            if image.isNull():
                self._response.complete(QImage(), err_msg or "Decode failed")
                return

            # Stage 2: High-quality smooth downscale to exact target bucket (EXIF-orientation safe)
            final_target = _compute_scaled_size(image.width(), image.height(), self._bucket)
            if image.width() > final_target.width() or image.height() > final_target.height():
                image = image.scaled(
                    final_target,
                    Qt.AspectRatioMode.KeepAspectRatio,
                    Qt.TransformationMode.SmoothTransformation,
                )

            if self._shutdown.is_set() or self._response.is_cancelled:
                return

            # Save to L2 high-quality WebP disk cache atomically
            tmp_path = disk_path.with_name(f"{disk_path.stem}.{threading.get_ident()}.tmp.webp")
            try:
                disk_path.parent.mkdir(parents=True, exist_ok=True)
                if image.save(str(tmp_path), "WEBP", WEBP_CACHE_QUALITY):
                    os.replace(tmp_path, disk_path)
                elif tmp_path.exists():
                    tmp_path.unlink(missing_ok=True)
            except OSError:
                try:
                    tmp_path.unlink(missing_ok=True)
                except OSError:
                    pass

            self._ram_cache.put(cache_key, image)
            self._response.complete(image)
        except Exception as exc:
            self._response.complete(QImage(), str(exc) or "Thumbnail decode error")


def _decode_provider_path(raw_path: str) -> str:
    """Decode base64-encoded path (immune to #, %, ?, &, Unicode) with legacy fallback."""
    if raw_path.startswith("b64/"):
        token = raw_path[4:]
        pad = "=" * ((4 - len(token) % 4) % 4)
        try:
            decoded = base64.urlsafe_b64decode((token + pad).encode("ascii")).decode("utf-8")
            return normalize_path(decoded)
        except Exception:
            pass
    return normalize_path(unquote(raw_path))


class ThumbnailProvider(QQuickAsyncImageProvider):
    """QQuickAsyncImageProvider serving fast scaled thumbnails with MB-capped RAM + Disk cache."""

    def __init__(
        self,
        cache_dir: str | Path | None = None,
        max_ram_mb: int = 160,
        max_ram_items: int = 600,
    ) -> None:
        super().__init__()
        self._cache_dir = Path(cache_dir) if cache_dir is not None else _default_cache_dir()
        self._cache_dir.mkdir(parents=True, exist_ok=True)
        self._ram_cache = _RamImageCache(max_mb=max_ram_mb, max_items=max_ram_items)

        self._pool = QThreadPool()
        self._pool.setMaxThreadCount(max(2, min(8, os.cpu_count() or 4)))

        self._shutdown_event = threading.Event()
        self._active_lock = threading.Lock()
        self._active_responses: set[_ThumbResponse] = set()

    def _release_response(self, response: _ThumbResponse) -> None:
        with self._active_lock:
            self._active_responses.discard(response)

    def requestImageResponse(self, id: str, requestedSize: QSize) -> QQuickImageResponse:
        response = _ThumbResponse(self._release_response)
        with self._active_lock:
            self._active_responses.add(response)

        if self._shutdown_event.is_set():
            response.complete(QImage(), "Shutting down")
            return response

        # Parse image://thumbs/b64/<urlsafe_b64>?m=<mtime_token> (safe with #, %, ?, &, Unicode)
        parts = urlsplit(id)
        file_path = _decode_provider_path(parts.path)
        query = parse_qs(parts.query)
        mtime_token = query.get("m", ["0"])[0]
        bucket = _select_bucket(requestedSize)

        cache_key = (file_path, mtime_token, bucket)
        cached = self._ram_cache.get(cache_key)
        if cached is not None:
            # Always emit finished queued so Qt has time to connect its slot after return
            response.complete(cached)
            return response

        worker = _ThumbDecodeRunnable(
            file_path=file_path,
            mtime_token=mtime_token,
            bucket=bucket,
            cache_dir=self._cache_dir,
            ram_cache=self._ram_cache,
            response=response,
            shutdown_event=self._shutdown_event,
        )
        self._pool.start(worker)
        return response

    def shutdown(self) -> None:
        self._shutdown_event.set()
        self._pool.clear()
        with self._active_lock:
            pending = list(self._active_responses)
        for resp in pending:
            resp.cancel()
        self._pool.waitForDone(1500)
        self._ram_cache.clear()
