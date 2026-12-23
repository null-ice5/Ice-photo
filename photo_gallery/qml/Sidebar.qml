import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import AppTheme

Item {
    id: sidebarRoot
    objectName: "sidebar"

    property bool expanded: true
    property int sidebarWidth: Theme.sidebarDefaultWidth
    property bool isResizing: false
    property var model: null

    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0

    function svgRasterSize(logicalPx) {
        var px = Math.max(24, Math.ceil(logicalPx * dpr * 2))
        return Qt.size(px, px)
    }

    signal addFolderRequested()
    signal folderSelected(string folderPath)
    signal folderRemoveRequested(string folderPath)
    signal folderRefreshRequested(string folderPath)
    signal folderRevealRequested(string folderPath)
    signal folderCustomizeRequested(var anchorItem, string folderPath, string folderName, string currentIcon, string currentColor)
    signal windowMoveRequested()
    signal windowToggleMaximizeRequested()

    implicitWidth: expanded ? sidebarWidth : 0
    Layout.preferredWidth: implicitWidth
    clip: true

    Behavior on implicitWidth {
        enabled: !sidebarRoot.isResizing
        NumberAnimation {
            duration: Theme.animNormal
            easing.type: Easing.OutCubic
        }
    }

    // Restrained translucent sidebar surface
    Rectangle {
        anchors.fill: parent
        color: Theme.sidebarBackground

        Behavior on color {
            ColorAnimation { duration: Theme.animNormal }
        }
    }

    // Responsive inner container (tracks sidebarWidth smoothly down to 175px; stays fixed during collapse)
    Item {
        width: Math.max(Theme.sidebarMinWidth, sidebarRoot.sidebarWidth)
        height: parent.height

        // Transparent top drag zone over the Sidebar header (native Aero Snap + double-click maximize)
        Item {
            objectName: "sidebarDragStrip"
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 46
            z: 1

            DragHandler {
                target: null
                onActiveChanged: {
                    if (active) {
                        sidebarRoot.windowMoveRequested()
                    }
                }
            }

            TapHandler {
                onDoubleTapped: sidebarRoot.windowToggleMaximizeRequested()
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 11
            anchors.topMargin: 14
            anchors.bottomMargin: Theme.spaceMd
            spacing: Theme.spaceMd

            // Borderless Minimalist Line-Art Brand Header (aligned with sidebar row icons)
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 9
                Layout.rightMargin: 4
                spacing: 10

                Image {
                    id: appLogoImage
                    objectName: "sidebarAppLogo"
                    readonly property bool isReady: status === Image.Ready
                    width: 22
                    height: 22
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    Layout.minimumWidth: 22
                    Layout.minimumHeight: 22
                    Layout.maximumWidth: 22
                    Layout.maximumHeight: 22
                    Layout.alignment: Qt.AlignVCenter
                    fillMode: Image.PreserveAspectFit
                    sourceSize: sidebarRoot.svgRasterSize(22)
                    smooth: true
                    mipmap: true
                    antialiasing: true
                    source: Theme.isDark
                        ? ((typeof appLogoDarkUri !== "undefined" && appLogoDarkUri) ? appLogoDarkUri : "")
                        : ((typeof appLogoLightUri !== "undefined" && appLogoLightUri) ? appLogoLightUri : "")
                }

                Text {
                    objectName: "sidebarAppTitle"
                    text: "Ice-Photo"
                    font.family: Theme.fontDisplay
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // LIBRARY Section
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    text: "LIBRARY"
                    Layout.leftMargin: 10
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Theme.weightSemibold
                    font.letterSpacing: 0.8
                    color: Theme.textTertiary
                }

                // All Photos Row
                Rectangle {
                    id: allPhotosItem
                    objectName: "sidebarAllPhotosRow"
                    Layout.fillWidth: true
                    height: 38
                    radius: 7
                    antialiasing: true
                    readonly property bool isActive: sidebarRoot.model ? sidebarRoot.model.activeFolder === "" : true

                    color: isActive
                        ? Theme.sidebarActive
                        : (allPhotosMouse.containsMouse ? Theme.sidebarHover : "transparent")
                    border.width: isActive ? 1 : 0
                    border.color: Theme.sidebarActiveBorder

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    // Crisp 3x18 left inner accent indicator bar
                    Rectangle {
                        visible: allPhotosItem.isActive
                        anchors.left: parent.left
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 18
                        radius: 1.5
                        antialiasing: true
                        color: Theme.sidebarIndicator
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 11

                        Image {
                            objectName: "sidebarLeadingIcon"
                            width: 19
                            height: 19
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 19
                            Layout.minimumWidth: 19
                            Layout.minimumHeight: 19
                            Layout.maximumWidth: 19
                            Layout.maximumHeight: 19
                            Layout.alignment: Qt.AlignVCenter
                            fillMode: Image.PreserveAspectFit
                            sourceSize: sidebarRoot.svgRasterSize(19)
                            smooth: true
                            mipmap: true
                            source: Theme.svgIcon(
                                Theme.iconPhotos,
                                allPhotosItem.isActive ? Theme.sidebarActiveIcon : Theme.textSecondary,
                                1.65
                            )
                        }

                        Text {
                            text: "All Photos"
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: allPhotosItem.isActive ? Font.Medium : Font.Normal
                            color: allPhotosItem.isActive ? Theme.sidebarActiveText : Theme.textPrimary
                        }

                        Text {
                            text: sidebarRoot.model ? sidebarRoot.model.totalPhotoCount.toLocaleString() : "0"
                            Layout.alignment: Qt.AlignVCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            font.features: ({ "tnum": 1 })
                            color: allPhotosItem.isActive ? Theme.sidebarActiveCount : Theme.textTertiary
                        }
                    }

                    MouseArea {
                        id: allPhotosMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sidebarRoot.folderSelected("")
                    }
                }
            }

            // FOLDERS Section Header
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.leftMargin: 10
                Layout.rightMargin: 2

                Text {
                    text: "FOLDERS"
                    Layout.fillWidth: true
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.weight: Theme.weightSemibold
                    font.letterSpacing: 0.8
                    color: Theme.textTertiary
                }

                Rectangle {
                    id: addFolderBtn
                    width: 24
                    height: 24
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    Layout.maximumWidth: 24
                    Layout.maximumHeight: 24
                    radius: 5
                    color: addFolderHover.containsMouse ? Theme.sidebarHover : "transparent"

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 13
                        height: 13
                        sourceSize: sidebarRoot.svgRasterSize(13)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        source: Theme.svgIcon(
                            Theme.iconPlus,
                            addFolderHover.containsMouse ? Theme.textPrimary : Theme.textSecondary,
                            1.6
                        )
                    }

                    MouseArea {
                        id: addFolderHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sidebarRoot.addFolderRequested()
                    }

                    StyledToolTip {
                        visible: addFolderHover.containsMouse
                        text: "Add Folder (Ctrl+O)"
                    }
                }
            }

            // Folder List
            ListView {
                id: folderListView
                objectName: "sidebarFolderList"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: sidebarRoot.model ? sidebarRoot.model.folders : []

                property real wheelTargetY: 0
                readonly property bool wheelScrolling: sidebarWheelAnim.running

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
                    if (sidebarWheelAnim.running) {
                        sidebarWheelAnim.stop()
                    }
                    wheelTargetY = clampScrollY(contentY)
                }

                function applyWheelScroll(angleDeltaY, pixelDeltaY) {
                    if (maxScrollY() <= minScrollY()) {
                        stopWheelScroll()
                        return
                    }
                    if (pixelDeltaY !== 0) {
                        if (sidebarWheelAnim.running) {
                            sidebarWheelAnim.stop()
                        }
                        var directY = clampScrollY(contentY - pixelDeltaY)
                        contentY = directY
                        wheelTargetY = directY
                        return
                    }
                    if (angleDeltaY === 0) {
                        return
                    }
                    var scrollDelta = (angleDeltaY / 120.0) * 114
                    var baseY = sidebarWheelAnim.running ? wheelTargetY : contentY
                    var targetY = clampScrollY(baseY - scrollDelta)
                    wheelTargetY = targetY
                    if (Math.abs(targetY - contentY) < 0.5) {
                        if (sidebarWheelAnim.running) {
                            sidebarWheelAnim.stop()
                        }
                        contentY = targetY
                        return
                    }
                    sidebarWheelAnim.stop()
                    sidebarWheelAnim.from = contentY
                    sidebarWheelAnim.to = targetY
                    sidebarWheelAnim.start()
                }

                NumberAnimation {
                    id: sidebarWheelAnim
                    target: folderListView
                    property: "contentY"
                    duration: 130
                    easing.type: Easing.OutCubic
                }

                onDraggingChanged: if (dragging) stopWheelScroll()
                onFlickingChanged: if (flicking) stopWheelScroll()
                onContentHeightChanged: stopWheelScroll()
                onHeightChanged: stopWheelScroll()
                onCountChanged: stopWheelScroll()

                WheelHandler {
                    target: null
                    onWheel: function(event) {
                        folderListView.applyWheelScroll(event.angleDelta.y, event.pixelDelta.y)
                        event.accepted = true
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    id: sidebarScrollBar
                    policy: ScrollBar.AsNeeded
                    width: 4
                    onPressedChanged: {
                        if (pressed) {
                            folderListView.stopWheelScroll()
                        }
                    }
                    contentItem: Rectangle {
                        radius: 2
                        color: Theme.scrollbarThumb
                    }
                    background: Item {}
                }

                delegate: Rectangle {
                    id: folderRow
                    objectName: "sidebarFolderRow"
                    required property var modelData
                    required property int index

                    readonly property bool isActive: sidebarRoot.model
                        ? sidebarRoot.model.activeFolder === modelData.path
                        : false
                    readonly property bool isHovered: rowHover.hovered
                    readonly property string customIcon: (modelData.icon && modelData.icon.length > 0)
                        ? modelData.icon
                        : "folder"
                    readonly property string customColor: modelData.color ? modelData.color : ""
                    readonly property bool hasColor: customColor.length > 0

                    width: folderListView.width
                    height: 38
                    radius: 7
                    antialiasing: true
                    color: isActive
                        ? (hasColor
                            ? Theme.tintedColor(customColor, Theme.isDark ? 0.10 : 0.08)
                            : Theme.sidebarActive)
                        : (isHovered ? Theme.sidebarHover : "transparent")
                    border.width: isActive ? 1 : 0
                    border.color: hasColor
                        ? Theme.tintedColor(customColor, Theme.isDark ? 0.22 : 0.16)
                        : Theme.sidebarActiveBorder

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }

                    HoverHandler {
                        id: rowHover
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.LeftButton) {
                                sidebarRoot.folderSelected(folderRow.modelData.path)
                            } else if (mouse.button === Qt.RightButton) {
                                folderContextMenu.targetAnchor = folderRow
                                folderContextMenu.targetPath = folderRow.modelData.path
                                folderContextMenu.targetName = folderRow.modelData.name
                                folderContextMenu.targetIcon = folderRow.customIcon
                                folderContextMenu.targetColor = folderRow.customColor
                                folderContextMenu.popup()
                            }
                        }
                    }

                    // Crisp 3x18 left inner accent indicator bar (inherits folder color if set)
                    Rectangle {
                        visible: folderRow.isActive
                        anchors.left: parent.left
                        anchors.leftMargin: 2
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 18
                        radius: 1.5
                        antialiasing: true
                        color: folderRow.hasColor ? folderRow.customColor : Theme.sidebarIndicator
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 6
                        spacing: 11

                        // Leading folder icon (strictly 19x19; click icon or right-click row to customize)
                        Item {
                            width: 19
                            height: 19
                            Layout.preferredWidth: 19
                            Layout.preferredHeight: 19
                            Layout.minimumWidth: 19
                            Layout.minimumHeight: 19
                            Layout.maximumWidth: 19
                            Layout.maximumHeight: 19
                            Layout.alignment: Qt.AlignVCenter

                            Image {
                                objectName: "sidebarLeadingIcon"
                                anchors.fill: parent
                                width: 19
                                height: 19
                                fillMode: Image.PreserveAspectFit
                                sourceSize: sidebarRoot.svgRasterSize(19)
                                smooth: true
                                mipmap: true
                                source: Theme.folderIconSvg(
                                    folderRow.customIcon,
                                    folderRow.hasColor
                                        ? folderRow.customColor
                                        : (folderRow.isActive ? Theme.sidebarActiveIcon : Theme.textSecondary),
                                    1.65
                                )
                            }

                            MouseArea {
                                id: iconCustomizeArea
                                anchors.fill: parent
                                anchors.margins: -3
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    sidebarRoot.folderCustomizeRequested(
                                        folderRow,
                                        folderRow.modelData.path,
                                        folderRow.modelData.name,
                                        folderRow.customIcon,
                                        folderRow.customColor
                                    )
                                }
                            }

                            StyledToolTip {
                                visible: iconCustomizeArea.containsMouse
                                delay: 600
                                text: "Customize icon & color"
                            }
                        }

                        Text {
                            text: folderRow.modelData.name
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: folderRow.isActive ? Font.Medium : Font.Normal
                            color: folderRow.isActive ? Theme.sidebarActiveText : Theme.textPrimary
                        }

                        // Count badge (swaps cleanly with hover actions)
                        Text {
                            visible: !folderRow.isHovered
                            Layout.alignment: Qt.AlignVCenter
                            Layout.rightMargin: 4
                            text: folderRow.modelData.count.toLocaleString()
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.Normal
                            font.features: ({ "tnum": 1 })
                            color: folderRow.isActive ? Theme.sidebarActiveCount : Theme.textTertiary
                        }

                        // Trailing hover actions: Refresh & Remove (24x24 hit targets, 13x13 icons)
                        Row {
                            visible: folderRow.isHovered
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 2

                            Rectangle {
                                width: 24
                                height: 24
                                radius: 5
                                color: rescanArea.containsMouse ? Theme.pillHover : "transparent"

                                Behavior on color {
                                    ColorAnimation { duration: Theme.animFast }
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 13
                                    height: 13
                                    sourceSize: sidebarRoot.svgRasterSize(13)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    source: Theme.svgIcon(
                                        Theme.iconRefresh,
                                        rescanArea.containsMouse ? Theme.textPrimary : Theme.textSecondary,
                                        1.6
                                    )
                                }

                                MouseArea {
                                    id: rescanArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: sidebarRoot.folderRefreshRequested(folderRow.modelData.path)
                                }

                                StyledToolTip {
                                    visible: rescanArea.containsMouse
                                    text: "Rescan folder"
                                }
                            }

                            Rectangle {
                                width: 24
                                height: 24
                                radius: 5
                                color: removeArea.containsMouse ? Theme.dangerHoverBg : "transparent"

                                Behavior on color {
                                    ColorAnimation { duration: Theme.animFast }
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 13
                                    height: 13
                                    sourceSize: sidebarRoot.svgRasterSize(13)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    source: Theme.svgIcon(
                                        Theme.iconClose,
                                        removeArea.containsMouse ? Theme.dangerHoverIcon : Theme.textSecondary,
                                        1.6
                                    )
                                }

                                MouseArea {
                                    id: removeArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: sidebarRoot.folderRemoveRequested(folderRow.modelData.path)
                                }

                                StyledToolTip {
                                    visible: removeArea.containsMouse
                                    text: "Remove folder"
                                }
                            }
                        }
                    }

                    StyledToolTip {
                        visible: rowHover.hovered
                            && !iconCustomizeArea.containsMouse
                            && !rescanArea.containsMouse
                            && !removeArea.containsMouse
                        delay: 650
                        text: folderRow.modelData.path
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: Theme.spaceLg
                    visible: folderListView.count === 0
                    width: parent.width - Theme.spaceMd
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    text: "Add a folder to start browsing your photos."
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSm
                    color: Theme.textTertiary
                }
            }

            // Background scanning status footer
            Rectangle {
                Layout.fillWidth: true
                height: visible ? 30 : 0
                visible: sidebarRoot.model ? sidebarRoot.model.isScanning : false
                radius: 7
                color: Theme.accentSubtle
                border.width: 1
                border.color: Theme.accentBorderSubtle

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    Rectangle {
                        width: 6
                        height: 6
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: Theme.accent

                        SequentialAnimation on opacity {
                            running: sidebarRoot.expanded
                                && sidebarRoot.width > 4
                                && (sidebarRoot.model ? sidebarRoot.model.isScanning : false)
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.3; duration: 600; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
                        }
                    }

                    Text {
                        text: "Indexing folders\u2026"
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: Theme.weightMedium
                        color: Theme.textSecondary
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    // Custom Right-Click Context Menu for Sidebar Folders
    Menu {
        id: folderContextMenu
        objectName: "folderContextMenu"

        property var targetAnchor: null
        property string targetPath: ""
        property string targetName: ""
        property string targetIcon: "folder"
        property string targetColor: ""

        topPadding: 6
        bottomPadding: 6
        leftPadding: 0
        rightPadding: 0
        implicitWidth: 212

        background: Item {
            implicitWidth: 212
            Rectangle {
                id: folderMenuBg
                anchors.fill: parent
                visible: false
                radius: Theme.radiusMd
                color: Theme.popoverBackground
                border.width: 1
                border.color: Theme.popoverBorder
            }
            MultiEffect {
                source: folderMenuBg
                anchors.fill: folderMenuBg
                autoPaddingEnabled: true
                shadowEnabled: true
                shadowColor: Theme.popoverShadow
                shadowBlur: 0.44
                shadowVerticalOffset: 6
                shadowHorizontalOffset: 0
            }
        }

        delegate: MenuItem {
            id: folderMenuItem
            readonly property bool isDanger: folderMenuItem.text === "Remove Folder"
            implicitWidth: 212
            implicitHeight: 30
            padding: 0
            indicator: Item {}

            contentItem: Text {
                leftPadding: 14
                rightPadding: 14
                text: folderMenuItem.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMd
                font.weight: Font.Normal
                color: (folderMenuItem.isDanger && folderMenuItem.highlighted)
                    ? Theme.dangerHoverIcon
                    : (folderMenuItem.isDanger ? Theme.danger : Theme.textPrimary)
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
            }

            background: Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                radius: 6
                color: folderMenuItem.highlighted
                    ? (folderMenuItem.isDanger ? Theme.dangerHoverBg : Theme.menuItemHover)
                    : "transparent"
            }
        }

        Action {
            text: "Customize Icon & Color\u2026"
            onTriggered: {
                if (folderContextMenu.targetPath) {
                    sidebarRoot.folderCustomizeRequested(
                        folderContextMenu.targetAnchor,
                        folderContextMenu.targetPath,
                        folderContextMenu.targetName,
                        folderContextMenu.targetIcon,
                        folderContextMenu.targetColor
                    )
                }
            }
        }

        Action {
            text: "Rescan Folder"
            onTriggered: {
                if (folderContextMenu.targetPath) {
                    sidebarRoot.folderRefreshRequested(folderContextMenu.targetPath)
                }
            }
        }

        Action {
            text: "Reveal in Explorer"
            onTriggered: {
                if (folderContextMenu.targetPath) {
                    sidebarRoot.folderRevealRequested(folderContextMenu.targetPath)
                }
            }
        }

        MenuSeparator {
            padding: 0
            topPadding: 4
            bottomPadding: 4
            contentItem: Rectangle {
                implicitHeight: 1
                color: Theme.divider
            }
        }

        Action {
            text: "Remove Folder"
            onTriggered: {
                if (folderContextMenu.targetPath) {
                    sidebarRoot.folderRemoveRequested(folderContextMenu.targetPath)
                }
            }
        }
    }
}
