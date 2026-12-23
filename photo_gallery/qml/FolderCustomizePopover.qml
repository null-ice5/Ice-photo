import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtQuick.Layouts
import AppTheme

Popup {
    id: popover
    objectName: "folderCustomizePopover"

    property string folderPath: ""
    property string folderName: ""
    property string selectedIcon: "folder"
    property string selectedColor: ""

    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1.0

    function svgRasterSize(logicalPx) {
        var px = Math.max(24, Math.ceil(logicalPx * dpr * 2))
        return Qt.size(px, px)
    }

    signal appearanceChanged(string folderPath, string icon, string color)

    // 282px width with 14px padding -> 254px inner width:
    // 10 swatches * 20px + 9 gaps * 6px = 254px exact symmetric fit!
    width: 282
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
        var effH = Math.max(height, implicitHeight, 326)
        var maxX = Math.max(8, parentItem.width - effW - 8)
        var maxY = Math.max(8, parentItem.height - effH - 8)
        x = Math.round(Math.max(8, Math.min(maxX, x)))
        y = Math.round(Math.max(8, Math.min(maxY, y)))
    }

    function openForItem(anchorItem, path, name, icon, color) {
        folderPath = path || ""
        folderName = name || ""
        selectedIcon = (icon && icon.length > 0) ? icon : "folder"
        selectedColor = color || ""

        var parentItem = popover.parent
        var targetX = 24
        var targetY = 64

        if (anchorItem && parentItem) {
            var mapped = anchorItem.mapToItem(parentItem, anchorItem.width, 0)
            targetX = mapped.x + 10
            targetY = mapped.y - 6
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

        // Header with folder name
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: popover.folderName
                Layout.fillWidth: true
                elide: Text.ElideRight
                font.family: Theme.fontDisplay
                font.pixelSize: 13
                font.weight: Font.Medium
                color: Theme.textPrimary
            }

            Rectangle {
                width: 22
                height: 22
                Layout.preferredWidth: 22
                Layout.preferredHeight: 22
                radius: 5
                antialiasing: true
                color: closePopArea.containsMouse ? Theme.pillHover : "transparent"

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
                    id: closePopArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: popover.close()
                }
            }
        }

        // COLOR Section (10 swatches centered with exact 6px spacing inside 254px)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "COLOR"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                color: Theme.textTertiary
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: 22

                Row {
                    id: swatchRow
                    objectName: "folderSwatchRow"
                    anchors.centerIn: parent
                    spacing: 6

                    Repeater {
                        model: Theme.folderColors

                        Item {
                            id: swatchSlot
                            objectName: "folderColorSwatch"
                            required property var modelData
                            readonly property bool isDefault: modelData.key === ""
                            readonly property bool isSelected: popover.selectedColor.toLowerCase() === modelData.key.toLowerCase()

                            width: 20
                            height: 20

                            // Selection ring
                            Rectangle {
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                radius: 10
                                antialiasing: true
                                color: "transparent"
                                border.width: swatchSlot.isSelected ? 1.5 : 0
                                border.color: swatchSlot.isDefault ? Theme.textSecondary : swatchSlot.modelData.key
                            }

                            // Crisp circular swatch
                            Rectangle {
                                anchors.centerIn: parent
                                width: swatchSlot.isSelected ? 14 : 16
                                height: swatchSlot.isSelected ? 14 : 16
                                radius: width / 2
                                antialiasing: true
                                color: swatchSlot.isDefault ? "transparent" : swatchSlot.modelData.key
                                border.width: swatchSlot.isDefault ? 1.5 : (swatchMouse.containsMouse ? 1 : 0)
                                border.color: swatchSlot.isDefault
                                    ? Theme.textTertiary
                                    : Qt.rgba(1, 1, 1, 0.35)

                                Behavior on width { NumberAnimation { duration: 90 } }
                                Behavior on height { NumberAnimation { duration: 90 } }

                                Rectangle {
                                    visible: swatchSlot.isDefault
                                    anchors.centerIn: parent
                                    width: parent.width - 4
                                    height: 1.4
                                    radius: 1
                                    rotation: -45
                                    antialiasing: true
                                    color: Theme.textTertiary
                                }
                            }

                            MouseArea {
                                id: swatchMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    popover.selectedColor = swatchSlot.modelData.key
                                    popover.appearanceChanged(
                                        popover.folderPath,
                                        popover.selectedIcon,
                                        popover.selectedColor
                                    )
                                }
                            }

                            StyledToolTip {
                                visible: swatchMouse.containsMouse
                                text: swatchSlot.modelData.name
                            }
                        }
                    }
                }
            }
        }

        // Hairline Divider
        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.divider
        }

        // ICON Section (4x4 Grid of true 44x44 square tiles with 20x20 icons)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "ICON"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                color: Theme.textTertiary
            }

            Item {
                Layout.fillWidth: true
                implicitHeight: iconGrid.implicitHeight

                Grid {
                    id: iconGrid
                    objectName: "folderIconGrid"
                    anchors.horizontalCenter: parent.horizontalCenter
                    columns: 4
                    columnSpacing: 14
                    rowSpacing: 10

                    Repeater {
                        model: Theme.folderIconKeys

                        Rectangle {
                            id: iconTile
                            objectName: "folderIconTile"
                            required property string modelData
                            readonly property bool isSelected: popover.selectedIcon === modelData

                            // Strictly square 44x44 tile (never stretched horizontally)
                            width: 44
                            height: 44
                            radius: 8
                            antialiasing: true
                            color: isSelected
                                ? (popover.selectedColor.length > 0
                                    ? Theme.tintedColor(popover.selectedColor, Theme.isDark ? 0.15 : 0.11)
                                    : Theme.sidebarActive)
                                : (iconTileMouse.containsMouse ? Theme.sidebarHover : "transparent")
                            border.width: isSelected ? 1 : 0
                            border.color: popover.selectedColor.length > 0
                                ? Theme.tintedColor(popover.selectedColor, 0.35)
                                : Theme.sidebarActiveBorder

                            Behavior on color { ColorAnimation { duration: 90 } }

                            Image {
                                objectName: "folderPickerIcon"
                                anchors.centerIn: parent
                                width: 20
                                height: 20
                                sourceSize: popover.svgRasterSize(20)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                                source: Theme.folderIconSvg(
                                    iconTile.modelData,
                                    iconTile.isSelected || iconTileMouse.containsMouse
                                        ? (popover.selectedColor.length > 0 ? popover.selectedColor : Theme.textPrimary)
                                        : Theme.textSecondary,
                                    1.65
                                )
                            }

                            MouseArea {
                                id: iconTileMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    popover.selectedIcon = iconTile.modelData
                                    popover.appearanceChanged(
                                        popover.folderPath,
                                        popover.selectedIcon,
                                        popover.selectedColor
                                    )
                                }
                            }

                            StyledToolTip {
                                visible: iconTileMouse.containsMouse
                                text: iconTile.modelData.charAt(0).toUpperCase() + iconTile.modelData.slice(1)
                            }
                        }
                    }
                }
            }
        }
    }
}
