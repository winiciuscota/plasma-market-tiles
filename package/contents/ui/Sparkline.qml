import QtQuick

Canvas {
    id: c
    property var values: []
    property color lineColor: "#3fb950"
    onValuesChanged: requestPaint()
    onLineColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var v = values
        if (!v || v.length < 2 || width < 4) return
        var lo = Math.min.apply(null, v), hi = Math.max.apply(null, v)
        var span = (hi - lo) || 1
        var pad = 4
        function X(i) { return pad + i * (width - 2 * pad) / (v.length - 1) }
        function Y(x) { return pad + (1 - (x - lo) / span) * (height - 2 * pad) }
        var g = ctx.createLinearGradient(0, 0, 0, height)
        g.addColorStop(0, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.35))
        g.addColorStop(1, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0))
        ctx.beginPath()
        ctx.moveTo(X(0), height)
        for (var i = 0; i < v.length; i++) ctx.lineTo(X(i), Y(v[i]))
        ctx.lineTo(X(v.length - 1), height)
        ctx.closePath()
        ctx.fillStyle = g
        ctx.fill()
        ctx.beginPath()
        for (var j = 0; j < v.length; j++) j ? ctx.lineTo(X(j), Y(v[j])) : ctx.moveTo(X(j), Y(v[j]))
        ctx.strokeStyle = lineColor
        ctx.lineWidth = 1.5
        ctx.lineJoin = "round"
        ctx.stroke()
        // latest price marker
        var lx = X(v.length - 1), ly = Y(v[v.length - 1])
        ctx.beginPath()
        ctx.arc(lx - 1.5, ly, 3, 0, 2 * Math.PI)
        ctx.fillStyle = lineColor
        ctx.fill()
        ctx.lineWidth = 1
        ctx.strokeStyle = "#1a1c26"
        ctx.stroke()
    }
}
