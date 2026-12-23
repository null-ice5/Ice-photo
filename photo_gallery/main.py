"""Entry point for the lightweight Windows 11 PySide6 + Qt Quick Photo Gallery."""

from __future__ import annotations

import ctypes
import os
import sys
from pathlib import Path

from PySide6.QtCore import QTimer, QUrl, Qt
from PySide6.QtGui import QGuiApplication, QSurfaceFormat
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterSingletonType
from PySide6.QtQuickControls2 import QQuickStyle

from backend.app_logo import build_app_icon, get_sidebar_logo_data_uri
from backend.database import GalleryDatabase
from backend.gallery_model import GalleryModel, is_supported_image_file
from backend.scanner import FolderScanner
from backend.single_instance import (
    DEFAULT_SERVER_NAME,
    SingleInstanceServer,
    try_forward_to_primary,
)
from backend.thumb_provider import ThumbnailProvider
from backend.win_backdrop import WinBackdropController


def _parse_cli_targets(args: list[str]) -> tuple[str | None, list[str]]:
    """Parse CLI arguments into an optional Quick-View image file and optional folders."""
    startup_file: str | None = None
    startup_folders: list[str] = []

    for raw in args:
        cleaned = raw.strip().strip('"').strip("'")
        if not cleaned or cleaned.startswith("-"):
            continue
        try:
            resolved = Path(cleaned).expanduser().resolve()
        except OSError:
            continue
        resolved_str = str(resolved)
        if resolved.is_dir():
            startup_folders.append(resolved_str)
        elif startup_file is None and is_supported_image_file(resolved_str):
            startup_file = resolved_str

    return startup_file, startup_folders


def _bring_window_to_front(window) -> None:
    """Restore and focus the main application window when activated by another instance."""
    if window is None:
        return
    try:
        if hasattr(window, "visibility") and window.visibility() == window.Visibility.Minimized:
            window.showNormal()
        elif hasattr(window, "isVisible") and not window.isVisible():
            window.show()
        if hasattr(window, "raise_"):
            window.raise_()
        if hasattr(window, "requestActivate"):
            window.requestActivate()
    except Exception:
        pass


