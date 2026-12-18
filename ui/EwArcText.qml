import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "Arc.js" as Arc

// One line of text arched over what sits below it, each character turned to
// follow the curve (the layout is Arc.js from Omarchy's Elsewhen). A Text per
// character keeps it looking like the neighbouring text. No eliding.
Item {
    id: root

    property string text: ""
    // How far the ends drop below the middle.
    property real rise: 6
    property int pixelSize: Theme.fontSizeSmall
    property color color: Theme.onSurfaceVariant

    // Only here to learn which font the rest of the shell uses.
    StyledText {
        id: fontProbe
        visible: false
        text: ""
    }

    FontMetrics {
        id: metrics
        font.family: fontProbe.font.family
        font.pixelSize: root.pixelSize
    }

    // Scripts that join, stack or run right to left cannot be set one character
    // at a time, so those lines are set flat.
    readonly property bool flat: /[̀-ͯ֐-ࣿऀ-෿฀-໿က-႟ក-៿יִ-﷿ﹰ-﻿\uD800-\uDFFF]/.test(text)

    readonly property var glyphs: flat ? [] : text.split("")

    readonly property var placed: {
        // advanceWidth does not register the font as a dependency.
        var _ = metrics.font.family + metrics.font.pixelSize
        var widths = []
        for (var i = 0; i < glyphs.length; i++) widths.push(metrics.advanceWidth(glyphs[i]))
        return Arc.layout(widths, rise, false)
    }

    // Room for the end characters' corners once they are turned.
    readonly property real slack: Math.round(metrics.height / 2)

    implicitWidth: flat ? Math.ceil(flatText.implicitWidth) + 2 * slack : Math.ceil(placed.width) + 2 * slack
    implicitHeight: flat ? Math.ceil(flatText.implicitHeight) : Math.ceil(placed.height + metrics.height)

    readonly property real originX: (width - placed.width) / 2

    Text {
        id: flatText
        visible: root.flat
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: root.flat ? root.text : ""
        color: root.color
        font.family: fontProbe.font.family
        font.pixelSize: root.pixelSize
    }

    Repeater {
        model: root.glyphs.length

        Text {
            required property int index
            // The count changes a beat before the arrays behind it do.
            readonly property string glyph: root.glyphs[index] || ""
            readonly property var spot: root.placed.chars[index] || { x: 0, y: 0, rotation: 0 }

            // Exactly one advance wide, so the glyph's middle is where the arc put it.
            width: metrics.advanceWidth(glyph)
            height: metrics.height
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter

            x: root.originX + spot.x
            y: spot.y
            rotation: spot.rotation
            transformOrigin: Item.Center

            textFormat: Text.PlainText
            text: glyph
            color: root.color
            font.family: fontProbe.font.family
            font.pixelSize: root.pixelSize
            renderType: Text.QtRendering  // native rendering ignores the rotation
        }
    }
}
