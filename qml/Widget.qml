import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.impl

// Orbital's dashboard components, bound to a configurable block.
Item {
    id: root
    required property var b
    required property var v
    readonly property var system: board.values["@" + b.source] || ({})
    readonly property var info: system.info || ({})
    readonly property real fraction: Math.max(0, Math.min(1, Number(v.text || 0) / 100))
    readonly property color fg: b.css.color || "white"
    function speed(value) {
        if (value === undefined)
            return "—";
        if (value >= 1024)
            return (value / 1024).toFixed(1) + " MB/s";
        if (value < 1)
            return Math.round(value * 1024) + " B/s";
        return value.toFixed(1) + " KB/s";
    }
    Loader {
        anchors.margins: root.b.type === "history" ? 16 : root.b.type === "network" ? (root.width > 350 ? 20 : 12) : 0
        anchors.fill: parent
        sourceComponent: ({
                ring: ring,
                network: network,
                history: history,
                icon: icon
            })[root.b.type] || metric
    }
    Component {
        id: ring
        ColumnLayout {
            spacing: 15
            Item {
                Layout.fillHeight: true
            }
            CircleProgress {
                Layout.preferredWidth: 90
                Layout.preferredHeight: 90
                Layout.alignment: Qt.AlignHCenter
                value: root.fraction
                centerText: root.v.text !== undefined ? Math.round(root.fraction * 100) + "%" : "—"
                subText: root.b.title
                primaryColor: {
                    switch (root.b.path) {
                    case "cpu":
                        return cpuColor(value);
                    case "memory":
                        return memColor(value);
                    case "disk":
                        return diskColor(value);
                    case "battery":
                        return batteryColor(value * 100, root.info.batteryNote);
                    default:
                        return root.b.color;
                    }
                }
                textColor: root.fg
            }
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 4
                visible: root.b.path === "cpu" && !root.v.error
                Repeater {
                    model: (root.info.cores || []).slice(0, Math.max(1, Math.floor((root.width - 20) / 12)))
                    Rectangle {
                        width: 8
                        height: 8
                        radius: 2
                        color: cpuColor(modelData)
                    }
                }
            }
            Text {
                visible: root.b.path !== "cpu" || !!root.v.error
                Layout.alignment: Qt.AlignHCenter
                text: root.v.error || root.info[root.b.path + "Note"] || root.b.source
                textFormat: Text.PlainText
                color: "#aaa"
                font.pixelSize: 12
            }
            Item {
                Layout.fillHeight: true
            }
        }
    }
    Component {
        id: network
        RowLayout {
            spacing: 12
            Column {
                spacing: 2
                Layout.fillWidth: true
                Text {
                    text: root.b.title
                    textFormat: Text.PlainText
                    color: root.fg
                    font.bold: true
                    font.pixelSize: 16
                }
                Text {
                    text: "Total Traffic"
                    color: "#888"
                    font.pixelSize: 12
                }
            }
            Repeater {
                model: ["rx", "tx"]
                Column {
                    spacing: 2
                    Text {
                        text: (index ? "↑ " : "↓ ") + root.speed(root.info[modelData])
                        anchors.right: parent.right
                        color: index ? "#ff9800" : "#00e676"
                        font.pixelSize: root.width < 365 ? 12 : 15
                        font.bold: true
                    }
                    Text {
                        text: index ? "Upload" : "Download"
                        color: "#888"
                        font.pixelSize: 10
                        anchors.right: parent.right
                    }
                }
            }
        }
    }
    Component {
        id: history
        ColumnLayout {
            spacing: 12
            Text {
                text: root.b.title
                textFormat: Text.PlainText
                font.pixelSize: 16
                font.bold: true
                color: root.fg
            }
            LineChart {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                chartTitle: "CPU Usage"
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
            Rectangle {
                Layout.fillWidth: true
                height: 2
                color: "#333"
            }
            LineChart {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                chartTitle: "Memory Usage"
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
            Rectangle {
                Layout.fillWidth: true
                height: 2
                color: "#333"
            }
            LineChart {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                chartTitle: "Network I/O"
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
        Column {
            spacing: 10
            topPadding: height / 2 - 28
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.b.title
                textFormat: Text.PlainText
                color: "#aaa"
                font.pixelSize: 14
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: (root.v.text ?? "—") + " " + root.b.unit
                textFormat: Text.PlainText
                color: root.fg
                font.bold: true
                font.pixelSize: 23
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.v.error || ""
                color: "#ff9800"
                font.pixelSize: 12
                visible: !!text
            }
        }
    }
    Component {
        id: icon
        ColumnLayout {
            spacing: 8
            Item {
                Layout.fillHeight: true
            }
            IconImage {
                Layout.alignment: Qt.AlignHCenter
                sourceSize: Qt.size(36, 36)
                color: root.fg
                source: "../assets/" + (root.b.path === "terminal" ? "terminal" : "settings") + ".svg"
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.b.title
                textFormat: Text.PlainText
                color: root.fg
                font.pixelSize: 13
            }
            Item {
                Layout.fillHeight: true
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
    function batteryColor(percent, state) {
        if (state === "Charging")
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
