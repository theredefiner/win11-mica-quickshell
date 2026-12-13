import QtQuick
import qs

// One icon from the index in Icons.qml, with a lettered fallback so a missing
// icon never leaves a hole in the bar or the Start grid.
Item {
    id: root

    property string iconName: ""
    property int iconSize: 20
    property string fallbackText: ""
    // Monochrome glyphs from the icon themes are drawn with thin strokes, which
    // read as washed out on the light bar. "embolden" redraws the same glyph four
    // times nudged a fraction of a pixel outwards, thickening the strokes the way
    // a fake-bold does in a font.
    property bool embolden: false

    implicitWidth: iconSize
    implicitHeight: iconSize

    readonly property string fileUrl: Icons.url(root.iconName)

    // Dark mode swaps in the white copies from assets/win11/white. An earlier
    // version recoloured the dark glyphs with MultiEffect, but a layer effect
    // that turns on at runtime left the icons blank, so the colour is baked
    // into a second file instead. The coloured Windows logo and the pink bell
    // have no white copy and keep their own colours.
    readonly property string assetFile: root.iconName.indexOf("asset:win11/") === 0
        ? root.iconName.substring("asset:win11/".length)
        : ""
    readonly property bool hasWhiteCopy: root.assetFile !== ""
        && root.assetFile !== "windows.svg"
        && root.assetFile !== "bell-accent.svg"
    readonly property string shownUrl: Theme.dark && root.hasWhiteCopy
        ? Icons.asset("win11/white/" + root.assetFile)
        : root.fileUrl

    Image {
        id: image
        anchors.fill: parent
        visible: root.shownUrl !== ""
        source: root.shownUrl
        fillMode: Image.PreserveAspectFit
        smooth: true
        sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
    }

    Repeater {
        model: root.embolden && root.shownUrl !== "" ? [-0.6, 0.6] : []

        delegate: Image {
            required property real modelData

            x: image.x + modelData
            y: image.y + modelData
            width: image.width
            height: image.height
            source: root.shownUrl
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: 0.5
            sourceSize: Qt.size(root.iconSize * 3, root.iconSize * 3)
        }
    }

    Repeater {
        model: root.embolden && root.shownUrl !== "" ? [-0.6, 0.6] : []

        delegate: Image {
            required property real modelData

            x: image.x - modelData
            y: image.y + modelData
            width: image.width
            height: image.height
            source: root.shownUrl
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: 0.5
            sourceSize: Qt.size(root.iconSize * 3, root.iconSize * 3)
        }
    }

    Text {
        anchors.centerIn: parent
        visible: !image.visible
        text: root.fallbackText !== "" ? root.fallbackText : (root.iconName !== "" ? root.iconName.charAt(0).toUpperCase() : "?")
        color: Theme.textPrimary
        font.family: Theme.fontFamily
        font.pixelSize: Math.max(9, Math.round(root.iconSize * 0.55))
        font.weight: Font.DemiBold
    }
}
