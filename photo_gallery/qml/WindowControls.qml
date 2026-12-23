import QtQuick
import QtQuick.Layouts
import AppTheme

Row {
    id: controlsRoot
    objectName: "windowControls"

    property bool isMaximized: false
    property bool overLightbox: false

    signal minimizeRequested()
    signal toggleMaximizeRequested()
    signal closeRequested()

    width: 138
    height: 34
    spacing: 0

    readonly property bool useDarkSurface: overLightbox || Theme.isDark
    readonly property color iconColor: useDarkSurface ? "#F4F5F7" : "#0F172A"
    readonly property color hoverBg: (overLightbox || Theme.isDark || Theme.isWallpaperMode)
        ? (useDarkSurface ? Qt.rgba(1.0, 1.0, 1.0, 0.10) : Qt.rgba(0.0, 0.0, 0.0, 0.08))
        : Qt.rgba(0.0, 0.0, 0.0, 0.07)
    readonly property color pressedBg: useDarkSurface
        ? Qt.rgba(1.0, 1.0, 1.0, 0.06)
        : Qt.rgba(0.0, 0.0, 0.0, 0.12)
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0

    function captionSvg(body, colorVal) {
        var svg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12' fill='none' "
            + "stroke='" + colorVal.toString() + "' stroke-width='1.08' "
            + "stroke-linecap='round' stroke-linejoin='round'>" + body + "</svg>"
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg)
    }

    function iconRasterSize() {
        var px = Math.max(20, Math.ceil(11 * dpr * 2))
        return Qt.size(px, px)
    }

    // 1. Minimize Button (46x34)
    Rectangle {
        id: minBtn
        objectName: "windowMinimizeBtn"
        width: 46
        height: 34
        color: minMouse.pressed
            ? controlsRoot.pressedBg
            : (minMouse.containsMouse ? controlsRoot.hoverBg : "transparent")

        Behavior on color {
            ColorAnimation { duration: 100 }
        }

        Image {
            anchors.centerIn: parent
            width: 11
            height: 11
            sourceSize: controlsRoot.iconRasterSize()
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            source: controlsRoot.captionSvg(
                "<line x1='1' y1='6' x2='11' y2='6'/>",
                controlsRoot.iconColor
            )
        }

        MouseArea {
            id: minMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: controlsRoot.minimizeRequested()
        }

        StyledToolTip {
            visible: minMouse.containsMouse
            y: minBtn.height + 6
            text: "Minimize"
        }
    }

    // 2. Maximize / Restore Button (46x34)
    Rectangle {
        id: maxBtn
        objectName: "windowMaximizeBtn"
        width: 46
        height: 34
        color: maxMouse.pressed
            ? controlsRoot.pressedBg
            : (maxMouse.containsMouse ? controlsRoot.hoverBg : "transparent")

        Behavior on color {
            ColorAnimation { duration: 100 }
        }

        Image {
            anchors.centerIn: parent
            width: 11
            height: 11
            sourceSize: controlsRoot.iconRasterSize()
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            source: controlsRoot.captionSvg(
                controlsRoot.isMaximized
                    ? "<rect x='1.5' y='3.5' width='7' height='7' rx='0.7'/><path d='M3.5 3.5V2.2c0-.4.3-.7.7-.7h5.6c.4 0 .7.3.7.7v5.6c0 .4-.3.7-.7.7H8.5'/>"
                    : "<rect x='1.5' y='1.5' width='9' height='9' rx='0.8'/>",
                controlsRoot.iconColor
            )
        }

        MouseArea {
            id: maxMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: controlsRoot.toggleMaximizeRequested()
        }

        StyledToolTip {
            visible: maxMouse.containsMouse
            y: maxBtn.height + 6
            text: controlsRoot.isMaximized ? "Restore" : "Maximize"
        }
    }

    // 3. Close Button (46x34, native Windows 11 #C42B1C red hover, respects top-right corner)
    Rectangle {
        id: closeBtn
        objectName: "windowCloseBtn"
        width: 46
        height: 34
        topRightRadius: controlsRoot.isMaximized ? 0 : 8
        antialiasing: true
        color: closeMouse.pressed
            ? "#B3261E"
            : (closeMouse.containsMouse ? "#C42B1C" : "transparent")

        Behavior on color {
            ColorAnimation { duration: 100 }
        }

        Image {
            anchors.centerIn: parent
            width: 11
            height: 11
            sourceSize: controlsRoot.iconRasterSize()
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            source: controlsRoot.captionSvg(
                "<line x1='1.5' y1='1.5' x2='10.5' y2='10.5'/><line x1='10.5' y1='1.5' x2='1.5' y2='10.5'/>",
                (closeMouse.containsMouse || closeMouse.pressed) ? "#FFFFFF" : controlsRoot.iconColor
            )
        }

        MouseArea {
            id: closeMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: controlsRoot.closeRequested()
        }

        StyledToolTip {
            visible: closeMouse.containsMouse
            y: closeBtn.height + 6
            text: "Close"
        }
    }
}
