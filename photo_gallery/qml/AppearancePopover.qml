import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import AppTheme

Popup {
    id: popover
    objectName: "appearancePopover"

    property string bgMode: "solid"
    property string bgImageUrl: ""
    property real bgPanelOpacity: 0.38
    property real bgImageBlur: 0.35
    property real bgImageDim: 0.25

    signal modeSelected(string mode)
    signal panelOpacityLiveChanged(real opacity)
    signal panelOpacityCommitted(real opacity)
    signal imageBlurLiveChanged(real blur)
    signal imageBlurCommitted(real blur)
    signal imageDimLiveChanged(real dim)
    signal imageDimCommitted(real dim)
    signal imageChosen(string fileUrl)
    signal imageCleared()
    signal resetRequested()

    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0

    function svgRasterSize(logicalPx) {
        var px = Math.max(24, Math.ceil(logicalPx * dpr * 2))
        return Qt.size(px, px)
    }

    width: 280
    padding: 14
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    function clampPosition() {
        var parentItem = popover.parent
        if (!parentItem) {
            return
        }
        var effW = Math.max(width, implicitWidth)
        var effH = Math.max(height, implicitHeight)
        var maxX = Math.max(8, parentItem.width - effW - 8)
        var maxY = Math.max(8, parentItem.height - effH - 8)
        x = Math.round(Math.max(8, Math.min(maxX, x)))
        y = Math.round(Math.max(8, Math.min(maxY, y)))
    }

    function openBelow(anchorItem) {
        var parentItem = popover.parent
        var targetX = 24
        var targetY = 62
        if (anchorItem && parentItem) {
            var mapped = anchorItem.mapToItem(parentItem, anchorItem.width, anchorItem.height)
            targetX = mapped.x - width
            targetY = mapped.y + 10
        }
        x = Math.round(targetX)
        y = Math.round(targetY)
        clampPosition()
        open()
    }

    onHeightChanged: if (visible) clampPosition()

    Connections {
        target: popover.parent
        function onWidthChanged() { if (popover.visible) popover.clampPosition() }
        function onHeightChanged() { if (popover.visible) popover.clampPosition() }
    }

    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 120
            easing.type: Easing.OutCubic
        }
    }

    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1.0
            to: 0.0
            duration: 90
            easing.type: Easing.InCubic
        }
    }

    FileDialog {
        id: bgImageDialog
        title: "Choose Background Image"
        nameFilters: ["Image files (*.jpg *.jpeg *.png *.webp *.bmp)"]
        onAccepted: {
            popover.imageChosen(selectedFile.toString())
        }
    }

    background: Item {
        Rectangle {
            id: popBg
            anchors.fill: parent
            visible: false
            radius: 10
            antialiasing: true
            color: Theme.popoverBackground
            border.width: 1
            border.color: Theme.popoverBorder
        }

        MultiEffect {
            source: popBg
            anchors.fill: popBg
            autoPaddingEnabled: true
            shadowEnabled: true
            shadowColor: Theme.popoverShadow
            shadowBlur: 0.44
            shadowVerticalOffset: 6
            shadowHorizontalOffset: 0
        }
    }

    contentItem: ColumnLayout {
        spacing: 12

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "Background"
                Layout.fillWidth: true
                font.family: Theme.fontDisplay
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }

            Rectangle {
                width: 22
                height: 22
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: 5
                antialiasing: true
                color: closeBtnMouse.containsMouse ? Theme.pillHover : "transparent"

                Image {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    sourceSize: popover.svgRasterSize(12)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    source: Theme.svgIcon(Theme.iconClose, Theme.textSecondary, 1.65)
                }

                MouseArea {
                    id: closeBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popover.close()
                }
            }
        }

        // 2-Mode Segmented Control: Solid | Wallpaper
        Rectangle {
            Layout.fillWidth: true
            height: 32
            radius: 7
            antialiasing: true
            color: Theme.inputBackground
            border.width: 1
            border.color: Theme.controlBorder

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3

                Repeater {
                    model: [
                        { key: "solid", label: "Solid" },
                        { key: "image", label: "Wallpaper" }
                    ]

                    Rectangle {
                        id: segBtn
                        objectName: "bgModeSegment_" + modelData.key
                        required property var modelData
                        readonly property bool isSelected: popover.bgMode === modelData.key

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 5
                        antialiasing: true
                        color: isSelected
                            ? Theme.sidebarActive
                            : (segMouse.containsMouse ? Theme.sidebarHover : "transparent")
                        border.width: isSelected ? 1 : 0
                        border.color: Theme.sidebarActiveBorder

                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: segBtn.modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: segBtn.isSelected ? Font.Medium : Font.Normal
                            color: segBtn.isSelected ? Theme.textPrimary : Theme.textSecondary
                        }

                        MouseArea {
                            id: segMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popover.modeSelected(segBtn.modelData.key)
                        }
                    }
                }
            }
        }

        // SOLID MODE DESCRIPTION
        Text {
            visible: popover.bgMode === "solid"
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            lineHeight: 1.38
            text: "Clean opaque 3-tier surfaces optimized for distraction-free photo browsing."
            font.family: Theme.fontFamily
            font.pixelSize: 12
            color: Theme.textSecondary
        }

        // WALLPAPER MODE CONTROLS (Wallpaper Picker + UI Transparency + Blur + Dimming)
        ColumnLayout {
            visible: popover.bgMode === "image"
            Layout.fillWidth: true
            spacing: 10

            // 1. Wallpaper Preview Card
            Rectangle {
                Layout.fillWidth: true
                height: 88
                radius: 7
                antialiasing: true
                clip: true
                color: Theme.inputBackground
                border.width: 1
                border.color: Theme.controlBorder

                Image {
                    anchors.fill: parent
                    visible: popover.bgImageUrl.length > 0
                    source: popover.bgImageUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    smooth: true
                    mipmap: true
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 4
                    visible: popover.bgImageUrl.length === 0

                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 18
                        height: 18
                        sourceSize: popover.svgRasterSize(18)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        source: Theme.svgIcon(Theme.iconPhotos, Theme.textTertiary, 1.65)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No wallpaper selected"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.textTertiary
                    }
                }
            }

            // Choose Image & Clear Buttons
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    height: 28
                    radius: 6
                    antialiasing: true
                    color: chooseBtnMouse.containsMouse ? Theme.controlHover : Theme.controlSurface
                    border.width: 1
                    border.color: chooseBtnMouse.containsMouse ? Theme.cardHoverBorder : Theme.controlBorder

                    Text {
                        anchors.centerIn: parent
                        text: "Choose Image\u2026"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        id: chooseBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: bgImageDialog.open()
                    }
                }

                Rectangle {
                    width: 62
                    Layout.preferredWidth: 62
                    height: 28
                    radius: 6
                    antialiasing: true
                    opacity: popover.bgImageUrl.length > 0 ? 1.0 : 0.45
                    color: clearBgMouse.containsMouse && popover.bgImageUrl.length > 0
                        ? Theme.dangerHoverBg
                        : Theme.controlSurface
                    border.width: 1
                    border.color: Theme.controlBorder

                    Text {
                        anchors.centerIn: parent
                        text: "Clear"
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Normal
                        color: clearBgMouse.containsMouse && popover.bgImageUrl.length > 0
                            ? Theme.dangerHoverIcon
                            : Theme.textSecondary
                    }

                    MouseArea {
                        id: clearBgMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: popover.bgImageUrl.length > 0
                        cursorShape: Qt.PointingHandCursor
                        onClicked: popover.imageCleared()
                    }
                }
            }

            // 2. UI Transparency (Glassness) Slider (10% - 85%)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "UI Transparency"
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }
                    Text {
                        text: Math.round(panelOpacitySlider.value * 100) + "%"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        color: Theme.textSecondary
                    }
                }

                Slider {
                    id: panelOpacitySlider
                    Layout.fillWidth: true
                    implicitHeight: 22
                    from: 0.10
                    to: 0.85
                    stepSize: 0.01
                    value: popover.bgPanelOpacity

                    onMoved: popover.panelOpacityLiveChanged(value)
                    onPressedChanged: {
                        if (!pressed) {
                            popover.panelOpacityCommitted(value)
                        }
                    }

                    background: Rectangle {
                        x: panelOpacitySlider.leftPadding
                        y: panelOpacitySlider.topPadding + panelOpacitySlider.availableHeight / 2 - height / 2
                        width: panelOpacitySlider.availableWidth
                        height: 3
                        radius: 1.5
                        antialiasing: true
                        color: Theme.divider

                        Rectangle {
                            width: panelOpacitySlider.visualPosition * parent.width
                            height: parent.height
                            radius: 1.5
                            antialiasing: true
                            color: Theme.accent
                        }
                    }

                    handle: Rectangle {
                        x: panelOpacitySlider.leftPadding + panelOpacitySlider.visualPosition * (panelOpacitySlider.availableWidth - width)
                        y: panelOpacitySlider.topPadding + panelOpacitySlider.availableHeight / 2 - height / 2
                        width: 12
                        height: 12
                        radius: 6
                        antialiasing: true
                        color: Theme.isDark ? "#F4F5F7" : "#FFFFFF"
                        border.width: 1
                        border.color: panelOpacitySlider.pressed ? Theme.accent : Theme.controlBorder
                    }
                }
            }

            // 3. Wallpaper Blur Slider (0% - 100%)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Wallpaper Blur"
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }
                    Text {
                        text: Math.round(bgBlurSlider.value * 100) + "%"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        color: Theme.textSecondary
                    }
                }

                Slider {
                    id: bgBlurSlider
                    Layout.fillWidth: true
                    implicitHeight: 22
                    from: 0.0
                    to: 1.0
                    stepSize: 0.02
                    value: popover.bgImageBlur

                    onMoved: popover.imageBlurLiveChanged(value)
                    onPressedChanged: {
                        if (!pressed) {
                            popover.imageBlurCommitted(value)
                        }
                    }

                    background: Rectangle {
                        x: bgBlurSlider.leftPadding
                        y: bgBlurSlider.topPadding + bgBlurSlider.availableHeight / 2 - height / 2
                        width: bgBlurSlider.availableWidth
                        height: 3
                        radius: 1.5
                        antialiasing: true
                        color: Theme.divider

                        Rectangle {
                            width: bgBlurSlider.visualPosition * parent.width
                            height: parent.height
                            radius: 1.5
                            antialiasing: true
                            color: Theme.accent
                        }
                    }

                    handle: Rectangle {
                        x: bgBlurSlider.leftPadding + bgBlurSlider.visualPosition * (bgBlurSlider.availableWidth - width)
                        y: bgBlurSlider.topPadding + bgBlurSlider.availableHeight / 2 - height / 2
                        width: 12
                        height: 12
                        radius: 6
                        antialiasing: true
                        color: Theme.isDark ? "#F4F5F7" : "#FFFFFF"
                        border.width: 1
                        border.color: bgBlurSlider.pressed ? Theme.accent : Theme.controlBorder
                    }
                }
            }

            // 4. Wallpaper Dimming Slider (0% - 75%)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Wallpaper Dimming"
                        Layout.fillWidth: true
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                    }
                    Text {
                        text: Math.round(bgDimSlider.value * 100) + "%"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.features: ({ "tnum": 1 })
                        color: Theme.textSecondary
                    }
                }

                Slider {
                    id: bgDimSlider
                    Layout.fillWidth: true
                    implicitHeight: 22
                    from: 0.0
                    to: 0.75
                    stepSize: 0.01
                    value: popover.bgImageDim

                    onMoved: popover.imageDimLiveChanged(value)
                    onPressedChanged: {
                        if (!pressed) {
                            popover.imageDimCommitted(value)
                        }
                    }

                    background: Rectangle {
                        x: bgDimSlider.leftPadding
                        y: bgDimSlider.topPadding + bgDimSlider.availableHeight / 2 - height / 2
                        width: bgDimSlider.availableWidth
                        height: 3
                        radius: 1.5
                        antialiasing: true
                        color: Theme.divider

                        Rectangle {
                            width: bgDimSlider.visualPosition * parent.width
                            height: parent.height
                            radius: 1.5
                            antialiasing: true
                            color: Theme.accent
                        }
                    }

                    handle: Rectangle {
                        x: bgDimSlider.leftPadding + bgDimSlider.visualPosition * (bgDimSlider.availableWidth - width)
                        y: bgDimSlider.topPadding + bgDimSlider.availableHeight / 2 - height / 2
                        width: 12
                        height: 12
                        radius: 6
                        antialiasing: true
                        color: Theme.isDark ? "#F4F5F7" : "#FFFFFF"
                        border.width: 1
                        border.color: bgDimSlider.pressed ? Theme.accent : Theme.controlBorder
                    }
                }
            }
        }

        // Hairline Divider + Subtle Reset Action
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.divider
        }

        Rectangle {
            Layout.fillWidth: true
            height: 26
            radius: 6
            antialiasing: true
            color: resetMouse.containsMouse ? Theme.pillHover : "transparent"

            Text {
                anchors.centerIn: parent
                text: "Reset"
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.Normal
                color: resetMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
            }

            MouseArea {
                id: resetMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: popover.resetRequested()
            }
        }
    }
}
