import QtQuick
import QtQuick.Layouts
import "../../web/src/chart.mjs" as Charts

Item {
    id: root
    required property var card
    required property var row
    required property var theme
    readonly property var dataSet: Charts.plotData(row.points, card.plot)
    readonly property bool compact: height < 100
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.min(13, root.height * .08)
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: root.card.title
                textFormat: Text.PlainText
                color: root.theme.fg
                font.family: root.theme.fontFamily
                font.pixelSize: 13 * root.theme.fontScale
                elide: Text.ElideRight
            }
            Text {
                Layout.maximumWidth: root.width * .53
                text: root.row.text == null ? "—" : root.row.text + " " + root.card.unit
                textFormat: Text.PlainText
                color: root.card.color
                font.family: root.theme.fontFamily
                font.bold: true
                font.pixelSize: Math.min(24, Math.max(14,root.height*.14))*root.theme.fontScale
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 10
                elide: Text.ElideRight
            }
        }
        Canvas {
            id: chart
            objectName: "pluginPlot"
            Layout.fillWidth:true
            Layout.fillHeight:true
            property var series: root.dataSet
            property color tint: root.card.color
            onSeriesChanged: requestPaint()
            onTintChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"), points = series.points
                c.clearRect(0,0,width,height)
                if (!points.length) return
                c.fillStyle = tint
                c.strokeStyle = tint
                c.globalAlpha = .14
                for (let i of [.05,.5,.95]) c.fillRect(0,height*i,width,1)
                c.globalAlpha = 1
                if (root.card.plot === "bar") {
                    const w = width*.72/points.length
                    for (let p of points) c.fillRect(width*p.x-w/2, Math.min(series.zero,p.y)*height,w,Math.max(1,Math.abs(series.zero-p.y)*height))
                    return
                }
                c.beginPath()
                points.forEach((p,i) => i ? c.lineTo(p.x*width,p.y*height) : c.moveTo(p.x*width,p.y*height))
                c.lineWidth=2
                c.lineJoin="round"
                c.stroke()
                if (points.length === 1) {
                    c.beginPath()
                    c.arc(width/2,height/2,3,0,2*Math.PI)
                    c.fill()
                } else if (root.card.plot === "area") {
                    c.lineTo(width,height)
                    c.lineTo(0,height)
                    c.closePath()
                    const gradient=c.createLinearGradient(0,0,0,height)
                    gradient.addColorStop(0,Qt.rgba(tint.r,tint.g,tint.b,.4))
                    gradient.addColorStop(1,Qt.rgba(tint.r,tint.g,tint.b,.025))
                    c.fillStyle=gradient
                    c.fill()
                }
            }
            Text {
                anchors.centerIn: parent
                visible: !chart.series.points.length
                text: root.row.error || "等待采样"
                color: root.theme.muted
                font.pixelSize: 12
            }
        }
        Text {
            visible: !root.compact
            Layout.fillWidth: true
            text: "最低  "+root.dataSet.low+"      最高  "+root.dataSet.high
            font.pixelSize: 11 * root.theme.fontScale
            color: root.theme.muted
            elide: Text.ElideRight
        }
    }
}
