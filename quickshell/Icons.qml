pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Qt resolves icon names through the *current* icon theme, and a bare Hyprland
// session has no platform theme, so QIcon falls back to a nearly empty "hicolor"
// and every lookup returns "". This singleton sidesteps Qt entirely: scripts/
// iconindex.sh indexes the icon files actually installed on the machine
// (Papirus, Adwaita, hicolor, ~/.local/share/icons, /usr/share/pixmaps) and
// caches the result in $XDG_CACHE_HOME, so start-up is instant after the first
// run. Ship-owned Windows 11 icons live in assets/ and are addressed with the
// "asset:" prefix, e.g. "asset:bell.svg".
QtObject {
    id: root

    property var index: ({})
    property bool ready: false

    function build(text) {
        const next = ({});
        const lines = text.split("\n");
        let count = 0;

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (line.length < 3)
                continue;

            const tab = line.indexOf("\t");
            if (tab < 1)
                continue;

            next[line.substring(0, tab)] = line.substring(tab + 1);
            count++;
        }

        root.index = next;
        root.ready = true;
        console.log("win11-rice: indexed " + count + " icon names");
    }

    // Bundled Windows 11 icons (assets/win11 or assets/).
    function asset(name) {
        if (!name)
            return "";
        return "file://" + Quickshell.shellPath("assets/" + name);
    }

    // Accepts an icon name ("kitty"), an absolute path, a bundled asset
    // ("asset:win11/bell.svg") or a name with an extension. A fallback may be
    // chained with a pipe, e.g. "audio-volume-high|asset:win11/volume-high.svg",
    // so a name the installed theme does not ship still draws something.
    // Returns "" when nothing matches, so callers can fall back.
    function url(name) {
        if (!name)
            return "";

        const raw = "" + name;
        if (raw.slice(0, 6) === "asset:")
            return root.asset(raw.slice(6));

        // An already-resolved file URL (the tray builds Papirus paths this way).
        if (raw.slice(0, 7) === "file://")
            return raw;

        if (raw.charAt(0) === "/")
            return "file://" + raw;

        const index = root.index;
        let hit = index[raw];

        if (!hit && raw.indexOf(".") !== -1)
            hit = index[raw.replace(/\.[a-zA-Z]+$/, "")];

        if (!hit)
            hit = index[raw.toLowerCase()];

        if (!hit && raw.slice(-9) === "-symbolic")
            hit = index[raw.slice(0, -9)];

        if (!hit)
            hit = index[raw + "-symbolic"];

        if (hit)
            return "file://" + hit;

        // Last resort: whatever Qt itself can resolve, then the chained
        // fallback in "name|fallback".
        const qt = Quickshell.iconPath(raw, true);
        if (qt !== "")
            return qt;

        const pipe = raw.indexOf("|");
        if (pipe > 0)
            return root.url(raw.substring(pipe + 1));

        return "";
    }
}
