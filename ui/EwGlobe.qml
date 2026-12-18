import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "../ElsewhenSolar.js" as Solar
import "../Model.js" as Model

// A spinnable orthographic globe: coastlines, the day/night line with the
// night side shaded, and a dot for every city. Drag to spin (it keeps turning
// when thrown), tap a city to turn it to face you and read its time below.
Item {
    id: root

    property color foreground: Theme.surfaceText
    property color surfaceBase: Theme.hostSurface
    property color daylightMarker: "#E5C736"
    property color accent: Theme.primary

    property var land: []
    // [name, zone, lat, lon, rank] for the built-in cities and the tracked ones.
    property var builtIn: []
    property var tracked: []
    property var homeRow: []
    property var offsets: ({})

    property double nowMs: Date.now()
    property bool hour24: false
    property string offsetMode: "home"
    property int homeOffsetMinutes: 0
    property real moonPhase: 0.5
    property bool smoothMotion: true

    signal addRequested(string label, string zone, real lat, real lon)
    signal exitRequested()
    signal offsetModeToggleRequested()

    readonly property real footerHeight: 60
    readonly property real canvasHeight: Math.max(120, Math.min(width, 360))
    implicitHeight: canvasHeight + footerHeight

    // Meridian facing the viewer, latitude under the viewer, and the throw.
    property real spin: 20
    property real viewLat: 20
    property real velocity: 0
    property bool dragging: false

    readonly property real dragSpinRate: 0.45
    readonly property real dragTiltRate: 0.35
    readonly property real dragLatLimit: 80
    readonly property real flyLatLimit: 70
    readonly property real throwDecay: 0.96

    readonly property var trackedNames: tracked.map(function(c) { return String(c[0]).toLowerCase() })
    readonly property string homeName: homeRow.length > 0 ? String(homeRow[0]).toLowerCase() : ""
    readonly property var allCities: Model.mergeCities(homeRow, builtIn, tracked, [])
    readonly property real radius: Math.max(40, Math.min(width, canvasHeight) / 2 - 6)
    readonly property var sub: Solar.subsolarPoint(nowMs)
    readonly property int minute: Math.floor(nowMs / 60000)
    readonly property var landCoarse: land.map(function(ring) { return Solar.decimateRing(ring, 2, 8) })

    readonly property bool reduced: smoothMotion && (dragging || flight.running || Math.abs(velocity) > 0.01)

    property string selectedKey: ""
    readonly property int selected: {
        if (selectedKey === "") return -1
        for (var i = 0; i < allCities.length; i++)
            if (keyAt(i) === selectedKey) return i
        return -1
    }
    readonly property var selectedCity: selected >= 0 ? allCities[selected] : null

    function keyAt(i) {
        var c = allCities[i]
        return (c === undefined || c === null) ? "" : Model.factsKey({ label: c[0], id: c[1] })
    }

    function isHome(i) {
        var c = allCities[i]
        return c !== undefined && homeName !== "" && String(c[0]).toLowerCase() === homeName
    }

    function isTracked(i) {
        var c = allCities[i]
        return c !== undefined && trackedNames.indexOf(String(c[0]).toLowerCase()) >= 0
    }

    function cityDaylight(i) {
        var c = allCities[i]
        return c !== undefined && Solar.isDaylight(c[2], c[3], sub)
    }

    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    function flyTo(lat, lon) {
        flight.stop()
        velocity = 0
        flightSpin.from = spin
        flightSpin.to = spin + Solar.shortestTurn(spin, lon)
        flightLat.from = viewLat
        flightLat.to = clamp(lat, -flyLatLimit, flyLatLimit)
        flight.restart()
    }

    // Turn to a city by name and zone, selecting it.
    function showCity(label, zone, instant) {
        for (var i = 0; i < allCities.length; i++) {
            if (allCities[i][0] === label && allCities[i][1] === zone) {
                selectedKey = keyAt(i)
                if (instant) {
                    flight.stop()
                    velocity = 0
                    spin = allCities[i][3]
                    viewLat = clamp(allCities[i][2], -flyLatLimit, flyLatLimit)
                } else {
                    flyTo(allCities[i][2], allCities[i][3])
                }
                return
            }
        }
    }

    // Face your city. No flight: this runs while the popout is still opening.
    function showFirst() {
        if (homeRow.length > 3) showCity(homeRow[0], homeRow[1], true)
        else if (tracked.length > 0) showCity(tracked[0][0], tracked[0][1], true)
    }

    function pickAt(cx, cy) {
        var hit = hitAt(cx, cy)
        selectedKey = hit >= 0 ? keyAt(hit) : ""
        if (hit >= 0) flyTo(allCities[hit][2], allCities[hit][3])
        return hit
    }

    function hitAt(px, py) {
        for (var i = 0; i < labels.length; i++) {
            var b = labels[i].box
            if (px >= b.x - 3 && px <= b.x + b.w + 3 && py >= b.y - 3 && py <= b.y + b.h + 3)
                return labels[i].index
        }
        var best = -1
        var bestD = 13
        for (var j = 0; j < plotted.length; j++) {
            var d = Math.hypot(px - plotted[j].x, py - plotted[j].y)
            if (d < bestD) {
                bestD = d
                best = plotted[j].index
            }
        }
        return best
    }

    onSpinChanged: canvas.requestPaint()
    onViewLatChanged: canvas.requestPaint()
    onLandChanged: canvas.requestPaint()
    onAllCitiesChanged: canvas.requestPaint()
    onMinuteChanged: canvas.requestPaint()
    onForegroundChanged: canvas.requestPaint()
    onReducedChanged: canvas.requestPaint()
    onSelectedKeyChanged: canvas.requestPaint()
    onRadiusChanged: canvas.requestPaint()

    // Near-side cities in priority order, thinned; `keep` always survives.
    readonly property var plotted: {
        if (allCities.length === 0 || radius <= 0) return []
        var cand = []
        for (var i = 0; i < allCities.length; i++) {
            var p = Solar.project(allCities[i][2], allCities[i][3], spin, viewLat, radius)
            if (!p.visible) continue
            var must = isHome(i) || isTracked(i) || i === selected
            cand.push({ index: i, x: p.x, y: p.y, cosc: p.cosc, rank: allCities[i][4], keep: must })
        }
        cand.sort(function(a, b) {
            if (a.keep !== b.keep) return a.keep ? -1 : 1
            if (a.rank !== b.rank) return a.rank - b.rank
            return b.cosc - a.cosc
        })
        return Solar.declutter(cand, 19)
    }

    readonly property var labels: {
        if (reduced) return []
        var cand = []
        for (var i = 0; i < plotted.length; i++) {
            var p = plotted[i]
            if (p.cosc < 0.12) continue
            cand.push({ index: p.index, name: allCities[p.index][0], x: p.x, y: p.y,
                        rank: p.keep ? 0 : p.rank, cosc: p.cosc })
        }
        return Solar.layoutLabels(cand, Theme.fontSizeSmall * 0.62, Theme.fontSizeSmall + 3, 14,
                                  width / 2 - 4, 6)
    }

    ParallelAnimation {
        id: flight
        NumberAnimation { id: flightSpin; target: root; property: "spin"; duration: 450; easing.type: Easing.OutCubic }
        NumberAnimation { id: flightLat; target: root; property: "viewLat"; duration: 450; easing.type: Easing.OutCubic }
    }

    // The throw: keeps turning after a flick and slows to a stop.
    Timer {
        interval: 16
        repeat: true
        running: !root.dragging && Math.abs(root.velocity) > 0.01 && root.visible
        onTriggered: {
            root.spin += root.velocity
            root.velocity *= root.throwDecay
            if (Math.abs(root.velocity) <= 0.01) {
                root.velocity = 0
                canvas.requestPaint()
            }
        }
    }

    // The night side as a polygon: the terminator swept by longitude and closed
    // through the pole that is in darkness.
    function nightRing() {
        var s = { lat: Math.abs(sub.lat) < 1 ? (sub.lat < 0 ? -1 : 1) : sub.lat, lon: sub.lon }
        var pts = Solar.terminator(s, 360).slice(0, -1)
        pts.sort(function(a, b) { return a[1] - b[1] })
        var ring = []
        for (var i = 0; i < pts.length; i++) ring.push(pts[i][1], pts[i][0])
        var pole = s.lat > 0 ? -90 : 90
        var step = pole < 0 ? -6 : 6
        var first = pts[0]
        var last = pts[pts.length - 1]
        ring.push(180, last[0])
        for (var la = last[0] + step; pole < 0 ? la > pole : la < pole; la += step) ring.push(180, la)
        ring.push(180, pole, -180, pole)
        for (var lb = pole - step; pole < 0 ? lb < first[0] : lb > first[0]; lb -= step) ring.push(-180, lb)
        return ring
    }

    Canvas {
        id: canvas
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.canvasHeight
        renderStrategy: Canvas.Cooperative

        property var landPolys: []

        // `night` picks the labels of cities in darkness, which keep light ink.
        function paintLabels(ctx, ink, night) {
            ctx.fillStyle = ink
            for (var i = 0; i < root.labels.length; i++) {
                var L = root.labels[i]
                var city = root.allCities[L.index]
                if (city === undefined) continue
                if (root.cityDaylight(L.index) === night) continue
                var strong = root.isHome(L.index) || root.isTracked(L.index)
                ctx.font = (strong ? "bold " : "") + Theme.fontSizeSmall + "px sans-serif"
                ctx.fillText(city[0], L.box.x, L.box.y + L.box.h / 2)
            }
        }

        function strokePath(ctx, pts) {
            var segs = Solar.visibleSegments(pts, root.spin, root.viewLat, root.radius)
            for (var i = 0; i < segs.length; i++) {
                ctx.moveTo(segs[i][0].x, segs[i][0].y)
                for (var j = 1; j < segs[i].length; j++) ctx.lineTo(segs[i][j].x, segs[i][j].y)
            }
        }

        function tracePolys(ctx, rings) {
            var out = []
            for (var i = 0; i < rings.length; i++) {
                var poly = Solar.clipRingToDisc(rings[i], root.spin, root.viewLat, root.radius)
                if (poly.length < 3) continue
                out.push(poly)
                ctx.moveTo(poly[0].x, poly[0].y)
                for (var q = 1; q < poly.length; q++) ctx.lineTo(poly[q].x, poly[q].y)
                ctx.closePath()
            }
            return out
        }

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.translate(width / 2, height / 2)
            var r = root.radius
            var fg = root.foreground
            var i, lat, lon, pts

            // Ocean disc.
            ctx.beginPath()
            ctx.arc(0, 0, r, 0, Math.PI * 2)
            ctx.fillStyle = Model.mix(root.surfaceBase, fg, 0.06)
            ctx.fill()
            ctx.lineWidth = 1
            ctx.strokeStyle = Theme.withAlpha(fg, 0.22)
            ctx.stroke()

            // Graticule every 30 degrees, or 60 while moving.
            var gStep = root.reduced ? 60 : 30
            ctx.beginPath()
            for (lon = -180; lon < 180; lon += gStep) {
                pts = []
                for (lat = -90; lat <= 90; lat += 3) pts.push([lat, lon])
                strokePath(ctx, pts)
            }
            for (lat = -60; lat <= 60; lat += gStep) {
                pts = []
                for (lon = -180; lon <= 180; lon += 3) pts.push([lat, lon])
                strokePath(ctx, pts)
            }
            ctx.lineWidth = 1
            ctx.strokeStyle = Theme.withAlpha(fg, 0.10)
            ctx.stroke()

            // Land, filled bright.
            var rings = root.reduced && root.landCoarse.length > 0 ? root.landCoarse : root.land
            ctx.beginPath()
            var polys = tracePolys(ctx, rings)
            ctx.fillStyle = Model.mix(root.surfaceBase, fg, 0.85)
            ctx.fill()
            canvas.landPolys = polys

            // The night side, shaded over sea and land alike.
            ctx.save()
            ctx.beginPath()
            ctx.arc(0, 0, r, 0, Math.PI * 2)
            ctx.clip()
            ctx.beginPath()
            tracePolys(ctx, [root.nightRing()])
            ctx.fillStyle = Theme.withAlpha(root.surfaceBase, 0.45)
            ctx.fill()
            ctx.restore()

            // Day/night line.
            ctx.beginPath()
            strokePath(ctx, Solar.terminator(root.sub, 180))
            ctx.lineWidth = 1
            ctx.strokeStyle = Theme.withAlpha(root.daylightMarker, 0.6)
            ctx.stroke()

            // Cities: gold in daylight, dark at night, each edged in the opposite tone.
            for (i = 0; i < root.plotted.length; i++) {
                var p = root.plotted[i]
                var day = root.cityDaylight(p.index)
                var isSel = p.index === root.selected
                ctx.beginPath()
                ctx.arc(p.x, p.y, isSel ? 3.8 : 2.4, 0, Math.PI * 2)
                ctx.fillStyle = day ? root.daylightMarker : Theme.withAlpha(root.surfaceBase, 0.92)
                ctx.fill()
                ctx.lineWidth = 1.2
                ctx.strokeStyle = day ? Theme.withAlpha(root.surfaceBase, 0.7) : Theme.withAlpha(fg, 0.85)
                ctx.stroke()
                if (root.isHome(p.index) || root.isTracked(p.index)) {
                    ctx.beginPath()
                    ctx.arc(p.x, p.y, 5.6, 0, Math.PI * 2)
                    ctx.lineWidth = 1.4
                    ctx.strokeStyle = Theme.withAlpha(root.accent, 0.8)
                    ctx.stroke()
                }
                if (isSel) {
                    ctx.beginPath()
                    ctx.arc(p.x, p.y, 7.5, 0, Math.PI * 2)
                    ctx.lineWidth = 1.5
                    ctx.strokeStyle = root.accent
                    ctx.stroke()
                }
            }

            // City names: light everywhere, then dark clipped to the land for cities
            // in daylight. Cities in darkness keep light ink, as the land there is shaded.
            ctx.textBaseline = "middle"
            paintLabels(ctx, fg, true)
            paintLabels(ctx, fg, false)
            ctx.save()
            ctx.beginPath()
            for (var lp = 0; lp < polys.length; lp++) {
                var poly2 = polys[lp]
                ctx.moveTo(poly2[0].x, poly2[0].y)
                for (var r2 = 1; r2 < poly2.length; r2++) ctx.lineTo(poly2[r2].x, poly2[r2].y)
                ctx.closePath()
            }
            ctx.clip()
            paintLabels(ctx, root.surfaceBase, false)
            ctx.restore()
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

            property real lastX: 0
            property real lastY: 0
            property bool moved: false

            onPressed: function(mouse) {
                lastX = mouse.x
                lastY = mouse.y
                moved = false
                flight.stop()
                root.dragging = true
                root.velocity = 0
            }
            onPositionChanged: function(mouse) {
                if (!pressed) return
                var dx = mouse.x - lastX
                var dy = mouse.y - lastY
                if (Math.abs(dx) + Math.abs(dy) > 2) moved = true
                root.spin -= dx * root.dragSpinRate
                root.viewLat = root.clamp(root.viewLat + dy * root.dragTiltRate, -root.dragLatLimit, root.dragLatLimit)
                root.velocity = -dx * root.dragSpinRate
                lastX = mouse.x
                lastY = mouse.y
            }
            onReleased: function(mouse) {
                root.dragging = false
                if (moved) return
                root.velocity = 0
                root.pickAt(mouse.x - canvas.width / 2, mouse.y - canvas.height / 2)
            }
        }
    }

    // The selected city: name and badge, local time, offset, and an add button.
    Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.footerHeight

        readonly property bool has: root.selectedCity !== null
        readonly property string zone: has ? root.selectedCity[1] : ""
        readonly property var off: has ? root.offsets[zone] : undefined
        readonly property string clock: (has && off !== undefined)
            ? Model.formatClock(root.nowMs, off, root.hour24, null) : ""
        readonly property string offsetLabel: {
            if (!has || off === undefined) return ""
            return root.offsetMode === "utc" ? Model.utcOffsetLabel(off, null)
                                             : Model.relativeOffsetLabel(off, root.homeOffsetMinutes, null)
        }
        readonly property string badge: root.isHome(root.selected) ? "here"
            : (root.isTracked(root.selected) ? "on your list" : "")

        Text {
            visible: !footer.has
            anchors.centerIn: parent
            text: "Tap a city, or drag to spin"
            color: Theme.onSurfaceVariant
            font.pixelSize: Theme.fontSizeSmall
        }

        Column {
            visible: footer.has
            anchors.left: parent.left
            anchors.leftMargin: Theme.spacingS
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Row {
                spacing: Theme.spacingS

                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.selected < 0 || root.cityDaylight(root.selected)
                    color: root.daylightMarker
                }

                EwMoon {
                    width: 10
                    height: 10
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.selected >= 0 && !root.cityDaylight(root.selected)
                    phase: root.moonPhase
                    color: root.foreground
                }

                Text {
                    text: footer.has ? root.selectedCity[0] : ""
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.DemiBold
                }

                Text {
                    visible: footer.badge !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: footer.badge
                    color: root.accent
                    font.pixelSize: Theme.fontSizeSmall
                }
            }

            Row {
                spacing: Theme.spacingS

                Text {
                    text: footer.clock
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeMedium
                }

                Text {
                    id: offsetText
                    visible: text !== ""
                    text: footer.offsetLabel
                    color: Theme.onSurfaceVariant
                    font.pixelSize: Theme.fontSizeSmall

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.offsetModeToggleRequested()
                    }
                }

                Text {
                    visible: footer.has
                    text: footer.zone.replace(/_/g, " ")
                    color: Theme.onSurfaceVariant
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        Rectangle {
            visible: footer.has && !root.isTracked(root.selected) && !root.isHome(root.selected)
            anchors.right: parent.right
            anchors.rightMargin: Theme.spacingS
            anchors.verticalCenter: parent.verticalCenter
            width: addLabel.implicitWidth + Theme.spacingL * 2
            height: 30
            radius: height / 2
            color: Theme.primary

            Text {
                id: addLabel
                anchors.centerIn: parent
                text: "Add to list"
                color: Theme.onPrimary
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
            }

            StateLayer {
                anchors.fill: parent
                onClicked: {
                    var c = root.selectedCity
                    root.addRequested(c[0], c[1], c[2], c[3])
                }
            }
        }
    }
}
