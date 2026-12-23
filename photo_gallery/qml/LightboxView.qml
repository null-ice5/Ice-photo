import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import AppTheme

Item {
    id: lightbox
    objectName: "lightboxView"
    clip: true

    property var model: null
    property bool isOpen: false
    property bool quickViewMode: false
    property int currentIndex: -1
    property bool isFullscreen: false

    signal closed(int lastIndex)
    signal toggleFullscreenRequested()
    signal windowMoveRequested()
    signal windowToggleMaximizeRequested()

    // Internal viewer state
    property var currentItem: ({})
    property string prevThumbUrl: ""
    property string nextThumbUrl: ""
    property var imageInfo: ({})
    property real zoomScale: 1.0
    property real panX: 0.0
    property real panY: 0.0
    property bool hudVisible: true
    property bool infoVisible: false
    property bool hudHovered: false

    readonly property int totalCount: model ? (quickViewMode ? model.quickViewCount : model.count) : 0
    readonly property bool hasPrev: currentIndex > 0
    readonly property bool hasNext: currentIndex >= 0 && currentIndex < totalCount - 1
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0

    function svgRasterSize(logicalPx) {
        var px = Math.max(24, Math.ceil(logicalPx * dpr * 2))
        return Qt.size(px, px)
    }

    visible: opacity > 0.005
    opacity: isOpen ? 1.0 : 0.0
    enabled: isOpen
    focus: isOpen

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.animNormal
            easing.type: Easing.OutCubic
        }
    }

    function _itemAt(idx) {
        if (!model || idx < 0) {
            return ({})
        }
        return quickViewMode ? model.getQuickViewItem(idx) : model.getItem(idx)
    }

    function openAt(index) {
        if (!model || index < 0 || index >= model.count) {
            return
        }
        quickViewMode = false
        currentIndex = index
        _loadCurrentItem()
        isOpen = true
        infoVisible = false
        revealHud()
        forceActiveFocus()
    }

    function openQuickViewAt(index) {
        if (!model || index < 0 || index >= model.quickViewCount) {
            return
        }
        quickViewMode = true
        currentIndex = index
        _loadCurrentItem()
        isOpen = true
        infoVisible = false
        revealHud()
        forceActiveFocus()
    }

    function close() {
        if (!isOpen) {
            return
        }
        var wasQuick = quickViewMode
        var lastIdx = currentIndex
        isOpen = false
        quickViewMode = false
        infoVisible = false
        hudHovered = false
        hudTimer.stop()
        resetZoom()
        if (wasQuick && model) {
            model.exitQuickView()
        }
        closed(wasQuick ? -1 : lastIdx)
    }

    function nextPhoto() {
        if (!hasNext) {
            return
        }
        currentIndex += 1
        _loadCurrentItem()
    }

    function prevPhoto() {
        if (!hasPrev) {
            return
        }
        currentIndex -= 1
        _loadCurrentItem()
    }

    function resetZoom() {
        zoomScale = 1.0
        panX = 0.0
        panY = 0.0
    }

    function setZoom(targetScale, focalX, focalY) {
        var clamped = Math.max(1.0, Math.min(8.0, targetScale))
        if (Math.abs(clamped - 1.0) < 0.02) {
            resetZoom()
            return
        }
        if (focalX !== undefined && focalX !== null && focalY !== undefined && focalY !== null
                && viewport.width > 0 && viewport.height > 0) {
            var cx = viewport.width * 0.5
            var cy = viewport.height * 0.5
            var ratio = clamped / zoomScale
            var dx = focalX - cx
            var dy = focalY - cy
            panX = dx - (dx - panX) * ratio
            panY = dy - (dy - panY) * ratio
        }
        zoomScale = clamped
        _clampPan()
    }

    function revealHud() {
        hudVisible = true
        if (isOpen && !hudHovered && !infoVisible) {
            hudTimer.restart()
        } else {
            hudTimer.stop()
        }
    }

    function _loadCurrentItem() {
        resetZoom()
        var cnt = totalCount
        if (!model || currentIndex < 0 || currentIndex >= cnt) {
            currentItem = ({})
            prevThumbUrl = ""
            nextThumbUrl = ""
            imageInfo = ({})
            return
        }
        currentItem = _itemAt(currentIndex)
        var prevItem = currentIndex > 0 ? _itemAt(currentIndex - 1) : ({})
        var nextItem = currentIndex < cnt - 1 ? _itemAt(currentIndex + 1) : ({})
        prevThumbUrl = prevItem.thumbUrl || ""
        nextThumbUrl = nextItem.thumbUrl || ""
        if (infoVisible && currentItem.path) {
            imageInfo = model.getImageInfo(currentItem.path)
        } else {
            imageInfo = ({})
        }
    }

    function _clampPan() {
        if (zoomScale <= 1.01) {
            panX = 0.0
            panY = 0.0
            return
        }
        var paintedW = fullImage.paintedWidth > 0 ? fullImage.paintedWidth : viewport.width
        var paintedH = fullImage.paintedHeight > 0 ? fullImage.paintedHeight : viewport.height
        var maxX = Math.max(0, (paintedW * zoomScale - viewport.width) * 0.5)
        var maxY = Math.max(0, (paintedH * zoomScale - viewport.height) * 0.5)
        panX = Math.max(-maxX, Math.min(maxX, panX))
        panY = Math.max(-maxY, Math.min(maxY, panY))
    }

    onInfoVisibleChanged: {
        if (infoVisible && model && currentItem.path && !imageInfo.dimensions) {
            imageInfo = model.getImageInfo(currentItem.path)
        }
        if (infoVisible) {
            hudVisible = true
            hudTimer.stop()
        } else {
            revealHud()
        }
    }

    onWidthChanged: _clampPan()
    onHeightChanged: _clampPan()

    // Keep Lightbox safe if photos are deleted/filtered externally while open
    Connections {
        target: lightbox.model
        function onCountChanged() {
            if (!lightbox.isOpen || lightbox.quickViewMode) {
                return
            }
            var cnt = lightbox.model ? lightbox.model.count : 0
            if (cnt <= 0) {
                lightbox.close()
                return
            }
            if (lightbox.currentIndex >= cnt) {
                lightbox.currentIndex = cnt - 1
            }
            lightbox._loadCurrentItem()
        }
    }

    Timer {
        id: hudTimer
        interval: Theme.hudHideDelayMs
        repeat: false
        onTriggered: {
            if (!lightbox.hudHovered && !lightbox.infoVisible) {
                lightbox.hudVisible = false
            }
        }
    }

    // Keyboard Controls
    Keys.onPressed: function(event) {
        if (!lightbox.isOpen) {
            return
        }
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Space || event.key === Qt.Key_Backspace) {
            lightbox.close()
            event.accepted = true
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
            lightbox.nextPhoto()
            event.accepted = true
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
            lightbox.prevPhoto()
            event.accepted = true
        } else if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal) {
            lightbox.setZoom(lightbox.zoomScale * 1.35)
            lightbox.revealHud()
            event.accepted = true
        } else if (event.key === Qt.Key_Minus) {
            lightbox.setZoom(lightbox.zoomScale / 1.35)
            lightbox.revealHud()
            event.accepted = true
        } else if (event.key === Qt.Key_0) {
            lightbox.resetZoom()
            lightbox.revealHud()
            event.accepted = true
        } else if (event.key === Qt.Key_I) {
            lightbox.infoVisible = !lightbox.infoVisible
            event.accepted = true
        } else if (event.key === Qt.Key_F) {
            lightbox.toggleFullscreenRequested()
            event.accepted = true
        }
    }

    // Deep cinema backdrop
    Rectangle {
        anchors.fill: parent
        color: Theme.lightboxBackdrop
        z: 0
    }

    // Interactive photo stage
    Item {
        id: viewport
        anchors.fill: parent
        z: 1
        clip: true

        Item {
            id: stage
            width: viewport.width
            height: viewport.height
            x: lightbox.panX
            y: lightbox.panY
            scale: lightbox.zoomScale
            transformOrigin: Item.Center

            Behavior on scale {
                enabled: !panArea.pressed
                NumberAnimation {
                    duration: Theme.animFast
                    easing.type: Easing.OutCubic
                }
            }

            // Instant cached thumbnail preview while full-resolution photo decodes
            Image {
                anchors.fill: parent
                source: lightbox.isOpen && lightbox.currentItem.thumbUrl ? lightbox.currentItem.thumbUrl : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                smooth: true
                mipmap: true
                visible: fullImage.status !== Image.Ready
            }

            // Full-resolution photo layer
            Image {
                id: fullImage
                anchors.fill: parent
                source: lightbox.isOpen && lightbox.currentItem.fileUrl ? lightbox.currentItem.fileUrl : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                autoTransform: true
                cache: false
                smooth: true
                mipmap: lightbox.zoomScale <= 2.0
                opacity: status === Image.Ready ? 1.0 : 0.0

                Behavior on opacity {
                    NumberAnimation { duration: 100 }
                }
            }

            // Lightweight adjacent thumbnail prefetchers (warm L1 RAM cache for instant flipping)
            Image {
                visible: false
                asynchronous: true
                cache: false
                sourceSize: Qt.size(1280, 1280)
                source: lightbox.isOpen ? lightbox.prevThumbUrl : ""
            }
            Image {
                visible: false
                asynchronous: true
                cache: false
                sourceSize: Qt.size(1280, 1280)
                source: lightbox.isOpen ? lightbox.nextThumbUrl : ""
            }
        }

        // Mouse pan, wheel zoom, double-click zoom, and HUD wake
        MouseArea {
            id: panArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: lightbox.zoomScale > 1.01
                ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                : (lightbox.hudVisible ? Qt.ArrowCursor : Qt.BlankCursor)

            property real dragStartX: 0
            property real dragStartY: 0
            property real origPanX: 0
            property real origPanY: 0

            onPressed: function(mouse) {
                dragStartX = mouse.x
                dragStartY = mouse.y
                origPanX = lightbox.panX
                origPanY = lightbox.panY
                lightbox.revealHud()
            }

            onPositionChanged: function(mouse) {
                lightbox.revealHud()
                if (pressed && lightbox.zoomScale > 1.01) {
                    lightbox.panX = origPanX + (mouse.x - dragStartX)
                    lightbox.panY = origPanY + (mouse.y - dragStartY)
                    lightbox._clampPan()
                }
            }

            onDoubleClicked: function(mouse) {
                if (lightbox.zoomScale > 1.05) {
                    lightbox.resetZoom()
                } else {
                    lightbox.setZoom(2.5, mouse.x, mouse.y)
                }
                lightbox.revealHud()
            }

            onWheel: function(wheel) {
                var factor = wheel.angleDelta.y > 0 ? 1.22 : (1.0 / 1.22)
                lightbox.setZoom(lightbox.zoomScale * factor, wheel.x, wheel.y)
                lightbox.revealHud()
                wheel.accepted = true
            }
        }
    }

    // Top window drag strip inside Lightbox (always active when windowed, clear of 138x34 buttons)
    Item {
        objectName: "lightboxDragStrip"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 138
        height: 36
        z: 12
        visible: lightbox.isOpen && !lightbox.isFullscreen

        DragHandler {
            target: null
            onActiveChanged: {
                if (active) {
                    lightbox.windowMoveRequested()
                }
            }
        }

        TapHandler {
            onDoubleTapped: lightbox.windowToggleMaximizeRequested()
        }
    }

    // =========================================================================
    // Auto-Hiding Translucent Apple HUD Controls (strictly inside viewport)
    // =========================================================================
    Item {
        id: hudLayer
        objectName: "lightboxHudLayer"
        anchors.fill: parent
        z: 10
        opacity: lightbox.hudVisible ? 1.0 : 0.0
        enabled: opacity > 0.1

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.animNormal
                easing.type: Easing.OutCubic
            }
        }

        // Top Floating Control Bar (clear below 34px integrated window buttons when windowed)
        Item {
            id: topHudBar
            objectName: "lightboxTopBar"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: lightbox.isFullscreen ? 18 : 42
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            height: 34

            // Left: Back Pill
            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: 34
                implicitHeight: 34
                width: closeRow.implicitWidth + 22
                radius: Theme.radiusPill
                antialiasing: true
                color: closeMouse.containsMouse ? Theme.lightboxControlHover : Theme.lightboxControlBg
                border.width: 1
                border.color: Theme.lightboxControlBorder

                Row {
                    id: closeRow
                    anchors.centerIn: parent
                    spacing: 6

                    Image {
                        width: 15
                        height: 15
                        sourceSize: lightbox.svgRasterSize(15)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        anchors.verticalCenter: parent.verticalCenter
                        source: Theme.svgIcon(Theme.iconArrowLeft, Theme.lightboxTextPrimary, 1.65)
                    }

                    Text {
                        text: "Back"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Theme.weightMedium
                        color: Theme.lightboxTextPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: lightbox.hudHovered = true
                    onExited: { lightbox.hudHovered = false; lightbox.revealHud() }
                    onClicked: lightbox.close()
                }
            }

            // Center: Minimal Index Counter Pill (tabular numerals, no filename clutter)
            Rectangle {
                id: counterPill
                objectName: "lightboxCounterPill"
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                height: 32
                implicitHeight: 32
                width: counterText.implicitWidth + 26
                visible: lightbox.totalCount > 0
                radius: Theme.radiusPill
                antialiasing: true
                color: Theme.lightboxControlBg
                border.width: 1
                border.color: Theme.lightboxControlBorder

                Text {
                    id: counterText
                    objectName: "lightboxCounterText"
                    anchors.centerIn: parent
                    text: lightbox.totalCount > 0
                        ? ((lightbox.currentIndex + 1) + " / " + lightbox.totalCount)
                        : ""
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    color: Theme.lightboxTextPrimary
                }
            }

            // Right: Action Pill (Info, Reveal in Explorer, Fullscreen)
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 34
                implicitHeight: 34
                width: rightActionsRow.implicitWidth + 10
                radius: Theme.radiusPill
                antialiasing: true
                color: Theme.lightboxControlBg
                border.width: 1
                border.color: Theme.lightboxControlBorder

                HoverHandler {
                    onHoveredChanged: {
                        lightbox.hudHovered = hovered
                        if (!hovered) lightbox.revealHud()
                    }
                }

                Row {
                    id: rightActionsRow
                    anchors.centerIn: parent
                    spacing: 4

                    // Info toggle
                    Rectangle {
                        width: 26
                        height: 26
                        radius: Theme.radiusPill
                        antialiasing: true
                        color: lightbox.infoVisible
                            ? Theme.lightboxControlHover
                            : (infoBtnArea.containsMouse ? Theme.lightboxControlHover : "transparent")
                        border.width: lightbox.infoVisible ? 1 : 0
                        border.color: Theme.accent

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: lightbox.svgRasterSize(15)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                Theme.iconInfo,
                                lightbox.infoVisible ? Theme.accent : Theme.lightboxTextPrimary,
                                1.6
                            )
                        }

                        MouseArea {
                            id: infoBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lightbox.infoVisible = !lightbox.infoVisible
                        }

                        StyledToolTip {
                            visible: infoBtnArea.containsMouse
                            text: "Photo Info (I)"
                        }
                    }

                    // Reveal in File Explorer
                    Rectangle {
                        width: 26
                        height: 26
                        radius: Theme.radiusPill
                        antialiasing: true
                        color: revealBtnArea.containsMouse ? Theme.lightboxControlHover : "transparent"

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: lightbox.svgRasterSize(15)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(Theme.iconExternal, Theme.lightboxTextPrimary, 1.6)
                        }

                        MouseArea {
                            id: revealBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (lightbox.model && lightbox.currentItem.path) {
                                    lightbox.model.revealInExplorer(lightbox.currentItem.path)
                                }
                            }
                        }

                        StyledToolTip {
                            visible: revealBtnArea.containsMouse
                            text: "Reveal in File Explorer"
                        }
                    }

                    // Fullscreen toggle
                    Rectangle {
                        width: 26
                        height: 26
                        radius: Theme.radiusPill
                        antialiasing: true
                        color: fsBtnArea.containsMouse ? Theme.lightboxControlHover : "transparent"

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: lightbox.svgRasterSize(15)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                lightbox.isFullscreen ? Theme.iconCompress : Theme.iconExpand,
                                Theme.lightboxTextPrimary,
                                1.6
                            )
                        }

                        MouseArea {
                            id: fsBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: lightbox.toggleFullscreenRequested()
                        }

                        StyledToolTip {
                            visible: fsBtnArea.containsMouse
                            text: lightbox.isFullscreen ? "Exit Fullscreen (F)" : "Fullscreen (F)"
                        }
                    }
                }
            }
        }

        // Left Prev Navigation Pill
        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            height: 40
            radius: Theme.radiusPill
            antialiasing: true
            visible: lightbox.hasPrev
            color: prevMouse.containsMouse ? Theme.lightboxControlHover : Theme.lightboxControlBg
            border.width: 1
            border.color: Theme.lightboxControlBorder

            Image {
                anchors.centerIn: parent
                width: 18
                height: 18
                sourceSize: lightbox.svgRasterSize(18)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                source: Theme.svgIcon(Theme.iconChevronLeft, Theme.lightboxTextPrimary, 1.6)
            }

            MouseArea {
                id: prevMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: lightbox.hudHovered = true
                onExited: { lightbox.hudHovered = false; lightbox.revealHud() }
                onClicked: lightbox.prevPhoto()
            }
        }

        // Right Next Navigation Pill
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            width: 40
            height: 40
            radius: Theme.radiusPill
            antialiasing: true
            visible: lightbox.hasNext
            color: nextMouse.containsMouse ? Theme.lightboxControlHover : Theme.lightboxControlBg
            border.width: 1
            border.color: Theme.lightboxControlBorder

            Image {
                anchors.centerIn: parent
                width: 18
                height: 18
                sourceSize: lightbox.svgRasterSize(18)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                source: Theme.svgIcon(Theme.iconChevronRight, Theme.lightboxTextPrimary, 1.6)
            }

            MouseArea {
                id: nextMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: lightbox.hudHovered = true
                onExited: { lightbox.hudHovered = false; lightbox.revealHud() }
                onClicked: lightbox.nextPhoto()
            }
        }

        // Bottom Floating Zoom Pill (strictly anchored inside visible viewport)
        Rectangle {
            id: bottomZoomPill
            objectName: "lightboxZoomPill"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 24
            z: 20
            implicitHeight: 34
            height: 34
            width: zoomRow.implicitWidth + 16
            radius: Theme.radiusPill
            antialiasing: true
            color: Theme.lightboxControlBg
            border.width: 1
            border.color: Theme.lightboxControlBorder

            HoverHandler {
                onHoveredChanged: {
                    lightbox.hudHovered = hovered
                    if (!hovered) lightbox.revealHud()
                }
            }

            Row {
                id: zoomRow
                anchors.centerIn: parent
                spacing: 4

                Rectangle {
                    width: 26
                    height: 26
                    radius: Theme.radiusPill
                    antialiasing: true
                    color: zoomOutMouse.containsMouse ? Theme.lightboxControlHover : "transparent"

                    Image {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        sourceSize: lightbox.svgRasterSize(14)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        source: Theme.svgIcon(
                            Theme.iconMinus,
                            lightbox.zoomScale > 1.01 ? Theme.lightboxTextPrimary : Theme.lightboxTextSecondary,
                            1.6
                        )
                    }

                    MouseArea {
                        id: zoomOutMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lightbox.setZoom(lightbox.zoomScale / 1.35)
                    }
                }

                Rectangle {
                    height: 26
                    width: 56
                    radius: Theme.radiusPill
                    antialiasing: true
                    color: zoomResetMouse.containsMouse ? Theme.lightboxControlHover : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: Math.round(lightbox.zoomScale * 100) + "%"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        color: Theme.lightboxTextPrimary
                    }

                    MouseArea {
                        id: zoomResetMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lightbox.resetZoom()
                    }

                    StyledToolTip {
                        visible: zoomResetMouse.containsMouse
                        y: -implicitHeight - 8
                        text: "Reset Zoom (0)"
                    }
                }

                Rectangle {
                    width: 26
                    height: 26
                    radius: Theme.radiusPill
                    antialiasing: true
                    color: zoomInMouse.containsMouse ? Theme.lightboxControlHover : "transparent"

                    Image {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        sourceSize: lightbox.svgRasterSize(14)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        source: Theme.svgIcon(
                            Theme.iconPlus,
                            lightbox.zoomScale < 7.95 ? Theme.lightboxTextPrimary : Theme.lightboxTextSecondary,
                            1.6
                        )
                    }

                    MouseArea {
                        id: zoomInMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lightbox.setZoom(lightbox.zoomScale * 1.35)
                    }
                }
            }
        }
    }

    // Lightweight Read-Only Photo Info Popover
    Item {
        objectName: "lightboxInfoCard"
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: lightbox.isFullscreen ? 62 : 86
        anchors.rightMargin: 20
        z: 30
        width: 276
        height: infoCol.implicitHeight + 28
        visible: lightbox.infoVisible

        Rectangle {
            id: infoCardBg
            anchors.fill: parent
            visible: false
            radius: Theme.radiusLg
            color: Qt.rgba(0.13, 0.13, 0.15, 0.94)
            border.width: 1
            border.color: Theme.lightboxControlBorder
        }

        MultiEffect {
            source: infoCardBg
            anchors.fill: infoCardBg
            autoPaddingEnabled: true
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55)
            shadowBlur: 0.45
            shadowVerticalOffset: 6
            shadowHorizontalOffset: 0
        }

        ColumnLayout {
            id: infoCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 8

            Text {
                text: lightbox.currentItem.filename || ""
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.fontSizeMd
                font.weight: Theme.weightSemibold
                color: Theme.lightboxTextPrimary
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.lightboxControlBorder
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 6

                Text { text: "Dimensions"; font.pixelSize: Theme.fontSizeSm; color: Theme.lightboxTextSecondary }
                Text {
                    text: lightbox.imageInfo.dimensions || (fullImage.sourceSize.width > 0 ? (fullImage.sourceSize.width + " \u00D7 " + fullImage.sourceSize.height) : "\u2014")
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.lightboxTextPrimary
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                }

                Text { text: "File Size"; font.pixelSize: Theme.fontSizeSm; color: Theme.lightboxTextSecondary }
                Text {
                    text: lightbox.currentItem.sizeLabel || "\u2014"
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.lightboxTextPrimary
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                }

                Text { text: "Modified"; font.pixelSize: Theme.fontSizeSm; color: Theme.lightboxTextSecondary }
                Text {
                    text: lightbox.imageInfo.modified || lightbox.currentItem.dateLabel || "\u2014"
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.lightboxTextPrimary
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                }

                Text { text: "Folder"; font.pixelSize: Theme.fontSizeSm; color: Theme.lightboxTextSecondary }
                Text {
                    text: lightbox.currentItem.folderName || "\u2014"
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.lightboxTextPrimary
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    horizontalAlignment: Text.AlignRight
                }
            }
        }
    }
}
