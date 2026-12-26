import QtQuick
import "../web/src/adaptive.mjs" as Adaptive
import QtQuick.Layouts
import "../web/src/health.mjs" as Health
import QtQuick.Controls.impl

// Orbital's dashboard components, bound to a configurable block.
Item {
    id: root
    required property var b
    required property var v
    readonly property var system: board.values["@" + b.source] || ({})
    readonly property var info: system.info || ({})
    readonly property real fraction: Math.max(0, Math.min(1, Number(v.text || 0) / 100))
    readonly property color fg: b.css.color || board.display.foreground || "#ffffff"
    readonly property color muted: b.css.color ? Qt.rgba(fg.r, fg.g, fg.b, .72) : board.display.muted || "#aaaaaa"
    readonly property color track: Qt.rgba(fg.r, fg.g, fg.b, .095)
    readonly property string fontFamily: b.font_family || board.display.font_family || Qt.application.font.family
    readonly property real fontScale: b.font_scale || board.display.font_scale || 1
    readonly property bool horizontal: width > height * 1.65
    readonly property var chartPlan: b.type === "history" ? Adaptive.historyLayout(width, height, fontScale) : null
    Loader {
        anchors.margins: root.chartPlan ? root.chartPlan.pad : 0
        anchors.fill: parent
        sourceComponent: root.b.type.startsWith("plugin:") ? pluginCard : ({
                http_switch: toggleCard,
                service: serviceCard,
                toggle: toggleCard,
                journal: journalCard,
                clock: clock,
                sparkline: sparkline,
                ring: ring,
                network: network,
                history: history,
                icon: icon
            })[root.b.type] || metric
    }
    Component {
        id: pluginCard
        Loader {
            id: host
            property string entry: String(board.plugins[root.b.type]?.url || "")
            function loadCard() {
                if (!entry) { source = ""; return }
                setSource(entry, {
                    card: Qt.binding(() => root.b),
                    row: Qt.binding(() => root.v),
                    theme: root
                })
            }
            onEntryChanged: loadCard()
            Text {
                anchors.centerIn: parent
                visible: !host.entry || host.status === Loader.Error
                color: root.muted
                text: "插件不可用 · " + root.b.type.slice(7)
            }
        }
    }
    // Keep the last successful reading visible on a failed refresh.
    Rectangle {
        visible: !!root.v.stale && root.b.type !== "clock" && root.b.type !== "icon"
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Math.min(12, root.width * .08, root.height * .11)
        width: 6
        height: 6
        radius: 3
        color: "#ffb459"
        Accessible.name: qsTr("Stale data")
    }
    Component {
        id: serviceCard
        Item {
            readonly property color tone: root.v.error || root.v.text === "failed" ? "#ff917e" : root.v.on ? root.b.color : root.muted
            id: summary
            Column {
                anchors.centerIn: parent
                width: parent.width*.83
                spacing: Math.min(11,root.height*.06)
                Row {
                    spacing: 7
                    Rectangle { width: 8; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: summary.tone }
                    Text {
                        text: root.b.title
                        width: summary.width*.83-16
                        textFormat: Text.PlainText
                        color: root.muted
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: Math.min(15*root.fontScale,root.height*.22)
                    }
                }
                Text {
                    width: parent.width
                    text: root.v.pending ? "执行中…" : Health.serviceLabel(root.v)
                    textFormat: Text.PlainText
                    font.family: root.fontFamily
                    font.pixelSize: Math.min(29*root.fontScale,root.height*.31,root.width*.21)
                    font.weight: Font.DemiBold
                    color: root.fg
                    elide: Text.ElideRight
                }
                Text {
                    visible: root.height >= 100
                    text: root.v.actionError || (root.v.on && root.v.service ? "PID " + (root.v.service.pid || "—") + "   ·   " + Health.duration(root.v.service.uptime) : root.b.control.unit)
                    textFormat: Text.PlainText
                    width: parent.width
                    color: root.v.actionError ? "#ffb362" : root.muted
                    font.family: root.fontFamily
                    font.pixelSize: 12*root.fontScale
                    elide: Text.ElideRight
                }
            }
        }
    }
    Component {
        id: toggleCard
        Item {
            id: toggleBody
            readonly property bool localSwitch: root.b.type === "toggle"
            readonly property bool enabledSetting: localSwitch ? !!board.display[root.b.path] : !!root.v.on
            readonly property bool showState: !localSwitch && (root.b.type === "service" ||
                root.v.pending || root.v.actionError || root.v.error || root.v.on === undefined)
            readonly property real knob: Math.min(26, height*.36, width*.26)
            Column {
                anchors.centerIn: parent
                width: parent.width*.86
                spacing: Math.min(parent.height*.08,10)
                Text {
                    text: root.b.title
                    textFormat: Text.PlainText
                    color: root.fg
                    font.family: root.fontFamily
                    font.pixelSize: Math.min(16*root.fontScale, root.height*.24)
                    horizontalAlignment: Text.AlignHCenter
                    width: parent.width
                    elide: Text.ElideRight
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !toggleBody.showState
                    height: toggleBody.knob
                    width: height*1.8
                    radius: height/2
                    color: toggleBody.enabledSetting ? root.b.color : root.track
                    Rectangle {
                        x: toggleBody.enabledSetting ? parent.width-width-3 : 3
                        y: 3
                        width: Math.max(3,parent.height-6)
                        height: width
                        radius: width/2
                        color: "white"
                        Behavior on x { NumberAnimation { duration: 120 } }
                    }
                }
                Text {
                    visible: toggleBody.showState
                    text: root.v.pending ? "执行中…" : root.v.actionError || root.v.error || root.v.text || "读取中…"
                    textFormat: Text.PlainText
                    color: root.v.actionError || root.v.error ? "#ffb362" : toggleBody.enabledSetting ? root.b.color : root.muted
                    font.pixelSize: Math.min(14*root.fontScale, root.height*.23)
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }
            }
        }
    }
    Component {
        id: journalCard
        Column {
            anchors.fill: parent
            anchors.margins: Math.min(12,root.height*.1)
            spacing: 5
            Text {
                text: root.b.title + (root.v.state ? "   ·   " + root.v.state : "")
                textFormat: Text.PlainText
                width: parent.width
                elide: Text.ElideRight
                font.family: root.fontFamily
                font.bold: true
                font.pixelSize: 14*root.fontScale
                color: root.fg
            }
            Text {
                width: parent.width
                height: Math.max(0,parent.height-y)
                text: root.v.error || (root.v.log ? root.v.log.split("\n").reverse().join("\n") : "暂无日志")
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                clip: true
                color: root.v.error ? "#ffb362" : root.muted
                font.family: "monospace"
                font.pixelSize: 12*root.fontScale
            }
        }
    }
    Component {
        id: clock
        Item {
            id: dial
            property date now: new Date()
            readonly property bool side: width > height * 2.8
            readonly property bool dateVisible: width >= 78 && height >= 45
            readonly property real clockWidth: width * (side && dateVisible ? .52 : .9)
            readonly property real size: Math.min(108 * root.fontScale, clockWidth * .34,
                                                   height * (side || !dateVisible ? .68 : .46))
            Timer {
                // Align each tick to wall time so a delayed frame cannot accumulate drift.
                interval: Math.max(100, 60025 - Date.now() % 60000)
                running: true
                onTriggered: {
                    dial.now = new Date()
                    interval = 60025 - Date.now() % 60000
                    restart()
                }
            }
            Text {
                x: dial.side && dial.dateVisible ? dial.width * .04 : dial.width * .05
                width: dial.clockWidth
                y: dial.height * (dial.side || !dial.dateVisible ? .5 : .42) - height / 2
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatTime(dial.now, "HH:mm")
                color: root.fg
                font.family: root.fontFamily
                font.pixelSize: dial.size
                font.weight: Font.DemiBold
                font.letterSpacing: -dial.size * .035
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 8
            }
            Text {
                visible: dial.dateVisible
                width: dial.width * (dial.side ? .36 : .86)
                x: dial.width * (dial.side ? .59 : .07)
                y: (dial.side ? dial.height * .5 : dial.height * .42 + dial.size * .81) - height / 2
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDate(dial.now, "M月d日") + "  " + ["周日","周一","周二","周三","周四","周五","周六"][dial.now.getDay()]
                color: root.muted
                font.family: root.fontFamily
                font.pixelSize: Math.min(24 * root.fontScale, dial.height * .16, Math.max(11, dial.size * .3))
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 7
                elide: Text.ElideRight
            }
        }
    }
    Component {
        id: sparkline
        Item {
            id: spark
            readonly property real pad: Math.min(20, width * .085, height * .11)
            readonly property bool side: width > height * 2.25 && width >= 126
            readonly property bool drawPlot: side || height >= 72
            readonly property real textW: (width - 2 * pad) * (side ? .46 : 1)
            readonly property real textH: (height - 2 * pad) * (side || !drawPlot ? 1 : .58)
            readonly property bool hasSample: root.v.text != null && root.v.text !== "" && isFinite(Number(root.v.text))
            readonly property real sampleTime: root.v.time || 0
            readonly property int hourCount: root.v.hour?.length || 0
            readonly property bool hasHour: hourCount > 0
            property var samples: []

            // The board also emits updates for other cards. Repaint this chart only on its own samples.
            function refresh() {
                const points = hourCount > 1 || (hasHour && !(root.v.points?.length > 1))
                    ? root.v.hour.slice() : (root.v.points || []).slice()
                const latest = root.v.number ?? Number(root.v.text)
                if (hasSample && (!points.length || points[points.length - 1] !== latest))
                    points.push(latest)
                samples = points
            }
            Component.onCompleted: Qt.callLater(refresh)
            onHourCountChanged: Qt.callLater(refresh)
            onSampleTimeChanged: Qt.callLater(refresh)

            Text {
                x: spark.pad
                width: spark.textW - windowLabel.width
                y: spark.pad
                height: spark.textH * .37
                verticalAlignment: Text.AlignVCenter
                text: root.b.title
                textFormat: Text.PlainText
                font.family: root.fontFamily
                font.pixelSize: 14 * root.fontScale
                fontSizeMode: Text.Fit
                minimumPixelSize: 7
                color: root.muted
                elide: Text.ElideRight
            }
            Text {
                id: windowLabel
                x: spark.pad + spark.textW - width
                y: spark.pad
                height: spark.textH * .37
                verticalAlignment: Text.AlignVCenter
                text: spark.hasHour && spark.textW > 120 && !root.v.stale ? "  1h" : ""
                font.family: root.fontFamily
                font.pixelSize: Math.min(12 * root.fontScale, height * .76)
                color: root.muted
            }
            Text {
                x: spark.pad
                width: spark.textW
                y: spark.pad + spark.textH * .37
                height: spark.textH * .63
                verticalAlignment: Text.AlignVCenter
                text: spark.hasSample ? root.v.text + (root.b.unit ? " " + root.b.unit : "") : "—"
                textFormat: Text.PlainText
                font.family: root.fontFamily
                font.pixelSize: Math.min(52 * root.fontScale, height * .82)
                font.weight: Font.DemiBold
                fontSizeMode: Text.Fit
                minimumPixelSize: 8
                elide: Text.ElideRight
                color: root.fg
            }
            Item {
                visible: spark.drawPlot
                x: spark.side ? spark.width * .53 : spark.pad
                y: spark.side ? spark.pad : spark.pad + spark.textH
                width: spark.width - x - spark.pad
                height: spark.height - y - spark.pad
                Trend {
                    anchors.fill: parent
                    visible: spark.samples.length > 1
                    points: spark.samples
                    ink: root.b.color || board.display.accent
                }
                Text {
                    visible: spark.samples.length < 2
                    anchors.fill: parent
                    text: spark.hasSample ? qsTr("Collecting…") : qsTr("No data")
                    font.family: root.fontFamily
                    font.pixelSize: 12 * root.fontScale
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 6
                    verticalAlignment: Text.AlignVCenter
                    color: root.muted
                }
            }
        }
    }
    Component {
        id: ring
        Item {
            id: gauge
            readonly property var plan: Adaptive.gauge(width, height, root.fontScale)
            readonly property bool cpu: root.b.path === "cpu" && !!root.info.cores?.length && (!root.v.error || !!root.v.stale)
            readonly property real bodyHeight: plan.diameter + (plan.caption ? plan.caption + plan.gap : 0) + (plan.note ? plan.note + plan.gap : 0)
            readonly property real inset: plan.side ? Math.max(plan.pad, (width - plan.diameter - plan.gap - 150*root.fontScale)/2) : plan.pad
            readonly property real rightStart: plan.side ? dial.x + dial.width + plan.gap : plan.pad
            readonly property real rightWidth: Math.max(1,width-rightStart-inset)
            CircleProgress {
                id: dial
                appearance: root
                width: gauge.plan.diameter
                height: width
                x: gauge.plan.side ? gauge.inset : (gauge.width-width)/2
                y: (gauge.height-gauge.bodyHeight)/2
                strokeWidth: Math.max(2, Math.min(16,width*.083))
                value: root.fraction
                centerText: root.v.text != null ? Math.round(root.fraction*100) + "%" : "—"
                subText: gauge.plan.inside && width >= 52 ? root.b.title : ""
                primaryColor: {
                    switch (root.b.path) {
                    case "cpu": return cpuColor(value)
                    case "memory": return memColor(value)
                    case "disk": return diskColor(value)
                    case "battery": return batteryColor(value*100,root.info.batteryOnline ?? (root.info.batteryNote === "Charging"))
                    default: return root.b.color || board.display.accent
                    }
                }
                textColor: root.fg
            }
            Text {
                id: caption
                visible: !gauge.plan.inside
                x: gauge.rightStart
                width: gauge.rightWidth
                height: gauge.plan.side ? Math.min(30*root.fontScale, gauge.height*.44) : gauge.plan.caption
                y: gauge.plan.side ? gauge.height * (gauge.plan.extra ? .33 : .5) - height/2 : dial.y+dial.height+gauge.plan.gap
                horizontalAlignment: gauge.plan.side ? Text.AlignLeft : Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                font.family: root.fontFamily
                font.pixelSize: Math.max(7,Math.min(18*root.fontScale,height*.77))
                fontSizeMode: Text.Fit
                minimumPixelSize: 7
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: root.b.title
                color: root.fg
            }
            Item {
                id: annotation
                visible: gauge.plan.extra
                x: gauge.rightStart
                width: gauge.rightWidth
                height: gauge.plan.side ? Math.min(gauge.height*.3,22*root.fontScale) : gauge.plan.note
                y: gauge.plan.side ? gauge.height*.68-height/2 : dial.y+gauge.bodyHeight-height
                Row {
                    visible: gauge.cpu
                    anchors.verticalCenter: parent.verticalCenter
                    x: gauge.plan.side ? 0 : (parent.width-width)/2
                    spacing: 3
                    Repeater {
                        model: (root.info.cores || []).slice(0, Math.floor(annotation.width/10))
                        Rectangle {
                            width: 7; height: 7; radius: 2
                            color: root.cpuColor(modelData)
                        }
                    }
                }
                Text {
                    visible: !gauge.cpu
                    anchors.fill: parent
                    horizontalAlignment: gauge.plan.side ? Text.AlignLeft : Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 8
                    elide: Text.ElideRight
                    text: (!root.v.stale && root.v.error) ||
                          (root.b.path === "battery" && root.info.batteryOnline ? "Plugged in" :
                           root.info[root.b.path + "Note"]) || root.b.source
                    textFormat: Text.PlainText
                    color: root.muted
                    font.family: root.fontFamily
                    font.pixelSize: 12 * root.fontScale
                }
            }
        }
    }
    Component {
        id: network
        NetworkCard {
            appearance: root
            samples: root.system
            title: root.b.title
            ink: root.fg
        }
    }
    Component {
        id: history
        GridLayout {
            id: charts
            columns: root.chartPlan.columns
            uniformCellWidths: true
            rowSpacing: root.chartPlan.gap
            columnSpacing: root.chartPlan.columnGap
            Text {
                visible: root.chartPlan.title
                Layout.columnSpan: charts.columns
                Layout.fillWidth: true
                text: root.b.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: root.fontFamily
                font.pixelSize: root.chartPlan.titleSize
                font.bold: true
                color: root.fg
            }
            LineChart {
                appearance: root
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 1
                Layout.fillHeight: true
                plan: root.chartPlan
                chartTitle: plan.short ? "CPU" : "CPU Usage"
                reading: Adaptive.reading("cpu",root.info,width)
                datasets: [
                    {
                        label: "Total",
                        values: root.system.cpu || [],
                        color: "#ff5252"
                    }
                ]
                fixedMax: 100
                suffix: "%"
            }
            LineChart {
                appearance: root
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 1
                Layout.fillHeight: true
                plan: root.chartPlan
                chartTitle: plan.short ? "RAM" : "Memory Usage"
                reading: Adaptive.reading("memory",root.info,width)
                datasets: [
                    {
                        label: "RAM",
                        values: root.system.memory || [],
                        color: "#2196f3"
                    }
                ]
                fixedMax: 100
                suffix: "%"
            }
            LineChart {
                appearance: root
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.preferredHeight: 1
                Layout.fillHeight: true
                plan: root.chartPlan
                chartTitle: plan.short ? "Net" : "Network I/O"
                reading: Adaptive.reading("rx",root.info,width)
                datasets: [
                    {
                        label: "Down",
                        values: root.system.rx || [],
                        color: "#00e676"
                    },
                    {
                        label: "Up",
                        values: root.system.tx || [],
                        color: "#ff9800"
                    }
                ]
                suffix: " KB/s"
            }
        }
    }
    Component {
        id: metric
        Item {
            id: metricTile
            readonly property var plan: Adaptive.metricLayout(width,height,root.fontScale)
            readonly property real contentWidth: width - plan.pad*2
            readonly property bool failed: !root.v.stale && !!root.v.error
            Text {
                x: metricTile.plan.pad
                width: metricTile.contentWidth * (metricTile.plan.side ? .4 : 1)
                height: metricTile.height * (metricTile.plan.side ? .8 : .29)
                y: metricTile.plan.side ? metricTile.height*.1 : metricTile.height*.12
                horizontalAlignment: metricTile.plan.side ? Text.AlignLeft : Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.b.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: root.muted
                font.family: root.fontFamily
                font.pixelSize: metricTile.plan.titleSize
                fontSizeMode: Text.Fit
                minimumPixelSize: 6
            }
            Text {
                x: metricTile.plan.pad + metricTile.contentWidth * (metricTile.plan.side ? .45 : 0)
                width: metricTile.contentWidth * (metricTile.plan.side ? .55 : 1)
                height: metricTile.height * (metricTile.plan.side ? .8 : .5)
                y: metricTile.height * (metricTile.plan.side ? .1 : .41)
                horizontalAlignment: metricTile.plan.side ? Text.AlignRight : Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: metricTile.failed ? root.v.error : (root.v.text ?? "—") + (root.b.unit ? " " + root.b.unit : "")
                textFormat: Text.PlainText
                color: metricTile.failed ? "#ff9800" : root.fg
                font.bold: !metricTile.failed
                font.family: root.fontFamily
                font.pixelSize: metricTile.failed ? Math.min(14*root.fontScale,metricTile.plan.valueSize) : metricTile.plan.valueSize
                fontSizeMode: Text.Fit
                minimumPixelSize: 8
                elide: Text.ElideRight
            }
        }
    }
    Component {
        id: icon
        Item {
            id: shortcut
            readonly property bool side: width > height*1.65 && width>=96
            readonly property bool label: side || height>=60
            IconImage {
                id: symbol
                readonly property int extent: Math.max(1,Math.round(Math.min(80,shortcut.width*(shortcut.side ? .26:.64),shortcut.height*(shortcut.label && !shortcut.side ? .48:.68))))
                sourceSize: Qt.size(extent,extent)
                x: shortcut.side ? shortcut.width*.11 : (shortcut.width-width)/2
                y: shortcut.height*(shortcut.label && !shortcut.side ? .37:.5)-height/2
                color: root.fg
                source: "../assets/" + (root.b.path === "terminal" ? "terminal" : "settings") + ".svg"
            }
            Text {
                visible: shortcut.label
                x: shortcut.side ? symbol.x+symbol.width+shortcut.width*.06 : shortcut.width*.06
                width: shortcut.width*.94-x
                height: shortcut.height*(shortcut.side ? .7:.26)
                y: shortcut.height*(shortcut.side ? .5:.77)-height/2
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: shortcut.side ? Text.AlignLeft : Text.AlignHCenter
                fontSizeMode: Text.Fit
                minimumPixelSize: 7
                elide: Text.ElideRight
                text: root.b.title
                textFormat: Text.PlainText
                color: root.fg
                font.family: root.fontFamily
                font.pixelSize: 14 * root.fontScale
            }
        }
    }
    // --- 1. CPU 配色 (经典性能监控色: 绿 -> 黄 -> 红) ---
    function cpuColor(v) {
        var value = Math.max(0, Math.min(1, v));
        if (value < 0.4)
            return "#4CAF50"; // Green
        if (value < 0.7)
            return "#FFC107"; // Amber
        return "#FF5252"; // Red
    }

    // --- 2. 内存 配色 (科技冷色调: 蓝 -> 紫 -> 粉红) ---
    function memColor(v) {
        var value = Math.max(0, Math.min(1, v));
        if (value < 0.5)
            return "#2196F3"; // Blue
        if (value < 0.8)
            return "#9C27B0"; // Purple
        return "#E91E63"; // Pink/Red
    }

    // --- 3. 硬盘 配色 (数据存储色: 青 -> 橙 -> 红) ---
    function diskColor(v) {
        var value = Math.max(0, Math.min(1, v));
        if (value < 0.6)
            return "#00E5FF"; // Cyan
        if (value < 0.85)
            return "#FF9800"; // Orange
        return "#FF5252"; // Red
    }

    // --- 4. 电池 配色 (充电状态优先) ---
    function batteryColor(percent, powered) {
        if (powered)
            return "#00E676"; // Bright Green
        var p = Math.max(0, Math.min(100, percent));
        if (p >= 80)
            return "#4CAF50";
        if (p >= 30)
            return "#FFC107";
        if (p >= 15)
            return "#FF9800";
        return "#FF5252";
    }
}
