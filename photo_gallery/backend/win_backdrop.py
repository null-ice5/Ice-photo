"""Native Windows 11 DWM borderless extended client frame, rounded corners & theme sync."""

from __future__ import annotations

import ctypes
import os
import sys

from PySide6.QtCore import QAbstractNativeEventFilter, QObject, Property, Signal, Slot
from PySide6.QtGui import QGuiApplication

# Win32 DWMWA constants
DWMWA_USE_IMMERSIVE_DARK_MODE_BEFORE_20H1 = 19
DWMWA_USE_IMMERSIVE_DARK_MODE = 20
DWMWA_WINDOW_CORNER_PREFERENCE = 33

DWMWCP_ROUND = 2

# Win32 messages & hit-test constants
WM_NCCALCSIZE = 0x0083
WM_NCHITTEST = 0x0084

HTLEFT = 10
HTRIGHT = 11
HTTOP = 12
HTTOPLEFT = 13
HTTOPRIGHT = 14
HTBOTTOM = 15
HTBOTTOMLEFT = 16
HTBOTTOMRIGHT = 17

# Win32 style & system metrics
GWL_STYLE = -16
WS_THICKFRAME = 0x00040000

SM_CXSIZEFRAME = 32
SM_CYSIZEFRAME = 33
SM_CXPADDEDBORDER = 92

# Win32 SetWindowPos / RedrawWindow flags
SWP_NOSIZE = 0x0001
SWP_NOMOVE = 0x0002
SWP_NOZORDER = 0x0004
SWP_NOACTIVATE = 0x0010
SWP_FRAMECHANGED = 0x0020

RDW_INVALIDATE = 0x0001
RDW_UPDATENOW = 0x0100
RDW_FRAME = 0x0400

if sys.platform == "win32":
    from ctypes import wintypes

    class MARGINS(ctypes.Structure):
        _fields_ = [
            ("cxLeftWidth", ctypes.c_int),
            ("cxRightWidth", ctypes.c_int),
            ("cyTopHeight", ctypes.c_int),
            ("cyBottomHeight", ctypes.c_int),
        ]

    class NCCALCSIZE_PARAMS(ctypes.Structure):
        _fields_ = [
            ("rgrc", wintypes.RECT * 3),
            ("lppos", ctypes.c_void_p),
        ]

    class WIN32_MSG(ctypes.Structure):
        _fields_ = [
            ("hwnd", wintypes.HWND),
            ("message", wintypes.UINT),
            ("wParam", wintypes.WPARAM),
            ("lParam", wintypes.LPARAM),
            ("time", wintypes.DWORD),
            ("pt", wintypes.POINT),
        ]

    _user32 = ctypes.WinDLL("user32", use_last_error=False)
    _dwmapi = ctypes.WinDLL("dwmapi", use_last_error=False)

    _user32.IsZoomed.argtypes = [wintypes.HWND]
    _user32.IsZoomed.restype = wintypes.BOOL
    _user32.GetWindowRect.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.RECT)]
    _user32.GetWindowRect.restype = wintypes.BOOL
    _user32.GetWindowLongW.argtypes = [wintypes.HWND, ctypes.c_int]
    _user32.GetWindowLongW.restype = wintypes.LONG
    _user32.GetSystemMetrics.argtypes = [ctypes.c_int]
    _user32.GetSystemMetrics.restype = ctypes.c_int
    _user32.SetWindowPos.argtypes = [
        wintypes.HWND,
        wintypes.HWND,
        ctypes.c_int,
        ctypes.c_int,
        ctypes.c_int,
        ctypes.c_int,
        wintypes.UINT,
    ]
    _user32.SetWindowPos.restype = wintypes.BOOL
    _user32.RedrawWindow.argtypes = [
        wintypes.HWND,
        ctypes.c_void_p,
        ctypes.c_void_p,
        wintypes.UINT,
    ]
    _user32.RedrawWindow.restype = wintypes.BOOL

    if hasattr(_user32, "GetDpiForWindow"):
        _user32.GetDpiForWindow.argtypes = [wintypes.HWND]
        _user32.GetDpiForWindow.restype = wintypes.UINT
    if hasattr(_user32, "GetSystemMetricsForDpi"):
        _user32.GetSystemMetricsForDpi.argtypes = [ctypes.c_int, wintypes.UINT]
        _user32.GetSystemMetricsForDpi.restype = ctypes.c_int

    _dwmapi.DwmSetWindowAttribute.argtypes = [
        wintypes.HWND,
        wintypes.DWORD,
        ctypes.c_void_p,
        wintypes.DWORD,
    ]
    _dwmapi.DwmSetWindowAttribute.restype = ctypes.c_long
    _dwmapi.DwmExtendFrameIntoClientArea.argtypes = [
        wintypes.HWND,
        ctypes.POINTER(MARGINS),
    ]
    _dwmapi.DwmExtendFrameIntoClientArea.restype = ctypes.c_long
