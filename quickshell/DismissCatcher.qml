import QtQuick
import Quickshell
import Quickshell.Wayland

// Invisible full-screen click catcher. It sits between the taskbar and the
// flyouts, so a click anywhere (including on the Start button that opened the
// menu) dismisses the open flyout instead of hitting a window or the bar.
// HyprlandFocusGrab alone does not fire for clicks on layer surfaces, which is
// why clicking the Start button used to leave the menu open.
PanelWindow {
    id: root

    property bool active: false
    signal dismissed()

    screen: Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    visible: active
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    // Nearly transparent, not fully: some compositors give a fully
    // transparent layer surface no pointer input, which is why clicks fell
    // through to the desktop instead of closing the flyout.
    color: "#01000000"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    WlrLayershell.namespace: "win11-catcher"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.dismissed()
    }
}
