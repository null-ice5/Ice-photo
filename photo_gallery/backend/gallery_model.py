"""QAbstractListModel and controller exposed to QML for ultra-smooth browsing."""

from __future__ import annotations

import base64
import datetime
import os
import re
import subprocess
import sys
from dataclasses import dataclass

from PySide6.QtCore import (
    QAbstractListModel,
    QByteArray,
    QModelIndex,
    QObject,
    QUrl,
    Property,
    Qt,
    Signal,
    Slot,
)
from PySide6.QtGui import QGuiApplication, QImageIOHandler, QImageReader

from .database import GalleryDatabase, normalize_path
from .scanner import FolderScanner

EXTERNAL_IMAGE_EXTENSIONS: frozenset[str] = frozenset(
    {
        ".jpg",
        ".jpeg",
        ".png",
        ".webp",
        ".bmp",
        ".gif",
        ".tif",
        ".tiff",
        ".avif",
        ".heic",
    }
)

_NATURAL_SPLIT_RE = re.compile(r"(\d+)")


def _supported_open_extensions() -> frozenset[str]:
    if QGuiApplication.instance() is None:
        return EXTERNAL_IMAGE_EXTENSIONS
    qt_exts = {
        f".{bytes(fmt).decode('ascii', errors='ignore').lower()}"
        for fmt in QImageReader.supportedImageFormats()
    }
    return EXTERNAL_IMAGE_EXTENSIONS | qt_exts


def is_supported_image_file(file_path: str) -> bool:
    """Return True if path points to an existing local image file supported for Quick-View."""
    if not file_path:
        return False
    try:
        if not os.path.isfile(file_path):
            return False
    except OSError:
        return False
    _, ext = os.path.splitext(file_path)
    return ext.lower() in _supported_open_extensions()


def _natural_sort_key(filename: str) -> list[tuple[int, int | str]]:
    """Explorer-style natural case-insensitive sort key (e.g., IMG_2 before IMG_10)."""
    parts = _NATURAL_SPLIT_RE.split(filename.lower())
    return [(0, int(p)) if p.isdigit() else (1, p) for p in parts if p]

VALID_FOLDER_ICONS: frozenset[str] = frozenset(
    {
        "folder",
        "image",
        "camera",
        "star",
        "heart",
        "sparkles",
        "palette",
        "gamepad",
        "film",
        "book",
        "globe",
        "bookmark",
        "archive",
        "flame",
        "moon",
        "layers",
    }
)

_HEX_COLOR_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")

SIDEBAR_MIN_WIDTH = 175
SIDEBAR_MAX_WIDTH = 360
SIDEBAR_DEFAULT_WIDTH = 230

VALID_BG_MODES: frozenset[str] = frozenset({"solid", "image"})
BG_PANEL_OPACITY_MIN = 0.10
BG_PANEL_OPACITY_MAX = 0.85
BG_PANEL_OPACITY_DEFAULT = 0.38
BG_IMAGE_BLUR_DEFAULT = 0.35
BG_IMAGE_DIM_MIN = 0.0
BG_IMAGE_DIM_MAX = 0.75
BG_IMAGE_DIM_DEFAULT = 0.25


@dataclass(slots=True)
class PhotoRecord:
    path: str
    folder: str
    filename: str
    mtime: float
    size: int
    file_url: str
    thumb_url: str
    date_label: str
    size_label: str


def _format_size(num_bytes: int) -> str:
    if num_bytes < 1024:
        return f"{num_bytes} B"
    if num_bytes < 1024 * 1024:
        return f"{num_bytes / 1024:.1f} KB"
    if num_bytes < 1024 * 1024 * 1024:
        return f"{num_bytes / (1024 * 1024):.1f} MB"
    return f"{num_bytes / (1024 * 1024 * 1024):.2f} GB"


def _format_date(timestamp: float, today: datetime.date) -> str:
    try:
        dt = datetime.datetime.fromtimestamp(timestamp)
    except (OSError, OverflowError, ValueError):
        return ""
    d = dt.date()
    delta = (today - d).days
    if delta == 0:
        return "Today"
    if delta == 1:
        return "Yesterday"
    if d.year == today.year:
        return dt.strftime("%b %d").replace(" 0", " ")
    return dt.strftime("%b %d, %Y").replace(" 0", " ")


