import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// Windows 11 style toast: the newest notification slides in from the right
// edge, above the taskbar, and closes itself after a few seconds.
PanelWindow {
    id: root

    property var item: null
    // Set true to slide the card in; false slides it back out.
    property bool reveal: false
    signal activated()
    // Not "closed": QtQuick.Window already has a closed signal.
    signal closeRequested()

    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    visible: item !== null
    anchors {
        bottom: true
        right: true
    }
    margins {
        bottom: Theme.popupBottom
        right: Theme.popupGap
    }
    implicitWidth: 360
    implicitHeight: 104
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "win11-toast"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        id: card
        // Starts off the right edge of its own surface and slides left, which
        // reads as coming in from the right side of the screen.
        x: root.reveal ? 0 : width
        opacity: root.reveal ? 1 : 0
        width: parent.width
        height: parent.height
        radius: Theme.radiusPopup
        color: Theme.micaBright
        border.width: 1
        border.color: Theme.border
        clip: true

        Behavior on x {
            NumberAnimation {
                duration: 260
                easing.type: Easing.OutCubic
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }

        Rectangle {
            id: iconBadge
            anchors {
                left: parent.left
                leftMargin: 14
                verticalCenter: parent.verticalCenter
            }
            width: 34
            height: 34

            AppIcon {
                anchors.fill: parent
                iconSize: 30
                iconName: root.item && root.item.appIcon ? root.item.appIcon : "asset:win11/bell-accent.svg"
                fallbackText: root.item && root.item.appName ? root.item.appName.charAt(0).toUpperCase() : "N"
            }
        }

        Column {
            anchors {
                left: iconBadge.right
                leftMargin: 12
                right: closeButton.left
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            spacing: 2

            Text {
                width: parent.width
                text: root.item && root.item.appName ? root.item.appName : "Notification"
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                text: root.item && root.item.summary ? root.item.summary : ""
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeBody
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: text.length > 0
                text: root.item && root.item.body ? root.item.body : ""
                color: Theme.textSecondary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeCaption
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.Wrap
            }
        }

        // Small close button, as on the Windows toast.
        Item {
            id: closeButton
            anchors {
                top: parent.top
                right: parent.right
                topMargin: 8
                rightMargin: 8
            }
            width: 20
            height: 20

            Rectangle {
                anchors.fill: parent
                radius: 10
                color: closeMouse.containsMouse ? Theme.hover : "transparent"
            }

            AppIcon {
                anchors.centerIn: parent
                iconSize: 8
                iconName: "asset:win11/close.svg"
                fallbackText: "x"
            }

            MouseArea {
                id: closeMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.closeRequested()
            }
        }

        MouseArea {
            anchors.fill: parent
            // Under the close button, which is a separate item above it.
            onClicked: root.activated()
        }
    }
}
