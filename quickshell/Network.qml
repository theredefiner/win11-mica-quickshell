pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Live Wi-Fi / Ethernet / Bluetooth state, read from scripts/net.sh (iwctl and
// bluetoothctl). The bar uses it for the status glyph, Quick Settings for the
// tile subtitles, so both stay in step.
QtObject {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/net.sh")

    // "wifi", "ethernet" or "none": what currently carries the connection.
    property string type: "none"
    property string iface: ""
    property bool wifiOn: false
    property string wifiState: "off"
    property string ssid: ""
    property int strength: 0
    property bool ethUp: false
    property string ethIface: ""
    property bool bluetoothOn: false
    property string bluetoothDevice: ""
    property bool ready: false

    function apply(text) {
        const values = {};
        const lines = text.split("\n");
        for (let i = 0; i < lines.length; i++) {
            const eq = lines[i].indexOf("=");
            if (eq > 0)
                values[lines[i].substring(0, eq)] = lines[i].substring(eq + 1);
        }
        root.type = values["type"] !== undefined ? values["type"] : "none";
        root.iface = values["iface"] || "";
        root.wifiOn = values["wifi_on"] === "1";
        root.wifiState = values["wifi_state"] || "off";
        root.ssid = values["ssid"] || "";
        root.strength = parseInt(values["strength"]) || 0;
        root.ethUp = values["eth_up"] === "1";
        root.ethIface = values["eth_iface"] || "";
        root.bluetoothOn = values["bt_on"] === "1";
        root.bluetoothDevice = values["bt_device"] || "";
        root.ready = true;
    }

    function refresh() {
        if (!status.running)
            status.running = true;
    }

    // The glyph loses an arc as the signal drops, like the Windows one. The
    // four files are drawn in the same thick style as the supplied art, so the
    // tray keeps one look at every level.
    function signalIcon(percent) {
        if (percent >= 75)
            return "asset:win11/wifi-signal-3.svg";
        if (percent >= 50)
            return "asset:win11/wifi-signal-2.svg";
        if (percent >= 25)
            return "asset:win11/wifi-signal-1.svg";
        return "asset:win11/wifi-signal-0.svg";
    }

    // ---- Live signal -----------------------------------------------------
    // /proc/net/wireless holds the current level of every wireless interface
    // and the kernel updates it as beacons arrive. Reading it is free, so the
    // percentage can follow the signal every second instead of every poll.
    // "wlan0: 0000   32.  -78.  -256 ..." -> link level is the fourth field.
    property var recentLevels: []

    function applySignal(line) {
        if (root.iface === "" || line.indexOf(root.iface + ":") !== 0)
            return;

        const fields = line.split(/[:\s]+/);
        const levelText = fields.length > 3 ? fields[3] : "";
        const level = parseFloat(levelText);
        if (!isFinite(level) || level <= -256)
            return;

        const percent = Math.max(0, Math.min(100, Math.round((level + 100) * 2)));
        // A three sample average: the raw level jitters a few points per dB and
        // an unsteady number is harder to read than a steady one.
        const next = root.recentLevels.concat([percent]).slice(-3);
        root.recentLevels = next;
        let sum = 0;
        for (let i = 0; i < next.length; i++)
            sum += next[i];
        root.strength = Math.round(sum / next.length);
    }

    // procfs has no change notification and FileView skips a re-read when the
    // text looks the same, so one long-lived reader prints the file once a
    // second and the lines are parsed as they arrive.
    property Process signalReader: Process {
        command: ["bash", "-c", "while :; do cat /proc/net/wireless 2>/dev/null; sleep 1; done"]
        running: true

        stdout: SplitParser {
            onRead: function (line) {
                root.applySignal(line);
            }
        }
    }

    // One short-lived iwctl/bluetoothctl call per poll; the four seconds keep
    // the bar honest without waking anything up.
    property Process status: Process {
        command: ["bash", root.script, "status"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: root.apply(text)
        }
    }

    property Timer poll: Timer {
        interval: 4000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }
}
