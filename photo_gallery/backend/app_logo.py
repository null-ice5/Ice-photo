"""Borderless pure line-art vector logo (Hexagonal Ice-Aperture) and QIcon for Ice-Photo."""

from __future__ import annotations

from functools import lru_cache
from pathlib import Path
import sys
from urllib.parse import quote

from PySide6.QtCore import QByteArray, Qt
from PySide6.QtGui import QIcon, QPainter, QPixmap
from PySide6.QtSvg import QSvgRenderer

_ICON_SIZES = (16, 24, 32, 48, 64, 128, 256)

_DARK_STROKE = "#38BDF8"
_LIGHT_STROKE = "#2563EB"

_MARK_STROKES = (
    "<polygon points='12,2.5 20.23,7.25 20.23,16.75 12,21.5 3.77,16.75 3.77,7.25'/>"
    "<line x1='12' y1='8' x2='20.23' y2='12.75'/>"
    "<line x1='15.46' y1='10' x2='15.46' y2='19.5'/>"
    "<line x1='15.46' y1='14' x2='7.23' y2='18.75'/>"
    "<line x1='12' y1='16' x2='3.77' y2='11.25'/>"
    "<line x1='8.54' y1='14' x2='8.54' y2='4.5'/>"
    "<line x1='8.54' y1='10' x2='16.77' y2='5.25'/>"
)


@lru_cache(maxsize=16)
def get_logo_mark_svg(color: str = _DARK_STROKE, stroke_width: float = 1.65) -> str:
    """Return the borderless 24x24 pure single-stroke Hexagonal Ice-Aperture SVG."""
    return (
        f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' "
        f"fill='none' stroke='{color}' stroke-width='{stroke_width}' "
        f"stroke-linecap='round' stroke-linejoin='round'>"
        f"{_MARK_STROKES}</svg>"
    )


@lru_cache(maxsize=4)
def get_logo_svg(dark_mode: bool = True) -> str:
    """Return the borderless 24x24 line-art SVG tinted for Dark or Light mode."""
    return get_logo_mark_svg(_DARK_STROKE if dark_mode else _LIGHT_STROKE)


@lru_cache(maxsize=4)
def get_sidebar_logo_data_uri(dark_mode: bool = True) -> str:
    """Return URL-encoded data:image/svg+xml URI for the borderless sidebar logo mark."""
    return "data:image/svg+xml;utf8," + quote(get_logo_svg(dark_mode=dark_mode), safe="")


@lru_cache(maxsize=1)
def get_app_icon_svg() -> str:
    """Return the borderless transparent-background taskbar icon SVG."""
    return get_logo_mark_svg(_DARK_STROKE, stroke_width=1.65)


def get_custom_ico_path() -> Path | None:
    """Locate the custom multi-size ice_photo.ico in assets/ or build/ (frozen-safe)."""
    if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS"):
        base_dir = Path(sys._MEIPASS)
        candidates = [base_dir / "assets" / "ice_photo.ico"]
    else:
        base_dir = Path(__file__).resolve().parent.parent
        candidates = [
            base_dir / "build" / "ice_photo.ico",
            base_dir / "assets" / "ice_photo.ico",
        ]

    existing = [p for p in candidates if p.is_file() and p.stat().st_size > 0]
    if not existing:
        return None
    # Prefer the most recently updated copy so replacing build/ice_photo.ico takes effect immediately
    existing.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    return existing[0]


def build_app_icon() -> QIcon:
    """Load the custom multi-size ice_photo.ico for taskbar/titlebar, with SVG fallback."""
    ico_path = get_custom_ico_path()
    if ico_path is not None:
        custom_icon = QIcon(str(ico_path))
        if not custom_icon.isNull() and custom_icon.availableSizes():
            return custom_icon

    icon = QIcon()
    svg_bytes = QByteArray(get_app_icon_svg().encode("utf-8"))
    renderer = QSvgRenderer(svg_bytes)
    if not renderer.isValid():
        return icon

    for size in _ICON_SIZES:
        pixmap = QPixmap(size, size)
        pixmap.fill(Qt.GlobalColor.transparent)
        painter = QPainter(pixmap)
        painter.setRenderHint(QPainter.RenderHint.Antialiasing, True)
        painter.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform, True)
        renderer.render(painter)
        painter.end()
        icon.addPixmap(pixmap)

    return icon
