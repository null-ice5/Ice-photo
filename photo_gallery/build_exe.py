"""Build script for Ice-Photo Windows 11 executable (--onedir) and Inno Setup 6 installer.

Usage:
    python build_exe.py              # Generate build/ice_photo.ico + dist/Ice-Photo/Ice-Photo.exe
    python build_exe.py --installer  # Also compile dist/Ice-Photo-Setup-1.0.0.exe via Inno Setup 6
    python build_exe.py --ico-only   # Only regenerate build/ice_photo.ico from backend/app_logo.py
"""

from __future__ import annotations

import argparse
import os
import shutil
import struct
import subprocess
import sys
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent
ASSETS_DIR = PROJECT_DIR / "assets"
ASSETS_ICO_PATH = ASSETS_DIR / "ice_photo.ico"
BUILD_DIR = PROJECT_DIR / "build"
DIST_DIR = PROJECT_DIR / "dist"
ICO_PATH = BUILD_DIR / "ice_photo.ico"
ISS_PATH = PROJECT_DIR / "installer" / "ice_photo.iss"
APP_NAME = "Ice-Photo"
APP_VERSION = "1.0.0"

ICO_SIZES = (16, 24, 32, 48, 64, 128, 256)

# Exclude heavy unused Qt modules while keeping QtCore, QtGui, QtQml, QtQuick,
# QtQuickControls2, QtSvg, and QtNetwork (required for single-instance IPC).
EXCLUDED_MODULES = (
    "PySide6.Qt3DAnimation",
    "PySide6.Qt3DCore",
    "PySide6.Qt3DExtras",
    "PySide6.Qt3DInput",
    "PySide6.Qt3DLogic",
    "PySide6.Qt3DRender",
    "PySide6.QtBluetooth",
    "PySide6.QtCharts",
    "PySide6.QtConcurrent",
    "PySide6.QtDataVisualization",
    "PySide6.QtDBus",
    "PySide6.QtDesigner",
    "PySide6.QtGraphs",
    "PySide6.QtHelp",
    "PySide6.QtHttpServer",
    "PySide6.QtLocation",
    "PySide6.QtMultimedia",
    "PySide6.QtMultimediaWidgets",
    "PySide6.QtNfc",
    "PySide6.QtOpenGLWidgets",
    "PySide6.QtPdf",
    "PySide6.QtPdfWidgets",
    "PySide6.QtPositioning",
    "PySide6.QtPrintSupport",
    "PySide6.QtQuick3D",
    "PySide6.QtRemoteObjects",
    "PySide6.QtScxml",
    "PySide6.QtSensors",
    "PySide6.QtSerialBus",
    "PySide6.QtSerialPort",
    "PySide6.QtSpatialAudio",
    "PySide6.QtSql",
    "PySide6.QtStateMachine",
    "PySide6.QtTest",
    "PySide6.QtTextToSpeech",
    "PySide6.QtUiTools",
    "PySide6.QtWebChannel",
    "PySide6.QtWebEngineCore",
    "PySide6.QtWebEngineQuick",
    "PySide6.QtWebEngineWidgets",
    "PySide6.QtWebSockets",
    "PySide6.QtWidgets",
    "PySide6.QtXml",
    "tkinter",
)


