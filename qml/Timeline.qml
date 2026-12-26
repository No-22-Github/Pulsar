import QtQuick
import "../web/src/health.mjs" as Health

Item {
    id: chart
    required property var samples
    required property color ink
    required property color muted
    property var secondary: ({})
    property color secondaryInk: "#ffb466"
    property string unit: ""
    readonly property real floorSpan: unit==="%" ? 1 : 0
    readonly property real lower: secondary.count ? Math.min(samples.min,secondary.min) : samples.min ?? 0
    readonly property real upper: secondary.count ? Math.max(samples.max,secondary.max) : samples.max ?? 0
    function plotLines(data) {
        return Health.segments(Object.assign({},data,{min:lower,max:Math.max(upper,lower+floorSpan)}),width,plot.height)
    }
    readonly property var lines: plotLines(samples)
    readonly property var extra: plotLines(secondary)
    onExtraChanged: plot.requestPaint()
    property int selected: -1
    readonly property int pick: Math.min(selected, (samples.times?.length || 0) - 1)
    function otherValue() {
        if (!secondary.count || pick < 0) return ""
        const idx = secondary.times.indexOf(samples.times[pick])
        return idx < 0 ? "" : "    ↑ " + Number(secondary.values[idx].toFixed(2)) + " " + unit
    }
    function at(t) { return Qt.formatDateTime(new Date(t * 1000), samples.end-samples.start>=86400 ? "MM-dd HH:mm" : "HH:mm:ss") }
    onLinesChanged: plot.requestPaint()
    onInkChanged: plot.requestPaint()
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        width:parent.width
        horizontalAlignment:Text.AlignHCenter
        minimumPixelSize:9
        fontSizeMode:Text.HorizontalFit
        text: chart.pick < 0 ? "拖动查看采样均值" :
            chart.at(chart.samples.times[chart.pick]) + (chart.secondary.count ? "   ↓ " : "    ") + Number(chart.samples.values[chart.pick].toFixed(2)) + " " + chart.unit + chart.otherValue()
        color: chart.pick < 0 ? chart.muted : chart.ink
        font.pixelSize: 12
    }
    Canvas {
        id: plot
        anchors.fill: parent
        anchors.topMargin: 22
        anchors.bottomMargin: 22
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.strokeStyle = chart.muted
            c.globalAlpha = 0.2
            for (let i = 0; i <= 4; ++i) {
                const y = 6 + (height-12) * i/4
                c.beginPath()
                c.moveTo(0,y)
                c.lineTo(width,y)
                c.stroke()
            }
            c.globalAlpha = 1
            c.strokeStyle = c.fillStyle = chart.ink
            c.lineWidth = 2
            c.lineJoin = "round"
            function trace(lines, tint) {
              c.strokeStyle = c.fillStyle = tint
              for (const line of lines) {
                c.beginPath()
                c.moveTo(line[0].x,line[0].y)
                for (const point of line) c.lineTo(point.x,point.y)
                c.stroke()
                const last = line[line.length-1]
                c.beginPath()
                c.arc(last.x,last.y,2.5,0,Math.PI*2)
                c.fill()
              }
            }
            trace(chart.lines,chart.ink)
            trace(chart.extra,chart.secondaryInk)
        }
        Rectangle {
            visible: chart.pick >= 0
            x: !visible ? 0 : 4 + (parent.width - 8) * (chart.samples.times[chart.pick]-chart.samples.start)/(chart.samples.end-chart.samples.start)
            width: 1
            height: parent.height
            color: chart.ink
        }
        MouseArea {
            anchors.fill: parent
            preventStealing:true
            function select(x) {
                let distance = Infinity
                for (const line of chart.lines)
                    for (const p of line)
                        if (Math.abs(x-p.x) < distance) {
                            distance = Math.abs(x-p.x)
                            chart.selected = p.i
                        }
            }
            onPressed: e => select(e.x)
            onPositionChanged: e => select(e.x)
            onCanceled: chart.selected = -1
            onReleased: chart.selected = -1
        }
    }
    Text {
        anchors.bottom: parent.bottom
        color: chart.muted
        font.pixelSize: 11
        text: chart.samples.start ? chart.at(chart.samples.start) : ""
    }
    Text {
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        color: chart.muted
        font.pixelSize: 11
        text: chart.samples.end ? chart.at(chart.samples.end) : ""
    }
}
