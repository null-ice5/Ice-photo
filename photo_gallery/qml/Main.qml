import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import AppTheme

ApplicationWindow {
    id: root

    width: 1180
    height: 720
    minimumWidth: 860
    minimumHeight: 540
    visible: true
    title: (galleryModel && galleryModel.activeFolderName && galleryModel.activeFolderName !== "All Photos")
        ? (galleryModel.activeFolderName + " \u2014 Ice-Photo")
        : "Ice-Photo"
    color: Theme.windowBackground

    property bool sidebarVisible: galleryModel ? galleryModel.prefSidebarVisible : true
    property int sidebarWidth: galleryModel ? galleryModel.prefSidebarWidth : Theme.sidebarDefaultWidth
    property bool isResizingSidebar: false
    property int tileSize: galleryModel ? galleryModel.prefTileSize : Theme.tileDefaultSize
    property bool cropThumbnails: galleryModel ? galleryModel.prefCropThumbnails : true
    property bool searchOpen: false
    property bool isFullscreen: visibility === Window.FullScreen
    readonly property bool isMaximized: visibility === Window.Maximized
    property bool _wasFullscreen: false

    // Quick Zen Mode (Tab toggles Sidebar + Floating Pill for distraction-free viewing)
    property bool zenMode: false
    property bool _preZenSidebarVisible: true

    // Wallpaper & UI Transparency live state (synced with SQLite preferences)
    property string bgImageUrl: galleryModel ? galleryModel.bgImageUrl : ""
    property real bgImageBlur: galleryModel ? galleryModel.bgImageBlur : 0.35
    property real bgImageDim: galleryModel ? galleryModel.bgImageDim : 0.25

    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0

    function svgRasterSize(logicalPx) {
        var px = Math.max(24, Math.ceil(logicalPx * root.dpr * 2))
        return Qt.size(px, px)
    }

    function toggleZenMode() {
        if (!zenMode) {
            _preZenSidebarVisible = sidebarVisible
            zenMode = true
            sidebarVisible = false
        } else {
            exitZenMode()
        }
    }

    function exitZenMode() {
        if (!zenMode) {
            return
        }
        zenMode = false
        sidebarVisible = _preZenSidebarVisible
    }

    function toggleFullscreen() {
        if (visibility === Window.FullScreen) {
            showNormal()
        } else {
            showFullScreen()
        }
    }

    function toggleMaximize() {
        if (visibility === Window.Maximized) {
            showNormal()
        } else {
            showMaximized()
        }
    }

    onVisibilityChanged: function(vis) {
        var nowFs = (vis === Window.FullScreen)
        if (_wasFullscreen && !nowFs && winBackdrop) {
            winBackdrop.applyToWindow(root, Theme.isDark)
        }
        _wasFullscreen = nowFs
    }

    function adjustTileSize(delta) {
        var nextVal = Math.max(Theme.tileMinSize, Math.min(Theme.tileMaxSize, tileSize + delta))
        tileSize = nextVal
        if (galleryModel) {
            galleryModel.saveTileSize(nextVal)
        }
    }

    Component.onCompleted: {
        if (galleryModel) {
            Theme.isDark = galleryModel.prefDarkTheme
            Theme.bgMode = galleryModel.bgMode
            Theme.bgPanelOpacity = galleryModel.bgPanelOpacity
            root.bgImageUrl = galleryModel.bgImageUrl
            root.bgImageBlur = galleryModel.bgImageBlur
            root.bgImageDim = galleryModel.bgImageDim
        }
        if (winBackdrop) {
            winBackdrop.applyToWindow(root, Theme.isDark)
        }
    }

    // Keep live UI state synced when galleryModel wallpaper preferences or Open-With triggers fire
    Connections {
        target: galleryModel
        function onBgPreferencesChanged() {
            if (!galleryModel) return
            Theme.bgMode = galleryModel.bgMode
            Theme.bgPanelOpacity = galleryModel.bgPanelOpacity
            root.bgImageUrl = galleryModel.bgImageUrl
            root.bgImageBlur = galleryModel.bgImageBlur
            root.bgImageDim = galleryModel.bgImageDim
        }
        function onExternalFileOpened(index) {
            if (index >= 0) {
                lightboxView.openQuickViewAt(index)
            }
        }
    }

    // Immediately sync Win11 dark/light titlebar on theme toggle
    Connections {
        target: Theme
        function onIsDarkChanged() {
            if (galleryModel) {
                galleryModel.saveDarkTheme(Theme.isDark)
            }
            if (winBackdrop) {
                winBackdrop.setDarkMode(root, Theme.isDark)
            }
        }
    }

    // Global Keyboard Shortcuts
    Shortcut {
        sequence: "Tab"
        enabled: !lightboxView.isOpen && !searchField.activeFocus
            && !appearancePopover.visible && !folderCustomizePopover.visible && !sortMenu.visible
        onActivated: root.toggleZenMode()
    }
    Shortcut {
        sequence: "Escape"
        enabled: root.zenMode && !lightboxView.isOpen && !searchField.activeFocus
            && !appearancePopover.visible && !folderCustomizePopover.visible && !sortMenu.visible
        onActivated: root.exitZenMode()
    }
    Shortcut {
        sequence: "Ctrl+O"
        onActivated: folderDialog.open()
    }
    Shortcut {
        sequence: "Ctrl+B"
        onActivated: {
            if (root.zenMode) {
                root.zenMode = false
            }
            root.sidebarVisible = !root.sidebarVisible
            if (galleryModel) {
                galleryModel.saveSidebarVisible(root.sidebarVisible)
            }
        }
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: !lightboxView.isOpen
        onActivated: {
            if (root.zenMode) {
                root.exitZenMode()
            }
            root.searchOpen = true
            searchField.forceActiveFocus()
            searchField.selectAll()
        }
    }
    Shortcut {
        sequence: "Ctrl+T"
        onActivated: Theme.toggleTheme()
    }
    Shortcut {
        sequence: "Ctrl++"
        enabled: !lightboxView.isOpen && !searchField.activeFocus
        onActivated: root.adjustTileSize(24)
    }
    Shortcut {
        sequence: "Ctrl+="
        enabled: !lightboxView.isOpen && !searchField.activeFocus
        onActivated: root.adjustTileSize(24)
    }
    Shortcut {
        sequence: "Ctrl+-"
        enabled: !lightboxView.isOpen && !searchField.activeFocus
        onActivated: root.adjustTileSize(-24)
    }
    Shortcut {
        sequence: "Ctrl+0"
        enabled: !lightboxView.isOpen && !searchField.activeFocus
        onActivated: {
            root.tileSize = Theme.tileDefaultSize
            if (galleryModel) {
                galleryModel.saveTileSize(root.tileSize)
            }
        }
    }
    Shortcut {
        sequence: "F11"
        onActivated: root.toggleFullscreen()
    }

    // Native Folder Picker Dialog
    FolderDialog {
        id: folderDialog
        title: "Add Photo Folder"
        onAccepted: {
            if (galleryModel) {
                galleryModel.addFolder(selectedFolder.toString())
            }
        }
    }

    // =========================================================================
    // Cached Custom Wallpaper Background Layer (ONE static layer, 0 GPU scroll cost)
    // =========================================================================
    Item {
        id: wallpaperLayer
        objectName: "wallpaperLayer"
        anchors.fill: parent
        z: -10
        visible: Theme.bgMode === "image" && root.bgImageUrl.length > 0
        clip: true
        layer.enabled: visible
        layer.smooth: true

        Image {
            id: wallpaperImage
            anchors.fill: parent
            source: wallpaperLayer.visible ? root.bgImageUrl : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            smooth: true
            mipmap: true
            visible: root.bgImageBlur <= 0.005
        }

        MultiEffect {
            anchors.fill: parent
            source: wallpaperImage
            visible: wallpaperLayer.visible && root.bgImageBlur > 0.005
            blurEnabled: root.bgImageBlur > 0.005
            blurMax: 64
            blur: root.bgImageBlur
            autoPaddingEnabled: false
        }

        // Subtle dimming scrim controlled directly by bgImageDim
        Rectangle {
            anchors.fill: parent
            color: Theme.isDark
                ? Qt.rgba(0.02, 0.025, 0.04, root.bgImageDim)
                : Qt.rgba(0.96, 0.97, 0.99, root.bgImageDim)
        }
    }

    // =========================================================================
    // Main Split Layout: Resizable Sidebar + Full-Bleed Grid & Floating Pill
    // =========================================================================
    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            Layout.fillHeight: true
            expanded: root.sidebarVisible
            sidebarWidth: root.sidebarWidth
            isResizing: root.isResizingSidebar
            model: galleryModel

            onAddFolderRequested: folderDialog.open()
            onFolderSelected: function(path) { if (galleryModel) galleryModel.selectFolder(path) }
            onFolderRemoveRequested: function(path) { if (galleryModel) galleryModel.removeFolder(path) }
            onFolderRefreshRequested: function(path) { if (galleryModel) galleryModel.refreshFolder(path) }
            onFolderRevealRequested: function(path) { if (galleryModel) galleryModel.revealInExplorer(path) }
            onFolderCustomizeRequested: function(anchorItem, path, name, icon, color) {
                folderCustomizePopover.openForItem(anchorItem, path, name, icon, color)
            }
            onWindowMoveRequested: root.startSystemMove()
            onWindowToggleMaximizeRequested: root.toggleMaximize()
        }

        Item {
            id: mainArea
            objectName: "mainArea"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0
            clip: true

            // Full-bleed virtualized Photo Grid (photos scroll smoothly beneath floating pill)
            PhotoGrid {
                id: photoGrid
                anchors.fill: parent
                model: galleryModel
                desiredTileSize: root.tileSize
                cropThumbnails: root.cropThumbnails
                topContentInset: root.zenMode
                    ? Theme.gridPadding
                    : (floatingToolbar.needsDropBelowCaption ? 92 : 66)

                onPhotoActivated: function(index) {
                    lightboxView.openAt(index)
                }
                onAddFolderRequested: folderDialog.open()
                onTileSizeZoomDelta: function(delta) {
                    root.adjustTileSize(delta)
                }
                onSetAppBackgroundRequested: function(filePath) {
                    if (galleryModel && filePath) {
                        galleryModel.setBgImagePath(filePath)
                        galleryModel.setBgMode("image")
                    }
                }
            }

            // Lightweight non-interactive top gradient scrim behind floating pill
            Rectangle {
                id: topScrim
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: floatingToolbar.needsDropBelowCaption ? 98 : 76
                z: 5
                enabled: false
                opacity: root.zenMode ? 0.0 : 1.0
                gradient: Gradient {
                    GradientStop {
                        position: 0.0
                        color: Theme.isWallpaperMode
                            ? Qt.alpha(Theme.windowBackground, Theme.bgPanelOpacity * 0.45)
                            : Qt.alpha(Theme.canvasBackground, 0.72)
                    }
                    GradientStop { position: 1.0; color: "transparent" }
                }

                Behavior on opacity {
                    NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic }
                }
            }

            // Transparent top drag strip (strictly behind floatingToolbar & windowControls)
            Item {
                id: topDragStrip
                objectName: "windowDragStrip"
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 36
                z: 6

                DragHandler {
                    target: null
                    onActiveChanged: {
                        if (active) {
                            root.startSystemMove()
                        }
                    }
                }

                TapHandler {
                    onDoubleTapped: root.toggleMaximize()
                }
            }

            // =================================================================
            // Centered Floating Pill Toolbar (auto-clears 138x34 window buttons)
            // =================================================================
            Item {
                id: floatingToolbar
                objectName: "floatingToolbar"
                readonly property int captionReserve: root.isFullscreen ? 0 : 146
                readonly property real desiredWidth: Math.min(parent.width - 24, toolbarContent.implicitWidth + 20)
                readonly property bool needsDropBelowCaption: !root.isFullscreen
                    && (desiredWidth > Math.max(0, parent.width - captionReserve - 12))
                readonly property real centeredX: Math.round((parent.width - width) / 2)

                x: needsDropBelowCaption
                    ? Math.max(12, centeredX)
                    : Math.max(12, Math.min(centeredX, parent.width - captionReserve - width))
                y: needsDropBelowCaption ? 38 : 12
                height: 42
                width: desiredWidth
                z: 10
                opacity: root.zenMode ? 0.0 : 1.0
                enabled: !root.zenMode

                transform: Translate {
                    y: root.zenMode ? -64 : 0
                    Behavior on y {
                        NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic }
                    }
                }

                Behavior on opacity {
                    NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    id: floatingToolbarBg
                    anchors.fill: parent
                    visible: false
                    radius: 21
                    antialiasing: true
                    color: Theme.pillBackground
                    border.width: 1
                    border.color: Theme.pillBorder

                    Behavior on color {
                        ColorAnimation { duration: Theme.animNormal }
                    }
                }

                MultiEffect {
                    source: floatingToolbarBg
                    anchors.fill: floatingToolbarBg
                    autoPaddingEnabled: true
                    shadowEnabled: true
                    shadowColor: Theme.pillShadow
                    shadowBlur: 0.42
                    shadowVerticalOffset: 4
                    shadowHorizontalOffset: 0
                }

                RowLayout {
                    id: toolbarContent
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    // 1. Sidebar Toggle Button
                    Rectangle {
                        width: 28
                        height: 28
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        antialiasing: true
                        color: sidebarBtnArea.containsMouse ? Theme.pillHover : "transparent"

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: root.svgRasterSize(15)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                Theme.iconSidebar,
                                root.sidebarVisible ? Theme.textPrimary : Theme.textSecondary,
                                1.65
                            )
                        }

                        MouseArea {
                            id: sidebarBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.sidebarVisible = !root.sidebarVisible
                                if (galleryModel) {
                                    galleryModel.saveSidebarVisible(root.sidebarVisible)
                                }
                            }
                        }

                        StyledToolTip {
                            visible: sidebarBtnArea.containsMouse
                            text: "Toggle Sidebar (Ctrl+B)"
                        }
                    }

                    // 2. Active View Title + Muted Count
                    Row {
                        spacing: 6
                        Layout.leftMargin: 2
                        Layout.rightMargin: 4

                        Text {
                            text: galleryModel ? galleryModel.activeFolderName : "All Photos"
                            font.family: Theme.fontDisplay
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: Theme.textPrimary
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            text: (galleryModel ? galleryModel.count : 0).toLocaleString()
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            font.features: ({ "tnum": 1 })
                            color: Theme.textTertiary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // Hairline divider
                    Rectangle {
                        width: 1
                        height: 16
                        color: Theme.divider
                    }

                    // 3. Compact Grid Zoom Slider (- [slider] +)
                    RowLayout {
                        spacing: 4

                        Rectangle {
                            width: 22
                            height: 22
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 11
                            antialiasing: true
                            color: zoomMinusArea.containsMouse ? Theme.pillHover : "transparent"

                            Image {
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                sourceSize: root.svgRasterSize(12)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                                source: Theme.svgIcon(Theme.iconMinus, Theme.textSecondary, 1.65)
                            }

                            MouseArea {
                                id: zoomMinusArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.adjustTileSize(-24)
                            }

                            StyledToolTip {
                                visible: zoomMinusArea.containsMouse
                                text: "Smaller tiles (Ctrl+-)"
                            }
                        }

                        Slider {
                            id: zoomSlider
                            implicitWidth: 82
                            implicitHeight: 24
                            from: Theme.tileMinSize
                            to: Theme.tileMaxSize
                            stepSize: 2
                            value: root.tileSize

                            onMoved: {
                                root.tileSize = Math.round(value)
                            }
                            onPressedChanged: {
                                if (!pressed && galleryModel) {
                                    galleryModel.saveTileSize(root.tileSize)
                                }
                            }

                            background: Rectangle {
                                x: zoomSlider.leftPadding
                                y: zoomSlider.topPadding + zoomSlider.availableHeight / 2 - height / 2
                                width: zoomSlider.availableWidth
                                height: 3
                                radius: 1.5
                                antialiasing: true
                                color: Theme.divider

                                Rectangle {
                                    width: zoomSlider.visualPosition * parent.width
                                    height: parent.height
                                    radius: 1.5
                                    antialiasing: true
                                    color: Theme.accent
                                }
                            }

                            handle: Rectangle {
                                x: zoomSlider.leftPadding + zoomSlider.visualPosition * (zoomSlider.availableWidth - width)
                                y: zoomSlider.topPadding + zoomSlider.availableHeight / 2 - height / 2
                                width: 12
                                height: 12
                                radius: 6
                                antialiasing: true
                                color: Theme.isDark ? "#F4F5F7" : "#FFFFFF"
                                border.width: 1
                                border.color: zoomSlider.pressed ? Theme.accent : Theme.controlBorder
                            }
                        }

                        Rectangle {
                            width: 22
                            height: 22
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 11
                            antialiasing: true
                            color: zoomPlusArea.containsMouse ? Theme.pillHover : "transparent"

                            Image {
                                anchors.centerIn: parent
                                width: 12
                                height: 12
                                sourceSize: root.svgRasterSize(12)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                                source: Theme.svgIcon(Theme.iconPlus, Theme.textSecondary, 1.65)
                            }

                            MouseArea {
                                id: zoomPlusArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.adjustTileSize(24)
                            }

                            StyledToolTip {
                                visible: zoomPlusArea.containsMouse
                                text: "Larger tiles (Ctrl++)"
                            }
                        }
                    }

                    // Hairline divider
                    Rectangle {
                        width: 1
                        height: 16
                        color: Theme.divider
                    }

                    // 4. Grid Mode Toggle (Square Crop / Original Aspect)
                    Rectangle {
                        width: 28
                        height: 28
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        antialiasing: true
                        color: aspectBtnArea.containsMouse ? Theme.pillHover : "transparent"

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: root.svgRasterSize(15)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                root.cropThumbnails ? Theme.iconSquareGrid : Theme.iconAspectGrid,
                                Theme.textPrimary,
                                1.65
                            )
                        }

                        MouseArea {
                            id: aspectBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.cropThumbnails = !root.cropThumbnails
                                if (galleryModel) {
                                    galleryModel.saveCropThumbnails(root.cropThumbnails)
                                }
                            }
                        }

                        StyledToolTip {
                            visible: aspectBtnArea.containsMouse
                            text: root.cropThumbnails ? "Switch to Original Aspect Grid" : "Switch to Square Grid"
                        }
                    }

                    // 5. Sort Dropdown Button (Newest ▾)
                    Rectangle {
                        id: sortButton
                        height: 28
                        width: sortLabelRow.implicitWidth + 16
                        Layout.preferredWidth: width
                        Layout.preferredHeight: 28
                        radius: 14
                        antialiasing: true
                        color: (sortArea.containsMouse || sortMenu.visible) ? Theme.pillHover : "transparent"

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Row {
                            id: sortLabelRow
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text: {
                                    var order = galleryModel ? galleryModel.sortOrder : "date_desc"
                                    switch (order) {
                                    case "date_asc": return "Oldest"
                                    case "name_asc": return "A\u2013Z"
                                    case "name_desc": return "Z\u2013A"
                                    case "size_desc": return "Largest"
                                    default: return "Newest"
                                    }
                                }
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                font.weight: Font.Medium
                                color: Theme.textPrimary
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Image {
                                width: 12
                                height: 12
                                sourceSize: root.svgRasterSize(12)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                                anchors.verticalCenter: parent.verticalCenter
                                source: Theme.svgIcon(Theme.iconChevronDown, Theme.textSecondary, 1.65)
                            }
                        }

                        MouseArea {
                            id: sortArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sortMenu.open()
                        }

                        Menu {
                            id: sortMenu
                            objectName: "sortMenu"
                            y: sortButton.height + 8
                            topPadding: 6
                            bottomPadding: 6
                            leftPadding: 0
                            rightPadding: 0
                            implicitWidth: 168

                            background: Item {
                                implicitWidth: 168
                                Rectangle {
                                    id: sortMenuBg
                                    anchors.fill: parent
                                    visible: false
                                    radius: Theme.radiusMd
                                    antialiasing: true
                                    color: Theme.popoverBackground
                                    border.width: 1
                                    border.color: Theme.popoverBorder
                                }
                                MultiEffect {
                                    source: sortMenuBg
                                    anchors.fill: sortMenuBg
                                    autoPaddingEnabled: true
                                    shadowEnabled: true
                                    shadowColor: Theme.popoverShadow
                                    shadowBlur: 0.42
                                    shadowVerticalOffset: 6
                                    shadowHorizontalOffset: 0
                                }
                            }

                            delegate: MenuItem {
                                id: sortMenuItem
                                implicitWidth: 168
                                implicitHeight: 30
                                padding: 0

                                indicator: Item {
                                    x: 13
                                    y: (sortMenuItem.height - height) / 2
                                    width: 14
                                    height: 14
                                    visible: sortMenuItem.checked

                                    Image {
                                        anchors.centerIn: parent
                                        width: 13
                                        height: 13
                                        sourceSize: root.svgRasterSize(13)
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        mipmap: true
                                        source: Theme.svgIcon(Theme.iconCheck, Theme.accent, 1.8)
                                    }
                                }

                                contentItem: Text {
                                    leftPadding: 34
                                    rightPadding: 12
                                    text: sortMenuItem.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeMd
                                    font.weight: sortMenuItem.checked ? Font.Medium : Font.Normal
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
                                    color: sortMenuItem.highlighted ? Theme.menuItemHover : "transparent"
                                }
                            }

                            Action {
                                text: "Newest First"
                                checkable: true
                                checked: galleryModel ? galleryModel.sortOrder === "date_desc" : true
                                onTriggered: { if (galleryModel) galleryModel.setSortOrder("date_desc") }
                            }
                            Action {
                                text: "Oldest First"
                                checkable: true
                                checked: galleryModel ? galleryModel.sortOrder === "date_asc" : false
                                onTriggered: { if (galleryModel) galleryModel.setSortOrder("date_asc") }
                            }
                            Action {
                                text: "Name (A\u2013Z)"
                                checkable: true
                                checked: galleryModel ? galleryModel.sortOrder === "name_asc" : false
                                onTriggered: { if (galleryModel) galleryModel.setSortOrder("name_asc") }
                            }
                            Action {
                                text: "Name (Z\u2013A)"
                                checkable: true
                                checked: galleryModel ? galleryModel.sortOrder === "name_desc" : false
                                onTriggered: { if (galleryModel) galleryModel.setSortOrder("name_desc") }
                            }
                            Action {
                                text: "Largest First"
                                checkable: true
                                checked: galleryModel ? galleryModel.sortOrder === "size_desc" : false
                                onTriggered: { if (galleryModel) galleryModel.setSortOrder("size_desc") }
                            }
                        }
                    }

                    // 6. Expandable Search Pill (compact icon by default; expands inline on click / Ctrl+F)
                    Rectangle {
                        id: searchPill
                        objectName: "expandableSearchPill"
                        readonly property bool expanded: root.searchOpen
                            || (galleryModel && galleryModel.searchQuery.length > 0)
                        height: 28
                        width: expanded ? 156 : 28
                        Layout.preferredWidth: width
                        Layout.preferredHeight: 28
                        radius: 14
                        antialiasing: true
                        color: expanded
                            ? Theme.inputBackground
                            : (searchBtnArea.containsMouse ? Theme.pillHover : "transparent")
                        border.width: expanded ? 1 : 0
                        border.color: searchField.activeFocus ? Theme.inputFocusBorder : Theme.controlBorder
                        clip: true

                        Behavior on width {
                            NumberAnimation { duration: Theme.animNormal; easing.type: Easing.OutCubic }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 7
                            anchors.rightMargin: 6
                            spacing: 5

                            Item {
                                width: 14
                                height: 14
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14

                                Image {
                                    anchors.centerIn: parent
                                    width: 14
                                    height: 14
                                    sourceSize: root.svgRasterSize(14)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    source: Theme.svgIcon(
                                        Theme.iconSearch,
                                        searchField.activeFocus ? Theme.textPrimary : Theme.textSecondary,
                                        1.65
                                    )
                                }

                                MouseArea {
                                    id: searchBtnArea
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.searchOpen = !root.searchOpen
                                        if (root.searchOpen) {
                                            searchField.forceActiveFocus()
                                        } else {
                                            searchField.text = ""
                                            if (galleryModel) galleryModel.setSearchQuery("")
                                        }
                                    }
                                }

                                StyledToolTip {
                                    visible: searchBtnArea.containsMouse && !searchPill.expanded
                                    text: "Filter photos (Ctrl+F)"
                                }
                            }

                            TextInput {
                                id: searchField
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                visible: searchPill.expanded
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSm
                                color: Theme.textPrimary
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.textOnAccent
                                verticalAlignment: TextInput.AlignVCenter
                                clip: true

                                onTextChanged: { if (galleryModel) galleryModel.setSearchQuery(text) }
                                Keys.onEscapePressed: {
                                    text = ""
                                    if (galleryModel) galleryModel.setSearchQuery("")
                                    root.searchOpen = false
                                    photoGrid.focusGrid()
                                }

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: "Filter photos\u2026"
                                    font: searchField.font
                                    color: Theme.textTertiary
                                    visible: searchField.text.length === 0
                                }
                            }

                            Item {
                                visible: searchField.text.length > 0
                                width: 14
                                height: 14
                                Layout.preferredWidth: 14
                                Layout.preferredHeight: 14

                                Image {
                                    anchors.centerIn: parent
                                    width: 11
                                    height: 11
                                    sourceSize: root.svgRasterSize(11)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    source: Theme.svgIcon(Theme.iconClose, Theme.textSecondary, 1.65)
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchField.text = ""
                                        if (galleryModel) galleryModel.setSearchQuery("")
                                        root.searchOpen = false
                                    }
                                }
                            }
                        }
                    }

                    // Hairline divider
                    Rectangle {
                        width: 1
                        height: 16
                        color: Theme.divider
                    }

                    // 7. Wallpaper & Transparency Appearance Button
                    Rectangle {
                        id: appearanceButton
                        objectName: "appearanceButton"
                        width: 28
                        height: 28
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        antialiasing: true
                        color: (appearanceBtnArea.containsMouse || appearancePopover.visible)
                            ? Theme.pillHover
                            : (Theme.isWallpaperMode ? Theme.accentSubtle : "transparent")
                        border.width: Theme.isWallpaperMode ? 1 : 0
                        border.color: Theme.accentBorderSubtle

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: root.svgRasterSize(15)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                Theme.iconAppearance,
                                Theme.isWallpaperMode ? Theme.accent : Theme.textPrimary,
                                1.65
                            )
                        }

                        MouseArea {
                            id: appearanceBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (appearancePopover.visible) {
                                    appearancePopover.close()
                                } else {
                                    appearancePopover.openBelow(appearanceButton)
                                }
                            }
                        }

                        StyledToolTip {
                            visible: appearanceBtnArea.containsMouse && !appearancePopover.visible
                            text: "Background & Transparency"
                        }
                    }

                    // 8. Light / Dark Mode Toggle Button
                    Rectangle {
                        width: 28
                        height: 28
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        antialiasing: true
                        color: themeBtnArea.containsMouse ? Theme.pillHover : "transparent"

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }

                        Image {
                            anchors.centerIn: parent
                            width: 15
                            height: 15
                            sourceSize: root.svgRasterSize(15)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                Theme.isDark ? Theme.iconSun : Theme.iconMoon,
                                Theme.textPrimary,
                                1.65
                            )
                        }

                        MouseArea {
                            id: themeBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Theme.toggleTheme()
                        }

                        StyledToolTip {
                            visible: themeBtnArea.containsMouse
                            text: Theme.isDark ? "Switch to Light Mode (Ctrl+T)" : "Switch to Dark Mode (Ctrl+T)"
                        }
                    }

                    // 9. Compact Circular "+" Add Folder Button
                    Rectangle {
                        width: 28
                        height: 28
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        antialiasing: true
                        color: addPillArea.containsMouse ? Theme.controlHover : Theme.controlSurface
                        border.width: 1
                        border.color: addPillArea.containsMouse ? Theme.cardHoverBorder : Theme.controlBorder

                        Behavior on color { ColorAnimation { duration: Theme.animFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize: root.svgRasterSize(14)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                Theme.iconPlus,
                                addPillArea.containsMouse ? Theme.accent : Theme.textPrimary,
                                1.65
                            )
                        }

                        MouseArea {
                            id: addPillArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: folderDialog.open()
                        }

                        StyledToolTip {
                            visible: addPillArea.containsMouse
                            text: "Add Folder (Ctrl+O)"
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // Interactive Jitter-Free Sidebar Resize Handle
    // =========================================================================
    Item {
        id: sidebarResizeHandle
        objectName: "sidebarResizeHandle"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        x: Math.round(sidebar.width) - 3
        width: 7
        z: 20
        visible: root.sidebarVisible && sidebar.width > 2

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: (resizeMouseArea.containsMouse || root.isResizingSidebar) ? 2 : 1
            color: root.isResizingSidebar
                ? Theme.accent
                : (resizeMouseArea.containsMouse ? Theme.tintedColor(Theme.accent, 0.72) : Theme.divider)

            Behavior on width { NumberAnimation { duration: Theme.animFast } }
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }

        MouseArea {
            id: resizeMouseArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.SplitHCursor
            preventStealing: true

            property real pressGlobalX: 0
            property int startWidth: Theme.sidebarDefaultWidth
            property bool dragged: false

            onPressed: function(mouse) {
                var pt = mapToItem(root.contentItem, mouse.x, 0)
                pressGlobalX = pt.x
                startWidth = root.sidebarWidth
                dragged = false
                root.isResizingSidebar = true
            }

            onPositionChanged: function(mouse) {
                if (!pressed) {
                    return
                }
                var pt = mapToItem(root.contentItem, mouse.x, 0)
                var deltaX = pt.x - pressGlobalX
                if (Math.abs(deltaX) >= 1) {
                    dragged = true
                }
                var nextW = Math.max(
                    Theme.sidebarMinWidth,
                    Math.min(Theme.sidebarMaxWidth, Math.round(startWidth + deltaX))
                )
                if (nextW !== root.sidebarWidth) {
                    root.sidebarWidth = nextW
                }
            }

            onReleased: {
                root.isResizingSidebar = false
                if (dragged && galleryModel) {
                    galleryModel.setSidebarWidth(root.sidebarWidth)
                }
            }

            onCanceled: {
                root.isResizingSidebar = false
                if (dragged && galleryModel) {
                    galleryModel.setSidebarWidth(root.sidebarWidth)
                }
            }

            onDoubleClicked: {
                root.isResizingSidebar = false
                root.sidebarWidth = Theme.sidebarDefaultWidth
                if (galleryModel) {
                    galleryModel.setSidebarWidth(Theme.sidebarDefaultWidth)
                }
            }
        }
    }

    // =========================================================================
    // Wallpaper & UI Transparency Appearance Popover
    // =========================================================================
    AppearancePopover {
        id: appearancePopover
        parent: Overlay.overlay
        bgMode: Theme.bgMode
        bgImageUrl: root.bgImageUrl
        bgPanelOpacity: Theme.bgPanelOpacity
        bgImageBlur: root.bgImageBlur
        bgImageDim: root.bgImageDim

        onModeSelected: function(mode) {
            Theme.bgMode = mode
            if (galleryModel) {
                galleryModel.setBgMode(mode)
            }
        }
        onPanelOpacityLiveChanged: function(val) {
            Theme.bgPanelOpacity = val
        }
        onPanelOpacityCommitted: function(val) {
            Theme.bgPanelOpacity = val
            if (galleryModel) {
                galleryModel.setBgPanelOpacity(val)
            }
        }
        onImageBlurLiveChanged: function(val) {
            root.bgImageBlur = val
        }
        onImageBlurCommitted: function(val) {
            root.bgImageBlur = val
            if (galleryModel) {
                galleryModel.setBgImageBlur(val)
            }
        }
        onImageDimLiveChanged: function(val) {
            root.bgImageDim = val
        }
        onImageDimCommitted: function(val) {
            root.bgImageDim = val
            if (galleryModel) {
                galleryModel.setBgImageDim(val)
            }
        }
        onImageChosen: function(fileUrl) {
            if (galleryModel) {
                galleryModel.setBgImagePath(fileUrl)
                galleryModel.setBgMode("image")
            }
        }
        onImageCleared: {
            if (galleryModel) {
                galleryModel.setBgImagePath("")
            }
        }
        onResetRequested: {
            if (galleryModel) {
                galleryModel.resetBgAppearance()
            }
        }
        onClosed: photoGrid.focusGrid()
    }

    // =========================================================================
    // Floating Folder Icon & Color Customization Popover
    // =========================================================================
    FolderCustomizePopover {
        id: folderCustomizePopover
        parent: Overlay.overlay

        onAppearanceChanged: function(folderPath, icon, color) {
            if (galleryModel) {
                galleryModel.setFolderAppearance(folderPath, icon, color)
            }
        }
        onClosed: photoGrid.focusGrid()
    }

    // =========================================================================
    // Full-Window Lightbox Overlay
    // =========================================================================
    LightboxView {
        id: lightboxView
        anchors.fill: parent
        z: 100
        model: galleryModel
        isFullscreen: root.isFullscreen

        onClosed: function(lastIndex) {
            if (lastIndex >= 0) {
                photoGrid.ensureVisible(lastIndex)
            }
            photoGrid.focusGrid()
        }
        onToggleFullscreenRequested: root.toggleFullscreen()
        onWindowMoveRequested: root.startSystemMove()
        onWindowToggleMaximizeRequested: root.toggleMaximize()
    }

    // =========================================================================
    // Integrated Native-Style Top-Right Window Controls (Minimize/Max/Close)
    // =========================================================================
    WindowControls {
        id: windowControls
        anchors.top: parent.top
        anchors.right: parent.right
        z: 160
        visible: !root.isFullscreen
        isMaximized: root.isMaximized
        overLightbox: lightboxView.isOpen

        onMinimizeRequested: root.showMinimized()
        onToggleMaximizeRequested: root.toggleMaximize()
        onCloseRequested: root.close()
    }

    // =========================================================================
    // Drag-and-Drop Folder Import Overlay
    // =========================================================================
    DropArea {
        id: folderDropArea
        anchors.fill: parent
        z: 200
        keys: ["text/uri-list"]

        onDropped: function(drop) {
            if (drop.hasUrls && galleryModel) {
                var urls = []
                for (var i = 0; i < drop.urls.length; i++) {
                    urls.push(drop.urls[i].toString())
                }
                galleryModel.addFolders(urls)
                drop.acceptProposedAction()
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: Theme.spaceLg
            radius: Theme.radiusXl
            antialiasing: true
            visible: folderDropArea.containsDrag
            color: Theme.dropOverlayBg
            border.width: 1.5
            border.color: Theme.accent

            Rectangle {
                anchors.centerIn: parent
                width: dropLabel.implicitWidth + 36
                height: 42
                radius: Theme.radiusPill
                antialiasing: true
                color: Theme.popoverBackground
                border.width: 1
                border.color: Theme.popoverBorder

                Text {
                    id: dropLabel
                    anchors.centerIn: parent
                    text: "Drop folder to add to Ice-Photo"
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.fontSizeMd
                    font.weight: Theme.weightMedium
                    color: Theme.textPrimary
                }
            }
        }
    }
}
