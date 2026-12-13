import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs

// Windows 11 "hidden icons" flyout: the tray items that normally hide behind
// the "^" chevron on the taskbar.
PanelWindow {
    id: root

    property bool opened: false
    signal dismissed()

    readonly property int columns: 4
    readonly property var items: SystemTray.items.values
    readonly property int rows: Math.max(1, Math.ceil(items.length / columns))

    // ---- Papirus icons for the tray ----------------------------------------
    // Tray items often send no icon at all, or a name the current theme does
    // not ship. Papirus has a full set, so its app names are indexed once and
    // matched against the item's icon name, app id and title.
    property var papirusNames: ({})

    Process {
        id: papirusIndex
        running: true
        command: ["bash", "-c", "ls /usr/share/icons/Papirus/48x48/apps 2>/dev/null"]

        stdout: StdioCollector {
            onStreamFinished: {
                const set = ({});
                const lines = text.split("\n");
                for (let i = 0; i < lines.length; i++) {
                    let name = lines[i].trim();
                    if (name.length < 5)
                        continue;
                    if (name.slice(-4) === ".svg")
                        name = name.slice(0, -4);
                    set[name] = true;
                }
                root.papirusNames = set;
                console.log("win11-rice: indexed " + Object.keys(set).length + " papirus icons");
            }
        }
    }

    // Tray items send their icon as a Qt URL such as
    // "image://icon/org.telegram.desktop-symbolic", not a plain name, so the
    // name is taken out of the URL first.
    function trayIconName(value) {
        if (!value)
            return "";
        let name = ("" + value).toLowerCase().trim();
        // "image://icon/" is 13 characters.
        if (name.indexOf("image://icon/") === 0)
            name = name.substring(13);
        if (name.indexOf("file://") === 0)
            return "";
        while (name.slice(-9) === "-symbolic")
            name = name.slice(0, -9);
        if (name.slice(-4) === ".svg" || name.slice(-4) === ".png")
            name = name.slice(0, -4);
        return name;
    }

    function papirusIcon(item) {
        const names = [];

        function add(value) {
            const name = root.trayIconName(value);
            if (name.length === 0)
                return;
            // The full name first: Papirus ships "org.telegram.desktop.svg",
            // so stripping the suffix too early would lose the match.
            names.push(name);
            if (name.slice(-8) === ".desktop")
                names.push(name.slice(0, -8));
            names.push(name.replace(/\./g, "-"));
            const dot = name.lastIndexOf(".");
            if (dot > 0 && dot < name.length - 1)
                names.push(name.substring(dot + 1));
            if (name.indexOf("org.") === 0 || name.indexOf("com.") === 0)
                names.push(name.substring(4));
        }

        if (!item)
            return "";
        add(item.icon);
        add(item.appId);
        add(item.title);

        for (let i = 0; i < names.length; i++) {
            const name = names[i];
            if (root.papirusNames[name])
                return "file:///usr/share/icons/Papirus/48x48/apps/" + name + ".svg";
        }

        return item.icon;
    }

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
    implicitWidth: 232
    implicitHeight: 44 + rows * 46 + 14
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "win11-tray"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    // DismissCatcher (shell.qml) closes this flyout. A HyprlandFocusGrab here
    // would take the outside click before the catcher could see it.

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

        Text {
            id: title
            anchors {
                left: parent.left
                top: parent.top
                leftMargin: 14
                topMargin: 12
            }
            text: "Hidden icons"
            color: Theme.textSecondary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeCaption
            font.weight: Font.Medium
        }

        Grid {
            id: grid
            anchors {
                left: parent.left
                right: parent.right
                top: title.bottom
                leftMargin: 8
                rightMargin: 8
                topMargin: 8
            }
            columns: root.columns
            spacing: 2

            Repeater {
                model: root.items

                delegate: Item {
                    id: trayCell
                    required property var modelData

                    readonly property bool isMenuOnly: modelData.onlyMenu ?? false

                    width: 50
                    height: 44

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusButton
                        color: cellMouse.containsMouse ? Theme.cardHover : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animFast
                            }
                        }

                        AppIcon {
                            anchors.centerIn: parent
                            iconSize: Theme.taskbarIconSize
                            iconName: root.papirusIcon(trayCell.modelData)
                            fallbackText: trayCell.modelData.title ? trayCell.modelData.title.charAt(0).toUpperCase() : "?"
                        }

                        // Tooltip on hover, like the Windows 11 tray.
                        Text {
                            id: tip
                            anchors {
                                horizontalCenter: parent.horizontalCenter
                                top: parent.bottom
                                topMargin: 1
                            }
                            text: trayCell.modelData.title ? trayCell.modelData.title : ""
                            color: Theme.textPrimary
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            elide: Text.ElideRight
                            width: 56
                            horizontalAlignment: Text.AlignHCenter
                            visible: cellMouse.containsMouse
                        }
                    }

                    MouseArea {
                        id: cellMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function (mouse) {
                            if (mouse.button === Qt.RightButton || trayCell.isMenuOnly)
                                trayCell.modelData.secondaryActivate();
                            else
                                trayCell.modelData.activate();
                            root.dismissed();
                        }
                    }
                }
            }
        }

        Text {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
                margins: 12
            }
            visible: root.items.length === 0
            text: "No icons"
            color: Theme.textSecondary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
