import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// Windows 11 notification centre: tracked notifications on top, month calendar
// below, anchored above the tray.
PanelWindow {
    id: root

    property bool opened: false
    property var notifications: []
    signal dismissed()
    signal dismissRequested(int id)
    signal clearRequested()

    // ---- Calendar state ----------------------------------------------------
    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth()

    readonly property date today: new Date()
    readonly property var dayCells: root.buildMonth(root.viewYear, root.viewMonth)

    function buildMonth(year, month) {
        const first = new Date(year, month, 1);
        const pad = (first.getDay() + 6) % 7; // Monday-first grid
        const days = new Date(year, month + 1, 0).getDate();
        const cells = [];
        for (let i = 0; i < pad; i++)
            cells.push(0);
        for (let d = 1; d <= days; d++)
            cells.push(d);
        while (cells.length % 7 !== 0)
            cells.push(0);
        return cells;
    }

    function shiftMonth(delta) {
        let month = root.viewMonth + delta;
        let year = root.viewYear;
        if (month < 0) {
            month = 11;
            year -= 1;
        } else if (month > 11) {
            month = 0;
            year += 1;
        }
        root.viewMonth = month;
        root.viewYear = year;
    }

    // shell.qml owns the list, so it does the removing.
    function clearAll() {
        root.clearRequested();
    }

    readonly property int cellSize: Math.floor((implicitWidth - 32) / 7)

    // ---- Window -----------------------------------------------------------
    // The surface stays mapped for one animation while the card slides out.
    property bool shown: false

    onOpenedChanged: {
        if (opened) {
            shown = true;
            closeTimer.stop();
        } else if (shown) {
            closeTimer.restart();
        }
    }

    Timer {
        id: closeTimer
        interval: Theme.animPopup
        onTriggered: root.shown = false
    }

    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    visible: shown
    anchors {
        bottom: true
        right: true
    }
    margins {
        bottom: Theme.popupBottom
        right: Theme.popupGap
    }
    implicitWidth: 380
    implicitHeight: 588
    color: "transparent"
    focusable: true
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "win11-notifications"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // DismissCatcher (shell.qml) closes this panel. A HyprlandFocusGrab here
    // would take the outside click before the catcher could see it.

    component CalendarArrow: Rectangle {
        id: arrow
        property string iconName
        signal tapped()

        width: 26
        height: 26
        radius: Theme.radiusButton
        color: arrowMouse.containsMouse ? Theme.hover : "transparent"

        AppIcon {
            anchors.centerIn: parent
            iconSize: 12
            iconName: arrow.iconName
        }

        MouseArea {
            id: arrowMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: arrow.tapped()
        }
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.radiusPopup
        color: Theme.mica
        border.width: 1
        border.color: Theme.border
        clip: true

        // Rises from the taskbar edge as one piece; the surface clips the part
        // that is still below it.
        property real reveal: root.opened ? 1 : 0
        transform: Translate {
            y: Math.round((1 - card.reveal) * (card.height + 4))
        }

        Behavior on reveal {
            NumberAnimation {
                duration: Theme.animPopup
                easing.type: Easing.OutCubic
            }
        }

        Column {
            id: content
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 16
            }
            spacing: 10

            // ---- Header ---------------------------------------------------
            Item {
                width: parent.width
                height: 26

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.notifications.length > 0 ? "Notifications" : "Notifications"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSubtitle
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    visible: root.notifications.length > 0
                    text: "Clear all"
                    color: clearMouse.containsMouse ? Theme.accent : Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption

                    MouseArea {
                        id: clearMouse
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        onClicked: root.clearAll()
                    }
                }
            }

            // ---- Notification list ----------------------------------------
            ListView {
                id: notificationList
                width: parent.width
                height: root.notifications.length > 0 ? Math.min(root.notifications.length * 70, 196) : 68
                clip: true
                model: root.notifications
                spacing: 6

                delegate: Rectangle {
                    id: notificationItem
                    required property var modelData

                    width: notificationList.width
                    height: 64
                    radius: Theme.radiusButton
                    color: itemMouse.containsMouse ? Theme.cardHover : Theme.card
                    border.width: 1
                    border.color: Theme.border

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animFast
                        }
                    }

                    Row {
                        anchors {
                            left: parent.left
                            leftMargin: 10
                            right: parent.right
                            rightMargin: 10
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 10

                        AppIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconSize: 20
                            iconName: notificationItem.modelData.appIcon ? notificationItem.modelData.appIcon : "asset:win11/bell.svg"
                        }

                        Column {
                            width: parent.width - 60
                            spacing: 1

                            Text {
                                width: parent.width
                                text: notificationItem.modelData.appName ? notificationItem.modelData.appName : "Notification"
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                text: notificationItem.modelData.summary ? notificationItem.modelData.summary : ""
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                visible: text.length > 0
                                text: notificationItem.modelData.body ? notificationItem.modelData.body : ""
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }
                    }

                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.dismissRequested(notificationItem.modelData.id)
                    }
                }
            }

            // ---- Empty state ----------------------------------------------
            Item {
                width: parent.width
                height: 68
                visible: root.notifications.length === 0

                Column {
                    anchors.centerIn: parent
                    spacing: 4

                    AppIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        iconSize: 26
                        iconName: "asset:win11/bell-off.svg"
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "No new notifications"
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }
            }

            // ---- Divider --------------------------------------------------
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.border
            }

            // ---- Calendar header -----------------------------------------
            Item {
                width: parent.width
                height: 28

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Qt.formatDateTime(new Date(root.viewYear, root.viewMonth, 1), "MMMM yyyy")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    font.weight: Font.DemiBold
                }

                Row {
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 2

                    CalendarArrow {
                        iconName: "asset:win11/chevron-left.svg"
                        onTapped: root.shiftMonth(-1)
                    }

                    CalendarArrow {
                        iconName: "asset:win11/chevron-right.svg"
                        onTapped: root.shiftMonth(1)
                    }
                }
            }

            // ---- Weekday header ------------------------------------------
            Row {
                width: parent.width

                Repeater {
                    model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

                    Text {
                        required property string modelData

                        width: root.cellSize
                        height: 24
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                    }
                }
            }

            // ---- Day grid -------------------------------------------------
            Grid {
                width: parent.width
                columns: 7
                rowSpacing: 2

                Repeater {
                    model: root.dayCells

                    delegate: Item {
                        id: dayCell
                        required property int modelData

                        readonly property bool isToday: dayCell.modelData > 0
                                                          && root.viewYear === root.today.getFullYear()
                                                          && root.viewMonth === root.today.getMonth()
                                                          && dayCell.modelData === root.today.getDate()

                        width: root.cellSize
                        height: 30

                        Rectangle {
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            radius: 13
                            color: dayCell.isToday ? Theme.accent : (dayMouse.containsMouse && dayCell.modelData > 0 ? Theme.cardHover : "transparent")

                            Text {
                                anchors.centerIn: parent
                                text: dayCell.modelData > 0 ? dayCell.modelData : ""
                                color: dayCell.isToday ? Theme.accentText : Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                                font.weight: dayCell.isToday ? Font.DemiBold : Font.Normal
                            }
                        }

                        MouseArea {
                            id: dayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: dayCell.modelData > 0
                        }
                    }
                }
            }
        }
    }
}
