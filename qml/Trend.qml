import QtQuick

Canvas {
    property var points: []
    property color ink: "#6ce6c4"
    property bool large: false
    onPointsChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const c = getContext("2d");
        c.reset();
        if (large) {
            c.strokeStyle = "#293447";
            for (let j = 0; j < 5; j++) {
                c.beginPath();
                c.moveTo(0, 4 + j * (height - 8) / 4);
                c.lineTo(width, 4 + j * (height - 8) / 4);
                c.stroke();
            }
        }
        if (!points.length)
            return;
        const hi = Math.max(...points), lo = Math.min(...points);
        const span = Math.max(hi - lo, 0.1);
        let x = 3, y = 4;
        c.strokeStyle = ink;
        c.lineWidth = 2.1;
        c.lineJoin = "round";
        c.beginPath();
        for (let i = 0; i < points.length; i++) {
            x = 3 + i * (width - 6) / Math.max(1, points.length - 1);
            y = height * .5 - (points[i] - (lo + hi) / 2) / span * (height - 10) * .85;
            if (i)
                c.lineTo(x, y);
            else
                c.moveTo(x, y);
        }
        c.stroke();
        const grad = c.createLinearGradient(0, 0, 0, height);
        grad.addColorStop(0, Qt.rgba(ink.r, ink.g, ink.b, .36));
        grad.addColorStop(1, Qt.rgba(ink.r, ink.g, ink.b, 0));
        c.lineTo(x, height);
        c.lineTo(3, height);
        c.closePath();
        c.fillStyle = grad;
        c.fill();
        c.beginPath();
        c.arc(x, y, 2.8, 0, Math.PI * 2);
        c.fillStyle = ink;
        c.fill();
    }
}