def _make_record(row: tuple[str, str, str, float, int], today: datetime.date) -> PhotoRecord:
    path, folder, filename, mtime, size = row
    file_url = QUrl.fromLocalFile(path).toString(QUrl.ComponentFormattingOption.FullyEncoded)
    encoded_b64 = base64.urlsafe_b64encode(path.encode("utf-8")).decode("ascii")
    mtime_token = int(mtime * 1000)
    thumb_url = f"image://thumbs/b64/{encoded_b64}?m={mtime_token}"
    return PhotoRecord(
        path=path,
        folder=folder,
        filename=filename,
        mtime=mtime,
        size=size,
        file_url=file_url,
        thumb_url=thumb_url,
        date_label=_format_date(mtime, today),
        size_label=_format_size(size),
    )


class GalleryModel(QAbstractListModel):
    """Virtualized photo list model backed by SQLite + incremental folder scanner."""

    PathRole = Qt.ItemDataRole.UserRole + 1
    FileUrlRole = Qt.ItemDataRole.UserRole + 2
    ThumbUrlRole = Qt.ItemDataRole.UserRole + 3
    FilenameRole = Qt.ItemDataRole.UserRole + 4
    FolderRole = Qt.ItemDataRole.UserRole + 5
    MtimeRole = Qt.ItemDataRole.UserRole + 6
    DateLabelRole = Qt.ItemDataRole.UserRole + 7
    SizeRole = Qt.ItemDataRole.UserRole + 8
    SizeLabelRole = Qt.ItemDataRole.UserRole + 9

    countChanged = Signal()
    foldersChanged = Signal()
    activeFolderChanged = Signal()
    sortOrderChanged = Signal()
    searchQueryChanged = Signal()
    isScanningChanged = Signal()
    totalPhotoCountChanged = Signal()
    preferencesChanged = Signal()
    bgPreferencesChanged = Signal()
    quickViewChanged = Signal()
    externalFileOpened = Signal(int)

    def __init__(
        self,
        db: GalleryDatabase,
        scanner: FolderScanner,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._db = db
        self._scanner = scanner

        self._photos: list[PhotoRecord] = []
        self._path_to_index: dict[str, int] = {}
        self._folders: list[dict] = []
        self._total_photo_count: int = 0

        # Transient non-destructive Quick-View list for CLI / "Open With" external images
        self._quick_view_active: bool = False
        self._quick_view_photos: list[PhotoRecord] = []

        self._active_folder: str = ""
        self._sort_order: str = self._db.get_setting("sort_order", "date_desc")
        self._search_query: str = ""

        # Lightweight persisted UI preferences
        self._is_dark_theme: bool = self._db.get_setting("dark_theme", "1") != "0"
        try:
            self._tile_size: int = max(110, min(340, int(self._db.get_setting("tile_size", "190"))))
        except ValueError:
            self._tile_size = 190
        self._crop_thumbnails: bool = self._db.get_setting("crop_thumbnails", "1") != "0"
        self._sidebar_visible: bool = self._db.get_setting("sidebar_visible", "1") != "0"
        try:
            saved_w = int(self._db.get_setting("sidebar_width", str(SIDEBAR_DEFAULT_WIDTH)))
            self._sidebar_width: int = max(SIDEBAR_MIN_WIDTH, min(SIDEBAR_MAX_WIDTH, saved_w))
        except ValueError:
            self._sidebar_width = SIDEBAR_DEFAULT_WIDTH

        # Wallpaper & UI transparency preferences (strictly 'solid' or 'image')
        raw_bg_mode = self._db.get_setting("bg_mode", "solid").strip().lower()
        if raw_bg_mode not in VALID_BG_MODES:
            # Automatically migrate legacy 'glass' (or any invalid value) to 'solid'
            self._bg_mode: str = "solid"
            if raw_bg_mode != "solid":
                self._db.set_setting("bg_mode", "solid")
        else:
            self._bg_mode = raw_bg_mode

        self._bg_image_path: str = self._db.get_setting("bg_image_path", "").strip()
        if self._bg_mode == "image" and (
            not self._bg_image_path or not os.path.isfile(self._bg_image_path)
        ):
            # Safely fall back to solid if previously saved wallpaper was deleted/moved
            self._bg_mode = "solid"
            self._db.set_setting("bg_mode", "solid")

        raw_panel = self._db.get_setting(
            "bg_panel_opacity",
            self._db.get_setting("bg_tint_opacity", str(BG_PANEL_OPACITY_DEFAULT)),
        )
        try:
            self._bg_panel_opacity: float = max(
                BG_PANEL_OPACITY_MIN, min(BG_PANEL_OPACITY_MAX, float(raw_panel))
            )
        except ValueError:
            self._bg_panel_opacity = BG_PANEL_OPACITY_DEFAULT

        try:
            raw_blur = float(self._db.get_setting("bg_image_blur", str(BG_IMAGE_BLUR_DEFAULT)))
            self._bg_image_blur: float = max(0.0, min(1.0, raw_blur))
        except ValueError:
            self._bg_image_blur = BG_IMAGE_BLUR_DEFAULT

        try:
            raw_dim = float(self._db.get_setting("bg_image_dim", str(BG_IMAGE_DIM_DEFAULT)))
            self._bg_image_dim: float = max(BG_IMAGE_DIM_MIN, min(BG_IMAGE_DIM_MAX, raw_dim))
        except ValueError:
            self._bg_image_dim = BG_IMAGE_DIM_DEFAULT

        self._scanner.photosBatchDiscovered.connect(self._on_batch_discovered)
        self._scanner.photosRemoved.connect(self._on_photos_removed)
        self._scanner.scanFinished.connect(self._on_scan_finished)
        self._scanner.scanningChanged.connect(self._on_scanning_changed)

        self._reload_folders()
        self._reload_photos()

    def start_initial_scan(self) -> None:
        """Kick off background incremental scans for all saved folders after UI shows."""
        folder_paths = [f["path"] for f in self._folders]
        if folder_paths:
            self._scanner.scan_all(folder_paths)

    # ------------------------------------------------------------------
    # QAbstractListModel implementation
    # ------------------------------------------------------------------
    def rowCount(self, parent: QModelIndex = QModelIndex()) -> int:
        if parent.isValid():
            return 0
        return len(self._photos)

    def roleNames(self) -> dict[int, QByteArray]:
        return {
            self.PathRole: QByteArray(b"path"),
            self.FileUrlRole: QByteArray(b"fileUrl"),
            self.ThumbUrlRole: QByteArray(b"thumbUrl"),
            self.FilenameRole: QByteArray(b"filename"),
            self.FolderRole: QByteArray(b"folder"),
            self.MtimeRole: QByteArray(b"mtime"),
            self.DateLabelRole: QByteArray(b"dateLabel"),
            self.SizeRole: QByteArray(b"size"),
            self.SizeLabelRole: QByteArray(b"sizeLabel"),
        }

    def data(self, index: QModelIndex, role: int = Qt.ItemDataRole.DisplayRole):
        if not index.isValid():
            return None
        row = index.row()
        if row < 0 or row >= len(self._photos):
            return None

        item = self._photos[row]
        if role == self.PathRole:
            return item.path
        if role == self.FileUrlRole:
            return item.file_url
        if role == self.ThumbUrlRole:
            return item.thumb_url
        if role == self.FilenameRole:
            return item.filename
        if role == self.FolderRole:
            return item.folder
        if role == self.MtimeRole:
            return item.mtime
        if role == self.DateLabelRole:
            return item.date_label
        if role == self.SizeRole:
            return item.size
        if role == self.SizeLabelRole:
            return item.size_label
        return None

    # ------------------------------------------------------------------
    # Properties exposed to QML
    # ------------------------------------------------------------------
    @Property(int, notify=countChanged)
    def count(self) -> int:
        return len(self._photos)

    @Property("QVariantList", notify=foldersChanged)
    def folders(self) -> list[dict]:
        return self._folders

    @Property(str, notify=activeFolderChanged)
    def activeFolder(self) -> str:
        return self._active_folder

    @Property(str, notify=activeFolderChanged)
    def activeFolderName(self) -> str:
        if not self._active_folder:
            return "All Photos"
        return os.path.basename(self._active_folder) or self._active_folder

    @Property(str, notify=sortOrderChanged)
    def sortOrder(self) -> str:
        return self._sort_order

    @Property(str, notify=searchQueryChanged)
    def searchQuery(self) -> str:
        return self._search_query

    @Property(bool, notify=isScanningChanged)
    def isScanning(self) -> bool:
        return self._scanner.is_scanning

    @Property(int, notify=totalPhotoCountChanged)
    def totalPhotoCount(self) -> int:
        return self._total_photo_count

    @Property(bool, notify=preferencesChanged)
    def prefDarkTheme(self) -> bool:
        return self._is_dark_theme

    @Property(int, notify=preferencesChanged)
    def prefTileSize(self) -> int:
        return self._tile_size

    @Property(bool, notify=preferencesChanged)
    def prefCropThumbnails(self) -> bool:
        return self._crop_thumbnails

    @Property(bool, notify=preferencesChanged)
    def prefSidebarVisible(self) -> bool:
        return self._sidebar_visible

    @Property(int, notify=preferencesChanged)
    def prefSidebarWidth(self) -> int:
        return self._sidebar_width

    @Property(str, notify=bgPreferencesChanged)
    def bgMode(self) -> str:
        return self._bg_mode

    @Property(str, notify=bgPreferencesChanged)
    def bgImagePath(self) -> str:
        return self._bg_image_path

    @Property(str, notify=bgPreferencesChanged)
    def bgImageUrl(self) -> str:
        if not self._bg_image_path or not os.path.isfile(self._bg_image_path):
            return ""
        return QUrl.fromLocalFile(self._bg_image_path).toString(
            QUrl.ComponentFormattingOption.FullyEncoded
        )

    @Property(float, notify=bgPreferencesChanged)
    def bgPanelOpacity(self) -> float:
        return self._bg_panel_opacity

    @Property(float, notify=bgPreferencesChanged)
    def bgImageBlur(self) -> float:
        return self._bg_image_blur

    @Property(float, notify=bgPreferencesChanged)
    def bgImageDim(self) -> float:
        return self._bg_image_dim

    @Property(bool, notify=quickViewChanged)
    def isQuickViewActive(self) -> bool:
        return self._quick_view_active

    @Property(int, notify=quickViewChanged)
    def quickViewCount(self) -> int:
        return len(self._quick_view_photos)

    # ------------------------------------------------------------------
    # QML-invokable slots
    # ------------------------------------------------------------------
    @Slot(str)
    def addFolder(self, folder_url_or_path: str) -> None:
        path = self._coerce_local_path(folder_url_or_path)
        if not path or not os.path.isdir(path):
            return
        norm = self._db.add_folder(path)
        self._reload_folders()
        self._scanner.scan_folder(norm)

    @Slot("QVariantList")
    def addFolders(self, urls_or_paths: list) -> None:
        added: list[str] = []
        for entry in urls_or_paths:
            path = self._coerce_local_path(str(entry))
            if path and os.path.isdir(path):
                added.append(self._db.add_folder(path))
        if added:
            self._reload_folders()
            self._scanner.scan_all(added)

    @Slot(str)
    def removeFolder(self, folder_path: str) -> None:
        norm = normalize_path(folder_path)
        self._scanner.unwatch_folder(norm)
        self._db.remove_folder(norm)
        if self._active_folder == norm:
            self._active_folder = ""
            self.activeFolderChanged.emit()
        self._reload_folders()
        self._reload_photos()

    @Slot(str)
    def selectFolder(self, folder_path: str) -> None:
        norm = normalize_path(folder_path) if folder_path else ""
        if norm == self._active_folder:
            return
        self._active_folder = norm
        self.activeFolderChanged.emit()
        self._reload_photos()

    @Slot(str)
    def setSortOrder(self, order: str) -> None:
        if order == self._sort_order:
            return
        self._sort_order = order
        self._db.set_setting("sort_order", order)
        self.sortOrderChanged.emit()
        self._reload_photos()

    @Slot(str)
    def setSearchQuery(self, query: str) -> None:
        if query == self._search_query:
            return
        self._search_query = query
        self.searchQueryChanged.emit()
        self._reload_photos()

    @Slot()
    def refreshAll(self) -> None:
        self._scanner.scan_all([f["path"] for f in self._folders])

    @Slot(str)
    def refreshFolder(self, folder_path: str) -> None:
        if folder_path:
            self._scanner.scan_folder(folder_path)
        else:
            self.refreshAll()

    @Slot(bool)
    def saveDarkTheme(self, is_dark: bool) -> None:
        self._is_dark_theme = bool(is_dark)
        self._db.set_setting("dark_theme", "1" if self._is_dark_theme else "0")
        self.preferencesChanged.emit()

    @Slot(int)
    def saveTileSize(self, size: int) -> None:
        clamped = max(110, min(340, int(size)))
        if clamped != self._tile_size:
            self._tile_size = clamped
            self._db.set_setting("tile_size", str(clamped))
            self.preferencesChanged.emit()

    @Slot(bool)
    def saveCropThumbnails(self, crop: bool) -> None:
        self._crop_thumbnails = bool(crop)
        self._db.set_setting("crop_thumbnails", "1" if self._crop_thumbnails else "0")
        self.preferencesChanged.emit()

    @Slot(bool)
    def saveSidebarVisible(self, visible: bool) -> None:
        self._sidebar_visible = bool(visible)
        self._db.set_setting("sidebar_visible", "1" if self._sidebar_visible else "0")
        self.preferencesChanged.emit()

    @Slot(int)
    def setSidebarWidth(self, width: int) -> None:
        clamped = max(SIDEBAR_MIN_WIDTH, min(SIDEBAR_MAX_WIDTH, int(width)))
        if clamped != self._sidebar_width:
            self._sidebar_width = clamped
            self._db.set_setting("sidebar_width", str(clamped))
            self.preferencesChanged.emit()

    @Slot(str)
    def setBgMode(self, mode: str) -> None:
        clean = mode.strip().lower() if isinstance(mode, str) else "solid"
        if clean not in VALID_BG_MODES:
            clean = "solid"
        if clean != self._bg_mode:
            self._bg_mode = clean
            self._db.set_setting("bg_mode", clean)
            self.bgPreferencesChanged.emit()

    @Slot(str)
    def setBgImagePath(self, url_or_path: str) -> None:
        if not url_or_path or not url_or_path.strip():
            if self._bg_image_path != "":
                self._bg_image_path = ""
                self._db.set_setting("bg_image_path", "")
                self.bgPreferencesChanged.emit()
            return
        local = self._coerce_local_path(url_or_path)
        if not local or not os.path.isfile(local):
            return
        if local != self._bg_image_path:
            self._bg_image_path = local
            self._db.set_setting("bg_image_path", local)
            self.bgPreferencesChanged.emit()

    @Slot(float)
    def setBgPanelOpacity(self, opacity: float) -> None:
        clamped = round(max(BG_PANEL_OPACITY_MIN, min(BG_PANEL_OPACITY_MAX, float(opacity))), 3)
        if abs(clamped - self._bg_panel_opacity) > 1e-4:
            self._bg_panel_opacity = clamped
            self._db.set_setting("bg_panel_opacity", f"{clamped:.3f}")
            self.bgPreferencesChanged.emit()

    @Slot(float)
    def setBgImageBlur(self, blur: float) -> None:
        clamped = round(max(0.0, min(1.0, float(blur))), 3)
        if abs(clamped - self._bg_image_blur) > 1e-4:
            self._bg_image_blur = clamped
            self._db.set_setting("bg_image_blur", f"{clamped:.3f}")
            self.bgPreferencesChanged.emit()

    @Slot(float)
    def setBgImageDim(self, dim: float) -> None:
        clamped = round(max(BG_IMAGE_DIM_MIN, min(BG_IMAGE_DIM_MAX, float(dim))), 3)
        if abs(clamped - self._bg_image_dim) > 1e-4:
            self._bg_image_dim = clamped
            self._db.set_setting("bg_image_dim", f"{clamped:.3f}")
            self.bgPreferencesChanged.emit()

    @Slot()
    def resetBgAppearance(self) -> None:
        self._bg_mode = "solid"
        self._bg_image_path = ""
        self._bg_panel_opacity = BG_PANEL_OPACITY_DEFAULT
        self._bg_image_blur = BG_IMAGE_BLUR_DEFAULT
        self._bg_image_dim = BG_IMAGE_DIM_DEFAULT
        self._db.set_setting("bg_mode", self._bg_mode)
        self._db.set_setting("bg_image_path", self._bg_image_path)
        self._db.set_setting("bg_panel_opacity", f"{self._bg_panel_opacity:.3f}")
        self._db.set_setting("bg_image_blur", f"{self._bg_image_blur:.3f}")
        self._db.set_setting("bg_image_dim", f"{self._bg_image_dim:.3f}")
        self.bgPreferencesChanged.emit()

    @Slot(str, str, str)
    def setFolderAppearance(self, folder_path: str, icon: str, color: str) -> None:
        """Validate and persist a folder's custom icon & accent color without rescanning."""
        if not folder_path:
            return
        norm = normalize_path(folder_path)
        clean_icon = icon.strip().lower() if isinstance(icon, str) else "folder"
        if clean_icon not in VALID_FOLDER_ICONS:
            clean_icon = "folder"

        clean_color = color.strip() if isinstance(color, str) else ""
        if clean_color and not _HEX_COLOR_RE.match(clean_color):
            clean_color = ""

        if self._db.set_folder_appearance(norm, clean_icon, clean_color):
            self._reload_folders()

    @Slot(int, result="QVariantMap")
    def getItem(self, index: int) -> dict:
        if index < 0 or index >= len(self._photos):
            return {}
        return self._record_to_dict(self._photos[index])

    @Slot(int, result="QVariantMap")
    def getQuickViewItem(self, index: int) -> dict:
        if index < 0 or index >= len(self._quick_view_photos):
            return {}
        return self._record_to_dict(self._quick_view_photos[index])

    @Slot(str)
    def openExternalFile(self, file_path: str) -> None:
        """Open an external image directly in Lightbox with sibling navigation without modifying SQLite."""
        local = self._coerce_local_path(file_path)
        if not local or not is_supported_image_file(local):
            return

        parent_dir = os.path.dirname(local)
        allowed_exts = _supported_open_extensions()
        today = datetime.date.today()

        siblings: list[tuple[str, str, str, float, int]] = []
        seen_target = False
        target_norm_case = os.path.normcase(local)

        if os.path.isdir(parent_dir):
            try:
                with os.scandir(parent_dir) as entries:
                    for entry in entries:
                        try:
                            if not entry.is_file(follow_symlinks=False):
                                continue
                        except OSError:
                            continue
                        _, ext = os.path.splitext(entry.name)
                        if ext.lower() not in allowed_exts:
                            continue
                        entry_path = normalize_path(entry.path)
                        try:
                            st = entry.stat(follow_symlinks=False)
                            mtime = float(st.st_mtime)
                            size = int(st.st_size)
                        except OSError:
                            mtime, size = 0.0, 0
                        if os.path.normcase(entry_path) == target_norm_case:
                            seen_target = True
                        siblings.append((entry_path, parent_dir, entry.name, mtime, size))
            except OSError:
                pass

        if not seen_target:
            try:
                st = os.stat(local)
                mtime, size = float(st.st_mtime), int(st.st_size)
            except OSError:
                mtime, size = 0.0, 0
            siblings.append((local, parent_dir, os.path.basename(local), mtime, size))

        siblings.sort(key=lambda row: _natural_sort_key(row[2]))
        records = [_make_record(row, today) for row in siblings]

        target_index = 0
        for idx, rec in enumerate(records):
            if os.path.normcase(rec.path) == target_norm_case:
                target_index = idx
                break

        self._quick_view_photos = records
        self._quick_view_active = True
        self.quickViewChanged.emit()
        self.externalFileOpened.emit(target_index)

    @Slot()
    def exitQuickView(self) -> None:
        """Clear transient Quick-View state and return cleanly to the saved library."""
        if not self._quick_view_active and not self._quick_view_photos:
            return
        self._quick_view_photos = []
        self._quick_view_active = False
        self.quickViewChanged.emit()

    @staticmethod
    def _record_to_dict(item: PhotoRecord) -> dict:
        return {
            "path": item.path,
            "fileUrl": item.file_url,
            "thumbUrl": item.thumb_url,
            "filename": item.filename,
            "folder": item.folder,
            "folderName": os.path.basename(item.folder) or item.folder,
            "mtime": item.mtime,
            "dateLabel": item.date_label,
            "size": item.size,
            "sizeLabel": item.size_label,
        }

    @Slot(str, result="QVariantMap")
    def getImageInfo(self, file_path: str) -> dict:
        """Read image dimensions & formatted timestamp directly from header (no pixel decode)."""
        if not file_path or not os.path.isfile(file_path):
            return {"width": 0, "height": 0, "dimensions": "", "modified": ""}
        w, h = 0, 0
        try:
            reader = QImageReader(file_path)
            reader.setAutoTransform(True)
            size = reader.size()
            if size.isValid():
                w, h = size.width(), size.height()
            # Account for EXIF 90/270-degree rotation in displayed dimensions
            transform = reader.transformation()
            if transform & QImageIOHandler.Transformation.TransformationRotate90:
                w, h = h, w
            del reader
        except Exception:
            w, h = 0, 0

        try:
            mtime = os.path.getmtime(file_path)
            modified = datetime.datetime.fromtimestamp(mtime).strftime("%b %d, %Y at %H:%M")
        except (OSError, OverflowError, ValueError):
            modified = ""

        dims = f"{w} × {h}" if (w > 0 and h > 0) else ""
        return {
            "width": w,
            "height": h,
            "dimensions": dims,
            "modified": modified,
        }

    @Slot(str)
    def revealInExplorer(self, file_path: str) -> None:
        if not file_path:
            return
        norm = normalize_path(file_path)
        if not os.path.exists(norm):
            return
        try:
            if sys.platform == "win32":
                subprocess.Popen(["explorer.exe", f"/select,{norm}"])
            elif sys.platform == "darwin":
                subprocess.Popen(["open", "-R", norm])
            else:
                subprocess.Popen(["xdg-open", os.path.dirname(norm)])
        except OSError:
            pass

    @Slot(str)
    def copyPathToClipboard(self, file_path: str) -> None:
        clipboard = QGuiApplication.clipboard()
        if clipboard is not None and file_path:
            clipboard.setText(normalize_path(file_path))

    # ------------------------------------------------------------------
    # Internal synchronization with database & scanner
    # ------------------------------------------------------------------
    @staticmethod
    def _coerce_local_path(value: str) -> str:
        if not value:
            return ""
        if value.startswith("file:"):
            local = QUrl(value).toLocalFile()
            return normalize_path(local) if local else ""
        return normalize_path(value)

    def _reload_folders(self) -> None:
        self._folders = self._db.get_folders()
        self._total_photo_count = self._db.get_total_count()
        self.foldersChanged.emit()
        self.totalPhotoCountChanged.emit()

    def _reload_photos(self) -> None:
        rows = self._db.get_photos(
            folder_path=self._active_folder,
            sort_order=self._sort_order,
            search_query=self._search_query,
        )
        today = datetime.date.today()
        records = [_make_record(row, today) for row in rows]

        self.beginResetModel()
        self._photos = records
        self._path_to_index = {rec.path: idx for idx, rec in enumerate(records)}
        self.endResetModel()
        self.countChanged.emit()

    def _matches_active_filter(self, folder: str, filename: str) -> bool:
        if self._active_folder and folder != self._active_folder:
            return False
        q = self._search_query.strip().lower()
        if q and q not in filename.lower():
            return False
        return True

    @Slot(str, list)
    def _on_batch_discovered(self, folder: str, records: list) -> None:
        self._reload_folders()

        today = datetime.date.today()
        new_items: list[PhotoRecord] = []
        updated_indices: list[int] = []

        for row in records:
            path, rec_folder, filename, mtime, size = row
            if not self._matches_active_filter(rec_folder, filename):
                continue
            existing_idx = self._path_to_index.get(path)
            rec = _make_record(row, today)
            if existing_idx is not None:
                self._photos[existing_idx] = rec
                updated_indices.append(existing_idx)
            else:
                new_items.append(rec)

        if updated_indices:
            min_i = min(updated_indices)
            max_i = max(updated_indices)
            self.dataChanged.emit(self.index(min_i, 0), self.index(max_i, 0))

        if new_items:
            start = len(self._photos)
            end = start + len(new_items) - 1
            self.beginInsertRows(QModelIndex(), start, end)
            for offset, rec in enumerate(new_items):
                self._path_to_index[rec.path] = start + offset
                self._photos.append(rec)
            self.endInsertRows()
            self.countChanged.emit()

    @Slot(str, list)
    def _on_photos_removed(self, folder: str, paths: list) -> None:
        self._reload_folders()
        if any(p in self._path_to_index for p in paths):
            self._reload_photos()

    @Slot(str)
    def _on_scan_finished(self, folder: str) -> None:
        self._reload_folders()
        # Recover gracefully if the active wallpaper image was deleted externally
        if self._bg_mode == "image" and (
            not self._bg_image_path or not os.path.isfile(self._bg_image_path)
        ):
            self._bg_mode = "solid"
            self._db.set_setting("bg_mode", "solid")
            self.bgPreferencesChanged.emit()
        # Re-query once scan finishes so final sort order matches SQLite cleanly
        if not self._active_folder or self._active_folder == folder:
            self._reload_photos()

    @Slot(bool)
    def _on_scanning_changed(self, _scanning: bool) -> None:
        self.isScanningChanged.emit()
