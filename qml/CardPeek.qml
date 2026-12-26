import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../web/src/adaptive.mjs" as Adaptive
import "../web/src/health.mjs" as Health

Item {
    id: root
    required property var card
    property bool expanded: false
    property string field: card.type === "network" ? "rx" : card.path
    property int seconds: card.interval > 60 ? 86400 : 300
    signal dismiss()
    signal openDetail(string metric, int period)
    signal inspect(string path)
    signal edit()
    readonly property var cfg: board.display
    readonly property string detail: String(board.plugins[card.type]?.detail || "")
    readonly property bool docker: card.type === "plugin:docker"
    readonly property var row: board.values[card.id] || ({})
    readonly property var info: board.values["@" + card.source]?.info || ({})
    readonly property bool history: card.type === "history"
    readonly property bool journal: card.type === "journal" || card.type === "service"
    readonly property bool clock: card.type === "clock"
    readonly property string kind: card.system ? field : ""
    readonly property bool network: kind === "rx" || kind === "tx"
    readonly property bool wide: panel.width >= 590
    readonly property bool hardware: ["cpu","memory","disk","battery","rx","tx"].includes(kind)
    readonly property string unit: network ? "KiB/s" : hardware ? "%" : card.unit
    readonly property color ink: cfg.foreground
    readonly property color faint: cfg.muted
    readonly property color tint: kind === "memory" ? "#56b4ff" : kind === "disk" ? "#4fd9f3" : kind === "tx" ? "#ffb466" : card.color
    readonly property color line: Qt.rgba(ink.r,ink.g,ink.b,.10)
    readonly property string warning: row.actionError || (row.stale ? "数据已过期" : row.error || Health.status(card,row))
    readonly property double sampleTime: row.time || 0
    readonly property var seriesData: {
        const sample = sampleTime
        return docker || journal || clock ? ({}) : board.metricTimeline(card.id,field,seconds)
    }
    readonly property var upload: {
        const sample = sampleTime
        return kind === "rx" ? board.metricTimeline(card.id,"tx",seconds) : ({})
    }
    property date now: new Date()
    Timer {running: root.clock; repeat:true; interval:1000; onTriggered: root.now=new Date()}
    function val(x, digits=1, suffix="") {return x == null ? "—" : Number(x).toFixed(digits)+suffix}
    function bytes(x) {
        if (!Number.isFinite(x)) return "—"
        const n = Math.max(0,Math.min(4,Math.floor(Math.log(Math.max(1,x))/Math.log(1024))))
        return val(x/Math.pow(1024,n),1," "+["B","KiB","MiB","GiB","TiB"][n])
    }
    function metric(x) {
        return network ? Adaptive.speed(x) : Number(x.toFixed(2)) + (unit ? " "+unit : "")
    }
    function current() {
        if(clock) return Qt.formatTime(now,"HH:mm:ss")
        if(journal) return card.type==="service" ? Health.serviceLabel(row) : row.state || "—"
        if(network) return (kind === "rx" ? "↓ " : "↑ ") + Adaptive.speed(info[kind])
        if(hardware) return val(info[kind],1," %")
        return row.text == null ? "—" : row.text + (unit ? " "+unit : "")
    }
    function facts() {
        const s = info
        if(clock) return [["日期",Qt.formatDate(now,"yyyy-MM-dd")],["星期","周"+"日一二三四五六"[now.getDay()]]]
        if(journal) return [["服务",card.control.unit || row.unit || card.source],["进程 ID",row.service?.pid || "—"],["运行时长",Health.duration(row.service?.uptime)]]
        if(kind==="cpu") return [["核心温度",val(s.cpuTemp,1," °C")],["负载 1 / 5 / 15 分",[s.load,s.load5,s.load15].map(x=>val(x,2)).join("   ")]]
        if(kind==="memory") return [["已用 / 总量",s.memoryNote?.replace(" GB"," GiB")],["可用内存",bytes(s.MemAvailable*1048576)],["文件缓存",bytes(s.Cached*1048576)],["交换区已用",s.SwapTotal ? bytes((s.SwapTotal-s.SwapFree)*1048576) : "—"]]
        if(network) return [[kind==="rx"?"↑ 上传":"↓ 下载",Adaptive.speed(s[kind==="rx"?"tx":"rx"])],["累计接收",bytes(s.rxBytes)],["累计发送",bytes(s.txBytes)],["活动接口",(s.interfaces||[]).join(" · ") || "—"]]
        if(kind==="disk") return [["已用 / 总量",s.diskNote?.replace(" GB"," GiB")],["可用空间",bytes(s.diskFree)],["文件系统",s.diskFs],["挂载点","/"]]
        if(kind==="battery") return [["外部电源",s.batteryOnline==null?s.batteryNote:s.batteryOnline?"已连接":"未连接"],["电池电压",val(s.batteryVoltage,3," V")],["电流",val(s.batteryCurrent,0," mA")],["功率",val(s.batteryPower,2," W")]]
        return [["来源",card.origin || card.source],["刷新间隔",card.interval+" 秒"],["数据点",seriesData.count || 0]]
    }
    component Label: Text {
        color: root.ink
        textFormat: Text.PlainText
        font.family: root.cfg.font_family || Qt.application.font.family
        font.pixelSize: 14
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    component Pill: Button {
        id: button
        property bool selected: false
        implicitWidth: Math.max(42,label.implicitWidth+22)
        implicitHeight: 37
        opacity: enabled ? 1 : .45
        background: Rectangle {
            radius: 10
            color: button.selected ? root.tint : button.down ? root.line : Qt.rgba(root.ink.r,root.ink.g,root.ink.b,.055)
        }
        contentItem: Label {
            id: label
            text: button.text
            color: button.selected ? "#101820" : root.ink
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 13
            font.weight: Font.Medium
        }
    }
    Rectangle {anchors.fill:parent; color:root.expanded ? root.cfg.background : "#ac000000"}
    MouseArea {
        anchors.fill: parent
        onClicked: if (!root.expanded) root.dismiss()
        onWheel: wheel => wheel.accepted=true
    }
    NumberAnimation {target:root;property:"opacity";from:0;to:1;duration:120;running:!root.expanded}
    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: root.expanded ? parent.width : Math.min(798,parent.width-(parent.width>660?76:26))
        height: root.expanded ? parent.height : Math.min(parent.height-32,root.wide?350:610)
        radius: root.expanded ? 0 : 24
        color: root.expanded ? root.cfg.background : root.cfg.surface
        border.color: root.expanded ? "transparent" : root.line
        NumberAnimation {target:panel; property:"scale";from:.96;to:1;duration:155;easing.type:Easing.OutCubic;running:!root.expanded}
        MouseArea {anchors.fill:parent}
        Flickable {
            anchors.fill:parent
            anchors.margins: root.wide ? 21 : 16
            contentWidth: width
            contentHeight: body.height
            boundsBehavior: Flickable.StopAtBounds
            clip:true
            ColumnLayout {
                id:body
                width:parent.width
                height:Math.max(implicitHeight,panel.height-(root.wide?42:32))
                spacing:12
                RowLayout {
                    Layout.fillWidth:true
                    spacing:10
                    Pill {visible: root.expanded; text:"‹"; Accessible.name:"返回";onClicked:root.dismiss()}
                    Label {text:root.card.title; font.pixelSize:20; font.weight:Font.DemiBold;Layout.fillWidth:true}
                    Row {
                        spacing:4
                        visible: root.history
                        Repeater {
                            model:[["cpu","CPU"],["memory","内存"],["rx","网络"]]
                            Pill {
                                required property var modelData
                                selected:root.field===modelData[0]
                                text:modelData[1]
                                onClicked:root.field=modelData[0]
                            }
                        }
                    }
                    Pill {visible:!root.expanded;text:"×";Accessible.name:"关闭";onClicked:root.dismiss()}
                }
                Rectangle {Layout.fillWidth:true;height:1;color:root.line}
                Loader {
                    id: pluginDetail
                    Layout.fillWidth:true
                    Layout.fillHeight:true
                    Layout.minimumHeight:150
                    visible: !!root.detail && status !== Loader.Error
                    Component.onCompleted: if (root.detail) setSource(root.detail, {
                        card: Qt.binding(() => root.card),
                        row: Qt.binding(() => root.row)
                    })
                }
                GridLayout {
                    visible: !pluginDetail.visible
                    columns:root.wide?2:1
                    Layout.fillHeight:true
                    Layout.fillWidth:true
                    columnSpacing:26
                    rowSpacing:16
                    ColumnLayout {
                        Layout.fillWidth:true
                        Layout.preferredWidth:root.wide?255:1
                        Layout.maximumWidth:root.wide?310:Infinity
                        Layout.alignment:Qt.AlignVCenter
                        spacing:10
                        Label {
                            text:root.current()
                            font.pixelSize:root.wide?37:32
                            font.weight:Font.DemiBold
                            color:root.tint
                            minimumPixelSize:16
                            fontSizeMode:Text.HorizontalFit
                            Layout.fillWidth:true
                        }
                        RowLayout {
                            visible:root.kind==="cpu"
                            spacing:5
                            Layout.fillWidth:true
                            Repeater {
                                model:root.kind==="cpu"?(root.info.cores || []).slice(0,12):[]
                                ColumnLayout {
                                    required property real modelData
                                    required property int index
                                    Layout.fillWidth:true
                                    Layout.preferredWidth:1
                                    spacing:3
                                    Rectangle {
                                        radius:4;color:root.line
                                        Layout.fillWidth:true
                                        implicitHeight:42
                                        Rectangle {
                                            anchors.bottom:parent.bottom
                                            radius:4;width:parent.width
                                            height:Math.max(2,parent.height*modelData)
                                            color:root.tint
                                        }
                                    }
                                    Label {text:Math.round(modelData*100)+"%";font.pixelSize:10;Layout.alignment:Qt.AlignHCenter}
                                }
                            }
                        }
                        Repeater {
                            model:root.facts()
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth:true
                                Label {text:modelData[0];color:root.faint;font.pixelSize:13}
                                Label {
                                    text:modelData[1] ?? "—"
                                    Layout.fillWidth:true;horizontalAlignment:Text.AlignRight
                                    font.pixelSize:13;minimumPixelSize:10;fontSizeMode:Text.HorizontalFit
                                    color:modelData[0]==="↑ 上传"?"#ffb466":root.ink
                                }
                            }
                        }
                    }
                    ColumnLayout {
                        visible:!root.clock && !root.journal
                        Layout.fillWidth:true
                        Layout.fillHeight:true
                        Layout.preferredWidth:root.wide?440:1
                        spacing:6
                        RowLayout {
                            Layout.fillWidth:true
                            Label {text:root.network?"流量趋势":"历史趋势";color:root.faint;Layout.fillWidth:true;font.pixelSize:13}
                            Repeater {
                                model:[[300,"5 分钟"],[3600,"1 小时"],[86400,"24 小时"]]
                                Pill {
                                    required property var modelData
                                    selected:root.seconds===modelData[0]
                                    text:modelData[1];implicitHeight:32
                                    onClicked:root.seconds=modelData[0]
                                }
                            }
                        }
                        Timeline {
                            visible:!!root.seriesData.count
                            Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:108
                            samples:root.seriesData;secondary:root.upload
                            ink:root.tint;muted:root.faint;unit:root.unit
                        }
                        Label {
                            visible:!root.seriesData.count
                            text:root.row.text != null && root.row.number==null ? "文本数据无数值趋势" : "此时段暂无数值样本"
                            color:root.faint; Layout.fillHeight:true;Layout.alignment:Qt.AlignHCenter
                        }
                        RowLayout {
                            visible:!!root.seriesData.count
                            Layout.fillWidth:true
                            Label {
                                visible: root.kind==="rx"
                                Layout.fillWidth: true
                                text:"↓ 峰值  "+Adaptive.speed(root.seriesData.max)
                                color:root.tint; font.pixelSize:12
                            }
                            Label {
                                visible:root.kind==="rx"
                                Layout.fillWidth:true
                                horizontalAlignment:Text.AlignRight
                                text:"↑ 峰值  "+Adaptive.speed(root.upload.count ? root.upload.max : null)
                                color:"#ffb466";font.pixelSize:12
                            }
                            Repeater {
                                model:root.kind==="rx"?[]:["min","mean","max"]
                                Label {
                                    required property string modelData
                                    required property int index
                                    Layout.fillWidth:true
                                    Layout.preferredWidth:1
                                    horizontalAlignment:index===2?Text.AlignRight:index===1?Text.AlignHCenter:Text.AlignLeft
                                    text:["最低","平均","峰值"][index]+"  "+root.metric(root.seriesData[modelData]||0)
                                    font.pixelSize:12;minimumPixelSize:10;fontSizeMode:Text.HorizontalFit
                                }
                            }
                        }
                    }
                    ListView {
                        visible:root.journal
                        Layout.fillWidth:true;Layout.fillHeight:true;Layout.preferredWidth:root.wide?440:1
                        Layout.minimumHeight:135;clip:true
                        model:root.row.log?root.row.log.split("\n").reverse():(root.row.events||[])
                        delegate:Label {
                            required property string modelData
                            width:ListView.view.width;text:modelData;font.pixelSize:13
                            wrapMode:Text.Wrap;elide:Text.ElideNone;bottomPadding:12
                        }
                    }
                    Label {
                        visible:root.clock
                        text:Qt.formatDateTime(root.now,"yyyy年M月d日  dddd")
                        Layout.fillWidth:true;color:root.faint
                    }
                }
                Label {
                    Layout.fillWidth:true
                    visible: root.expanded && root.kind==="rx"
                    color: root.faint; font.pixelSize:13
                    text:"平均下载   " + Adaptive.speed(root.seriesData.count ? root.seriesData.mean : null) + "       平均上传   " + Adaptive.speed(root.upload.count ? root.upload.mean : null)
                }
                Label {
                    Layout.fillWidth:true
                    visible:root.expanded && !root.docker
                    color:root.faint;font.pixelSize:13;wrapMode:Text.Wrap;elide:Text.ElideNone
                    text:[root.card.origin,root.card.source+" / "+root.field,root.card.interval+" 秒采样", (root.seriesData.count||0)+" 个样本",
                        root.card.limits?.alert_below!=null?"下限 "+root.card.limits.alert_below:"",
                        root.card.limits?.alert_above!=null?"上限 "+root.card.limits.alert_above:""].filter(Boolean).join("     ·     ")
                }
                Rectangle {Layout.fillWidth:true;height:1;color:root.line}
                RowLayout {
                    Layout.fillWidth:true
                    Label {
                        Layout.fillWidth:true;font.pixelSize:12;color:root.warning?"#ffb362":root.faint
                        text:(root.warning ? root.warning+"   ·   " : "") + (root.row.time?"更新于  "+Qt.formatTime(new Date(root.row.time*1000),"HH:mm:ss"):root.card.source)
                    }
                    Pill {
                        visible:root.docker || !root.card.system
                        text:root.row.refreshing?"刷新中":"刷新";enabled:!root.row.refreshing
                        onClicked:root.docker ? board.dockerRequest("list","") : board.refresh(root.card.id)
                    }
                    Pill {
                        visible:root.expanded && root.hardware
                        text:({cpu:"核心详情",memory:"内存详情",disk:"存储分区",battery:"电池详情"})[root.kind]||"网络接口"
                        onClicked:root.inspect(root.field)
                    }
                    Pill {
                        text:root.expanded||root.clock?"编辑卡片":root.card.type==="service"?"管理服务  ›":"详细信息  ›"
                        onClicked:if(root.expanded)root.edit();else root.openDetail(root.field,root.seconds)
                    }
                }
            }
        }
    }
}
