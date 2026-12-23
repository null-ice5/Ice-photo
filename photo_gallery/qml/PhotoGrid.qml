import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import AppTheme

Item {
    id: gridRoot
    objectName: "photoGrid"
    clip: true

    property var model: null
    property int desiredTileSize: Theme.tileDefaultSize
    property bool cropThumbnails: true
    property int topContentInset: Theme.gridPadding
    property bool hasFolders: model ? model.folders.length > 0 : false

    signal photoActivated(int index)
    signal addFolderRequested()
    signal tileSizeZoomDelta(int delta)
    signal setAppBackgroundRequested(string filePath)

    // Strict inner usable width guaranteeing columns * cellWidth <= usableWidth
    readonly property int usableWidth: Math.max(
        0,
        Math.floor(gridRoot.width - Theme.gridPadding * 2 - Theme.scrollbarGutter)
    )
    readonly property int colCount: Math.max(
        2,
        Math.floor((usableWidth + Theme.gridGap) / Math.max(Theme.tileMinSize, gridRoot.desiredTileSize + Theme.gridGap))
    )
    readonly property int tileCellSize: usableWidth > 0
        ? Math.max(48, Math.floor(usableWidth / colCount))
        : gridRoot.desiredTileSize

    // HiDPI device-pixel-aware thumbnail bucket selection (384 / 768 / 1280)
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0
    readonly property int physicalTilePx: Math.ceil(Math.max(1, tileCellSize - Theme.gridGap) * dpr)
    readonly property int thumbBucket: physicalTilePx <= 384 ? 384 : (physicalTilePx <= 768 ? 768 : 1280)

    function ensureVisible(idx) {
        photoGridView.stopWheelScroll()
        if (idx >= 0 && idx < photoGridView.count) {
            photoGridView.currentIndex = idx
            photoGridView.positionViewAtIndex(idx, GridView.Contain)
        }
    }

    function focusGrid() {
        photoGridView.forceActiveFocus()
    }

    // Tier-1 deepest grid canvas
    Rectangle {
        anchors.fill: parent
        color: Theme.canvasBackground

        Behavior on color {
            ColorAnimation { duration: Theme.animNormal }
        }
    }

    // Virtualized GridView (ZERO per-delegate MultiEffect or layer.enabled)
    GridView {
        id: photoGridView
        objectName: "photoGridView"
        x: Theme.gridPadding + Math.floor(Math.max(0, gridRoot.usableWidth - width) / 2)
        y: 0
        width: Math.min(gridRoot.usableWidth, gridRoot.colCount * gridRoot.tileCellSize)
        height: gridRoot.height
        topMargin: gridRoot.topContentInset
        bottomMargin: Theme.spaceXl
        clip: true
        activeFocusOnTab: true
        currentIndex: -1

        property bool keyboardSelectionActive: false
        property real wheelTargetY: 0
        readonly property bool wheelScrolling: wheelAnim.running

        function minScrollY() {
            return originY - topMargin
        }

        function maxScrollY() {
            var minY = minScrollY()
            return Math.max(minY, originY + contentHeight + bottomMargin - height)
        }

        function clampScrollY(val) {
            var minY = minScrollY()
            var maxY = maxScrollY()
            return Math.max(minY, Math.min(maxY, val))
        }

        function stopWheelScroll() {
            if (wheelAnim.running) {
                wheelAnim.stop()
            }
            wheelTargetY = clampScrollY(contentY)
        }

        function applyWheelScroll(angleDeltaY, pixelDeltaY) {
            // Precision touchpad: 1:1 direct clamped scroll with zero artificial lag
            if (pixelDeltaY !== 0) {
                if (wheelAnim.running) {
                    wheelAnim.stop()
                }
                var directY = clampScrollY(contentY - pixelDeltaY)
                contentY = directY
                wheelTargetY = directY
                return
            }
            if (angleDeltaY === 0) {
                return
            }
            var stepPx = Math.max(240, Math.round(cellHeight * 1.15))
            var scrollDelta = (angleDeltaY / 120.0) * stepPx
            var baseY = wheelAnim.running ? wheelTargetY : contentY
            var targetY = clampScrollY(baseY - scrollDelta)
            wheelTargetY = targetY
            if (Math.abs(targetY - contentY) < 0.5) {
                if (wheelAnim.running) {
                    wheelAnim.stop()
                }
                contentY = targetY
                return
            }
            wheelAnim.stop()
            wheelAnim.from = contentY
            wheelAnim.to = targetY
            wheelAnim.start()
        }

        NumberAnimation {
            id: wheelAnim
            target: photoGridView
            property: "contentY"
            duration: 150
            easing.type: Easing.OutCubic
        }

        model: gridRoot.model

        cellWidth: gridRoot.tileCellSize
        cellHeight: gridRoot.tileCellSize
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick

        // Generous virtualization buffer for locked 60fps scrolling
        cacheBuffer: Math.max(900, height * 1.6)
        displayMarginBeginning: 320
        displayMarginEnd: 320
        boundsBehavior: Flickable.StopAtBounds
        maximumFlickVelocity: 6500
        flickDeceleration: 2400

        onDraggingChanged: if (dragging) stopWheelScroll()
        onFlickingChanged: if (flicking) stopWheelScroll()
        onContentHeightChanged: stopWheelScroll()
        onHeightChanged: stopWheelScroll()
        onTopMarginChanged: stopWheelScroll()
        onCountChanged: stopWheelScroll()

        onActiveFocusChanged: {
            if (!activeFocus) {
                keyboardSelectionActive = false
            }
        }

        Connections {
            target: gridRoot.model
            function onActiveFolderChanged() { photoGridView.stopWheelScroll() }
            function onSearchQueryChanged() { photoGridView.stopWheelScroll() }
            function onSortOrderChanged() { photoGridView.stopWheelScroll() }
            function onModelReset() { photoGridView.stopWheelScroll() }
        }

        // Unified WheelHandler: Ctrl+Wheel zooms tile size; plain Wheel glides smoothly
        WheelHandler {
            target: null
            onWheel: function(event) {
                if (event.modifiers & Qt.ControlModifier) {
                    photoGridView.stopWheelScroll()
                    var step = event.angleDelta.y > 0 ? 18 : -18
                    gridRoot.tileSizeZoomDelta(step)
                    event.accepted = true
                    return
                }
                photoGridView.applyWheelScroll(event.angleDelta.y, event.pixelDelta.y)
                event.accepted = true
            }
        }

        // Keyboard grid navigation (reveals refined focus ring only when navigating by keyboard)
        Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Right
                    || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                photoGridView.stopWheelScroll()
                if (currentIndex < 0 && count > 0) {
                    currentIndex = 0
                }
                keyboardSelectionActive = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (currentIndex >= 0 && currentIndex < count) {
                    gridRoot.photoActivated(currentIndex)
                    event.accepted = true
                }
            }
        }

        ScrollBar.vertical: vScrollBar

        delegate: Item {
            id: tileWrapper
            required property int index
            required property string path
            required property string fileUrl
            required property string thumbUrl
            required property string filename
            required property string dateLabel
            required property string sizeLabel

            width: photoGridView.cellWidth
            height: photoGridView.cellHeight

            readonly property bool isHovered: tileMouse.containsMouse
            readonly property bool isKeyboardFocused: photoGridView.activeFocus
                && photoGridView.keyboardSelectionActive
                && photoGridView.currentIndex === index

            Rectangle {
                id: tileSurface
                anchors.fill: parent
                anchors.margins: Theme.gridGap / 2
                radius: Theme.radiusXs
                color: gridRoot.cropThumbnails ? Theme.cardPlaceholder : Theme.cardAspectBackdrop
                clip: true

                Image {
                    id: thumbImage
                    anchors.fill: parent
                    anchors.margins: gridRoot.cropThumbnails ? 0 : 8
                    source: tileWrapper.thumbUrl
                    asynchronous: true
                    cache: false
                    smooth: true
                    mipmap: true
                    fillMode: gridRoot.cropThumbnails ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                    sourceSize: Qt.size(gridRoot.thumbBucket, gridRoot.thumbBucket)
                    opacity: status === Image.Ready ? 1.0 : 0.0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.animFast
                            easing.type: Easing.OutQuad
                        }
                    }
                }

                // Subtle hover brightening wash
                Rectangle {
                    anchors.fill: parent
                    color: Theme.cardHoverTint
                    opacity: tileWrapper.isHovered ? 1.0 : 0.0
                    Behavior on opacity {
                        NumberAnimation { duration: Theme.animFast }
                    }
                }

                // Subtle bottom dark gradient caption strip on hover
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 34
                    visible: tileSurface.width >= 130
                    opacity: tileWrapper.isHovered ? 1.0 : 0.0
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.04, 0.05, 0.72) }
                    }

                    Behavior on opacity {
                        NumberAnimation { duration: Theme.animFast }
                    }

                    RowLayout {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.bottomMargin: 6
                        spacing: 6

                        Text {
                            text: tileWrapper.filename
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: "#F4F5F7"
                        }

                        Text {
                            visible: tileSurface.width >= 210
                            text: tileWrapper.dateLabel
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            color: Qt.rgba(0.95, 0.96, 0.97, 0.74)
                        }
                    }
                }

                // Ultra-subtle 1px perimeter hairline separating dark photos from canvas,
                // smoothly brightening on hover (140ms)
                Rectangle {
                    anchors.fill: parent
                    radius: tileSurface.radius
                    color: "transparent"
                    border.width: 1
                    border.color: tileWrapper.isHovered ? Theme.cardHoverBorder : Theme.cardPerimeterBorder

                    Behavior on border.color {
                        ColorAnimation { duration: Theme.animFast }
                    }
                }

                // Refined keyboard focus ring (1px inner separator + 1.5px muted accent),
                // ONLY visible during active keyboard navigation
                Rectangle {
                    visible: tileWrapper.isKeyboardFocused
                    anchors.fill: parent
                    anchors.margins: 1.5
                    radius: Math.max(2, tileSurface.radius - 1)
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.cardFocusSeparator
                }
                Rectangle {
                    visible: tileWrapper.isKeyboardFocused
                    anchors.fill: parent
                    radius: tileSurface.radius
                    color: "transparent"
                    border.width: 1.5
                    border.color: Theme.accent
                }
            }

            MouseArea {
                id: tileMouse
                anchors.fill: tileSurface
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor

                onPressed: photoGridView.stopWheelScroll()

                onClicked: function(mouse) {
                    photoGridView.keyboardSelectionActive = false
                    photoGridView.currentIndex = tileWrapper.index
                    if (mouse.button === Qt.LeftButton) {
                        gridRoot.photoActivated(tileWrapper.index)
                    } else if (mouse.button === Qt.RightButton) {
                        tileContextMenu.targetIndex = tileWrapper.index
                        tileContextMenu.targetPath = tileWrapper.path
                        tileContextMenu.popup()
                    }
                }
            }
        }
    }

    // Dedicated right-gutter vertical scrollbar (never overlaps photo tiles)
    ScrollBar {
        id: vScrollBar
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.rightMargin: 3
        policy: ScrollBar.AsNeeded
        width: hovered || pressed ? 8 : 5
        topPadding: Math.max(Theme.spaceSm, gridRoot.topContentInset - 8)
        bottomPadding: Theme.spaceSm

        onPressedChanged: {
            if (pressed) {
                photoGridView.stopWheelScroll()
            }
        }

        Behavior on width {
            NumberAnimation { duration: Theme.animFast }
        }

        contentItem: Rectangle {
            radius: width / 2
            antialiasing: true
            color: vScrollBar.hovered || vScrollBar.pressed
                ? Theme.scrollbarThumbHover
                : Theme.scrollbarThumb
            Behavior on color {
                ColorAnimation { duration: Theme.animFast }
            }
        }
        background: Item {}
    }

    // Fully Customized Right-Click Context Menu
    Menu {
        id: tileContextMenu
        objectName: "tileContextMenu"
        property int targetIndex: -1
        property string targetPath: ""

        topPadding: 6
        bottomPadding: 6
        leftPadding: 0
        rightPadding: 0
        implicitWidth: 204

        background: Item {
            implicitWidth: 204
            Rectangle {
                id: ctxMenuBg
                anchors.fill: parent
                visible: false
                radius: Theme.radiusMd
                antialiasing: true
                color: Theme.popoverBackground
                border.width: 1
                border.color: Theme.popoverBorder
            }
            MultiEffect {
                source: ctxMenuBg
                anchors.fill: ctxMenuBg
                autoPaddingEnabled: true
                shadowEnabled: true
                shadowColor: Theme.popoverShadow
                shadowBlur: 0.42
                shadowVerticalOffset: 6
                shadowHorizontalOffset: 0
            }
        }

        delegate: MenuItem {
            id: ctxItem
            implicitWidth: 204
            implicitHeight: 30
            padding: 0
            indicator: Item {}

            contentItem: Text {
                leftPadding: 14
                rightPadding: 14
                text: ctxItem.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMd
                font.weight: Font.Normal
                color: Theme.textPrimary
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }

            background: Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                radius: 6
                antialiasing: true
                color: ctxItem.highlighted ? Theme.menuItemHover : "transparent"
            }
        }

        Action {
            text: "Open Photo"
            onTriggered: {
                if (tileContextMenu.targetIndex >= 0) {
                    gridRoot.photoActivated(tileContextMenu.targetIndex)
                }
            }
        }
        Action {
            text: "Set as App Background"
            onTriggered: {
                if (tileContextMenu.targetPath) {
                    gridRoot.setAppBackgroundRequested(tileContextMenu.targetPath)
                }
            }
        }
        Action {
            text: "Reveal in File Explorer"
            onTriggered: {
                if (gridRoot.model && tileContextMenu.targetPath) {
                    gridRoot.model.revealInExplorer(tileContextMenu.targetPath)
                }
            }
        }
        Action {
            text: "Copy File Path"
            onTriggered: {
                if (gridRoot.model && tileContextMenu.targetPath) {
                    gridRoot.model.copyPathToClipboard(tileContextMenu.targetPath)
                }
            }
        }
    }

    // Restrained Empty State Overlay
    Item {
        anchors.fill: parent
        visible: photoGridView.count === 0

        ColumnLayout {
            anchors.centerIn: parent
            spacing: Theme.spaceMd
            width: Math.min(360, parent.width - 48)

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                width: 60
                height: 60
                radius: 14
                antialiasing: true
                color: Theme.controlSurface
                border.width: 1
                border.color: Theme.controlBorder

                Image {
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    sourceSize: Qt.size(
                        Math.ceil(24 * gridRoot.dpr * 2),
                        Math.ceil(24 * gridRoot.dpr * 2)
                    )
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    source: Theme.svgIcon(Theme.iconPhotos, Theme.textSecondary, 1.6)
                }
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: !gridRoot.hasFolders
                    ? "Your Photo Library"
                    : (gridRoot.model && gridRoot.model.searchQuery.length > 0
                        ? "No Matching Photos"
                        : (gridRoot.model && gridRoot.model.isScanning
                            ? "Scanning Photos\u2026"
                            : "No Photos in Folder"))
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.fontSizeXl
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeight: 1.38
                text: !gridRoot.hasFolders
                    ? "Add one or more local folders, or drag and drop folders directly onto this window."
                    : (gridRoot.model && gridRoot.model.searchQuery.length > 0
                        ? "Try a different filename filter or clear the search."
                        : "Supported formats: JPEG, PNG, WebP, BMP, and GIF.")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMd
                color: Theme.textSecondary
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Theme.spaceXs
                visible: !gridRoot.hasFolders
                width: addBtnText.implicitWidth + 32
                height: 34
                radius: 7
                antialiasing: true
                color: emptyAddMouse.containsMouse ? Theme.controlHover : Theme.controlSurface
                border.width: 1
                border.color: emptyAddMouse.containsMouse ? Theme.cardHoverBorder : Theme.controlBorder

                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                Text {
                    id: addBtnText
                    anchors.centerIn: parent
                    text: "Add Photo Folder"
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Font.Medium
                    color: Theme.textPrimary
                }

                MouseArea {
                    id: emptyAddMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: gridRoot.addFolderRequested()
                }
            }
        }
    }
}
