import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// Windows 11 style Start menu: floating above the taskbar, centered.
PanelWindow {
    id: root

    property bool opened: false
    signal dismissed()

    // Apps shown first in the pinned grid (desktop entry ids, fuzzy matched);
    // the grid is then filled with installed apps so it looks like Start.
    readonly property var pinnedAppIds: ["brave-browser", "chromium", "kitty", "org.gnome.Nautilus", "steam"]
    readonly property int pinnedSlots: 18

    property string userName: "user"

    readonly property var pinnedEntries: {
        const out = [];
        const seen = ({});

        for (let i = 0; i < root.pinnedAppIds.length; i++) {
            const entry = DesktopEntries.heuristicLookup(root.pinnedAppIds[i]);
            if (!entry || seen[entry.id])
                continue;
            seen[entry.id] = true;
            out.push(entry);
        }

        const all = DesktopEntries.applications.values;
        for (let j = 0; j < all.length && out.length < root.pinnedSlots; j++) {
            const entry = all[j];
            if (!entry || seen[entry.id] || !entry.icon || !entry.name)
                continue;
            seen[entry.id] = true;
            out.push(entry);
        }

        return out;
    }

    readonly property var entries: {
        const query = searchField.text.trim().toLowerCase();
        if (query.length === 0)
            return root.pinnedEntries;

        const all = DesktopEntries.applications.values;
        const out = [];
        for (let i = 0; i < all.length && out.length < 18; i++) {
            const entry = all[i];
            if (!entry)
                continue;
            const name = (entry.name || "").toLowerCase();
            const generic = (entry.genericName || "").toLowerCase();
            if (name.indexOf(query) !== -1 || generic.indexOf(query) !== -1)
                out.push(entry);
        }
        return out;
    }

    function launch(entry) {
        if (!entry)
            return;
        entry.execute();
        root.dismissed();
    }

    function close() {
        root.dismissed();
    }

    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    visible: shown
    anchors {
        bottom: true
        left: true
    }
    margins {
        bottom: Theme.popupBottom
        left: Math.round(((screen ? screen.width : 1920) - implicitWidth) / 2)
    }
    implicitWidth: Theme.startMenuWidth
    implicitHeight: Theme.startMenuHeight
    color: "transparent"
    focusable: true
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "win11-startmenu"
    WlrLayershell.layer: WlrLayer.Overlay
    // OnDemand, not Exclusive: an exclusive-keyboard layer surface takes the
    // pointer too (Hyprland's grab), so clicks outside never reached the
    // DismissCatcher and the menu stayed open. OnDemand still gives the search
    // field the keyboard on open (typing works), and lets the click through.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    // Closing is done by DismissCatcher in shell.qml. A HyprlandFocusGrab here
    // took the outside click itself and swallowed it, so the catcher never saw
    // the click and the menu stayed open.

    // The window has to stay mapped while the card slides out, so `opened`
    // drives a delayed `shown` flag that keeps the surface alive for one
    // animation. Without this the menu vanished in a single frame.
    property bool shown: false

    onOpenedChanged: {
        if (opened) {
            shown = true;
            closeTimer.stop();
            searchField.text = "";
            searchField.forceActiveFocus();
        } else if (shown) {
            closeTimer.restart();
        }
    }

    Timer {
        id: closeTimer
        interval: Theme.animPopup
        onTriggered: root.shown = false
    }

    Process {
        id: userNameProcess
        command: ["id", "-un"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name.length > 0)
                    root.userName = name;
            }
        }
    }

    component IconButton: Rectangle {
        id: button
        property string iconName
        property string fallbackText
        signal clicked()

        width: 40
        height: 34
        radius: Theme.radiusButton
        color: buttonMouse.containsMouse ? Theme.hover : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Theme.animFast
            }
        }

        AppIcon {
            anchors.centerIn: parent
            iconSize: 21
            iconName: button.iconName
            fallbackText: button.fallbackText
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: button.clicked()
        }
    }

    // ---- Card -------------------------------------------------------------
    Rectangle {
        id: card
        anchors.fill: parent
        radius: Theme.radiusPopup
        color: Theme.mica
        border.width: 1
        border.color: Theme.border
        clip: true

        // Windows 11 motion: the card rises from the taskbar edge as one piece.
        // It starts below its own surface (the compositor clips it), so the
        // first frame is empty and the whole card slides into view.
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

        Keys.onEscapePressed: root.close()

        // Empty space in the card also closes the menu. It sits under every
        // other child, so buttons and the search field still get their clicks.
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        // ---- Search -------------------------------------------------------
        Rectangle {
            id: searchBox
            anchors {
                top: parent.top
                topMargin: 20
                horizontalCenter: parent.horizontalCenter
            }
            width: parent.width - 40
            height: 40
            radius: height / 2
            color: searchBoxHover.hovered || searchField.activeFocus ? Theme.cardHover : Theme.card
            border.width: 1
            border.color: searchField.activeFocus ? Theme.accent : (searchBoxHover.hovered ? Theme.textSecondary : Theme.border)

            Behavior on color {
                ColorAnimation {
                    duration: Theme.animFast
                }
            }

            Behavior on border.color {
                ColorAnimation {
                    duration: Theme.animFast
                }
            }

            HoverHandler {
                id: searchBoxHover
            }

            Row {
                anchors {
                    left: parent.left
                    leftMargin: 12
                    verticalCenter: parent.verticalCenter
                }
                spacing: 8

                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 20
                    iconName: "asset:win11/search.svg"
                }

                TextInput {
                    id: searchField
                    anchors.verticalCenter: parent.verticalCenter
                    width: searchBox.width - 60
                    clip: true
                    color: Theme.textPrimary
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                    focus: true
                    onAccepted: root.launch(root.entries.length > 0 ? root.entries[0] : null)
                    Keys.onEscapePressed: root.close()

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: searchField.text.length === 0
                        text: "Search apps"
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody
                    }
                }
            }
        }

        // ---- Pinned / results header --------------------------------------
        Text {
            id: sectionLabel
            anchors {
                top: searchBox.bottom
                topMargin: 18
                left: parent.left
                leftMargin: 24
            }
            text: searchField.text.trim().length === 0 ? "Pinned" : "Results"
            color: Theme.textPrimary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.DemiBold
        }

        // ---- App grid ------------------------------------------------------
        Grid {
            id: appGrid
            anchors {
                top: sectionLabel.bottom
                topMargin: 8
                left: parent.left
                leftMargin: 16
            }
            columns: 6
            rows: 3
            rowSpacing: 4
            columnSpacing: 4

            Repeater {
                model: root.entries

                delegate: Item {
                    id: cell
                    required property var modelData

                    width: 92
                    height: 84

                    Rectangle {
                        id: cellBackground
                        anchors.fill: parent
                        radius: Theme.radiusButton
                        color: cellMouse.containsMouse ? Theme.card : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animFast
                            }
                        }
                    }

                    AppIcon {
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            top: parent.top
                            topMargin: 8
                        }
                        iconSize: 36
                        iconName: cell.modelData.icon
                        fallbackText: cell.modelData.name ? cell.modelData.name.charAt(0).toUpperCase() : "?"
                    }

                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            topMargin: 46
                            leftMargin: 6
                            rightMargin: 6
                        }
                        text: cell.modelData.name
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeCaption
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: cellMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.launch(cell.modelData)
                    }
                }
            }
        }

        Text {
            anchors {
                top: appGrid.bottom
                topMargin: 12
                left: parent.left
                leftMargin: 24
            }
            visible: root.entries.length === 0
            text: "No results"
            color: Theme.textSecondary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeBody
        }

        // ---- Bottom bar: user + power --------------------------------------
        Rectangle {
            id: bottomBar
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: 60
            // QML clips to a rectangle, not to the rounded card, so the bottom
            // bar carries the radius itself; the strip below squares its top
            // corners again. This is what keeps the card's bottom corners round.
            radius: Theme.radiusPopup
            // No paint of its own: the card already draws the mica. A second
            // translucent layer here made a darker band that read as a divider.
            color: "transparent"

            Row {
                anchors {
                    left: parent.left
                    leftMargin: 20
                    verticalCenter: parent.verticalCenter
                }
                spacing: 10

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    radius: width / 2
                    color: Theme.accentDim

                    Text {
                        anchors.centerIn: parent
                        text: root.userName.length > 0 ? root.userName.charAt(0).toUpperCase() : "U"
                        color: Theme.accent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody
                        font.weight: Font.DemiBold
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.userName
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                }
            }

            Row {
                anchors {
                    right: parent.right
                    rightMargin: 20
                    verticalCenter: parent.verticalCenter
                }
                spacing: 4

                IconButton {
                    iconName: "asset:win11/lock.svg"
                    fallbackText: "L"
                    onClicked: {
                        Quickshell.execDetached(["loginctl", "lock-session"]);
                        root.close();
                    }
                }

                IconButton {
                    iconName: "asset:win11/reboot.svg"
                    fallbackText: "R"
                    onClicked: {
                        Quickshell.execDetached(["systemctl", "reboot"]);
                        root.close();
                    }
                }

                IconButton {
                    iconName: "asset:win11/power.svg"
                    fallbackText: "P"
                    onClicked: {
                        Quickshell.execDetached(["systemctl", "poweroff"]);
                        root.close();
                    }
                }
            }
        }
    }
}