def _encode_ico_dib_frame(image) -> bytes:
    """Encode a square QImage (ARGB32) as a 32-bit BGRA ICO DIB + AND mask."""
    from PySide6.QtGui import QImage

    img = image.convertToFormat(QImage.Format.Format_ARGB32)
    size = img.width()
    row_bytes = size * 4
    bits = memoryview(img.constBits())
    stride = img.bytesPerLine()

    # ICO DIB pixel rows are stored bottom-up in BGRA order (matches little-endian ARGB32)
    pixel_chunks = [
        bytes(bits[y * stride : y * stride + row_bytes])
        for y in range(size - 1, -1, -1)
    ]
    pixel_data = b"".join(pixel_chunks)

    # 1-bpp AND mask padded to 32-bit boundary per row (zeroed; alpha channel controls mask)
    mask_stride = ((size + 31) // 32) * 4
    mask_data = b"\x00" * (mask_stride * size)

    header = struct.pack(
        "<IiiHHIIiiII",
        40,  # biSize
        size,  # biWidth
        size * 2,  # biHeight (color + AND mask)
        1,  # biPlanes
        32,  # biBitCount
        0,  # biCompression (BI_RGB)
        len(pixel_data) + len(mask_data),  # biSizeImage
        0,  # biXPelsPerMeter
        0,  # biYPelsPerMeter
        0,  # biClrUsed
        0,  # biClrImportant
    )
    return header + pixel_data + mask_data


def _encode_ico_png_frame(image) -> bytes:
    """Encode a QImage as compressed PNG bytes (standard for 256x256 Vista+ ICO entries)."""
    from PySide6.QtCore import QBuffer, QByteArray, QIODevice

    byte_array = QByteArray()
    buf = QBuffer(byte_array)
    buf.open(QIODevice.OpenModeFlag.WriteOnly)
    image.save(buf, "PNG")
    buf.close()
    return bytes(byte_array)


def generate_ico(output_path: Path = ICO_PATH) -> Path:
    """Rasterize backend/app_logo.py purely in memory and write a multi-size Windows .ico."""
    if str(PROJECT_DIR) not in sys.path:
        sys.path.insert(0, str(PROJECT_DIR))

    from PySide6.QtCore import QByteArray, Qt
    from PySide6.QtGui import QGuiApplication, QImage, QPainter
    from PySide6.QtSvg import QSvgRenderer

    from backend.app_logo import get_app_icon_svg

    app = QGuiApplication.instance()
    if app is None:
        app = QGuiApplication([sys.argv[0]])

    svg_bytes = QByteArray(get_app_icon_svg().encode("utf-8"))
    renderer = QSvgRenderer(svg_bytes)
    if not renderer.isValid():
        raise RuntimeError("Programmatic Ice-Photo SVG failed QSvgRenderer validation")

    frames: list[tuple[int, bytes]] = []
    for size in ICO_SIZES:
        img = QImage(size, size, QImage.Format.Format_ARGB32)
        img.fill(Qt.GlobalColor.transparent)
        painter = QPainter(img)
        painter.setRenderHint(QPainter.RenderHint.Antialiasing, True)
        painter.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform, True)
        renderer.render(painter)
        painter.end()

        if size >= 256:
            payload = _encode_ico_png_frame(img)
        else:
            payload = _encode_ico_dib_frame(img)
        frames.append((size, payload))

    output_path.parent.mkdir(parents=True, exist_ok=True)
    header = struct.pack("<HHH", 0, 1, len(frames))
    offset = 6 + 16 * len(frames)
    entries = []
    for size, payload in frames:
        dim_byte = 0 if size >= 256 else size
        entries.append(
            struct.pack(
                "<BBBBHHII",
                dim_byte,
                dim_byte,
                0,
                0,
                1,
                32,
                len(payload),
                offset,
            )
        )
        offset += len(payload)

    ico_bytes = header + b"".join(entries) + b"".join(p for _, p in frames)
    output_path.write_bytes(ico_bytes)
    print(f"[build_exe] Generated {output_path} ({len(ico_bytes):,} bytes, {len(frames)} sizes)")
    return output_path


def resolve_or_generate_ico(force_regenerate: bool = False) -> Path:
    """Use the canonical custom assets/ice_photo.ico (or generate a fallback if missing)."""
    if not force_regenerate:
        assets_exists = ASSETS_ICO_PATH.is_file() and ASSETS_ICO_PATH.stat().st_size > 0
        build_exists = ICO_PATH.is_file() and ICO_PATH.stat().st_size > 0

        if assets_exists and build_exists and ICO_PATH.stat().st_mtime > ASSETS_ICO_PATH.stat().st_mtime:
            shutil.copy2(ICO_PATH, ASSETS_ICO_PATH)
        elif not assets_exists and build_exists:
            ASSETS_DIR.mkdir(parents=True, exist_ok=True)
            shutil.copy2(ICO_PATH, ASSETS_ICO_PATH)

        if ASSETS_ICO_PATH.is_file() and ASSETS_ICO_PATH.stat().st_size > 0:
            print(f"[build_exe] Using custom icon: {ASSETS_ICO_PATH} ({ASSETS_ICO_PATH.stat().st_size:,} bytes)")
            return ASSETS_ICO_PATH

    ASSETS_DIR.mkdir(parents=True, exist_ok=True)
    return generate_ico(ASSETS_ICO_PATH)


