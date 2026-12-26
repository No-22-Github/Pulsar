import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../web/src/health.mjs" as Health

Page {
    id: page
    required property var card
    signal dismiss()
    readonly property var cfg: board.display
    readonly property var itemData: board.values[card.id] || ({})
    readonly property var stats: itemData.service || ({})
    readonly property bool wide: width >= 650
    readonly property bool running: !!itemData.on
    readonly property color accent: cfg.accent
    readonly property color ink: cfg.foreground
    readonly property color faint: cfg.muted
    readonly property color line: Qt.rgba(ink.r, ink.g, ink.b, .105)
    readonly property color signalColor: itemData.error || itemData.text === "failed" ? "#ff917e" : running ? accent : faint
    readonly property var messages: itemData.log ? itemData.log.split("\n").reverse() : itemData.events || []
    property string problem: ""
    readonly property string warning: problem || itemData.actionError || itemData.error || ""
    background: Rectangle { color: page.cfg.background }
    component Copy: Text {
        color: page.ink
        font.pixelSize: 14
        font.family: page.cfg.font_family || Qt.application.font.family
        textFormat: Text.PlainText
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Action: Button {
        id: action
        property color tone: page.ink
        property bool primary: false
        implicitWidth: Math.max(44, label.implicitWidth + 28)
        implicitHeight: 44
        opacity: enabled ? 1 : .4
        background: Rectangle {
            radius: 12
            color: action.primary ? page.accent : Qt.rgba(action.tone.r, action.tone.g, action.tone.b, action.down ? .24 : .08)
            opacity: action.down ? .65 : 1
        }
        contentItem: Copy {
            id: label
            color: action.primary ? "#101816" : action.tone
            text: action.text
            horizontalAlignment: Text.AlignHCenter
            font.weight: Font.DemiBold
        }
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: page.wide ? 20 : 14
        spacing: 16
        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            Action {
                text: "‹"
                Accessible.name: "返回"
                onClicked: page.dismiss()
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Copy { text: page.card.title; font.bold: true; font.pixelSize: 21; Layout.fillWidth: true }
                Copy { text: page.card.control.unit; color: page.faint; font.pixelSize: 12; Layout.fillWidth: true }
            }
            Copy {
                visible: page.wide && !!page.itemData.time
                color: page.faint
                font.pixelSize: 12
                text: "更新于 " + Qt.formatTime(new Date((page.itemData.time || 0)*1000),"HH:mm:ss")
            }
            Action {
                text: page.itemData.refreshing ? "刷新中" : "刷新"
                enabled: !page.itemData.refreshing && !page.itemData.pending
                onClicked: { page.problem = ""; board.refresh(page.card.id) }
            }
        }
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: page.wide ? 2 : 1
            rowSpacing: 14
            columnSpacing: 16
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: page.wide
                Layout.preferredWidth: page.wide ? page.width*.41 : 1
                Layout.preferredHeight: page.wide ? 1 : Math.min(280, page.height*.41)
                radius: 18
                color: page.cfg.surface
                border.color: page.line
                gradient: Gradient {
                    GradientStop {position: 0; color: Qt.tint(page.cfg.surface,Qt.rgba(page.signalColor.r,page.signalColor.g,page.signalColor.b,.095))}
                    GradientStop {position: 1; color: page.cfg.surface}
                }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: parent.height > 250 ? 22 : 12
                    spacing: 8
                    RowLayout {
                        Layout.fillHeight: true
                        spacing: 16
                        Rectangle {
                            implicitWidth: Math.min(64,Math.max(32,page.height*.14))
                            implicitHeight: implicitWidth
                            radius: width/2
                            color: Qt.rgba(page.signalColor.r,page.signalColor.g,page.signalColor.b,.12)
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width*.52; height: width; radius: height/2
                                color: "transparent"; border.color: page.signalColor; border.width: 2
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width*.48; height: width; radius: height/2
                                    color: page.signalColor
                                }
                            }
                        }
                        ColumnLayout {
                            spacing: 3
                            Copy {
                                text: page.itemData.pending ? "执行中…" : Health.serviceLabel(page.itemData)
                                font.pixelSize: page.height < 350 ? 23 : 32
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                            }
                            Copy {
                                text: [page.itemData.text, page.stats.substate].filter(Boolean).join("   /   ")
                                color: page.signalColor
                                Layout.fillWidth: true
                            }
                        }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: page.line }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Repeater {
                            model: [["运行时长",Health.duration(page.stats.uptime)],["进程 ID",page.stats.pid || "—"],["自动重启",page.stats.restarts ?? "—"]]
                            ColumnLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                spacing: 4
                                Copy {text: modelData[0]; color: page.faint; font.pixelSize: 12}
                                Copy {text: modelData[1]; font.pixelSize: 18; font.weight: Font.DemiBold; Layout.fillWidth: true}
                            }
                        }
                    }
                    Copy {visible: !!page.warning; text: page.warning; color: "#ffb362"; Layout.fillWidth: true; font.pixelSize: 12}
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 9
                        Repeater {
                            model: [["start","启动"],["restart","重启"],["stop","停止"]]
                            Action {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                text: modelData[1]
                                tone: modelData[0]==="stop" ? "#ff9886" : page.ink
                                primary: modelData[0] === (page.running ? "restart" : "start")
                                enabled: !page.itemData.pending && !(modelData[0]==="start" && page.running) &&
                                    !(modelData[0]==="stop" && page.itemData.text==="inactive")
                                onClicked: page.problem = board.control(page.card.id, modelData[0])
                            }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: page.wide ? page.width*.54 : 1
                Layout.preferredHeight: 1
                color: page.cfg.surface
                radius: 18
                border.color: page.line
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 12
                    RowLayout {
                        Layout.fillWidth: true
                        Copy {text: page.itemData.log ? "服务日志" : "状态记录"; font.pixelSize: 17; font.weight: Font.DemiBold; Layout.fillWidth: true}
                        Copy {text: "最新在前"; color: page.faint; font.pixelSize: 12}
                    }
                    ListView {
                        id: logList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: page.messages
                        ScrollBar.vertical: ScrollBar {}
                        delegate: Item {
                            required property string modelData
                            width: logList.width
                            height: Math.max(42, message.implicitHeight+20)
                            Rectangle {width: parent.width; height: 1; color: page.line}
                            Copy {y: 11; text: modelData.slice(0,8); font.pixelSize: 12; color: page.faint; font.family: "monospace"}
                            Copy {
                                id: message
                                x: 76; y: 10; width: parent.width-84
                                text: modelData.slice(9)
                                wrapMode: Text.Wrap
                                elide: Text.ElideNone
                                font.pixelSize: 13
                            }
                        }
                    }
                }
            }
        }
    }
}