else:
    _user32 = None
    _dwmapi = None


def _is_native_win32_platform() -> bool:
    """Return True only on real Windows GUI platform (skip non-Windows & offscreen tests)."""
    if sys.platform != "win32":
        return False
    env_platform = os.environ.get("QT_QPA_PLATFORM", "").strip().lower()
    if env_platform and env_platform != "windows":
        return False
    app = QGuiApplication.instance()
    if app is not None:
        try:
            if app.platformName().lower() != "windows":
                return False
        except Exception:
            return False
    return True


def _win_build_number() -> int:
    if sys.platform != "win32":
        return 0
    try:
        return int(sys.getwindowsversion().build)
    except Exception:
        return 0


def _get_window_dpi(hwnd: int) -> int:
    if _user32 is None or not hwnd:
        return 96
    try:
        if hasattr(_user32, "GetDpiForWindow"):
            dpi = int(_user32.GetDpiForWindow(hwnd))
            if dpi > 0:
                return dpi
    except Exception:
        pass
    return 96


def _get_maximized_frame_insets(hwnd: int) -> tuple[int, int]:
    """Return DPI-accurate (frame_x, frame_y) insets so maximized windows never clip off-screen."""
    if _user32 is None or not hwnd:
        return (0, 0)
    dpi = _get_window_dpi(hwnd)
    try:
        if hasattr(_user32, "GetSystemMetricsForDpi"):
            padded = int(_user32.GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi))
            fx = int(_user32.GetSystemMetricsForDpi(SM_CXSIZEFRAME, dpi)) + padded
            fy = int(_user32.GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi)) + padded
            return (max(0, fx), max(0, fy))
    except Exception:
        pass
    try:
        padded = int(_user32.GetSystemMetrics(SM_CXPADDEDBORDER))
        fx = int(_user32.GetSystemMetrics(SM_CXSIZEFRAME)) + padded
        fy = int(_user32.GetSystemMetrics(SM_CYSIZEFRAME)) + padded
        return (max(0, fx), max(0, fy))
    except Exception:
        return (8, 8)


def _set_dwm_attribute(hwnd: int, attribute: int, value: int) -> bool:
    if _dwmapi is None or not hwnd:
        return False
    try:
        val = ctypes.c_int(value)
        hr = _dwmapi.DwmSetWindowAttribute(
            hwnd,
            attribute,
            ctypes.byref(val),
            ctypes.sizeof(val),
        )
        return hr == 0
    except Exception:
        return False


def _extend_dwm_frame(hwnd: int) -> bool:
    """Extend 1px DWM glass margin into top client area to retain Win11 shadow & rounded corners."""
    if _dwmapi is None or not hwnd:
        return False
    try:
        margins = MARGINS(0, 0, 1, 0)
        hr = _dwmapi.DwmExtendFrameIntoClientArea(hwnd, ctypes.byref(margins))
        return hr == 0
    except Exception:
        return False


def _refresh_window_frame(hwnd: int) -> None:
    """Force Windows DWM to recalculate and repaint the non-client frame immediately."""
    if _user32 is None or not hwnd:
        return
    try:
        _user32.SetWindowPos(
            hwnd,
            0,
            0,
            0,
            0,
            0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED,
        )
        _user32.RedrawWindow(
            hwnd,
            None,
            None,
            RDW_INVALIDATE | RDW_UPDATENOW | RDW_FRAME,
        )
    except Exception:
        pass


