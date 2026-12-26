import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

ColumnLayout {
    id: root
    objectName: "dockerDetail"
    required property var card
    required property var row
    component ActionButton: Button {
        id: button
        implicitWidth: 74
        implicitHeight: 38
        opacity: enabled ? 1 : .45
        background: Rectangle {
            radius: 9
            color: Qt.rgba(root.cardTint.r,root.cardTint.g,root.cardTint.b,button.down ? .28 : .1)
        }
        contentItem: Text {
            text:button.text
            color:root.cardTint
            horizontalAlignment:Text.AlignHCenter
            verticalAlignment:Text.AlignVCenter
        }
    }
    readonly property color cardTint:card.color
    property string target: ""
    property string verb: ""
    readonly property var names: ({start:"启动",stop:"停止",restart:"重启"})
    Text {
        Layout.fillWidth:true
        color:board.display.muted
        text: root.row.pending ? "正在执行…" : root.row.error || (root.row.total ?
              "运行中  " + root.row.running + " / " + root.row.total + (root.row.total>64?"   ·   显示前 64 个":"") : "暂无容器")
    }
    Text {
        Layout.fillWidth:true
        visible:!!root.row.version
        text:"Docker  "+root.row.version+"     ·     "+root.row.images+" 个镜像     ·     "+root.row.storage
        color:board.display.foreground
        elide:Text.ElideRight
    }
    ListView {
        Layout.fillWidth:true
        Layout.fillHeight:true
        clip:true
        model:root.row.containers || []
        delegate: ColumnLayout {
            id: entry
            required property var modelData
            width:ListView.view.width
            spacing:5
            Text {
                Layout.fillWidth:true
                text:entry.modelData.name + "    ·    " + entry.modelData.state
                color:entry.modelData.state==="running"?root.card.color:board.display.muted
                textFormat:Text.PlainText
                font.bold:true
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth:true
                text:[entry.modelData.image,entry.modelData.cpu,entry.modelData.memory].filter(Boolean).join("    ·    ")
                color:board.display.foreground
                textFormat:Text.PlainText
                elide: Text.ElideRight
            }
            Row {
                visible:entry.modelData.allowed
                enabled:!root.row.pending && !root.row.stale && !root.target
                spacing:8
                Repeater {
                    model:entry.modelData.state==="running"?["stop","restart"]:["start"]
                    ActionButton {
                        required property string modelData
                        text:root.names[modelData]
                        onClicked:{ root.target=entry.modelData.name;root.verb=modelData }
                    }
                }
            }
            Item {height:10}
        }
    }
    RowLayout {
        visible:!!root.target
        Text {Layout.fillWidth:true;color:board.display.foreground;text:(root.names[root.verb]||"")+" "+root.target+"？";elide:Text.ElideRight}
        ActionButton {text:"取消";onClicked:root.target=""}
        ActionButton {enabled:!root.row.refreshing;text:"确认";onClicked:{board.dockerRequest(root.verb,root.target);root.target=""}}
    }
}
