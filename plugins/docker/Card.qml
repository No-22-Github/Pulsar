import QtQuick
import QtQuick.Layouts

Item {
    id: root
    objectName: "dockerSummary"
    required property var card
    required property var row
    required property var theme
    readonly property var items: row.containers || []
    component Label: Text {
        font.family: root.theme.fontFamily
        font.pixelSize: 13 * root.theme.fontScale
        color: root.theme.fg
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Math.min(14,root.height*.09)
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Label {text: root.card.title; Layout.fillWidth:true; font.bold:true}
            Label {
                text: root.row.total == null ? "—" : root.row.running + " / " + root.row.total
                font.pixelSize: Math.min(28,Math.max(16,root.height*.16))
                font.bold: true
                color: root.card.color
            }
        }
        Rectangle {
            Layout.fillWidth: true
            height: 4
            radius: 2
            color: root.theme.track
            Rectangle {
                height: 4
                radius: 2
                color: root.card.color
                width: parent.width * (root.row.total ? root.row.running/root.row.total : 0)
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.row.error && !root.items.length && !!root.row.version
            Repeater {
                model: [["引擎",root.row.version],["本地镜像",root.row.images],["存储",root.row.storage]]
                ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    visible: root.width > 230 || modelData[0] !== "存储"
                    Label {Layout.fillWidth:true; text:parent.modelData[0];color:root.theme.muted}
                    Label {Layout.fillWidth:true; text:parent.modelData[1] ?? "—";font.bold:true;font.pixelSize:15*root.theme.fontScale}
                }
            }
        }
        Label {
            Layout.fillWidth:true
            Layout.fillHeight:true
            visible: !!root.row.error || (!root.items.length && !root.row.version)
            text: root.row.error || (root.row.time ? "暂无容器" : "正在连接…")
            color: root.theme.muted
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.row.error && root.items.length > 0
            interactive: false
            clip: true
            model: root.items
            delegate: RowLayout {
                required property var modelData
                width: ListView.view.width
                height: 24 * root.theme.fontScale
                Rectangle {width:7;height:7;radius:4;color:modelData.state==="running"?root.card.color:root.theme.muted}
                Label {Layout.fillWidth:true;text:modelData.name}
                Label {text:modelData.cpu || modelData.state; color:root.theme.muted}
                Label {visible:root.width>240; text:modelData.memory||"";color:root.theme.muted}
            }
        }
    }
}
