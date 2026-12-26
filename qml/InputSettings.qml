import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Page {
    id: page
    objectName: "inputSettings"
    readonly property var cfg: board.display
    readonly property var health: linuxMonitor ? linuxMonitor.health : ({})
    readonly property var telemetry: [
        ["ambientLux", "环境光", " lx", 0], ["brightness", "当前亮度", "%", 0],
        ["cpuTemp", "CPU 最高温度", " °C", 1], ["gpuTemp", "GPU 最高温度", " °C", 1],
        ["battery", "电量", "%", 0], ["batteryNote", "电池状态"],
        ["batteryVoltage", "电池电压", " V", 3], ["batteryCurrent", "电池电流", " mA", 1],
        ["batteryPower", "电池端功率", " W", 3], ["pmicTemp", "充电芯片温度", " °C", 1],
        ["batteryTemp", "电池温度", " °C", 1], ["batteryHealth", "驱动报告状态"],
        ["batteryCapacityRatio", "满充 / 设计容量", "%", 1], ["batteryCycles", "循环次数", "", 0]
    ]
    readonly property var paletteColors: board.preferences.colors[cfg.terminal_scheme]
    background: Rectangle { color: page.cfg.background }
    header: Rectangle {
        implicitHeight: 54
        color: page.cfg.surface
        RowLayout {
            anchors.fill: parent
            ToolButton {
                text: "‹"
                font.pixelSize: 30
                implicitWidth: 54
                palette.buttonText: page.cfg.foreground
                background: Item {}
                onClicked: page.StackView.view.pop()
            }
            Text {
                text: "终端、软键盘、顶栏与 OLED"
                font.pixelSize: 18
                font.bold: true
                color: page.cfg.foreground
                Layout.fillWidth: true
            }
        }
    }
    component ToggleSwitch: Switch {
        indicator: Rectangle {
            implicitWidth: 46
            implicitHeight: 26
            x: parent.leftPadding
            y: (parent.height - height) / 2
            radius: 13
            color: parent.checked ? page.cfg.accent : "#646464"
            Rectangle {
                width: 20; height: 20; radius: 10; y: 3
                x: 3 + 20 * parent.parent.visualPosition
                color: "white"
            }
        }
    }
    component Option: Rectangle {
        id: opt
        property string label
        default property alias control: contents.data
        Layout.fillWidth: true
        implicitHeight: 52
        color: page.cfg.surface
        radius: 10
        data: RowLayout {
            id: contents
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            Text {
                Layout.fillWidth: true
                text: opt.label
                color: page.cfg.foreground
                font.pixelSize: 15
                elide: Text.ElideRight
            }
        }
    }
    Flickable {
        anchors.fill: parent
        contentHeight: body.implicitHeight + 32
        flickableDirection: Flickable.VerticalFlick
        clip: true
        ColumnLayout {
            id: body
            x: 16
            y: 12
            width: parent.width - 32
            spacing: 10
            Text {
                visible: !!board.message
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: board.message
                color: "#ffb362"
            }
            GridLayout {
                columns: page.width > 680 ? 2 : 1
                Layout.fillWidth: true
                columnSpacing: 18
                rowSpacing: 10
                Repeater {
                    model: ["终端","软键盘","顶栏","OLED 保护","环境光与设备状态"]
                    ColumnLayout {
                        id: section
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        spacing: 6
                        Text { text: section.modelData; color: page.cfg.muted; font.pixelSize: 14 }
                        Repeater {
                            model: board.preferences.toggles.filter(o => o.group === section.modelData)
                            Option {
                                required property var modelData
                                label: modelData.label
                                ToggleSwitch {
                                    id: toggle
                                    objectName: modelData.key
                                    checked: page.cfg[modelData.key]
                                    palette.highlight: page.cfg.accent
                                    onClicked: board.edit("display", { [modelData.key]: checked })
                                }
                                TapHandler {
                                    onTapped: e => { if (e.position.x < toggle.x) board.edit("display", { [modelData.key]: !page.cfg[modelData.key] }) }
                                }
                            }
                        }
                        Option {
                            visible: section.modelData === "终端"
                            label: "终端字号"
                            ToolButton {
                                text: "−"
                                enabled: page.cfg.terminal_font_size > 12
                                palette.buttonText: page.cfg.foreground
                                onClicked: board.edit("display", {terminal_font_size: page.cfg.terminal_font_size - 1})
                            }
                            Text { text: page.cfg.terminal_font_size + " px"; color: page.cfg.foreground }
                            ToolButton {
                                text: "+"
                                enabled: page.cfg.terminal_font_size < 22
                                palette.buttonText: page.cfg.foreground
                                onClicked: board.edit("display", {terminal_font_size: page.cfg.terminal_font_size + 1})
                            }
                        }
                        Option {
                            visible: section.modelData === "终端"
                            label: "终端配色"
                            Text { text: page.cfg.terminal_scheme + "    ›"; color: page.cfg.accent }
                            TapHandler { onTapped: page.StackView.view.push("qrc:/MyDesktop/Backend/qml/TerminalColorSchemePage.qml") }
                        }
                        Option {
                            visible: section.modelData === "OLED 保护"
                            label: "常亮看板"
                            ToolButton {
                                text: "应用推荐值"
                                palette.buttonText: page.cfg.accent
                                onClicked: board.edit("display", { oled_shift:true, shift_interval:60, idle_dim_seconds:120, dim_percent:65, idle_black_seconds:0 })
                            }
                        }
                        Option {
                            visible: section.modelData === "OLED 保护"
                            label: "定时微移画面"
                            ToggleSwitch {
                                checked: page.cfg.oled_shift
                                palette.highlight: page.cfg.accent
                                onClicked: board.edit("display", { oled_shift: checked })
                            }
                        }
                        Option {
                            visible: section.modelData === "环境光与设备状态"
                            label: "自动亮度"
                            ToggleSwitch {
                                objectName: "auto_brightness"
                                checked: page.cfg.auto_brightness
                                onClicked: board.edit("display", {auto_brightness: checked})
                            }
                        }
                        Text {
                            visible: section.modelData === "环境光与设备状态" && page.cfg.auto_brightness
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: page.cfg.muted
                            font.pixelSize: 13
                            text: !standaloneDevice ? "独立看板模式下生效" :
                                  page.health.ambientLux == null ? "暂无照度数据，保持当前亮度" :
                                  "手动调整亮度后，自动调节暂停 30 秒"
                        }
                        Repeater {
                            model: section.modelData === "OLED 保护" ? [
                                {key:"shift_pixels", title:"微移幅度", unit:" px", values:[1,2,3,4]},
                                {key:"shift_interval", title:"微移间隔", unit:" 秒", values:[30,60,120,300]},
                                {key:"idle_dim_seconds", title:"空闲变暗", unit:" 秒", values:[0,60,120,300,600,1800].filter(n => !page.cfg.idle_black_seconds || n < page.cfg.idle_black_seconds)},
                                {key:"idle_black_seconds", title:"纯黑待机", unit:" 秒", values:[0,300,600,1800,3600,7200].filter(n => !n || n > page.cfg.idle_dim_seconds)},
                                {key:"dim_percent", title:"遮罩强度", unit:"%", values:[30,50,65,80,90]}
                            ] : section.modelData === "环境光与设备状态" && page.cfg.auto_brightness ? [
                                {key:"brightness_min", title:"最低亮度", unit:"%", values:[1,3,5,8,10,15,20,25,30,40,50,60,75,90].filter(n=>n<=page.cfg.brightness_max)},
                                {key:"brightness_max", title:"最高亮度", unit:"%", values:[5,10,15,20,25,30,40,50,60,70,75,80,90,100].filter(n=>n>=page.cfg.brightness_min)}
                            ] : []
                            Option {
                                required property var modelData
                                label: modelData.title
                                id: preset
                                readonly property int valueNow: page.cfg[modelData.key]
                                readonly property var choices: modelData.values.includes(valueNow) ? modelData.values :
                                                              modelData.values.concat(valueNow).sort((a,b) => a-b)
                                readonly property int pos: choices.indexOf(valueNow)
                                function step(delta) {
                                    board.edit("display", { [modelData.key]: choices[pos + delta] })
                                }
                                ToolButton {
                                    text: "−"
                                    enabled: preset.pos > 0
                                    palette.buttonText: page.cfg.foreground
                                    onClicked: preset.step(-1)
                                }
                                Text {
                                    text: preset.valueNow ? preset.valueNow + modelData.unit : "关闭"
                                    color: page.cfg.foreground
                                }
                                ToolButton {
                                    text: "+"
                                    enabled: preset.pos < preset.choices.length - 1
                                    palette.buttonText: page.cfg.foreground
                                    onClicked: preset.step(1)
                                }
                            }
                        }
                        Repeater {
                            model: section.modelData === "环境光与设备状态" ? page.telemetry : []
                            RowLayout {
                                required property var modelData
                                readonly property var value: page.health[modelData[0]]
                                visible: value != null
                                Layout.fillWidth: true
                                Layout.minimumHeight: 26
                                Text { text: parent.modelData[1]; color: page.cfg.muted; Layout.fillWidth: true }
                                Text {
                                    color: page.cfg.foreground
                                    text: typeof parent.value === "number" ? parent.value.toFixed(parent.modelData[3]) + parent.modelData[2] : (parent.value ?? "")
                                }
                            }
                        }
                        Text {
                            visible: section.modelData === "环境光与设备状态" && !!page.health.batteryEstimated
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: page.cfg.muted
                            font.pixelSize: 13
                            text: "电量由电压估算，充电芯片温度不代表电芯温度。"
                        }
                        Rectangle {
                            visible: section.modelData === "终端"
                            Layout.fillWidth: true
                            implicitHeight: 50
                            color: page.paletteColors[17]
                            radius: 10
                            Text {
                                anchors.centerIn: parent
                                text: "pulsar:~$ echo Hello"
                                font.family: "monospace"
                                font.pixelSize: page.cfg.terminal_font_size
                                color: page.paletteColors[16]
                            }
                        }
                    }
                }
            }
        }
    }
}