def run_app(
    argv: list[str] | None = None,
    db_path: str | Path | None = None,
    cache_dir: str | Path | None = None,
    on_started=None,
    enable_single_instance: bool = True,
    instance_name: str = DEFAULT_SERVER_NAME,
) -> int:
    """Create, run, and cleanly tear down the Photo Gallery application."""
    cli_args = list(sys.argv if argv is None else argv)
    startup_file, startup_folders = _parse_cli_targets(cli_args[1:])

    # Fast single-instance handoff: forward Open-With image or activation and exit immediately
    if enable_single_instance and try_forward_to_primary(
        file_path=startup_file,
        server_name=instance_name,
    ):
        return 0

    # Use lightweight Basic Qt Quick Controls style so Theme.qml owns 100% of visual styling
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    QQuickStyle.setStyle("Basic")

    # Crisp fractional scaling on Windows 11 HiDPI displays (125%, 150%, 175%, 200%)
    QGuiApplication.setHighDpiScaleFactorRoundingPolicy(
        Qt.HighDpiScaleFactorRoundingPolicy.PassThrough
    )

    # Enable 4x MSAA on standard lightweight opaque swapchain (safe fallback)
    try:
        surface_format = QSurfaceFormat.defaultFormat()
        surface_format.setSamples(4)
        QSurfaceFormat.setDefaultFormat(surface_format)
    except Exception:
        pass

    # Set Windows 11 explicit AppUserModelID before QGuiApplication so the taskbar uses our logo
    if sys.platform == "win32":
        try:
            ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID(
                "IcePhoto.Gallery.App.1"
            )
        except Exception:
            pass

    app = QGuiApplication.instance()
    owns_app = app is None
    if app is None:
        app = QGuiApplication(cli_args)
    app.setApplicationName("Ice-Photo")
    app.setOrganizationName("Ice-Photo")
    app.setApplicationDisplayName("Ice-Photo")

    # Re-check CLI args now that Qt image plugins are initialized (handles extra plugin formats)
    if startup_file is None:
        startup_file, _ = _parse_cli_targets(cli_args[1:])

    app_icon = build_app_icon()
    if not app_icon.isNull():
        app.setWindowIcon(app_icon)

    if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS"):
        base_dir = Path(sys._MEIPASS)
    else:
        base_dir = Path(__file__).resolve().parent
    qml_dir = base_dir / "qml"

    # Register centralized Theme.qml singleton before loading QML
    theme_url = QUrl.fromLocalFile(str(qml_dir / "Theme.qml"))
    qmlRegisterSingletonType(theme_url, "AppTheme", 1, 0, "Theme")

    # Instantiate backend services parented to `app` so Python GC cannot destroy them early
    db = GalleryDatabase(db_path=db_path)
    scanner = FolderScanner(db, parent=app)
    gallery_model = GalleryModel(db, scanner, parent=app)
    thumb_provider = ThumbnailProvider(cache_dir=cache_dir, max_ram_mb=160)
    win_backdrop = WinBackdropController(parent=app)
    win_backdrop.install_event_filter(app)
    single_instance = SingleInstanceServer(server_name=instance_name, parent=app)
    if enable_single_instance:
        single_instance.start()

    # Optional CLI folder arguments: add directories directly (e.g. `Ice-Photo.exe "C:\Photos"`)
    for folder_arg in startup_folders:
        gallery_model.addFolder(folder_arg)

    engine = QQmlApplicationEngine()

    # Register image provider and context properties strictly BEFORE engine.load()
    engine.addImageProvider("thumbs", thumb_provider)
    root_ctx = engine.rootContext()
    root_ctx.setContextProperty("galleryModel", gallery_model)
    root_ctx.setContextProperty("winBackdrop", win_backdrop)
    root_ctx.setContextProperty("appLogoDarkUri", get_sidebar_logo_data_uri(dark_mode=True))
    root_ctx.setContextProperty("appLogoLightUri", get_sidebar_logo_data_uri(dark_mode=False))

    workers_stopped = False

    def _stop_workers() -> None:
        nonlocal workers_stopped
        if workers_stopped:
            return
        workers_stopped = True
        single_instance.stop()
        scanner.stop()
        thumb_provider.shutdown()

    app.aboutToQuit.connect(_stop_workers)

    exit_code = 0
    try:
        main_qml = QUrl.fromLocalFile(str(qml_dir / "Main.qml"))
        engine.load(main_qml)
        roots = engine.rootObjects()
        if not roots:
            return 1

        # Also set the multi-size programmatic QIcon directly on the root QQuickWindow
        if not app_icon.isNull() and hasattr(roots[0], "setIcon"):
            roots[0].setIcon(app_icon)
        del roots

        # Wire single-instance IPC signals to bring window forward and open forwarded files
        def _current_root_window():
            if workers_stopped:
                return None
            objs = engine.rootObjects()
            return objs[0] if objs else None

        def _on_forwarded_file(path: str) -> None:
            _bring_window_to_front(_current_root_window())
            gallery_model.openExternalFile(path)

        def _on_activate() -> None:
            _bring_window_to_front(_current_root_window())

        single_instance.openFileRequested.connect(_on_forwarded_file)
        single_instance.activateRequested.connect(_on_activate)

        # Open CLI-provided image file directly in Lightbox Quick-View without polluting folders
        if startup_file:
            QTimer.singleShot(0, lambda p=startup_file: gallery_model.openExternalFile(p))

        # Start background incremental folder sync right after first frame renders
        QTimer.singleShot(50, gallery_model.start_initial_scan)

        if on_started is not None:
            on_started(app, engine, gallery_model, win_backdrop)

        exit_code = app.exec()
    finally:
        # 1. Stop background threads, IPC server & native Win32 frame filter while alive
        _stop_workers()
        win_backdrop.remove_event_filter(app)
        # 2. Tear down QML engine & component tree BEFORE backend QObjects are freed
        #    so QML bindings never re-evaluate against null context properties.
        engine.clearComponentCache()
        del engine
        # 3. Release backend services and close SQLite cleanly
        db.close()
        del gallery_model
        del win_backdrop
        del scanner
        del single_instance
        if owns_app:
            del app

    return exit_code


def main() -> int:
    return run_app()


if __name__ == "__main__":
    raise SystemExit(main())
