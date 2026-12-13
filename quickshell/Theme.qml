pragma Singleton

import QtQuick
import Quickshell

// Windows 11 "Pink Mica" design tokens, light and dark.
// Kept in one place so every surface of the shell stays consistent.
QtObject {
    id: theme

    // ---- Theme ------------------------------------------------------------
    // One switch for the whole shell: the GTK side is handled by
    // scripts/darkmode.sh, this flag repaints the bar and every flyout.
    property bool dark: false

    function setDark(value) {
        if (theme.dark === value)
            return;
        theme.dark = value;
        Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/darkmode.sh"), value ? "on" : "off"]);
    }

    // ---- Typography -------------------------------------------------------
    // Windows and the AUR package name the font differently:
    //   Windows:        "Segoe UI Variable" / "... Text" / "... Display"
    //   ttf-segoe-ui-variable (AUR):
    //                   "Segoe UI Variable Static Text" and friends
    // Qt asks for one exact family and does not alias the others, so pick the
    // first family this machine really has. Without this the text silently
    // fell back to a generic sans font.
    readonly property string fontFamily: {
        const wanted = [
            "Segoe UI Variable Static Text",
            "Segoe UI Variable Text",
            "Segoe UI Variable",
            "Segoe UI Variable Static Small",
            "Segoe UI",
            "Microsoft Sans Serif"
        ];
        let available = [];
        try {
            available = Qt.fontFamilies();
        } catch (error) {
            available = [];
        }
        for (let i = 0; i < wanted.length; i++) {
            if (available.indexOf(wanted[i]) !== -1) {
                console.log("win11-rice: using font " + wanted[i]);
                return wanted[i];
            }
        }
        console.log("win11-rice: no Segoe font found, using Segoe UI Variable name anyway");
        return "Segoe UI Variable";
    }
    readonly property string fontFallback: "Microsoft Sans Serif"
    // Kept for reference: Qt takes a single family, fontconfig does the rest.
    readonly property var fontFamilies: ["Segoe UI Variable", "Segoe UI", "Microsoft Sans Serif", "sans-serif"]

    readonly property int fontSizeCaption: 11
    readonly property int fontSizeSmall: 12
    readonly property int fontSizeBody: 13
    readonly property int fontSizeSubtitle: 15
    readonly property int fontSizeTitle: 20
    readonly property int fontSizeClock: 13

    // ---- Colors -----------------------------------------------------------
    // The surfaces are deliberately translucent: Hyprland blurs the layers
    // behind them (see the layer rules in the README), so the desktop shows
    // through as soft pink mica. Dark mode keeps the same pink accent on a
    // near-black mica, like Windows 11 dark.
    // Around two thirds opaque: the blurred desktop reads through every surface,
    // which is what makes mica look like mica. Hyprland blurs the layer behind
    // it (see the layer rules in the README), so text stays readable.
    readonly property color mica: theme.dark ? "#8c1c151d" : "#8cf9eaf2"          // taskbar / shell backdrop
    readonly property color micaBright: theme.dark ? "#d9221a23" : "#d9fdf5f9"    // toasts, lifted mica
    // Cards sit on top of the mica and are a little more solid, so a tile reads
    // as lifted glass instead of a hole in the panel.
    readonly property color card: theme.dark ? "#9e2a242d" : "#9effffff"          // elevated card
    readonly property color cardHover: theme.dark ? "#c7332c35" : "#c7ffffff"
    readonly property color border: theme.dark ? "#33f2eaf0" : "#1f1a1517"        // subtle 1px border
    readonly property color accent: "#e8558c"                                     // Win11 pink accent
    readonly property color accentDim: "#33e8558c"
    readonly property color textPrimary: theme.dark ? "#f7f2f4" : "#1a1517"
    readonly property color textSecondary: theme.dark ? "#a6f7f2f4" : "#991a1517"
    readonly property color textDisabled: theme.dark ? "#66f7f2f4" : "#661a1517"
    readonly property color hover: theme.dark ? "#14ffffff" : "#14000000"
    readonly property color pressed: theme.dark ? "#0dffffff" : "#0d000000"
    readonly property color pillInactive: theme.dark ? "#59f7f2f4" : "#4d1a1517"
    readonly property color accentText: "#ffffff"

    // ---- Radii ------------------------------------------------------------
    readonly property int radiusTaskbar: 0
    readonly property int radiusPopup: 12
    readonly property int radiusButton: 6

    // ---- Metrics ----------------------------------------------------------
    readonly property int taskbarHeight: 48
    // Windows 11 "medium" taskbar icons, a little larger on request
    readonly property int taskbarIconSize: 28
    readonly property int taskbarButtonSize: 44
    // Tray / status glyphs (also medium)
    readonly property int trayIconSize: 22
    readonly property int statusIconSize: 22
    readonly property int searchHeight: 34
    readonly property int indicatorHeight: 3
    readonly property int indicatorWidthOpen: 6
    readonly property int indicatorWidthFocused: 16
    readonly property int popupGap: 8
    // Distance from the screen edge to the bottom of every flyout. shell.qml
    // corrects it to sit right above the taskbar when another bar (or a
    // different screen layout) pushes the taskbar up off the bottom edge.
    property int popupBottom: 56
    readonly property int startMenuWidth: 620
    readonly property int startMenuHeight: 600
    readonly property int quickSettingsWidth: 360

    // ---- Motion -----------------------------------------------------------
    readonly property int animFast: 120
    readonly property int animNormal: 180
    // Flyout slide: the whole card rises from the taskbar edge over this time.
    // Every flyout keeps its surface mapped for this long after closing, so the
    // slide down is seen to the end. The close timers read the same value.
    readonly property int animPopup: 280
}
