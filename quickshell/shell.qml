import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs

// Windows 11 "Dark Mica" quickshell rice.
// Run with: qs -p ~/.config/quickshell
ShellRoot {
    id: root

    property bool startMenuOpen: false
    property bool quickSettingsOpen: false
    property bool notificationsOpen: false
    property bool hiddenItemsOpen: false

    // Our own list of notifications. Quickshell only tracks notifications the
    // daemon marks persistent (expire_timeout 0, or resident), so almost every
    // normal notification would be dropped from trackedNotifications. Keeping
    // a plain list here makes the bell, the toast and the panel agree.
    property var notifications: []

    function addNotification(item) {
        const entry = {
            id: item.id,
            appName: item.appName ? item.appName : "Notification",
            appIcon: item.appIcon ? item.appIcon : "",
            summary: item.summary ? item.summary : "",
            body: item.body ? item.body : ""
        };
        const next = [entry];
        for (let i = 0; i < root.notifications.length && next.length < 30; i++)
            next.push(root.notifications[i]);
        root.notifications = next;
    }

    function removeNotification(id) {
        const kept = [];
        for (let i = 0; i < root.notifications.length; i++) {
            if (root.notifications[i].id !== id)
                kept.push(root.notifications[i]);
        }
        root.notifications = kept;
    }

    function clearNotifications() {
        root.notifications = [];
    }

    // ---- Dark mode ---------------------------------------------------------
    // scripts/darkmode.sh saves the state and switches the GTK side; the shell
    // reads it back at start-up so a restart keeps the look the user picked.
    Process {
        running: true
        command: ["bash", Quickshell.shellPath("scripts/darkmode.sh"), "get"]

        stdout: StdioCollector {
            onStreamFinished: Theme.dark = text.trim() === "on"
        }
    }

    // Icon names -> file paths, filled once from the installed icon themes.
    Process {
        running: true
        command: ["bash", Quickshell.shellPath("scripts/iconindex.sh")]

        stdout: StdioCollector {
            onStreamFinished: Icons.build(text)
        }
    }

    // Hyprland 0.55+ switched dispatchers to Lua when the compositor is
    // configured with hyprland.lua; the taskbar has to speak the right dialect
    // when it focuses or raises a window.
    property bool hyprlandLuaConfig: false

    Process {
        running: true
        command: ["bash", "-c", "test -f \"$HOME/.config/hypr/hyprland.lua\" && echo lua || echo hyprlang"]

        stdout: StdioCollector {
            onStreamFinished: root.hyprlandLuaConfig = text.trim() === "lua"
        }
    }

    // Flyouts are positioned relative to the screen edge, but another bar with
    // a bottom exclusive zone pushes this taskbar upwards. Ask Hyprland where
    // the taskbar layer actually ended up and offset the flyouts to match.
    readonly property real screenHeight: Quickshell.screens.length > 0 ? Quickshell.screens[0].height : 1080

    function alignFlyouts(text) {
        try {
            const data = JSON.parse(text);
            let y = -1;
            for (const monitorName in data) {
                const levels = data[monitorName].levels;
                for (const level in levels) {
                    const layers = levels[level];
                    for (let i = 0; i < layers.length; i++) {
                        if (layers[i].namespace === "win11-taskbar")
                            y = layers[i].y;
                    }
                }
            }
            console.log("win11-rice: taskbar layer y=" + y + " screenHeight=" + root.screenHeight);
            if (y < 0)
                return;
            Theme.popupBottom = Math.max(Theme.taskbarHeight, Math.round(root.screenHeight - y)) + Theme.popupGap;
            console.log("win11-rice: flyout bottom offset " + Theme.popupBottom);
        } catch (error) {
            console.log("win11-rice: layer probe failed: " + error);
        }
    }

    Process {
        id: taskbarGeometry
        running: true
        command: ["bash", "-c", "sleep 1; hyprctl layers -j"]

        stdout: StdioCollector {
            onStreamFinished: root.alignFlyouts(text)
        }
    }

    // ---- Toast -------------------------------------------------------------
    // A new notification slides in at the bottom right and plays a short chime.
    property var toastNotification: null
    property bool toastReveal: false

    function hideToast() {
        root.toastReveal = false;
        toastClearTimer.restart();
    }

    function announceNotification(item) {
        if (!item)
            return;
        // A plain copy of the fields: keeping the live Notification object in
        // the toast made the toast vanish as soon as that object changed.
        root.toastNotification = {
            appName: item.appName ? item.appName : "Notification",
            appIcon: item.appIcon ? item.appIcon : "",
            summary: item.summary ? item.summary : "",
            body: item.body ? item.body : ""
        };
        root.toastReveal = false;
        toastRevealTimer.restart();
        toastHideTimer.restart();

        const sound = Quickshell.shellPath("assets/sounds/notify.wav");
        Quickshell.execDetached(["bash", "-c", "paplay \"$0\" 2>/dev/null || pw-play \"$0\" 2>/dev/null", sound]);
    }

    Timer {
        id: toastRevealTimer
        interval: 30
        onTriggered: root.toastReveal = true
    }

    Timer {
        id: toastHideTimer
        interval: 6000
        onTriggered: root.hideToast()
    }

    Timer {
        id: toastClearTimer
        interval: 280
        onTriggered: root.toastNotification = null
    }

    // Receives desktop notifications; the panel lists the tracked ones.
    NotificationServer {
        id: notificationServer
        keepOnReload: true
        bodySupported: true
        actionsSupported: true

        onNotification: function (item) {
            root.addNotification(item);
            root.announceNotification(item);
        }
    }

    // ---- Flyout state ------------------------------------------------------
    // Only one flyout is open at a time. lastDismissedAt keeps the click that
    // closed a flyout from immediately reopening it (dismiss, then the same
    // click reaching the bar's button).
    property double lastDismissedAt: 0

    function closeAllPopups() {
        root.startMenuOpen = false;
        root.quickSettingsOpen = false;
        root.notificationsOpen = false;
        root.hiddenItemsOpen = false;
    }

    function dismissAll() {
        root.lastDismissedAt = Date.now();
        root.closeAllPopups();
    }

    // ---- Control from outside -----------------------------------------------
    // The installer binds the Windows key to this, so SUPER opens the Start
    // menu the way it does on Windows. Call it with:
    //   qs ipc call win11rice toggleStartMenu
    IpcHandler {
        target: "win11rice"

        function toggleStartMenu(): void {
            root.toggle("startMenuOpen");
        }

        function openStartMenu(): void {
            root.closeAllPopups();
            root.startMenuOpen = true;
        }

        function closeAll(): void {
            root.dismissAll();
        }

        function toggleQuickSettings(): void {
            root.toggle("quickSettingsOpen");
        }

        function toggleNotifications(): void {
            root.toggle("notificationsOpen");
        }

        function toggleDarkMode(): void {
            Theme.setDark(!Theme.dark);
        }
    }

    function toggle(key) {
        if (Date.now() - root.lastDismissedAt < 250)
            return;
        const wasOpen = root[key];
        root.closeAllPopups();
        if (!wasOpen)
            root[key] = true;
    }

    Taskbar {
        notificationCount: root.notifications.length
        hiddenItemsOpen: root.hiddenItemsOpen
        luaConfig: root.hyprlandLuaConfig

        onStartMenuRequested: root.toggle("startMenuOpen")
        onQuickSettingsRequested: root.toggle("quickSettingsOpen")
        onNotificationsRequested: root.toggle("notificationsOpen")
        onHiddenItemsRequested: root.toggle("hiddenItemsOpen")
    }

    // Sits above the taskbar but below the flyouts: clicking anywhere (the
    // Start button included) closes the open flyout.
    DismissCatcher {
        active: root.startMenuOpen || root.quickSettingsOpen || root.notificationsOpen || root.hiddenItemsOpen
        onDismissed: root.dismissAll()
    }

    StartMenu {
        opened: root.startMenuOpen
        onDismissed: root.dismissAll()
    }

    QuickSettings {
        opened: root.quickSettingsOpen
        onDismissed: root.dismissAll()
    }

    NotificationToast {
        item: root.toastNotification
        reveal: root.toastReveal

        onActivated: {
            root.hideToast();
            root.closeAllPopups();
            root.notificationsOpen = true;
        }

        onCloseRequested: root.hideToast()
    }

    NotificationPanel {
        opened: root.notificationsOpen
        notifications: root.notifications
        onDismissed: root.dismissAll()
        onDismissRequested: function (id) { root.removeNotification(id); }
        onClearRequested: root.clearNotifications()
    }

    TrayFlyout {
        opened: root.hiddenItemsOpen
        onDismissed: root.dismissAll()
    }
}
