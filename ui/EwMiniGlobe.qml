import QtQuick
import qs.Common
import "../ElsewhenSolar.js" as Solar
import "../Model.js" as Model

// A small drawn globe for where an icon would go. Drawn, not glyphed, so it
// can spin: `spin` is the longitude facing the viewer.
Item {
    id: root

    property real spin: 0
    property color color: Theme.surfaceText
    property color ocean: Theme.cardSurface
    property var land: []
    property bool showMarker: false
    property real markerLat: 0
    property real markerLon: 0
    property color markerColor: Theme.primary

    readonly property real radius: Math.min(width, height) / 2 - 1

    onSpinChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onLandChanged: canvas.requestPaint()
    onOceanChanged: canvas.requestPaint()
    onShowMarkerChanged: canvas.requestPaint()
    onMarkerLatChanged: canvas.requestPaint()
    onMarkerLonChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        renderStrategy: Canvas.Cooperative

        function strokePath(ctx, pts) {
            var segs = Solar.visibleSegments(pts, root.spin, 0, root.radius)
            for (var i = 0; i < segs.length; i++) {
                ctx.moveTo(segs[i][0].x, segs[i][0].y)
                for (var j = 1; j < segs[i].length; j++) ctx.lineTo(segs[i][j].x, segs[i][j].y)
            }
        }

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            ctx.translate(width / 2, height / 2)
            var r = root.radius
            if (r <= 0) return
            var c = root.color
            var lat, lon, pts, i

            ctx.beginPath()
            ctx.arc(0, 0, r, 0, Math.PI * 2)
            ctx.fillStyle = Model.mix(root.ocean, c, 0.16)
            ctx.fill()

            ctx.save()
            ctx.beginPath()
            ctx.arc(0, 0, r, 0, Math.PI * 2)
            ctx.clip()

            ctx.beginPath()
            for (lon = -90; lon < 90; lon += 90) {
                pts = []
                for (lat = -90; lat <= 90; lat += 6) pts.push([lat, lon])
                strokePath(ctx, pts)
            }
            pts = []
            for (lon = -180; lon <= 180; lon += 6) pts.push([0, lon])
            strokePath(ctx, pts)
            ctx.lineWidth = Math.max(1, r * 0.05)
            ctx.strokeStyle = Theme.withAlpha(c, 0.35)
            ctx.stroke()

            if (root.land.length > 0) {
                ctx.beginPath()
                for (i = 0; i < root.land.length; i++) {
                    var ring = root.land[i]
                    if (ring.length < 40) continue
                    var poly = Solar.clipRingToDisc(ring, root.spin, 0, root.radius)
                    if (poly.length < 3) continue
                    ctx.moveTo(poly[0].x, poly[0].y)
                    for (var q = 1; q < poly.length; q++) ctx.lineTo(poly[q].x, poly[q].y)
                    ctx.closePath()
                }
                ctx.fillStyle = Theme.withAlpha(c, 0.9)
                ctx.fill()
            }

            if (root.showMarker) {
                var mp = Solar.project(root.markerLat, root.markerLon, root.spin, 0, r)
                if (mp.visible) {
                    ctx.beginPath()
                    ctx.arc(mp.x, mp.y, Math.max(1.6, r * 0.14), 0, Math.PI * 2)
                    ctx.fillStyle = root.markerColor
                    ctx.fill()
                    ctx.lineWidth = Math.max(1, r * 0.05)
                    ctx.strokeStyle = root.ocean
                    ctx.stroke()
                }
            }
            ctx.restore()

            ctx.beginPath()
            ctx.arc(0, 0, r, 0, Math.PI * 2)
            ctx.lineWidth = Math.max(1, r * 0.06)
            ctx.strokeStyle = Theme.withAlpha(c, 0.55)
            ctx.stroke()
        }
    }
}
