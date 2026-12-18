import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "../Model.js" as Model
import "../ElsewhenSun.js" as Sun

// A city's 24 hours, midnight to midnight: its real daylight lit, a marker at
// now (the sun by day, the moon's phase by night), and sunrise/sunset times
// while the row is hovered. Dragging along it scrubs every clock.
Item {
    id: strip

    property bool ready: false
    property int offsetMinutes: 0
    property real progress: 0
    // The fixed civil band's answer, for a city with no coordinates yet.
    property bool fallbackLit: false
    property bool hasPlace: false
    property real lat: 0
    property real lon: 0
    property double nowMs: 0
    property bool hovered: false
    property bool hour24: false
    property real moonPhase: 0
    property color foreground: Theme.surfaceText
    property color daylightMarker: "#E5C736"

    signal scrubStarted(real fraction)
    signal scrubMoved(real fraction)
    signal scrubEnded()
    signal moonShowRequested()

    height: 24

    // Keyed to local midnight, not the ticking clock, so the sun and the
    // Repeaters below rebuild once a day rather than once a second.
    readonly property double dayMs: ready ? Sun.localMidnightMs(nowMs, offsetMinutes) : 0

    readonly property var sun: (ready && hasPlace) ? Sun.sunTimes(lat, lon, dayMs + 43200000, offsetMinutes) : null

    // Empty in polar day and night, when the sun does not cross the horizon.
    readonly property var sunMarks: {
        if (!sun || sun.kind !== "normal") return []
        var out = []
        var up = Sun.eventMark(sun.riseMinutes)
        var down = Sun.eventMark(sun.setMinutes)
        if (up !== null) out.push({ x: up, minutes: sun.riseMinutes, rising: true })
        if (down !== null) out.push({ x: down, minutes: sun.setMinutes, rising: false })
        return out
    }

    readonly property var spans: sun ? Sun.litSpans(sun) : [{ x0: Model.daylightStart(), x1: Model.daylightEnd() }]
    readonly property bool litNow: sun ? Sun.litAt(sun, ready ? progress * 1440 : 0) : (ready && fallbackLit)

    Rectangle {
        id: track
        visible: strip.ready
        anchors.left: parent.left
        anchors.right: parent.right
        y: 6
        height: 4
        radius: 2
        color: Theme.withAlpha(strip.foreground, 0.10)

        Repeater {
            model: strip.spans

            Rectangle {
                required property var modelData
                x: track.width * modelData.x0
                width: Math.max(1, track.width * (modelData.x1 - modelData.x0))
                height: track.height
                radius: track.radius
                color: Theme.withAlpha(strip.foreground, 0.28)
            }
        }

        Rectangle {
            id: nowMarker
            width: 10
            height: 10
            radius: 5
            x: Math.round(track.width * (strip.ready ? strip.progress : 0) - width / 2)
            y: (track.height - height) / 2
            color: strip.litNow ? strip.daylightMarker : "transparent"

            EwMoon {
                anchors.fill: parent
                visible: !strip.litNow
                phase: strip.moonPhase
                color: strip.foreground
            }

            Behavior on x { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }

    // Scrub, or Shift-click the moon to run its phase show.
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.SizeHorCursor
        preventStealing: true
        enabled: strip.ready

        property bool showing: false

        function onMoon(mouse) {
            if (strip.litNow) return false
            return Math.abs(mouse.x - (nowMarker.x + nowMarker.width / 2)) <= nowMarker.width
        }

        onPressed: function(mouse) {
            showing = (mouse.modifiers & Qt.ShiftModifier) !== 0 && onMoon(mouse)
            if (showing) strip.moonShowRequested()
            else strip.scrubStarted(Math.max(0, Math.min(1, mouse.x / width)))
        }
        onPositionChanged: function(mouse) {
            if (!showing) strip.scrubMoved(Math.max(0, Math.min(1, mouse.x / width)))
        }
        onReleased: {
            if (!showing) strip.scrubEnded()
            showing = false
        }
        onCanceled: {
            if (!showing) strip.scrubEnded()
            showing = false
        }
    }

    // Sunrise and sunset times, under the strip while the row is hovered.
    Repeater {
        model: strip.sunMarks

        Row {
            id: chip
            required property var modelData
            readonly property real center: track.width * modelData.x
            x: Math.max(0, Math.min(strip.width - width, center - width / 2))
            y: 11
            spacing: 1
            opacity: strip.hovered ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140 } }

            DIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: chip.modelData.rising ? "wb_twilight" : "bedtime"
                size: 11
                color: Theme.onSurfaceVariant
            }

            Text {
                text: Model.formatMinuteOfDay(chip.modelData.minutes, strip.hour24, null)
                color: Theme.onSurfaceVariant
                font.pixelSize: 10
            }
        }
    }
}
