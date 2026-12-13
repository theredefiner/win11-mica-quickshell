import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs

// Windows 11 style Quick Settings flyout, anchored above the tray pill.
// Wi-Fi and Bluetooth are real controllers here: the tile toggles the radio,
// the chevron opens the list and a click connects through iwctl/bluetoothctl
// (see scripts/net.sh). The last tile switches the whole desktop to dark mode.
PanelWindow {
    id: root

    property bool opened: false
    signal dismissed()

    property bool nightLight: false

    // ---- Audio ------------------------------------------------------------
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property real volume: sink?.audio?.volume ?? 0

    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    // The bundled glyphs only. An icon-theme name first ("audio-volume-high|…")
    // won the lookup and drew the theme's dark glyph, which is invisible on the
    // dark card, and it had no white copy to swap in.
    readonly property string volumeIcon: {
        if (!root.sink || !root.sink.audio || root.muted || root.volume <= 0.001)
            return "asset:win11/volume-muted.svg";
        if (root.volume < 0.34)
            return "asset:win11/volume-low.svg";
        if (root.volume < 0.67)
            return "asset:win11/volume-medium.svg";
        return "asset:win11/volume-high.svg";
    }

    function setVolume(value) {
        const clamped = Math.max(0, Math.min(1, value));
        if (root.sink && root.sink.audio) {
            root.sink.audio.muted = false;
            root.sink.audio.volume = clamped;
        }
    }

    function toggleMute() {
        if (root.sink && root.sink.audio)
            root.sink.audio.muted = !root.sink.audio.muted;
    }

    // ---- Battery ----------------------------------------------------------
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

    // ---- Wi-Fi / Bluetooth panels ----------------------------------------
    readonly property bool wifiOpen: root.wifiPanelOpen
    readonly property bool bluetoothOpen: root.bluetoothPanelOpen
    property bool wifiPanelOpen: false
    property bool bluetoothPanelOpen: false

    property var wifiNetworks: []
    property var bluetoothDevices: []
    property string pendingSsid: ""
    property bool wifiScanning: false
    property bool bluetoothScanning: false
    property bool busy: false
    property string actionError: ""

    readonly property string wifiSubtitle: {
        if (Net.type === "ethernet")
            return "Ethernet";
        if (!Net.wifiOn)
            return "Off";
        if (Net.ssid !== "")
            return Net.ssid + " · " + Net.strength + "%";
        return "Not connected";
    }

    readonly property string bluetoothSubtitle: {
        if (!Net.bluetoothOn)
            return "Off";
        if (Net.bluetoothDevice !== "")
            return Net.bluetoothDevice;
        return "On";
    }

    function parseWifi(text) {
        const list = [];
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const f = lines[i].split("\t");
            if (f.length < 5 || f[0] === "")
                continue;
            list.push({
                name: f[0],
                signal: parseInt(f[1]) || 0,
                security: f[2],
                saved: f[3] === "1",
                current: f[4] === "1"
            });
        }
        return list;
    }

    function parseBluetooth(text) {
        const list = [];
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const f = lines[i].split("\t");
            if (f.length < 4 || f[0] === "")
                continue;
            list.push({
                mac: f[0],
                name: f[1],
                paired: f[2] === "1",
                connected: f[3] === "1"
            });
        }
        return list;
    }

    function loadWifi() {
        if (!wifiList.running)
            wifiList.running = true;
    }

    function loadBluetooth() {
        if (!bluetoothList.running)
            bluetoothList.running = true;
    }

    // One process for every action keeps the error text in one place.
    function runAction(argv, followUp) {
        if (action.running)
            return;
        root.actionError = "";
        root.busy = true;
        action.argv = argv;
        action.followUp = followUp;
        action.running = true;
    }

    function toggleWifi() {
        root.wifiNetworks = [];
        root.pendingSsid = "";
        root.runAction(["wifi-power", Net.wifiOn ? "off" : "on"], "wifi");
    }

    function toggleBluetooth() {
        root.bluetoothDevices = [];
        root.runAction(["bt-power", Net.bluetoothOn ? "off" : "on"], "bt");
    }

    function toggleWifiPanel() {
        root.wifiPanelOpen = !root.wifiPanelOpen;
        if (root.wifiPanelOpen) {
            root.bluetoothPanelOpen = false;
            root.loadWifi();
            if (Net.wifiOn)
                wifiScan.running = true;
        }
    }

    function toggleBluetoothPanel() {
        root.bluetoothPanelOpen = !root.bluetoothPanelOpen;
        if (root.bluetoothPanelOpen) {
            root.wifiPanelOpen = false;
            root.loadBluetooth();
            if (Net.bluetoothOn)
                bluetoothScan.running = true;
        }
    }

    // A saved network connects straight away; a new protected one asks for the
    // password first (the field under the list).
    function selectNetwork(network) {
        if (network.current) {
            root.pendingSsid = "";
            return;
        }
        if (network.security !== "open" && !network.saved) {
            root.pendingSsid = network.name;
            return;
        }
        root.pendingSsid = "";
        root.runAction(["wifi-connect", network.name], "wifi");
    }

    function connectWithPassword(password) {
        if (root.pendingSsid === "")
            return;
        root.runAction(["wifi-connect", root.pendingSsid, password], "wifi");
    }

    function toggleDevice(device) {
        root.runAction(["bt-connect", device.mac], "bt");
    }

    function toggleNightLight() {
        root.nightLight = !root.nightLight;
        if (root.nightLight)
            Quickshell.execDetached(["hyprsunset", "-t", "3500"]);
        else
            Quickshell.execDetached(["pkill", "-x", "hyprsunset"]);
    }

    Process {
        id: wifiList
        command: ["bash", Net.script, "wifi-list"]

        stdout: StdioCollector {
            onStreamFinished: root.wifiNetworks = root.parseWifi(text)
        }
    }

    Process {
        id: bluetoothList
        command: ["bash", Net.script, "bt-list"]

        stdout: StdioCollector {
            onStreamFinished: root.bluetoothDevices = root.parseBluetooth(text)
        }
    }

    Process {
        id: wifiScan
        command: ["bash", Net.script, "wifi-scan"]
        onStarted: root.wifiScanning = true

        onExited: {
            root.wifiScanning = false;
            wifiFollowUp.restart();
        }
    }

    Process {
        id: bluetoothScan
        command: ["bash", Net.script, "bt-scan"]
        onStarted: root.bluetoothScanning = true

        onExited: {
            root.bluetoothScanning = false;
            bluetoothFollowUp.restart();
        }
    }

    Process {
        id: action
        property var argv: []
        property string followUp: ""
        command: ["bash", Net.script].concat(argv)

        stdout: StdioCollector {
            id: actionOut
        }
        stderr: StdioCollector {
            id: actionErr
        }

        onExited: function (code) {
            root.busy = false;
            const message = actionErr.text.trim() !== "" ? actionErr.text.trim() : actionOut.text.trim();
            root.actionError = code === 0 ? "" : (message !== "" ? message : "Command failed (" + code + ")");
            if (code === 0 && action.followUp === "wifi")
                root.pendingSsid = "";
            if (action.followUp === "wifi")
                wifiFollowUp.restart();
            else if (action.followUp === "bt")
                bluetoothFollowUp.restart();
            Net.refresh();
        }
    }

    Timer {
        id: wifiFollowUp
        interval: 2200
        onTriggered: {
            root.loadWifi();
            Net.refresh();
        }
    }

    Timer {
        id: bluetoothFollowUp
        interval: 2500
        onTriggered: root.loadBluetooth();
    }

    // While the Bluetooth list is open, keep it fresh so discovered devices
    // appear during a scan.
    Timer {
        interval: 2500
        repeat: true
        running: root.opened && root.bluetoothPanelOpen
        onTriggered: root.loadBluetooth()
    }

    Timer {
        id: passwordFocus
        interval: 60
        onTriggered: passwordField.forceActiveFocus()
    }

    onPendingSsidChanged: {
        if (root.pendingSsid !== "")
            passwordFocus.restart();
    }

    // ---- Flyout animation -------------------------------------------------
    // The surface stays mapped for one animation while the card slides out.
    property bool shown: false

    onOpenedChanged: {
        if (opened) {
            shown = true;
            closeTimer.stop();
            Net.refresh();
        } else if (shown) {
            closeTimer.restart();
            root.wifiPanelOpen = false;
            root.bluetoothPanelOpen = false;
            root.pendingSsid = "";
            root.actionError = "";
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
    implicitWidth: Theme.quickSettingsWidth
    // The card grows when a device list opens; the window follows it.
    implicitHeight: content.implicitHeight + 32
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "win11-quicksettings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    // DismissCatcher (shell.qml) closes this flyout. A HyprlandFocusGrab here
    // would take the outside click before the catcher could see it.

    // ---------------------------------------------------------------------
    // A Quick Settings tile: icon, name, one line of state, optional chevron.
    // ---------------------------------------------------------------------
    component ToggleTile: Rectangle {
        id: tile

        property string title
        property string subtitle
        property string iconName
        property string fallbackIcon: "?"
        property bool active: false
        property bool expandable: false
        property bool expanded: false
        property int iconSize: 22
        signal toggled()
        signal expandToggled()

        height: 64
        radius: Theme.radiusButton
        color: tile.active ? Theme.accentDim : Theme.card
        border.width: 1
        border.color: tile.active ? Theme.accent : Theme.border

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
                leftMargin: 12
                verticalCenter: parent.verticalCenter
            }
            spacing: 10

            AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                iconSize: tile.iconSize
                iconName: tile.iconName
                fallbackText: tile.fallbackIcon
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: tile.width - (tile.expandable ? 76 : 50)
                spacing: 2

                Text {
                    width: parent.width
                    text: tile.title
                    color: tile.active ? Theme.textPrimary : Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeCaption
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    text: tile.subtitle
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: tile.toggled()
        }

        Item {
            visible: tile.expandable
            width: 22
            height: 22
            anchors {
                right: parent.right
                rightMargin: 8
                verticalCenter: parent.verticalCenter
            }

            AppIcon {
                anchors.centerIn: parent
                iconSize: 11
                iconName: "asset:win11/chevron-left.svg"
                rotation: tile.expanded ? -90 : 90
            }

            MouseArea {
                anchors.fill: parent
                onClicked: tile.expandToggled()
            }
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

        Column {
            id: content
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 16
            }
            spacing: 14

            // ---- Tiles ----------------------------------------------------
            Grid {
                width: parent.width
                columns: 2
                spacing: 8

                ToggleTile {
                    width: (content.width - 8) / 2
                    title: "Wi-Fi"
                    subtitle: root.wifiSubtitle
                    iconSize: 20
                    iconName: Net.type === "ethernet"
                        ? "asset:win11/wired.svg"
                        : (!Net.wifiOn
                            ? "asset:win11/wifi-off.png"
                            : (Net.wifiState === "connected"
                                ? Net.signalIcon(Net.strength)
                                : "asset:win11/wifi-signal-0.svg"))
                    fallbackIcon: "W"
                    active: Net.wifiOn || Net.type === "ethernet"
                    expandable: true
                    expanded: root.wifiPanelOpen
                    onToggled: root.toggleWifi()
                    onExpandToggled: root.toggleWifiPanel()
                }

                ToggleTile {
                    width: (content.width - 8) / 2
                    title: "Bluetooth"
                    subtitle: root.bluetoothSubtitle
                    iconName: Net.bluetoothOn
                        ? "asset:win11/bluetooth.svg"
                        : "asset:win11/bluetooth-off.svg"
                    fallbackIcon: "B"
                    active: Net.bluetoothOn
                    expandable: true
                    expanded: root.bluetoothPanelOpen
                    onToggled: root.toggleBluetooth()
                    onExpandToggled: root.toggleBluetoothPanel()
                }

                ToggleTile {
                    width: (content.width - 8) / 2
                    title: "Dark mode"
                    subtitle: Theme.dark ? "On" : "Off"
                    iconName: "asset:win11/moon.svg"
                    fallbackIcon: "D"
                    active: Theme.dark
                    onToggled: Theme.setDark(!Theme.dark)
                }

                ToggleTile {
                    width: (content.width - 8) / 2
                    title: "Night light"
                    subtitle: root.nightLight ? "On" : "Off"
                    iconName: "asset:win11/night-light.png"
                    fallbackIcon: "N"
                    active: root.nightLight
                    onToggled: root.toggleNightLight()
                }
            }

            // ---- Wi-Fi and Bluetooth lists --------------------------------
            // One wrapper: the two panels never show at the same time, and a
            // closed panel must not leave a gap behind.
            Item {
                width: parent.width
                height: root.wifiPanelOpen
                    ? wifiPanel.height
                    : (root.bluetoothPanelOpen ? bluetoothPanel.height : 0)
                visible: height > 0

                Rectangle {
                    id: wifiPanel
                    visible: root.wifiPanelOpen
                    width: parent.width
                    height: wifiColumn.implicitHeight + 16
                    clip: true


                    radius: Theme.radiusButton
                    color: Theme.card
                    border.width: 1
                    border.color: Theme.border

                    Column {
                        id: wifiColumn
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 8
                        }
                        spacing: 4

                        Row {
                            width: parent.width
                            spacing: 8

                            Text {
                                id: wifiTitle
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Wi-Fi networks"
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            Item {
                                width: Math.max(0, parent.width - wifiTitle.width - scanButton.width - 8)
                                height: 1
                            }

                            Rectangle {
                                id: scanButton
                                width: 52
                                height: 22
                                radius: 4
                                color: scanMouse.containsMouse ? Theme.cardHover : "transparent"
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.wifiScanning ? "Scan…" : "Scan"
                                    color: root.wifiScanning ? Theme.textSecondary : Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }

                                MouseArea {
                                    id: scanMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !root.wifiScanning && Net.wifiOn
                                    onClicked: wifiScan.running = true
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            visible: root.actionError !== ""
                            text: root.actionError
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }

                        ListView {
                            id: wifiListView
                            width: parent.width
                            height: Math.min(contentHeight, 4 * 30)
                            model: root.wifiNetworks
                            clip: true
                            interactive: contentHeight > height
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: wifiRow
                                required property var modelData

                                width: wifiListView.width
                                height: 30
                                radius: 4
                                color: wifiRowMouse.containsMouse ? Theme.hover : "transparent"

                                AppIcon {
                                    anchors {
                                        left: parent.left
                                        leftMargin: 7
                                        verticalCenter: parent.verticalCenter
                                    }
                                    iconSize: 16
                                    iconName: Net.signalIcon(wifiRow.modelData.current ? Net.strength : wifiRow.modelData.signal)
                                }

                                Text {
                                    anchors {
                                        left: parent.left
                                        leftMargin: 31
                                        right: wifiStatus.left
                                        rightMargin: 6
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: wifiRow.modelData.name
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    elide: Text.ElideRight
                                }

                                Row {
                                    id: wifiStatus
                                    anchors {
                                        right: parent.right
                                        rightMargin: 8
                                        verticalCenter: parent.verticalCenter
                                    }
                                    spacing: 5

                                    // The stars from iwctl are coarse (four steps),
                                    // so the connected row shows the real RSSI
                                    // reading the bar uses.
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: (wifiRow.modelData.current ? Net.strength : wifiRow.modelData.signal) + "%"
                                        color: wifiRow.modelData.current ? Theme.accent : Theme.textSecondary
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: wifiRow.modelData.current
                                        text: "Connected"
                                        color: Theme.accent
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                    }

                                    AppIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !wifiRow.modelData.current
                                            && !wifiRow.modelData.saved
                                            && wifiRow.modelData.security !== "open"
                                        iconSize: 12
                                        iconName: "asset:win11/lock.svg"
                                    }
                                }

                                MouseArea {
                                    id: wifiRowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.selectNetwork(wifiRow.modelData)
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            visible: wifiListView.height === 0
                            text: Net.wifiOn ? "No networks found" : "Wi-Fi is off"
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }

                        // Password field for a protected network that is not
                        // saved yet: Enter or Connect joins it.
                        Rectangle {
                            width: parent.width
                            height: root.pendingSsid !== "" ? 28 : 0
                            visible: root.pendingSsid !== ""
                            radius: 4
                            color: Theme.micaBright
                            border.width: 1
                            border.color: Theme.accent

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 8
                                    right: connectButton.left
                                    rightMargin: 6
                                    verticalCenter: parent.verticalCenter
                                }
                                visible: passwordField.text.length === 0
                                text: "Password for " + root.pendingSsid
                                color: Theme.textDisabled
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }

                            TextInput {
                                id: passwordField
                                anchors {
                                    left: parent.left
                                    leftMargin: 8
                                    right: connectButton.left
                                    rightMargin: 6
                                    verticalCenter: parent.verticalCenter
                                }
                                height: 20
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                selectionColor: Theme.accent
                                selectedTextColor: Theme.accentText
                                clip: true

                                onAccepted: root.connectWithPassword(text)
                                Keys.onEscapePressed: root.pendingSsid = ""
                                onVisibleChanged: {
                                    if (!visible)
                                        text = "";
                                }
                            }

                            Rectangle {
                                id: connectButton
                                anchors {
                                    right: parent.right
                                    rightMargin: 4
                                    verticalCenter: parent.verticalCenter
                                }
                                width: 58
                                height: 20
                                radius: 4
                                color: connectMouse.containsMouse ? Theme.accent : Theme.accentDim

                                Text {
                                    anchors.centerIn: parent
                                    text: "Connect"
                                    color: connectMouse.containsMouse ? Theme.accentText : Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.weight: Font.Medium
                                }

                                MouseArea {
                                    id: connectMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.connectWithPassword(passwordField.text)
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: 22
                            radius: 4
                            visible: root.pendingSsid === ""
                            color: disconnectMouse.containsMouse ? Theme.hover : "transparent"

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 7
                                    verticalCenter: parent.verticalCenter
                                }
                                text: "Turn Wi-Fi " + (Net.wifiOn ? "off" : "on")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }

                            MouseArea {
                                id: disconnectMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.toggleWifi()
                            }
                        }
                    }
                }

                Rectangle {
                    id: bluetoothPanel
                    visible: root.bluetoothPanelOpen
                    width: parent.width
                    height: bluetoothColumn.implicitHeight + 16
                    clip: true
                    radius: Theme.radiusButton
                    color: Theme.card
                    border.width: 1
                    border.color: Theme.border

                    Column {
                        id: bluetoothColumn
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 8
                        }
                        spacing: 4

                        Row {
                            width: parent.width
                            spacing: 8

                            Text {
                                id: bluetoothTitle
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Bluetooth devices"
                                color: Theme.textPrimary
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Font.Medium
                            }

                            Item {
                                width: Math.max(0, parent.width - bluetoothTitle.width - bluetoothScanButton.width - 8)
                                height: 1
                            }

                            Rectangle {
                                id: bluetoothScanButton
                                width: 52
                                height: 22
                                radius: 4
                                color: bluetoothScanMouse.containsMouse ? Theme.cardHover : "transparent"
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    anchors.centerIn: parent
                                    text: root.bluetoothScanning ? "Scan…" : "Scan"
                                    color: root.bluetoothScanning ? Theme.textSecondary : Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }

                                MouseArea {
                                    id: bluetoothScanMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !root.bluetoothScanning && Net.bluetoothOn
                                    onClicked: bluetoothScan.running = true
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            visible: root.actionError !== ""
                            text: root.actionError
                            color: Theme.accent
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }

                        ListView {
                            id: bluetoothListView
                            width: parent.width
                            height: Math.min(contentHeight, 4 * 30)
                            model: root.bluetoothDevices
                            clip: true
                            interactive: contentHeight > height
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: bluetoothRow
                                required property var modelData

                                width: bluetoothListView.width
                                height: 30
                                radius: 4
                                color: bluetoothRowMouse.containsMouse ? Theme.hover : "transparent"

                                AppIcon {
                                    anchors {
                                        left: parent.left
                                        leftMargin: 7
                                        verticalCenter: parent.verticalCenter
                                    }
                                    iconSize: 16
                                    iconName: bluetoothRow.modelData.connected
                                        ? "asset:win11/bluetooth.svg"
                                        : "asset:win11/bluetooth-off.svg"
                                }

                                Text {
                                    anchors {
                                        left: parent.left
                                        leftMargin: 31
                                        right: bluetoothStatus.left
                                        rightMargin: 6
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: bluetoothRow.modelData.name
                                    color: Theme.textPrimary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    elide: Text.ElideRight
                                }

                                Text {
                                    id: bluetoothStatus
                                    anchors {
                                        right: parent.right
                                        rightMargin: 8
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: bluetoothRow.modelData.connected
                                        ? "Connected"
                                        : (bluetoothRow.modelData.paired ? "Paired" : "Available")
                                    color: bluetoothRow.modelData.connected ? Theme.accent : Theme.textSecondary
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                }

                                MouseArea {
                                    id: bluetoothRowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.toggleDevice(bluetoothRow.modelData)
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            visible: bluetoothListView.height === 0
                            text: Net.bluetoothOn ? "No devices found" : "Bluetooth is off"
                            color: Theme.textSecondary
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                        }

                        Rectangle {
                            width: parent.width
                            height: 22
                            radius: 4
                            color: bluetoothPowerMouse.containsMouse ? Theme.hover : "transparent"

                            Text {
                                anchors {
                                    left: parent.left
                                    leftMargin: 7
                                    verticalCenter: parent.verticalCenter
                                }
                                text: "Turn Bluetooth " + (Net.bluetoothOn ? "off" : "on")
                                color: Theme.textSecondary
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }

                            MouseArea {
                                id: bluetoothPowerMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.toggleBluetooth()
                            }
                        }
                    }
                }
            }

            // ---- Volume ---------------------------------------------------
            Column {
                width: parent.width
                spacing: 6

                Row {
                    width: parent.width
                    spacing: 8

                    Item {
                        width: 20
                        height: 20

                        AppIcon {
                            anchors.fill: parent
                            iconSize: 20
                            iconName: root.volumeIcon
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.toggleMute()
                        }
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Volume"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeBody
                    }

                    Item {
                        width: parent.width - 200
                        height: 1
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(root.volume * 100) + "%"
                        color: Theme.textSecondary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }
                }

                Item {
                    id: volumeHit
                    width: parent.width
                    height: 24

                    Rectangle {
                        id: volumeTrack
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 4
                        radius: 2
                        color: Theme.hover

                        Rectangle {
                            width: volumeTrack.width * root.volume
                            height: parent.height
                            radius: parent.radius
                            color: Theme.accent
                        }

                        Rectangle {
                            x: Math.max(0, Math.min(volumeTrack.width - width, volumeTrack.width * root.volume - width / 2))
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12
                            height: 12
                            radius: 6
                            color: Theme.accent
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        function apply(mouseX) {
                            root.setVolume(mouseX / width);
                        }
                        onPressed: function (mouse) {
                            apply(mouse.x);
                        }
                        onPositionChanged: function (mouse) {
                            if (pressed)
                                apply(mouse.x);
                        }
                        onWheel: function (wheel) {
                            root.setVolume(root.volume + (wheel.angleDelta.y > 0 ? 0.02 : -0.02));
                        }
                    }
                }
            }

            // ---- Battery --------------------------------------------------
            // The taskbar tray itself stays clean (no percentage); the numbers
            // live here, which is how Windows 11 shows them too.
            Row {
                width: parent.width
                spacing: 8

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    visible: root.batteryPresent

                    AppIcon {
                        anchors.fill: parent
                        iconSize: 20
                        iconName: "asset:win11/" + root.batteryAsset
                    }

                    // Charging: a pink bolt sits in the battery and pulses.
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

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Battery"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody
                }

                // The percentage sits next to the icon and label, not pushed
                // to the far edge.
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.batteryPresent ? root.batteryPercent + "%" : "—"
                    color: Theme.textSecondary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }
}
