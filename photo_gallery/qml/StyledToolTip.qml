import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import AppTheme

ToolTip {
    id: control

    delay: 500
    timeout: 4000
    margins: 8
    y: parent ? (parent.height + 7) : 7

    leftPadding: 10
    rightPadding: 10
    topPadding: 6
    bottomPadding: 6

    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 100
            easing.type: Easing.OutCubic
        }
    }

    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1.0
            to: 0.0
            duration: 80
            easing.type: Easing.InCubic
        }
    }

    contentItem: Text {
        text: control.text
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.Normal
        color: Theme.tooltipText
        wrapMode: Text.NoWrap
    }

    background: Item {
        Rectangle {
            id: tipBg
            anchors.fill: parent
            visible: false
            radius: 6
            color: Theme.tooltipBackground
            border.width: 1
            border.color: Theme.tooltipBorder
        }

        MultiEffect {
            source: tipBg
            anchors.fill: tipBg
            autoPaddingEnabled: true
            shadowEnabled: true
            shadowColor: Theme.tooltipShadow
            shadowBlur: 0.38
            shadowVerticalOffset: 4
            shadowHorizontalOffset: 0
        }
    }
}
