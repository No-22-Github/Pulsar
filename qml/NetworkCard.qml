import QtQuick
import "../web/src/adaptive.mjs" as Adaptive

Item {
    id: card
    required property var appearance
    required property string title
    required property color ink
    required property var samples
    readonly property var layout: Adaptive.network(width, height, appearance.fontScale)

    Text {
        visible: card.layout.title
        x: card.layout.pad
        y: card.layout.strip ? (card.height - height) / 2 : card.layout.pad
        width: card.layout.titleW
        text: card.title
        textFormat: Text.PlainText
        font.family: card.appearance.fontFamily
        font.pixelSize: card.layout.titleSize
        font.bold: true
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 8
        color: card.ink
        elide: Text.ElideRight
    }
    Repeater {
        model: ["rx", "tx"]
        Item {
            required property int index
            required property string modelData
            readonly property var box: card.layout.boxes[index]
            readonly property color accent: index ? "#ff9800" : "#00e676"
            readonly property string arrow: index ? "↑ " : "↓ "
            x: box.x
            y: box.y
            width: box.w
            height: box.h

            Text {
                visible: card.layout.label > 0
                y: card.layout.offset
                width: parent.width
                height: card.layout.label * 1.45
                text: parent.arrow + (index ? "Upload" : "Download")
                color: card.appearance.muted
                font.family: card.appearance.fontFamily
                font.pixelSize: Math.max(1,card.layout.label)
                fontSizeMode: Text.Fit
                minimumPixelSize: 6
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                y: card.layout.offset + card.layout.label * 1.45
                width: parent.width
                height: card.layout.number * 1.24
                text: (card.layout.label ? "" : parent.arrow) + Adaptive.speed((card.samples.info || {})[modelData])
                font.family: card.appearance.fontFamily
                font.pixelSize: card.layout.number
                font.bold: true
                fontSizeMode: Text.Fit
                minimumPixelSize: 5
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                color: parent.accent
            }
            Loader {
                active: card.layout.trend && (card.samples[modelData] || []).length > 1
                anchors.bottom: parent.bottom
                width: parent.width
                height: parent.height * .43
                sourceComponent: Component {
                    Trend {
                        points: card.samples[modelData] || []
                        ink: index ? "#ff9800" : "#00e676"
                    }
                }
            }
        }
    }
}
