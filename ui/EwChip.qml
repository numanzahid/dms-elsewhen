import QtQuick
import qs.Common
import qs.DCommon.Widgets

// A small pill button for the popout header.
Rectangle {
    id: chip

    property string label: ""
    property bool accent: false

    signal clicked()

    width: chipText.implicitWidth + Theme.spacingM * 2
    height: 26
    radius: height / 2
    color: accent ? Theme.primary : Theme.chipSurface

    StyledText {
        id: chipText
        anchors.centerIn: parent
        text: chip.label
        font.pixelSize: Theme.fontSizeSmall
        color: chip.accent ? Theme.onPrimary : Theme.surfaceText
    }

    StateLayer {
        anchors.fill: parent
        onClicked: chip.clicked()
    }
}