def build_onedir(ico_path: Path) -> Path:
    """Build dist/Ice-Photo/Ice-Photo.exe via PyInstaller --onedir."""
    qml_dir = PROJECT_DIR / "qml"
    main_py = PROJECT_DIR / "main.py"
    sep = ";" if os.name == "nt" else ":"

    cmd = [
        sys.executable,
        "-m",
        "PyInstaller",
        "--onedir",
        "--windowed",
        "--noconfirm",
        "--clean",
        "--name",
        APP_NAME,
        "--icon",
        str(ico_path),
        "--distpath",
        str(DIST_DIR),
        "--workpath",
        str(BUILD_DIR / "pyinstaller"),
        "--specpath",
        str(BUILD_DIR),
        "--add-data",
        f"{qml_dir}{sep}qml",
        "--add-data",
        f"{ASSETS_DIR}{sep}assets",
        "--hidden-import",
        "PySide6.QtNetwork",
        "--hidden-import",
        "PySide6.QtSvg",
        "--collect-submodules",
        "PySide6.QtNetwork",
    ]

    for mod in EXCLUDED_MODULES:
        cmd.extend(["--exclude-module", mod])

    cmd.append(str(main_py))

    print("[build_exe] Running PyInstaller (--onedir)...")
    result = subprocess.run(cmd, cwd=str(PROJECT_DIR))
    if result.returncode != 0:
        raise RuntimeError(f"PyInstaller failed with exit code {result.returncode}")

    exe_path = DIST_DIR / APP_NAME / f"{APP_NAME}.exe"
    if not exe_path.is_file():
        raise FileNotFoundError(f"Expected executable not found at {exe_path}")

    print(f"[build_exe] Built executable: {exe_path}")
    return exe_path


def find_iscc() -> Path | None:
    """Locate Inno Setup 6 Compiler (ISCC.exe) on PATH or standard Windows install locations."""
    for candidate_name in ("ISCC.exe", "ISCC"):
        found = shutil.which(candidate_name)
        if found:
            return Path(found)

    env_roots = [
        os.environ.get("ProgramFiles(x86)"),
        os.environ.get("ProgramFiles"),
        os.environ.get("LOCALAPPDATA"),
    ]
    candidate_paths: list[Path] = []
    if env_roots[0]:
        candidate_paths.append(Path(env_roots[0]) / "Inno Setup 6" / "ISCC.exe")
    if env_roots[1]:
        candidate_paths.append(Path(env_roots[1]) / "Inno Setup 6" / "ISCC.exe")
    if env_roots[2]:
        candidate_paths.append(Path(env_roots[2]) / "Programs" / "Inno Setup 6" / "ISCC.exe")

    for path in candidate_paths:
        if path.is_file():
            return path
    return None


def compile_installer() -> Path | None:
    """Compile installer/ice_photo.iss using Inno Setup 6 ISCC.exe if installed."""
    if not ISS_PATH.is_file():
        raise FileNotFoundError(f"Inno Setup script not found: {ISS_PATH}")

    iscc = find_iscc()
    if iscc is None:
        print(
            "\n[build_exe] Inno Setup 6 (ISCC.exe) was not found on this machine.\n"
            "  1. Download and install Inno Setup 6 from: https://jrsoftware.org/isdl.php\n"
            f"  2. Then run:  ISCC.exe \"{ISS_PATH}\"\n"
            "     (or re-run: python build_exe.py --installer)"
        )
        return None

    print(f"[build_exe] Compiling installer with {iscc}...")
    result = subprocess.run([str(iscc), str(ISS_PATH)], cwd=str(PROJECT_DIR))
    if result.returncode != 0:
        raise RuntimeError(f"ISCC.exe failed with exit code {result.returncode}")

    setup_exe = DIST_DIR / f"{APP_NAME}-Setup-{APP_VERSION}.exe"
    if setup_exe.is_file():
        size_mb = setup_exe.stat().st_size / (1024 * 1024)
        print(f"[build_exe] Installer created: {setup_exe} ({size_mb:.2f} MB)")
        return setup_exe

    print("[build_exe] ISCC completed, but expected installer file was not found in dist/.")
    return None


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Build Ice-Photo Windows 11 executable and optional Inno Setup 6 installer."
    )
    parser.add_argument(
        "--installer",
        action="store_true",
        help="Also compile the Windows 11 installer via Inno Setup 6 (ISCC.exe).",
    )
    parser.add_argument(
        "--ico-only",
        action="store_true",
        help="Sync/validate ice_photo.ico (generates fallback only if missing) and exit.",
    )
    parser.add_argument(
        "--regenerate-ico",
        action="store_true",
        help="Force-overwrite ice_photo.ico from backend/app_logo.py SVG fallback.",
    )
    args = parser.parse_args(argv)

    ico_path = resolve_or_generate_ico(force_regenerate=args.regenerate_ico)
    if args.ico_only:
        return 0

    build_onedir(ico_path)
    if args.installer:
        compile_installer()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
