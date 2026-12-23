pragma Singleton
import QtQuick

QtObject {
    id: theme

    // =========================================================================
    // Mode & Wallpaper Transparency State
    // =========================================================================
    property bool isDark: true
    property string bgMode: "solid"        // "solid" | "image"
    property real bgPanelOpacity: 0.38     // 0.10 - 0.85

    readonly property bool isWallpaperMode: bgMode === "image"

    function toggleTheme() {
        isDark = !isDark
    }

    // =========================================================================
    // 3-Tier Surface Depth + Wallpaper Glass Transparency System
    // =========================================================================
    readonly property color _baseCanvas: isDark ? "#0D0E11" : "#F6F7F9"
    readonly property color _basePanel: isDark ? "#141519" : "#FFFFFF"
    readonly property color _baseControl: isDark ? "#1C1E24" : "#F0F2F5"
    readonly property color _baseHover: isDark ? "#242730" : "#E5E8EE"

    // Tier 1: Opaque window base & ultra-transparent grid canvas in Wallpaper mode
    readonly property color windowBackground: _baseCanvas
    readonly property color canvasBackground: isWallpaperMode
        ? Qt.alpha(_baseCanvas, Math.max(0.035, bgPanelOpacity * 0.35))
        : _baseCanvas

    // Tier 2: Sidebar & Floating Pill (translucent tinted glass in Wallpaper mode)
    readonly property color sidebarBackground: isWallpaperMode
        ? Qt.alpha(_basePanel, bgPanelOpacity)
        : _basePanel
    readonly property color sidebarHover: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, isWallpaperMode ? 0.08 : 0.045)
        : Qt.rgba(0.06, 0.09, 0.16, isWallpaperMode ? 0.065 : 0.04)
    readonly property color sidebarActive: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, isWallpaperMode ? 0.13 : 0.085)
        : Qt.rgba(0.06, 0.09, 0.16, isWallpaperMode ? 0.10 : 0.065)
    readonly property color sidebarActiveBorder: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, isWallpaperMode ? 0.15 : 0.07)
        : Qt.rgba(0.06, 0.09, 0.16, isWallpaperMode ? 0.14 : 0.08)
    readonly property color sidebarActiveText: isDark ? "#F4F5F7" : "#0F172A"
    readonly property color sidebarActiveIcon: isDark ? "#F4F5F7" : "#0F172A"
    readonly property color sidebarActiveCount: isDark ? "#A1A5B0" : "#475569"
    readonly property color sidebarIndicator: isDark ? "#5E9BFF" : "#2563EB"

    // Tier 3: Elevated Controls, Inputs, Floating Pill, Menus & Popovers
    readonly property color controlSurface: isWallpaperMode
        ? Qt.alpha(_baseControl, Math.min(0.84, bgPanelOpacity + 0.18))
        : _baseControl
    readonly property color controlHover: isWallpaperMode
        ? Qt.alpha(_baseHover, Math.min(0.90, bgPanelOpacity + 0.26))
        : _baseHover
    readonly property color controlBorder: isWallpaperMode
        ? (isDark ? Qt.rgba(1.0, 1.0, 1.0, 0.14) : Qt.rgba(0.06, 0.09, 0.16, 0.16))
        : (isDark ? Qt.rgba(1.0, 1.0, 1.0, 0.08) : Qt.rgba(0.06, 0.09, 0.16, 0.09))
    readonly property color inputBackground: isWallpaperMode
        ? Qt.alpha(_baseControl, Math.min(0.82, bgPanelOpacity + 0.16))
        : _baseControl
    readonly property color inputBorder: controlBorder
    readonly property color inputFocusBorder: isDark ? "#5E9BFF" : "#2563EB"

    readonly property color pillBackground: isWallpaperMode
        ? Qt.alpha(_basePanel, bgPanelOpacity)
        : (isDark ? Qt.rgba(0.11, 0.118, 0.141, 0.94) : Qt.rgba(1.0, 1.0, 1.0, 0.96))
    readonly property color pillBorder: isWallpaperMode
        ? (isDark ? Qt.rgba(1.0, 1.0, 1.0, 0.14) : Qt.rgba(1.0, 1.0, 1.0, 0.50))
        : controlBorder
    readonly property color pillHover: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, isWallpaperMode ? 0.11 : 0.07)
        : Qt.rgba(0.06, 0.09, 0.16, isWallpaperMode ? 0.085 : 0.055)
    readonly property color pillShadow: isDark
        ? Qt.rgba(0.0, 0.0, 0.0, 0.48)
        : Qt.rgba(0.06, 0.09, 0.16, 0.14)

    // Popover / Menu surfaces (always >= 0.86 opacity for crisp readability over any wallpaper)
    readonly property color popoverBackground: isWallpaperMode
        ? Qt.alpha(isDark ? "#181A20" : "#FFFFFF", Math.max(0.86, Math.min(0.96, bgPanelOpacity + 0.35)))
        : (isDark ? "#FA1C1E24" : "#FCFFFFFF")
    readonly property color popoverBorder: isWallpaperMode
        ? (isDark ? Qt.rgba(1.0, 1.0, 1.0, 0.14) : Qt.rgba(0.06, 0.09, 0.16, 0.14))
        : (isDark ? Qt.rgba(1.0, 1.0, 1.0, 0.09) : Qt.rgba(0.06, 0.09, 0.16, 0.10))
    readonly property color popoverShadow: isDark
        ? Qt.rgba(0.0, 0.0, 0.0, 0.56)
        : Qt.rgba(0.06, 0.09, 0.16, 0.18)
    readonly property color menuItemHover: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.09)
        : Qt.rgba(0.06, 0.09, 0.16, 0.065)

    // Custom ToolTip surfaces (always high-contrast >= 0.92 opacity)
    readonly property color tooltipBackground: isWallpaperMode
        ? Qt.alpha(isDark ? "#1D2028" : "#FFFFFF", Math.max(0.92, Math.min(0.98, bgPanelOpacity + 0.45)))
        : (isDark ? "#22252D" : "#FFFFFF")
    readonly property color tooltipBorder: popoverBorder
    readonly property color tooltipText: isDark ? "#F4F5F7" : "#0F172A"
    readonly property color tooltipShadow: isDark
        ? Qt.rgba(0.0, 0.0, 0.0, 0.52)
        : Qt.rgba(0.06, 0.09, 0.16, 0.16)

    // Grid photo tile framing tokens
    readonly property color cardPlaceholder: isWallpaperMode
        ? (isDark ? Qt.rgba(0.09, 0.10, 0.12, 0.56) : Qt.rgba(0.92, 0.94, 0.96, 0.62))
        : (isDark ? "#16171C" : "#E9ECF0")
    readonly property color cardAspectBackdrop: isWallpaperMode
        ? (isDark ? Qt.rgba(0.08, 0.09, 0.11, 0.42) : Qt.rgba(0.93, 0.95, 0.97, 0.48))
        : (isDark ? "#131419" : "#ECEFF3")
    readonly property color cardPerimeterBorder: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, isWallpaperMode ? 0.10 : 0.06)
        : Qt.rgba(0.0, 0.0, 0.0, isWallpaperMode ? 0.09 : 0.06)
    readonly property color cardHoverTint: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.035)
        : Qt.rgba(0.0, 0.0, 0.0, 0.025)
    readonly property color cardHoverBorder: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.24)
        : Qt.rgba(0.06, 0.09, 0.16, 0.24)
    readonly property color cardFocusSeparator: isDark ? "#0D0E11" : "#FFFFFF"

    // Lightbox overlay tokens (rich high-opacity >= 0.92 cinema glass)
    readonly property color lightboxBackdrop: isWallpaperMode
        ? Qt.rgba(0.045, 0.048, 0.058, 0.92)
        : (isDark ? Qt.rgba(0.045, 0.048, 0.058, 0.98) : Qt.rgba(0.065, 0.070, 0.085, 0.96))
    readonly property color lightboxControlBg: Qt.rgba(0.11, 0.118, 0.141, 0.88)
    readonly property color lightboxControlHover: Qt.rgba(0.16, 0.172, 0.204, 0.94)
    readonly property color lightboxControlBorder: Qt.rgba(1.0, 1.0, 1.0, 0.11)
    readonly property color lightboxTextPrimary: "#F4F5F7"
    readonly property color lightboxTextSecondary: Qt.rgba(0.95, 0.96, 0.97, 0.66)

    // Typography colors
    readonly property color textPrimary: isDark ? "#F4F5F7" : "#0F172A"
    readonly property color textSecondary: isDark ? "#9CA0AB" : "#475569"
    readonly property color textTertiary: isDark ? "#717684" : "#64748B"
    readonly property color textOnAccent: "#FFFFFF"

    // Restrained Brand / Semantic Accents
    readonly property color accent: isDark ? "#5E9BFF" : "#2563EB"
    readonly property color accentHover: isDark ? "#7BB0FF" : "#1D4ED8"
    readonly property color accentSubtle: isDark
        ? Qt.rgba(0.37, 0.61, 1.0, 0.14)
        : Qt.rgba(0.145, 0.388, 0.922, 0.10)
    readonly property color accentBorderSubtle: isDark
        ? Qt.rgba(0.37, 0.61, 1.0, 0.28)
        : Qt.rgba(0.145, 0.388, 0.922, 0.22)
    readonly property color danger: isDark ? "#FF6B6B" : "#DC2626"
    readonly property color dangerHoverBg: isDark ? "#2EE5484D" : "#1CE5484D"
    readonly property color dangerHoverIcon: isDark ? "#FF6B6B" : "#DC2626"

    // Hairline borders & specular glass dividers
    readonly property color divider: isWallpaperMode
        ? (isDark ? Qt.rgba(1.0, 1.0, 1.0, 0.12) : Qt.rgba(1.0, 1.0, 1.0, 0.45))
        : (isDark ? Qt.rgba(1.0, 1.0, 1.0, 0.07) : Qt.rgba(0.06, 0.09, 0.16, 0.08))
    readonly property color scrollbarThumb: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.20)
        : Qt.rgba(0.06, 0.09, 0.16, 0.20)
    readonly property color scrollbarThumbHover: isDark
        ? Qt.rgba(1.0, 1.0, 1.0, 0.38)
        : Qt.rgba(0.06, 0.09, 0.16, 0.36)
    readonly property color dropOverlayBg: isDark
        ? Qt.rgba(0.37, 0.61, 1.0, 0.14)
        : Qt.rgba(0.145, 0.388, 0.922, 0.09)

    // =========================================================================
    // Typography Tokens
    // =========================================================================
    readonly property string fontFamily: "Segoe UI Variable Text, Segoe UI Variable, Inter, Segoe UI, sans-serif"
    readonly property string fontDisplay: "Segoe UI Variable Display, Segoe UI Variable, Inter, Segoe UI, sans-serif"

    readonly property int fontSizeXs: 11
    readonly property int fontSizeSm: 12
    readonly property int fontSizeMd: 13
    readonly property int fontSizeLg: 14
    readonly property int fontSizeXl: 20

    readonly property int weightRegular: Font.Normal
    readonly property int weightMedium: Font.Medium
    readonly property int weightSemibold: Font.DemiBold

    // =========================================================================
    // Radii Tokens
    // =========================================================================
    readonly property int radiusXs: 5
    readonly property int radiusSm: 6
    readonly property int radiusMd: 8
    readonly property int radiusLg: 10
    readonly property int radiusXl: 14
    readonly property int radiusPill: 999

    // =========================================================================
    // Spacing & Layout Tokens
    // =========================================================================
    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16
    readonly property int spaceXl: 24
    readonly property int space2xl: 32

    readonly property int sidebarDefaultWidth: 230
    readonly property int sidebarMinWidth: 175
    readonly property int sidebarMaxWidth: 360

    readonly property int gridGap: 8
    readonly property int gridPadding: 16
    readonly property int scrollbarGutter: 12
    readonly property int tileMinSize: 110
    readonly property int tileMaxSize: 340
    readonly property int tileDefaultSize: 196

    // =========================================================================
    // Motion Tokens
    // =========================================================================
    readonly property int animFast: 140
    readonly property int animNormal: 200
    readonly property int hudHideDelayMs: 2200

    // =========================================================================
    // Uniform-Stroke Vector Icon Paths (viewBox 0 0 24 24, stroke-width 1.65)
    // =========================================================================
    readonly property string iconSidebar: "<rect x='3' y='4' width='18' height='16' rx='2.5'/><line x1='9' y1='4' x2='9' y2='20'/>"
    readonly property string iconPhotos: "<rect x='3' y='4' width='18' height='16' rx='2.5'/><circle cx='8.5' cy='9.5' r='1.4'/><path d='M21 15.5l-4.5-4.5L7 20'/>"
    readonly property string iconFolder: "<path d='M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7z'/>"
    readonly property string iconPlus: "<line x1='12' y1='5' x2='12' y2='19'/><line x1='5' y1='12' x2='19' y2='12'/>"
    readonly property string iconMinus: "<line x1='5' y1='12' x2='19' y2='12'/>"
    readonly property string iconClose: "<line x1='6' y1='6' x2='18' y2='18'/><line x1='18' y1='6' x2='6' y2='18'/>"
    readonly property string iconRefresh: "<path d='M20 12a8 8 0 1 1-2.34-5.66'/><polyline points='20 4 20 9 15 9'/>"
    readonly property string iconSearch: "<circle cx='11' cy='11' r='6.5'/><line x1='16' y1='16' x2='20.5' y2='20.5'/>"
    readonly property string iconSun: "<circle cx='12' cy='12' r='4'/><path d='M12 2.5v2.2M12 19.3v2.2M4.9 4.9l1.6 1.6M17.5 17.5l1.6 1.6M2.5 12h2.2M19.3 12h2.2M4.9 19.1l1.6-1.6M17.5 6.5l1.6-1.6'/>"
    readonly property string iconMoon: "<path d='M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z'/>"
    readonly property string iconChevronDown: "<polyline points='6 9 12 15 18 9'/>"
    readonly property string iconChevronLeft: "<polyline points='15 5 8 12 15 19'/>"
    readonly property string iconChevronRight: "<polyline points='9 5 16 12 9 19'/>"
    readonly property string iconArrowLeft: "<line x1='19' y1='12' x2='5' y2='12'/><polyline points='11 6 5 12 11 18'/>"
    readonly property string iconCheck: "<polyline points='4.5 12.5 9.5 17.5 19.5 6.5'/>"
    readonly property string iconInfo: "<circle cx='12' cy='12' r='9'/><line x1='12' y1='11' x2='12' y2='16'/><line x1='12' y1='8' x2='12.01' y2='8'/>"
    readonly property string iconExternal: "<path d='M14 4h6v6'/><path d='M10 14L20 4'/><path d='M18 13v5a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h5'/>"
    readonly property string iconExpand: "<polyline points='15 4 20 4 20 9'/><polyline points='9 20 4 20 4 15'/><line x1='20' y1='4' x2='14' y2='10'/><line x1='4' y1='20' x2='10' y2='14'/>"
    readonly property string iconCompress: "<polyline points='4 14 10 14 10 20'/><polyline points='20 10 14 10 14 4'/><line x1='14' y1='10' x2='20' y2='4'/><line x1='10' y1='14' x2='4' y2='20'/>"
    readonly property string iconSquareGrid: "<rect x='4' y='4' width='7' height='7' rx='1.5'/><rect x='13' y='4' width='7' height='7' rx='1.5'/><rect x='4' y='13' width='7' height='7' rx='1.5'/><rect x='13' y='13' width='7' height='7' rx='1.5'/>"
    readonly property string iconAspectGrid: "<rect x='3' y='5' width='18' height='14' rx='2'/><rect x='7' y='8.5' width='10' height='7' rx='1'/>"
    readonly property string iconAppearance: "<polygon points='12 3 21 8 12 13 3 8 12 3'/><polyline points='3 12.5 12 17.5 21 12.5'/><polyline points='3 17 12 22 21 17'/>"

    // =========================================================================
    // Curated Folder Icons (16 uniform-stroke icons, viewBox 0 0 24 24, sw 1.6)
    // =========================================================================
    readonly property var folderIconKeys: [
        "folder", "image", "camera", "star",
        "heart", "sparkles", "palette", "gamepad",
        "film", "book", "globe", "bookmark",
        "archive", "flame", "moon", "layers"
    ]

    readonly property var folderIconPaths: ({
        "folder": "<path d='M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7z'/>",
        "image": "<rect x='3' y='4' width='18' height='16' rx='2.5'/><circle cx='8.5' cy='9.5' r='1.4'/><path d='M21 15.5l-4.5-4.5L7 20'/>",
        "camera": "<path d='M4 8.5A2 2 0 0 1 6 6.5h2l1.5-2h5l1.5 2h2a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-9z'/><circle cx='12' cy='13' r='3.5'/>",
        "star": "<polygon points='12 3.5 14.7 9 20.8 9.9 16.4 14.1 17.4 20.2 12 17.3 6.6 20.2 7.6 14.1 3.2 9.9 9.3 9 12 3.5'/>",
        "heart": "<path d='M12 20s-7.5-4.6-9.2-9.2C1.7 7.6 4.1 4.5 7.4 4.5c1.9 0 3.6 1 4.6 2.5 1-1.5 2.7-2.5 4.6-2.5 3.3 0 5.7 3.1 4.6 6.3C19.5 15.4 12 20 12 20z'/>",
        "sparkles": "<path d='M12 3l1.6 4.4L18 9l-4.4 1.6L12 15l-1.6-4.4L6 9l4.4-1.6L12 3z'/><path d='M18.5 14.5l.8 2.2 2.2.8-2.2.8-.8 2.2-.8-2.2-2.2-.8 2.2-.8.8-2.2z'/>",
        "palette": "<path d='M12 3a9 9 0 1 0 0 18h1.5a2.2 2.2 0 0 0 1.6-3.7 1.8 1.8 0 0 1 1.3-3H18a3 3 0 0 0 3-3A8.3 8.3 0 0 0 12 3z'/><circle cx='7.5' cy='10.5' r='0.8'/><circle cx='10.5' cy='7.5' r='0.8'/><circle cx='14.5' cy='7.5' r='0.8'/>",
        "gamepad": "<rect x='2.5' y='7' width='19' height='10' rx='5'/><line x1='7.5' y1='10' x2='7.5' y2='14'/><line x1='5.5' y1='12' x2='9.5' y2='12'/><circle cx='15.5' cy='10.8' r='0.7'/><circle cx='17.5' cy='13.2' r='0.7'/>",
        "film": "<rect x='3' y='4' width='18' height='16' rx='2'/><line x1='7' y1='4' x2='7' y2='20'/><line x1='17' y1='4' x2='17' y2='20'/><line x1='3' y1='9' x2='7' y2='9'/><line x1='3' y1='15' x2='7' y2='15'/><line x1='17' y1='9' x2='21' y2='9'/><line x1='17' y1='15' x2='21' y2='15'/>",
        "book": "<path d='M4 5.5A2.5 2.5 0 0 1 6.5 3H20v16.5H6.5A2.5 2.5 0 0 0 4 22V5.5z'/><path d='M4 19.5A2.5 2.5 0 0 1 6.5 17H20'/>",
        "globe": "<circle cx='12' cy='12' r='9'/><line x1='3' y1='12' x2='21' y2='12'/><path d='M12 3a13.5 13.5 0 0 1 0 18 13.5 13.5 0 0 1 0-18z'/>",
        "bookmark": "<path d='M6 4.5A1.5 1.5 0 0 1 7.5 3h9A1.5 1.5 0 0 1 18 4.5V21l-6-4-6 4V4.5z'/>",
        "archive": "<rect x='3' y='4' width='18' height='4' rx='1'/><path d='M5 8v10a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8'/><line x1='10' y1='12.5' x2='14' y2='12.5'/>",
        "flame": "<path d='M12 3c2.8 3 6 6.2 6 10.2A6 6 0 1 1 6 13.2c0-2.1 1-4.1 2.4-5.7.2 1.5 1 2.5 2.1 2.8-.4-2.4.3-5.1 1.5-7.3z'/>",
        "moon": "<path d='M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5z'/>",
        "layers": "<polygon points='12 3 21 8 12 13 3 8 12 3'/><polyline points='3 12.5 12 17.5 21 12.5'/><polyline points='3 17 12 22 21 17'/>"
    })

    // =========================================================================
    // Curated Folder Accent Palette (Default reset + 9 visually distinct tones)
    // =========================================================================
    readonly property var folderColors: [
        { key: "",        name: "Default" },
        { key: "#5E9BFF", name: "Blue"    },
        { key: "#818CF8", name: "Indigo"  },
        { key: "#C084FC", name: "Purple"  },
        { key: "#F472B6", name: "Rose"    },
        { key: "#EF4444", name: "Red"     },
        { key: "#FB923C", name: "Orange"  },
        { key: "#FBBF24", name: "Amber"   },
        { key: "#34D399", name: "Emerald" },
        { key: "#2DD4BF", name: "Teal"    }
    ]

    function folderIconSvg(iconKey, colorValue, strokeWidth) {
        var body = folderIconPaths[iconKey] || folderIconPaths["folder"]
        return svgIcon(body, colorValue, strokeWidth)
    }

    function tintedColor(hexColor, alpha) {
        if (!hexColor || hexColor.length === 0) {
            return "transparent"
        }
        return Qt.alpha(hexColor, alpha)
    }

    function svgIcon(body, colorValue, strokeWidth) {
        var sw = (strokeWidth !== undefined) ? strokeWidth : 1.65
        var c = colorValue.toString()
        var strokeStr = c
        if (c.length === 9 && c.charAt(0) === "#") {
            var a = parseInt(c.slice(1, 3), 16) / 255.0
            var r = parseInt(c.slice(3, 5), 16)
            var g = parseInt(c.slice(5, 7), 16)
            var b = parseInt(c.slice(7, 9), 16)
            strokeStr = "rgba(" + r + "," + g + "," + b + "," + a.toFixed(3) + ")"
        }
        var svg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24' fill='none' "
            + "stroke='" + strokeStr + "' stroke-width='" + sw + "' "
            + "stroke-linecap='round' stroke-linejoin='round'>" + body + "</svg>"
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg)
    }
}
