# Ice-Photo

A lightweight, ultra-smooth, strictly view-only local photo gallery for **Windows 11**, built with **Python 3.11+**, **PySide6 (Qt 6.7+)**, and **Qt Quick (QML)**.

## Highlights

- **Fast Virtualized Grid & Async Thumbnails:** `QQuickAsyncImageProvider` backed by a `QThreadPool`, 2-stage smooth downscaling (`384 / 768 / 1280` HiDPI buckets), EXIF auto-rotation, and a 2-tier cache (L1 MB-bounded RAM LRU + L2 WebP disk cache).
- **Instant Startup:** SQLite WAL library index (`library.db`) loads immediately on launch while a background scanner incrementally reconciles folder changes in batches.
- **Native Windows 11 Borderless Frame:** Seamless integrated top titlebar (`WM_NCCALCSIZE` / `WM_NCHITTEST` + DWM `DWMWCP_ROUND`), native rounded corners, drop shadow, Aero Snap, and edge resize.
- **Customizable Workspace:** Light & Dark themes, custom wallpaper background with live UI glass transparency/blur/dimming controls, resizable sidebar, custom folder icons & accent colors, and Zen Mode (`Tab`).
- **Distraction-Free Lightbox & Quick-View:** Full-resolution async viewing with zoom/pan, adjacent prefetching, silent keyboard flipping, Windows **"Open With"** CLI support, and single-instance forwarding.

## Project Structure

```text
Ice-photo/
├── .gitignore
├── README.md
└── photo_gallery/
    ├── main.py                      # App entry point, HiDPI/MSAA setup, single-instance handoff
    ├── build_exe.py                 # PyInstaller (--onedir) + Inno Setup 6 build script
    ├── requirements.txt             # Python runtime dependencies (PySide6)
    ├── assets/
    │   └── ice_photo.ico            # Multi-size Windows application icon
    ├── backend/
    │   ├── app_logo.py              # Sidebar vector mark & app QIcon loader
    │   ├── database.py              # SQLite WAL index & UI preferences store
    │   ├── gallery_model.py         # QAbstractListModel + Quick-View controller
    │   ├── scanner.py               # Background folder scanner & watcher
    │   ├── single_instance.py       # QLocalServer / QLocalSocket IPC forwarding
    │   ├── thumb_provider.py        # Async HiDPI thumbnail provider + 2-tier cache
    │   └── win_backdrop.py          # Win11 native borderless frame & DWM theme sync
    ├── installer/
    │   └── ice_photo.iss            # Windows 11 Inno Setup 6 installer script
    └── qml/
        ├── Main.qml                 # Main window, floating pill toolbar & overlays
        ├── Theme.qml                # Centralized Dark/Light & glass design tokens
        ├── Sidebar.qml              # Resizable library & custom folder sidebar
        ├── PhotoGrid.qml            # Virtualized GridView with smooth wheel scrolling
        ├── LightboxView.qml         # Full-resolution viewer with zoom/pan & auto-hide HUD
        ├── WindowControls.qml       # Integrated Windows 11 caption buttons
        ├── AppearancePopover.qml    # Solid / Wallpaper & transparency settings
        ├── FolderCustomizePopover.qml # Folder icon & accent color picker
        └── StyledToolTip.qml        # Custom themed tooltip component
```

## Quick Start

```powershell
# 1. Install dependencies (Python 3.11+ on Windows 11)
pip install -r photo_gallery\requirements.txt

# 2. Launch Ice-Photo
python photo_gallery\main.py

# Or open an image directly in Quick-View
python photo_gallery\main.py "C:\path\to\photo.jpg"
```

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `Ctrl+O` | Add photo folder |
| `Ctrl+B` | Toggle sidebar |
| `Ctrl+F` | Filter photos by filename |
| `Ctrl+T` | Toggle Light / Dark theme |
| `Ctrl++` / `Ctrl+-` / `Ctrl+Wheel` | Resize grid thumbnails |
| `Tab` | Toggle Zen Mode (hide sidebar & toolbar) |
| `F11` | Toggle Fullscreen |
| `Left` / `Right` | Previous / Next photo in Lightbox |
| `I` | Toggle Photo Info popover in Lightbox |
| `Esc` | Close Lightbox / exit Zen Mode |

## Building the Windows 11 Executable & Installer

Install `pyinstaller` (and optionally [Inno Setup 6](https://jrsoftware.org/isdl.php) for the Windows installer):

```powershell
pip install pyinstaller

# Build standalone folder bundle -> photo_gallery\dist\Ice-Photo\Ice-Photo.exe
python photo_gallery\build_exe.py

# Build bundle + Windows 11 Setup installer -> photo_gallery\dist\Ice-Photo-Setup-1.0.0.exe
python photo_gallery\build_exe.py --installer
```
