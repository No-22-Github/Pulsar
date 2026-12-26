import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property double value: 0.0 // 0.0 到 1.0
    property string centerText: "0%"
    property string subText: ""
    property color primaryColor: "#00E5FF"
    required property var appearance
    readonly property color bgColor: appearance.track
    property color textColor: "white"
    property int strokeWidth: 8

    // Qt Quick's software renderer does not draw the multisampled Shape.
    // Preserve the same measurements on framebuffer and software Wayland.
    readonly property real radius: Math.max(0,(Math.min(width,height)-strokeWidth)/2)
    readonly property bool raster: GraphicsInfo.api === GraphicsInfo.Software
    Canvas {
        id: ring
        visible: root.raster
        anchors.fill: parent
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: if (visible) requestPaint()
        onHeightChanged: if (visible) requestPaint()
        Connections {
            target: root
            function onStrokeWidthChanged() { if (ring.visible) ring.requestPaint() }
            function onValueChanged() { if (ring.visible) ring.requestPaint() }
            function onBgColorChanged() { if (ring.visible) ring.requestPaint() }
            function onPrimaryColorChanged() { if (ring.visible) ring.requestPaint() }
        }
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.lineWidth = root.strokeWidth
            c.lineCap = "round"
            const r = root.radius
            if (!r) return
            c.beginPath()
            c.arc(width / 2, height / 2, r, 0, Math.PI * 2)
            c.strokeStyle = root.bgColor
            c.stroke()
            if (root.value > 0) {
                c.beginPath()
                c.arc(width / 2, height / 2, r, -Math.PI / 2, 2 * Math.PI * root.value - Math.PI / 2)
                c.strokeStyle = root.primaryColor
                c.stroke()
            }
        }
    }
    Shape {
        visible: !root.raster
        id: shape
        anchors.fill: parent
        layer.enabled: !root.raster
        layer.samples: 4 // 抗锯齿

        // 1. 背景圆环
        ShapePath {
            strokeColor: root.bgColor
            strokeWidth: root.strokeWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root.radius
                radiusY: (root.height - root.strokeWidth) / 2
                startAngle: 0
                sweepAngle: 360
            }
        }

        // 2. 进度圆环
        ShapePath {
            strokeColor: root.primaryColor
            strokeWidth: root.strokeWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root.radius
                radiusY: (root.height - root.strokeWidth) / 2
                startAngle: -90 // 从12点钟方向开始
                sweepAngle: 360 * root.value
            }
        }
    }

    // 中心文字
    Column {
        anchors.centerIn: parent
        spacing: Math.min(4,root.height*.025)
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.width * .74
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.family: root.appearance.fontFamily
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 6
            text: root.centerText
            color: root.textColor
            font.pixelSize: Math.max(6,root.height * Math.min(root.subText ? .24 : .28,.2*root.appearance.fontScale))
            font.bold: true
        }
        Text {
            visible: root.subText !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.width * .74
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            font.family: root.appearance.fontFamily
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 6
            text: root.subText
            color: root.appearance.muted
            font.pixelSize: Math.max(6,root.height * Math.min(.125,.1*root.appearance.fontScale))
        }
    }
}