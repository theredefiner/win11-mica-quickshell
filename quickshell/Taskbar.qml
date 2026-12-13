import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs

// Windows 11 style taskbar: Start + search + running apps (center), then the
// status pill, hidden-icons chevron, clock and notification bell (right).
// There is no workspace badge: Windows 11 has nothing on the left either.
PanelWindow {
    id: root

    // Consumed by shell.qml
    signal startMenuRequested()
    signal quickSettingsRequested()
    signal notificationsRequested()
    signal hiddenItemsRequested()

    property bool hiddenItemsOpen: false
    property int notificationCount: 0

    // Hyprland 0.55+ reads dispatchers as Lua when the user's config is
    // hyprland.lua: the classic "focuswindow address:0x..." string is a Lua
    // syntax error there, and only a dispatcher object works. shell.qml detects
    // which config is in use and sets this.
    property bool luaConfig: false

    // Quickshell reports Hyprland window addresses without the 0x prefix
    // ("564384201100"); Hyprland only matches the prefixed form, and fails with
    // "window not found" without it. That is what stopped taskbar clicks from
    // focusing the app (and from switching to its workspace).
    function windowAddress(address) {
        const value = "" + address;
        if (value.length === 0)
            return "";
        return value.slice(0, 2) === "0x" ? value : "0x" + value;
    }

    function focusWindow(address) {
        const target = root.windowAddress(address);
        if (target === "")
            return;
        if (root.luaConfig)
            Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + target + "\" })");
        else
            Hyprland.dispatch("focuswindow address:" + target);
    }

    function raiseFloating() {
        if (root.luaConfig)
            Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\" })");
        else
            Hyprland.dispatch("alterzorder top");
    }

    readonly property var pinnedApps: ["brave-browser", "chromium", "kitty", "org.gnome.Nautilus"]

    // ---- Time of day picture in the search box -----------------------------
    // Like the Windows 11 search bar, which carries a small picture on its
    // right side. One of four generated scenes shows, by the hour.
    SystemClock {
        id: sceneClock
        enabled: true
        precision: SystemClock.Hours
    }

    readonly property int hourNow: sceneClock.date.getHours()

    readonly property string sceneName: {
        const h = root.hourNow;
        if (h >= 5 && h < 10)
            return "dawn";
        if (h >= 10 && h < 17)
            return "day";
        if (h >= 17 && h < 20)
            return "dusk";
        return "night";
    }

    // ---- Audio (for the quick settings pill) -------------------------------
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property real volume: sink?.audio?.volume ?? 0

    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    // Status glyphs come from the installed Win11 icon theme (medium size);
    // the bundled copies in assets/win11 are the fallback when a name is
    // missing from the theme.
    // The tray glyphs are drawn from the bundled files only: their strokes are
    // thickened in the SVG itself, so they stay sharp at 22 px. Resolving a
    // theme icon here would bring back the thin, washed-out look.
    readonly property string volumeAsset: {
        if (!root.sink || !root.sink.audio || root.muted || root.volume <= 0.001)
            return "asset:win11/volume-muted.svg";
        if (root.volume < 0.34)
            return "asset:win11/volume-low.svg";
        if (root.volume < 0.67)
            return "asset:win11/volume-medium.svg";
        return "asset:win11/volume-high.svg";
    }

    // The status glyph follows the link that carries the traffic: a cable in
    // the Ethernet port beats Wi-Fi, the way Windows shows it. The Wi-Fi glyph
    // drops an arc as the signal falls (Net.signalIcon).
    readonly property string networkAsset: {
        if (Net.type === "ethernet")
            return "asset:win11/wired.svg";
        if (!Net.wifiOn)
            return "asset:win11/wifi-off.png";
        if (Net.wifiState !== "connected")
            return "asset:win11/wifi-signal-0.svg";
        return Net.signalIcon(Net.strength);
    }

    readonly property bool batteryPresent: UPower.displayDevice?.isPresent ?? false
    readonly property int batteryPercent: Math.round((UPower.displayDevice?.percentage ?? 0) * 100)
    readonly property bool charging: (UPower.displayDevice?.state ?? 0) === UPowerDeviceState.Charging

    readonly property string batteryAsset: {
        if (root.batteryPercent >= 95)
            return "battery-full.svg";
        if (root.batteryPercent >= 60)
            return "battery-good.svg";
        if (root.batteryPercent >= 25)
            return "battery-low.svg";
        if (root.batteryPercent >= 10)
            return "battery-caution.svg";
        return "battery-empty.svg";
    }

    // ---- Window model ------------------------------------------------------
    readonly property var taskModel: root.buildModel()

    function classOf(toplevel) {
        if (!toplevel)
            return "";
        const ipc = toplevel.lastIpcObject;
        if (ipc && ipc.class)
            return ("" + ipc.class).toLowerCase();
        if (toplevel.wayland && toplevel.wayland.appId)
            return ("" + toplevel.wayland.appId).toLowerCase();
        return "";
    }

    // Desktop entries sometimes carry an unsubstituted placeholder as their
    // StartupWMClass (Chromium ships "@@startup_wm_class"), which would never
    // match a window and produced a duplicate taskbar button. Ignore those and
    // fall back to the entry id.
    function keyFor(entry, fallback) {
        const clean = function (value) {
            if (!value)
                return "";
            let s = ("" + value).toLowerCase().trim();
            if (s.length === 0 || s.indexOf("@@") !== -1)
                return "";
            if (s.slice(-8) === ".desktop")
                s = s.slice(0, -8);
            return s;
        };
        const fromClass = clean(entry && entry.startupClass);
        if (fromClass !== "")
            return fromClass;
        const fromId = clean(entry && entry.id);
        if (fromId !== "")
            return fromId;
        return clean(fallback);
    }

    function buildModel() {
        // Read the focus tracking so this binding updates when focus changes.
        const active = Hyprland.activeToplevel;
        const activeAddress = active ? active.address : "";
        const toplevels = Hyprland.toplevels.values;
        const result = [];
        const indexOfKey = {};

        for (let i = 0; i < root.pinnedApps.length; i++) {
            const id = root.pinnedApps[i];
            const entry = DesktopEntries.heuristicLookup(id);
            const key = root.keyFor(entry, id);
            indexOfKey[key] = result.length;
            result.push({
                key: key,
                label: entry ? entry.name : id,
                icon: entry ? entry.icon : "",
                pinned: true,
                count: 0,
                focused: false,
                toplevels: [],
                entry: entry
            });
        }

        for (let j = 0; j < toplevels.length; j++) {
            const toplevel = toplevels[j];
            const cls = root.classOf(toplevel);
            const key = cls.length > 0 ? cls : "window-" + j;
            let idx = indexOfKey[key];

            if (idx === undefined) {
                const entry = cls.length > 0 ? DesktopEntries.heuristicLookup(cls) : null;
                idx = result.length;
                indexOfKey[key] = idx;
                result.push({
                    key: key,
                    label: entry ? entry.name : (toplevel.title || key),
                    icon: entry ? entry.icon : "",
                    pinned: false,
                    count: 0,
                    focused: false,
                    toplevels: [],
                    entry: entry
                });
            }

            result[idx].count += 1;
            result[idx].toplevels.push(toplevel);
            if (toplevel.activated || (activeAddress !== "" && toplevel.address === activeAddress))
                result[idx].focused = true;
        }

        return result;
    }

    // Behaves like the Windows taskbar: focus (and, for floating windows, raise
    // above the other floats) or launch the pinned app when nothing is open.
    function activateApp(app) {
        if (app.count > 0) {
            let target = app.toplevels[0];
            for (let i = 0; i < app.toplevels.length; i++) {
                if (app.toplevels[i].activated) {
                    target = app.toplevels[i];
                    break;
                }
            }
            if (!target || !target.address)
                return;
            root.focusWindow(target.address);
            const ipc = target.lastIpcObject;
            if (ipc && ipc.floating)
                root.raiseFloating();
            return;
        }
        if (app.entry)
            app.entry.execute();
    }

    // ---- Window ------------------------------------------------------------
    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    anchors {
        left: true
        bottom: true
        right: true
    }
    implicitHeight: Theme.taskbarHeight
    exclusiveZone: Theme.taskbarHeight
    color: "transparent"
    WlrLayershell.namespace: "win11-taskbar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        id: mica
        anchors.fill: parent
        color: Theme.mica

        // A hairline highlight along the top edge, as on the Windows 11 bar.
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }
            height: 1
            color: Theme.border
        }

        // ---- Center: Start + search + running apps -------------------------
        // Children of a Row are otherwise pinned to its top, which is what
        // pushed the search pill up; every item is explicitly centered now.
        Row {
            id: centerGroup
            anchors.centerIn: parent
            spacing: 6

            // Start button with the Windows 11 logo.
            Item {
                id: startButton
                anchors.verticalCenter: parent.verticalCenter
                width: 44
                height: 40

                Rectangle {
                    anchors.centerIn: parent
                    width: 40
                    height: 36
                    radius: Theme.radiusButton
                    color: startMouse.containsMouse ? Theme.hover : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animFast
                        }
                    }

                    AppIcon {
                        anchors.centerIn: parent
                        iconSize: 26
                        iconName: "asset:windows.svg"
                    }
                }

                MouseArea {
                    id: startMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.startMenuRequested()
                }
            }

            // Search box: a pill, right of the Start button, that widens and
            // picks up the accent border on hover.
            Rectangle {
                id: searchBox
                anchors.verticalCenter: parent.verticalCenter
                width: searchMouse.containsMouse ? 264 : 250
                height: Theme.searchHeight
                radius: height / 2
                color: searchMouse.containsMouse ? Theme.cardHover : Theme.card
                border.width: 1
                border.color: searchMouse.containsMouse ? Theme.accent : Theme.border

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.animNormal
                        easing.type: Easing.OutCubic
                    }
                }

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

                Row {
                    anchors {
                        left: parent.left
                        leftMargin: 13
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 9

                    AppIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconSize: 17
                        iconName: "asset:win11/search.svg"
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Search"
                        color: searchMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                // Time of day picture, inside the right end of the pill. The
                // art is transparent and free-shaped (nothing touches its
                // edges), so no box shows. It keeps clear of the pill border.
                Image {
                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        rightMargin: 10
                    }
                    width: 64
                    height: 30
                    source: Quickshell.shellPath("assets/scenes/" + root.sceneName + ".svg")
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    sourceSize: Qt.size(192, 90)
                }

                MouseArea {
                    id: searchMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.startMenuRequested()
                }
            }

            Repeater {
                model: root.taskModel

                delegate: Item {
                    id: appButton
                    required property var modelData

                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.taskbarButtonSize
                    height: 40

                    Rectangle {
                        id: appHover
                        anchors.centerIn: parent
                        width: 40
                        height: 36
                        radius: Theme.radiusButton
                        color: appMouse.containsMouse ? Theme.hover : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animFast
                            }
                        }

                        AppIcon {
                            anchors.centerIn: parent
                            iconSize: Theme.taskbarIconSize
                            iconName: appButton.modelData.icon
                            fallbackText: appButton.modelData.label ? appButton.modelData.label.charAt(0).toUpperCase() : "?"
                        }
                    }

                    // Windows 11 indicator: short gray pill when open,
                    // wide accent pill when focused.
                    Rectangle {
                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            bottom: parent.bottom
                            bottomMargin: 1
                        }
                        height: Theme.indicatorHeight
                        radius: height / 2
                        color: appButton.modelData.focused ? Theme.accent : Theme.pillInactive
                        visible: appButton.modelData.count > 0
                        width: appButton.modelData.focused ? Theme.indicatorWidthFocused : Theme.indicatorWidthOpen

                        Behavior on width {
                            NumberAnimation {
                                duration: Theme.animNormal
                                easing.type: Easing.OutCubic
                            }
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.animNormal
                            }
                        }
                    }

                    MouseArea {
                        id: appMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        onClicked: root.activateApp(appButton.modelData)
                    }
                }
            }
        }

        // ---- Right: status pill, hidden icons, clock, notifications --------
        Row {
            id: rightGroup
            anchors {
                right: parent.right
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }
            spacing: 4

            // Volume / network / battery: no pill, no border, no percentage —
            // exactly like the Windows 11 tray. The percentage lives in Quick
            // Settings (click here to open it).
            Item {
                id: statusArea
                anchors.verticalCenter: parent.verticalCenter
                width: statusRow.implicitWidth + 10
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusButton
                    color: statusMouse.containsMouse ? Theme.hover : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animFast
                        }
                    }
                }

                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 9

                    AppIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconSize: Theme.statusIconSize
                        iconName: root.volumeAsset
                    }

                    // A pinch smaller than the other status glyphs: the Wi-Fi
                    // art fills its square more than the speaker or battery.
                    AppIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        iconSize: Theme.statusIconSize - 2
                        iconName: root.networkAsset
                    }

                    // The battery is drawn with an outline plus a level fill,
                    // so it stays crisp without the fake-bold copy pass. While
                    // it charges, a pink bolt pulses inside it.
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.statusIconSize
                        height: Theme.statusIconSize
                        visible: root.batteryPresent

                        AppIcon {
                            anchors.fill: parent
                            iconSize: Theme.statusIconSize
                            iconName: "asset:win11/" + root.batteryAsset
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 9
                            height: 9
                            visible: root.charging
                            source: Quickshell.shellPath("assets/win11/bolt.svg")
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            sourceSize: Qt.size(36, 36)

                            SequentialAnimation on opacity {
                                running: root.charging
                                loops: Animation.Infinite
                                NumberAnimation {
                                    to: 0.4
                                    duration: 850
                                    easing.type: Easing.InOutSine
                                }
                                NumberAnimation {
                                    to: 1.0
                                    duration: 850
                                    easing.type: Easing.InOutSine
                                }
                            }
                        }
                    }
                }

                MouseArea {
                    id: statusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.quickSettingsRequested()
                }
            }

            // Hidden icons (systray) chevron: the tray lives in a flyout, as on
            // Windows 11 where most icons hide behind "^".
            Item {
                id: trayChevron
                anchors.verticalCenter: parent.verticalCenter
                width: 26
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusButton
                    color: chevronMouse.containsMouse || root.hiddenItemsOpen ? Theme.hover : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animFast
                        }
                    }
                }

                AppIcon {
                    anchors.centerIn: parent
                    iconSize: 13
                    iconName: "asset:win11/chevron-left.svg"
                    rotation: 90
                }

                MouseArea {
                    id: chevronMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.hiddenItemsRequested()
                }
            }

            // Clock (a QtObject, so it is not anchored itself). Time only.
            SystemClock {
                id: systemClock
                enabled: true
                precision: SystemClock.Minutes
            }

            // Time on top, date under it, both at the same size.
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Text {
                    id: timeText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(systemClock.date, "h:mm AP")
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeClock
                    font.weight: Font.Medium
                    lineHeightMode: Text.FixedHeight
                    lineHeight: 15
                }

                Text {
                    id: dateText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(systemClock.date, "M/d/yyyy")
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeClock
                    font.weight: Font.Medium
                    lineHeightMode: Text.FixedHeight
                    lineHeight: 15
                }
            }

            // Notification bell, last so it sits in the far right corner.
            Item {
                id: bellButton
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusButton
                    color: bellMouse.containsMouse ? Theme.hover : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.animFast
                        }
                    }

                    // Pink bell while a notification is waiting, grey when
                    // there is nothing new.
                    AppIcon {
                        anchors.centerIn: parent
                        iconSize: Theme.statusIconSize
                        iconName: root.notificationCount > 0 ? "asset:win11/bell-accent.svg" : "asset:win11/bell.svg"
                    }

                    Rectangle {
                        visible: root.notificationCount > 0
                        anchors {
                            top: parent.top
                            right: parent.right
                            topMargin: 3
                            rightMargin: 3
                        }
                        width: 6
                        height: 6
                        radius: 3
                        color: Theme.accent
                    }
                }

                MouseArea {
                    id: bellMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.notificationsRequested()
                }
            }
        }
    }
}