class _Win32BorderlessFrameFilter(QAbstractNativeEventFilter):
    """Native Win32 filter handling WM_NCCALCSIZE & WM_NCHITTEST for managed top-level HWNDs."""

    def __init__(self) -> None:
        super().__init__()
        self._managed_hwnds: set[int] = set()

    def register_hwnd(self, hwnd: int) -> None:
        if hwnd:
            self._managed_hwnds.add(int(hwnd))

    def unregister_all(self) -> None:
        self._managed_hwnds.clear()

    def nativeEventFilter(self, eventType, message):
        if (
            _user32 is None
            or not self._managed_hwnds
            or eventType != b"windows_generic_MSG"
        ):
            return False, 0

        try:
            msg = WIN32_MSG.from_address(int(message))
        except Exception:
            return False, 0

        hwnd = int(msg.hwnd or 0)
        if hwnd not in self._managed_hwnds:
            return False, 0

        # 1. Remove OS non-client titlebar cleanly while preserving maximized work-area bounds
        if msg.message == WM_NCCALCSIZE and msg.wParam != 0:
            try:
                if _user32.IsZoomed(hwnd):
                    fx, fy = _get_maximized_frame_insets(hwnd)
                    params = NCCALCSIZE_PARAMS.from_address(int(msg.lParam))
                    params.rgrc[0].left += fx
                    params.rgrc[0].right -= fx
                    params.rgrc[0].top += fy
                    params.rgrc[0].bottom -= fy
            except Exception:
                pass
            return True, 0

        # 2. Native DPI-aware edge & corner resize hit-testing when windowed (not maximized/fullscreen)
        if msg.message == WM_NCHITTEST:
            try:
                if _user32.IsZoomed(hwnd):
                    return False, 0
                style = int(_user32.GetWindowLongW(hwnd, GWL_STYLE))
                if (style & WS_THICKFRAME) == 0:
                    return False, 0

                rect = wintypes.RECT()
                if not _user32.GetWindowRect(hwnd, ctypes.byref(rect)):
                    return False, 0

                # Signed 16-bit extraction for multi-monitor negative coordinates
                lparam = int(msg.lParam)
                x = ctypes.c_short(lparam & 0xFFFF).value
                y = ctypes.c_short((lparam >> 16) & 0xFFFF).value

                dpi = _get_window_dpi(hwnd)
                border = max(5, int(round(6 * dpi / 96.0)))

                on_left = rect.left <= x < rect.left + border
                on_right = rect.right - border <= x < rect.right
                on_top = rect.top <= y < rect.top + border
                on_bottom = rect.bottom - border <= y < rect.bottom

                if on_top and on_left:
                    return True, HTTOPLEFT
                if on_top and on_right:
                    return True, HTTOPRIGHT
                if on_bottom and on_left:
                    return True, HTBOTTOMLEFT
                if on_bottom and on_right:
                    return True, HTBOTTOMRIGHT
                if on_left:
                    return True, HTLEFT
                if on_right:
                    return True, HTRIGHT
                if on_top:
                    return True, HTTOP
                if on_bottom:
                    return True, HTBOTTOM
            except Exception:
                return False, 0

        return False, 0


class WinBackdropController(QObject):
    """Manages native Windows 11 borderless frame, rounded corners, and dark/light DWM sync."""

    darkModeChanged = Signal()
    nativeFrameChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._dark_mode: bool = True
        self._native_frame_active: bool = False
        self._filter: _Win32BorderlessFrameFilter | None = None
        self._installed_app: QGuiApplication | None = None

    @Property(bool, notify=darkModeChanged)
    def darkMode(self) -> bool:
        return self._dark_mode

    @Property(bool, notify=nativeFrameChanged)
    def nativeFrameActive(self) -> bool:
        return self._native_frame_active

    def install_event_filter(self, app: QGuiApplication) -> None:
        """Install the Win32 WM_NCCALCSIZE / WM_NCHITTEST native event filter once."""
        if not _is_native_win32_platform() or app is None:
            return
        if self._filter is None:
            self._filter = _Win32BorderlessFrameFilter()
        if self._installed_app is None:
            app.installNativeEventFilter(self._filter)
            self._installed_app = app

    def remove_event_filter(self, app: QGuiApplication | None = None) -> None:
        """Remove the native event filter cleanly before engine/app teardown."""
        target_app = app or self._installed_app
        if self._filter is not None:
            self._filter.unregister_all()
            if target_app is not None:
                try:
                    target_app.removeNativeEventFilter(self._filter)
                except Exception:
                    pass
            self._installed_app = None
        if self._native_frame_active:
            self._native_frame_active = False
            self.nativeFrameChanged.emit()

    @staticmethod
    def _apply_dark_mode_attr(hwnd: int, dark_mode: bool) -> bool:
        flag = 1 if dark_mode else 0
        if _set_dwm_attribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, flag):
            return True
        return _set_dwm_attribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE_BEFORE_20H1, flag)

    @Slot(QObject, bool)
    def applyToWindow(self, window: QObject, dark_mode: bool) -> None:
        """Apply native Win11 extended client frame, rounded corners, and DWM theme."""
        self._dark_mode = bool(dark_mode)
        self.darkModeChanged.emit()

        if not _is_native_win32_platform() or window is None:
            return
        try:
            hwnd = int(window.winId())
        except Exception:
            return
        if not hwnd:
            return

        if self._filter is not None:
            self._filter.register_hwnd(hwnd)

        build = _win_build_number()
        if build >= 18362:
            self._apply_dark_mode_attr(hwnd, self._dark_mode)
        if build >= 22000:
            _set_dwm_attribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE, DWMWCP_ROUND)
        _extend_dwm_frame(hwnd)
        _refresh_window_frame(hwnd)

        if not self._native_frame_active:
            self._native_frame_active = True
            self.nativeFrameChanged.emit()

    @Slot(QObject, bool)
    def setDarkMode(self, window: QObject, dark_mode: bool) -> None:
        """Live-update the Win11 DWM dark/light attribute immediately on Light/Dark toggle."""
        self._dark_mode = bool(dark_mode)
        self.darkModeChanged.emit()

        if not _is_native_win32_platform() or window is None:
            return
        if _win_build_number() < 18362:
            return
        try:
            hwnd = int(window.winId())
        except Exception:
            return
        if not hwnd:
            return

        self._apply_dark_mode_attr(hwnd, self._dark_mode)
        _refresh_window_frame(hwnd)
